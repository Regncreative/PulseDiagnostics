import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../app/dev_flags.dart';
import '../../app/theme/pulse_theme.dart';
import '../../app/theme/pulse_window_chrome.dart';
import '../../application/crash_history_controller.dart';
import '../../application/diagnostics_controller.dart';
import '../../application/health_navigation.dart';
import '../../application/settings_controller.dart';
import '../../application/shell_navigation.dart';
import '../../application/timeline_session_controller.dart';
import '../../ipc/pulse_ipc_client.dart';
import '../../l10n/l10n.dart';
import '../assistant/assistant_host.dart';
import '../assistant/assistant_page.dart';
import '../components/pulse_content_frame.dart';
import '../components/connection_indicator.dart';
import '../components/pulse_nav_rail.dart';
import '../components/pulse_title_bar.dart';
import '../crashes/crashes_page.dart';
import '../diagnostics/diagnostics_page.dart';
import '../health/health_view_models.dart';
import '../health/system_health_page.dart';
import '../inventory/inventory_page.dart';
import '../reports/reports_page.dart';
import '../settings/settings_page.dart';
import '../timeline/timeline_page.dart';
import '../utils/pulse_snack.dart';
import 'command_palette.dart';
import 'shell_page_stack.dart';

/// Sidebar / shell page indices. Append new pages: indices are stable ids
/// (the rail order and Ctrl+number shortcuts are set separately below).
abstract final class PulseShellPages {
  static const timeline = 0;
  static const health = 1;
  static const inventory = 2;
  static const reports = 3;
  static const diagnostics = 4;
  static const settings = 5;
  static const assistant = 6;
  static const crashes = 7;
  static const count = 8;
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = kStartPage >= 0 && kStartPage < PulseShellPages.count
      ? kStartPage
      : PulseShellPages.timeline;
  bool _paletteOpen = false;
  ShellNavigation? _shellNav;

  /// Stable page instances — ShellPageStack keeps state alive so Timeline ↔
  /// Inventory never tears down Inventory (root cause of the open flash).
  /// Made again only when the language changes; the keys keep the state then.
  List<Widget> _pages = const [];
  String? _pagesLanguage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final texts = context.l10n;
    if (texts.localeName == _pagesLanguage) return;
    _pagesLanguage = texts.localeName;
    _pages = [
      for (var i = 0; i < PulseShellPages.count; i++)
        KeyedSubtree(
          key: ValueKey('shell-page-$i'),
          child: _pageFor(i, _pageTitle(texts, i)),
        ),
    ];
  }

  static String _pageTitle(PulseLocalizations texts, int page) =>
      switch (page) {
        PulseShellPages.timeline => texts.pageTimeline,
        PulseShellPages.health => texts.pageHealth,
        PulseShellPages.inventory => texts.pageInventory,
        PulseShellPages.reports => texts.pageReports,
        PulseShellPages.diagnostics => texts.pageDiagnostics,
        PulseShellPages.assistant => texts.pageAssistant,
        PulseShellPages.crashes => texts.pageCrashes,
        _ => texts.pageSettings,
      };

  /// Page title with its shortcut, such as "Timeline (Ctrl+1)".
  static String _pageTooltip(PulseLocalizations texts, int page) {
    final position = _shortcutPages.indexOf(page);
    return '${_pageTitle(texts, page)} (Ctrl+${position + 1})';
  }

  static List<PulseNavItem> _primaryNav(PulseLocalizations texts) => [
    for (final (page, label, icon) in [
      (PulseShellPages.timeline, texts.railTimeline, LucideIcons.listTree),
      (PulseShellPages.crashes, texts.railCrashes, LucideIcons.octagonAlert),
      (PulseShellPages.health, texts.railHealth, LucideIcons.heartPulse),
      (
        PulseShellPages.inventory,
        texts.railInventory,
        LucideIcons.packageSearch,
      ),
      (PulseShellPages.reports, texts.railReports, LucideIcons.fileText),
      (
        PulseShellPages.diagnostics,
        texts.railDiagnostics,
        LucideIcons.stethoscope,
      ),
    ])
      PulseNavItem(
        label: label,
        icon: icon,
        pageIndex: page,
        tooltip: _pageTooltip(texts, page),
      ),
  ];

  static List<PulseNavItem> _secondaryNav(PulseLocalizations texts) => [
    PulseNavItem(
      label: texts.railAssistant,
      icon: LucideIcons.sparkles,
      pageIndex: PulseShellPages.assistant,
      tooltip: texts.assistantTooltip,
    ),
    PulseNavItem(
      label: texts.railSettings,
      icon: LucideIcons.settings,
      pageIndex: PulseShellPages.settings,
      tooltip: _pageTooltip(texts, PulseShellPages.settings),
    ),
  ];

  /// Ctrl+1…7 follow the rail from the top.
  static const _shortcutPages = [
    PulseShellPages.timeline,
    PulseShellPages.crashes,
    PulseShellPages.health,
    PulseShellPages.inventory,
    PulseShellPages.reports,
    PulseShellPages.diagnostics,
    PulseShellPages.settings,
  ];

  static const _digitKeys = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncPageVisibility(_index);
      _shellNav = context.read<ShellNavigation>();
      _shellNav!.addListener(_onShellNavigation);
      _onShellNavigation();
    });
  }

  @override
  void dispose() {
    _shellNav?.removeListener(_onShellNavigation);
    super.dispose();
  }

  void _onShellNavigation() {
    final nav = _shellNav;
    if (nav == null || !mounted) return;
    final page = nav.pendingShellPage;
    final panel = nav.pendingHealthPanel;
    final clearPanel = nav.clearHealthPanel;
    if (page == null && panel == null && !clearPanel) return;

    if (page != null) {
      _selectPage(page);
    }
    final healthNav = context.read<HealthNavigation>();
    if (clearPanel) {
      healthNav.clearPanel();
    } else if (panel != null) {
      healthNav.openPanel(panel);
    }
    nav.consume();
  }

  void _selectPage(int index) {
    if (index < 0 || index >= PulseShellPages.count) return;
    if (_index == index) return;
    setState(() => _index = index);
    _syncPageVisibility(index);
  }

  /// ShellPageStack keeps pages mounted — visibility side-effects must be driven
  /// by the shell, not by State.deactivate (which no longer fires on nav).
  void _syncPageVisibility(int index) {
    final timeline = context.read<TimelineSessionController>();
    final diag = context.read<DiagnosticsController>();
    unawaited(timeline.setPageVisible(index == PulseShellPages.timeline));
    context
        .read<CrashHistoryController>()
        .setPageVisible(index == PulseShellPages.crashes);
    if (index == PulseShellPages.diagnostics) {
      diag.frameMetrics.noteRebuild();
      diag.startPolling();
    } else {
      diag.stopPolling();
    }
    if (index == PulseShellPages.inventory) {
      // Inventory may have mounted before IPC was ready — nudge a load.
      InventoryPage.visibilityTick.value++;
    }
  }

  Future<void> _openCommandPalette({String initialQuery = ''}) async {
    if (_paletteOpen || !mounted) return;
    _paletteOpen = true;
    try {
      await showCommandPalette(
        context,
        initialQuery: initialQuery,
        commands: _buildCommands(),
      );
    } finally {
      _paletteOpen = false;
    }
  }

  List<PulseCommand> _buildCommands() {
    final settings = context.read<SettingsController>();
    final healthNav = context.read<HealthNavigation>();
    final texts = context.l10n;

    /// The English name stays findable in every language: guides and issue
    /// reports use it.
    PulseCommand goTo(
      int page, {
      required String id,
      required IconData icon,
      String? subtitle,
      List<String> keywords = const [],
    }) => PulseCommand(
      id: id,
      title: texts.paletteGoToPage(_pageTitle(texts, page)),
      subtitle: subtitle,
      icon: icon,
      keywords: [
        'navigate',
        'page',
        _pageTitle(englishTexts, page),
        ...keywords,
      ],
      onInvoke: () => _selectPage(page),
    );

    void openHealthPanel(HealthPanelKind kind) {
      _selectPage(PulseShellPages.health);
      healthNav.openPanel(kind);
    }

    Future<void> exportSettings() async {
      try {
        final saved = await settings.exportSettingsJson();
        if (!mounted) return;
        PulseSnack.success(context, saved.summary);
      } catch (e) {
        if (!mounted) return;
        PulseSnack.error(context, texts.messageFailed('$e'));
      }
    }

    PulseCommand openPanel(
      HealthPanelKind kind, {
      required String id,
      required String panel,
      required IconData icon,
      List<String> keywords = const [],
    }) => PulseCommand(
      id: id,
      title: texts.paletteOpenPanel(panel),
      icon: icon,
      keywords: ['health', 'panel', ...keywords],
      onInvoke: () => openHealthPanel(kind),
    );

    return [
      goTo(
        PulseShellPages.timeline,
        id: 'nav.timeline',
        icon: LucideIcons.listTree,
      ),
      goTo(
        PulseShellPages.crashes,
        id: 'nav.crashes',
        subtitle: texts.paletteCrashesNote,
        icon: LucideIcons.octagonAlert,
        keywords: const ['crash', 'bsod', 'blue screen'],
      ),
      goTo(
        PulseShellPages.health,
        id: 'nav.health',
        icon: LucideIcons.heartPulse,
      ),
      goTo(
        PulseShellPages.inventory,
        id: 'nav.inventory',
        icon: LucideIcons.packageSearch,
        keywords: const ['services', 'drivers', 'software'],
      ),
      goTo(
        PulseShellPages.reports,
        id: 'nav.reports',
        icon: LucideIcons.fileText,
        keywords: const ['export'],
      ),
      goTo(
        PulseShellPages.diagnostics,
        id: 'nav.diagnostics',
        icon: LucideIcons.activity,
      ),
      goTo(
        PulseShellPages.settings,
        id: 'nav.settings',
        icon: LucideIcons.settings,
        keywords: const ['preferences', 'language', 'dil'],
      ),
      goTo(
        PulseShellPages.assistant,
        id: 'nav.assistant',
        subtitle: texts.paletteAssistantNote,
        icon: LucideIcons.bot,
        keywords: const ['ai', 'chat', 'ollama', 'lm studio'],
      ),
      PulseCommand(
        id: 'theme.cycle',
        title: texts.paletteToggleTheme,
        subtitle: texts.paletteToggleThemeNote,
        icon: LucideIcons.sun,
        keywords: const ['theme', 'appearance', 'dark', 'light', 'system'],
        onInvoke: () {
          settings.cycleThemeMode();
        },
      ),
      openPanel(
        HealthPanelKind.cpu,
        id: 'health.cpu',
        panel: texts.panelCpu,
        icon: LucideIcons.cpu,
      ),
      openPanel(
        HealthPanelKind.memory,
        id: 'health.memory',
        panel: texts.panelMemory,
        icon: LucideIcons.memoryStick,
        keywords: const ['memory', 'ram'],
      ),
      openPanel(
        HealthPanelKind.gpu,
        id: 'health.gpu',
        panel: texts.panelGpu,
        icon: LucideIcons.circuitBoard,
      ),
      openPanel(
        HealthPanelKind.network,
        id: 'health.network',
        panel: texts.panelNetwork,
        icon: LucideIcons.wifi,
        keywords: const ['network'],
      ),
      openPanel(
        HealthPanelKind.disk,
        id: 'health.disk',
        panel: texts.panelDisk,
        icon: LucideIcons.hardDrive,
        keywords: const ['storage'],
      ),
      openPanel(
        HealthPanelKind.hardware,
        id: 'health.hardware',
        panel: texts.panelHardware,
        icon: LucideIcons.thermometer,
        keywords: const ['hardware', 'sensors'],
      ),
      PulseCommand(
        id: 'settings.export',
        title: texts.exportSettingsTitle,
        icon: LucideIcons.download,
        keywords: const ['export', 'settings', 'backup', 'json'],
        onInvoke: () {
          exportSettings();
        },
      ),
      PulseCommand(
        id: 'search.focus',
        title: texts.paletteFocusSearch,
        subtitle: texts.paletteFocusSearchNote,
        icon: LucideIcons.search,
        keywords: const ['find', 'search', 'command'],
        onInvoke: () {
          // Palette already closed; reopen empty for focus.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _openCommandPalette();
          });
        },
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // Bind the whole shell + active page to Material theme animation frames so
    // PulseTokens.* never lag behind Dark/Light switches.
    final materialTheme = Theme.of(context);
    final pulse = materialTheme.extension<PulseThemeData>();
    if (pulse != null) {
      PulseThemeScope.sync(pulse);
    }
    PulseWindowChrome.syncLater(materialTheme.brightness);
    final texts = context.l10n;

    // Do not watch IPC here — that rebuilt the entire page tree (and every
    // MouseRegion) on each connection tick. Sidebar status is isolated below.
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            () => _openCommandPalette(),
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
            () => _openCommandPalette(),
        for (final (index, key) in _shortcutPages.indexed) ...{
          SingleActivator(_digitKeys[index], control: true): () =>
              _selectPage(key),
          SingleActivator(_digitKeys[index], meta: true): () =>
              _selectPage(key),
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: PulseTokens.canvas,
          body: AssistantHost(
            child: Column(
              children: [
                PulseTitleBar(
                  onOpenSearch: () => _openCommandPalette(),
                ),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          PulseTokens.shellGutter,
                          0,
                          0,
                          PulseTokens.shellGutter,
                        ),
                        child: PulseNavRail(
                          selectedIndex: _index,
                          onSelected: _selectPage,
                          primaryItems: _primaryNav(texts),
                          secondaryItems: _secondaryNav(texts),
                          footer: const _RailServiceStatus(),
                        ),
                      ),
                      Expanded(
                        child: ColoredBox(
                          color: PulseTokens.canvas,
                          child: PulseContentFrame(
                            // Keep every page Element alive. AnimatedSwitcher was
                            // fading through a transparent frame (canvas flash)
                            // and disposing Inventory on every leave.
                            child: ShellPageStack(index: _index, pages: _pages),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pageFor(int index, String title) {
    switch (index) {
      case PulseShellPages.timeline:
        return TimelinePage(title: title);
      case PulseShellPages.health:
        return SystemHealthPage(title: title);
      case PulseShellPages.inventory:
        return InventoryPage(title: title);
      case PulseShellPages.reports:
        return ReportsPage(title: title);
      case PulseShellPages.diagnostics:
        return DiagnosticsPage(title: title);
      case PulseShellPages.settings:
        return SettingsPage(title: title);
      case PulseShellPages.assistant:
        return AssistantPage(title: title);
      case PulseShellPages.crashes:
        return CrashesPage(title: title);
      default:
        return SettingsPage(title: title);
    }
  }
}

/// Rail footer: a calm status dot for PulseService. Rebuilds only when the
/// connection state or service version changes.
class _RailServiceStatus extends StatelessWidget {
  const _RailServiceStatus();

  static const double _dotSize = 9;
  static const double _hitSize = 44;

  @override
  Widget build(BuildContext context) {
    final state = context.select<PulseIpcClient, IpcConnectionState>(
      (c) => c.status.state,
    );
    final version = context.select<PulseIpcClient, String>(
      (c) => c.status.serviceVersion,
    );
    final texts = context.l10n;
    final status = switch (state) {
      IpcConnectionState.connected => texts.serviceConnected,
      IpcConnectionState.connecting => texts.serviceConnecting,
      IpcConnectionState.error => texts.serviceUnavailable,
      IpcConnectionState.disconnected => texts.serviceOffline,
    };
    final message = version.isEmpty ? status : '$status · v$version';
    return Tooltip(
      message: message,
      preferBelow: false,
      child: Semantics(
        label: message,
        child: SizedBox(
          width: _hitSize,
          height: _hitSize,
          child: Center(child: ConnectionDot(state: state, size: _dotSize)),
        ),
      ),
    );
  }
}
