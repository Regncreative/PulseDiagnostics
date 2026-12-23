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
import '../../application/inventory_controller.dart';
import '../../application/evtx_import_controller.dart';
import '../../application/metric_recording_controller.dart';
import '../../application/moment_controller.dart';
import '../../application/reports_controller.dart';
import '../../application/settings_controller.dart';
import '../../application/shell_navigation.dart';
import '../../application/timeline_session_controller.dart';
import '../../application/timeline_window_controller.dart';
import '../../application/week_history_controller.dart';
import '../../features/history/widgets/moment_bar.dart';
import '../../ipc/pulse_ipc_client.dart';
import '../assistant/assistant_host.dart';
import '../assistant/assistant_page.dart';
import '../components/pulse_content_frame.dart';
import '../components/connection_indicator.dart';
import '../components/pulse_top_bar.dart';
import '../crashes/crashes_page.dart';
import '../diagnostics/diagnostics_page.dart';
import '../health/health_view_models.dart';
import '../health/system_health_page.dart';
import '../history/history_notice.dart';
import '../history/history_page.dart';
import '../inventory/inventory_page.dart';
import '../reports/reports_page.dart';
import '../settings/settings_page.dart';
import '../timeline/timeline_page.dart';
import '../utils/pulse_snack.dart';
import 'command_palette.dart';
import 'shell_page_stack.dart';

/// Shell page indices. Append new pages: indices are stable ids (the order in
/// the top bar and the Ctrl+number shortcuts are set separately below).
abstract final class PulseShellPages {
  static const timeline = 0;
  static const health = 1;
  static const inventory = 2;
  static const reports = 3;
  static const diagnostics = 4;
  static const settings = 5;
  static const assistant = 6;
  static const crashes = 7;
  static const history = 8;
  static const count = 9;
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
  late final List<Widget> _pages = [
    for (var i = 0; i < PulseShellPages.count; i++)
      KeyedSubtree(
        key: ValueKey('shell-page-$i'),
        child: _pageFor(i, _titles[i]),
      ),
  ];

  static const _pageItems = [
    PulseNavItem(
      label: 'Timeline',
      pageIndex: PulseShellPages.timeline,
      shortcut: 'Ctrl+1',
    ),
    PulseNavItem(
      label: 'Crashes',
      pageIndex: PulseShellPages.crashes,
      shortcut: 'Ctrl+2',
    ),
    PulseNavItem(
      label: 'System Health',
      pageIndex: PulseShellPages.health,
      shortcut: 'Ctrl+3',
    ),
    PulseNavItem(
      label: 'History',
      pageIndex: PulseShellPages.history,
      shortcut: 'Ctrl+8',
    ),
    PulseNavItem(
      label: 'Inventory',
      pageIndex: PulseShellPages.inventory,
      shortcut: 'Ctrl+4',
    ),
    PulseNavItem(
      label: 'Reports',
      pageIndex: PulseShellPages.reports,
      shortcut: 'Ctrl+5',
    ),
    PulseNavItem(
      label: 'Diagnostics',
      pageIndex: PulseShellPages.diagnostics,
      shortcut: 'Ctrl+6',
    ),
    PulseNavItem(label: 'Assistant', pageIndex: PulseShellPages.assistant),
  ];

  static const _settingsItem = PulseNavItem(
    label: 'Settings',
    pageIndex: PulseShellPages.settings,
    shortcut: 'Ctrl+7',
  );

  /// Ctrl+1…8. A page keeps its number when another one joins the top bar.
  static const _shortcutPages = [
    PulseShellPages.timeline,
    PulseShellPages.crashes,
    PulseShellPages.health,
    PulseShellPages.inventory,
    PulseShellPages.reports,
    PulseShellPages.diagnostics,
    PulseShellPages.settings,
    PulseShellPages.history,
  ];

  static const _digitKeys = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
    LogicalKeyboardKey.digit8,
  ];

  /// Pages that look at a moment (ADR-018 B2).
  static const _pagesWithTimeBar = {
    PulseShellPages.timeline,
    PulseShellPages.health,
  };

  static const _titles = [
    'Timeline',
    'System Health',
    'Inventory',
    'Reports',
    'Diagnostics',
    'Settings',
    'Assistant',
    'Crashes',
    'History',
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
    // The 24 hours first: the window of the Timeline is a part of them.
    context
        .read<MomentController>()
        .setPageVisible(_pagesWithTimeBar.contains(index));
    context
        .read<TimelineWindowController>()
        .setPageVisible(index == PulseShellPages.timeline);
    context
        .read<WeekHistoryController>()
        .setPageVisible(index == PulseShellPages.history);
    context
        .read<CrashHistoryController>()
        .setPageVisible(index == PulseShellPages.crashes);
    if (index == PulseShellPages.diagnostics) {
      diag.frameMetrics.noteRebuild();
      diag.startPolling();
    } else {
      diag.stopPolling();
    }
    if (index == PulseShellPages.diagnostics ||
        index == PulseShellPages.settings) {
      // Both show whether the history is recorded and how large it is.
      unawaited(context.read<MetricRecordingController>().refresh());
    }
    context
        .read<InventoryController>()
        .setPageVisible(index == PulseShellPages.inventory);
    context
        .read<ReportsController>()
        .setPageVisible(index == PulseShellPages.reports);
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

    void go(int page) => _selectPage(page);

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
        PulseSnack.error(context, 'Failed: $e');
      }
    }

    return [
      PulseCommand(
        id: 'nav.timeline',
        title: 'Go to Timeline',
        icon: LucideIcons.listTree,
        keywords: const ['navigate', 'page'],
        onInvoke: () => go(PulseShellPages.timeline),
      ),
      PulseCommand(
        id: 'nav.crashes',
        title: 'Go to Crashes',
        subtitle: 'Blue screens, app crashes and restarts',
        icon: LucideIcons.octagonAlert,
        keywords: const ['navigate', 'page', 'crash', 'bsod', 'blue screen'],
        onInvoke: () => go(PulseShellPages.crashes),
      ),
      PulseCommand(
        id: 'nav.health',
        title: 'Go to System Health',
        icon: LucideIcons.heartPulse,
        keywords: const ['navigate', 'page', 'health'],
        onInvoke: () => go(PulseShellPages.health),
      ),
      PulseCommand(
        id: 'nav.history',
        title: 'Go to History',
        subtitle: 'The last seven days',
        icon: LucideIcons.history,
        keywords: const ['navigate', 'page', 'week', 'past', 'days'],
        onInvoke: () => go(PulseShellPages.history),
      ),
      PulseCommand(
        id: 'nav.inventory',
        title: 'Go to Inventory',
        icon: LucideIcons.packageSearch,
        keywords: const ['navigate', 'page', 'services', 'drivers', 'software'],
        onInvoke: () => go(PulseShellPages.inventory),
      ),
      PulseCommand(
        id: 'nav.reports',
        title: 'Go to Reports',
        icon: LucideIcons.fileText,
        keywords: const ['navigate', 'page', 'export'],
        onInvoke: () => go(PulseShellPages.reports),
      ),
      PulseCommand(
        id: 'nav.diagnostics',
        title: 'Go to Diagnostics',
        icon: LucideIcons.activity,
        keywords: const ['navigate', 'page'],
        onInvoke: () => go(PulseShellPages.diagnostics),
      ),
      PulseCommand(
        id: 'nav.settings',
        title: 'Go to Settings',
        icon: LucideIcons.settings,
        keywords: const ['navigate', 'page', 'preferences'],
        onInvoke: () => go(PulseShellPages.settings),
      ),
      PulseCommand(
        id: 'nav.assistant',
        title: 'Go to Assistant',
        subtitle: 'Local AI diagnostics chat',
        icon: LucideIcons.bot,
        keywords: const ['assistant', 'ai', 'chat', 'ollama', 'lm studio'],
        onInvoke: () => go(PulseShellPages.assistant),
      ),
      PulseCommand(
        id: 'theme.cycle',
        title: 'Toggle theme',
        subtitle: 'Cycle light / dark / system',
        icon: LucideIcons.sun,
        keywords: const ['appearance', 'dark', 'light', 'system'],
        onInvoke: () {
          settings.cycleThemeMode();
        },
      ),
      PulseCommand(
        id: 'health.cpu',
        title: 'Open CPU panel',
        icon: LucideIcons.cpu,
        keywords: const ['health', 'panel'],
        onInvoke: () => openHealthPanel(HealthPanelKind.cpu),
      ),
      PulseCommand(
        id: 'health.memory',
        title: 'Open Memory panel',
        icon: LucideIcons.memoryStick,
        keywords: const ['health', 'panel', 'ram'],
        onInvoke: () => openHealthPanel(HealthPanelKind.memory),
      ),
      PulseCommand(
        id: 'health.gpu',
        title: 'Open GPU panel',
        icon: LucideIcons.circuitBoard,
        keywords: const ['health', 'panel'],
        onInvoke: () => openHealthPanel(HealthPanelKind.gpu),
      ),
      PulseCommand(
        id: 'health.network',
        title: 'Open Network panel',
        icon: LucideIcons.wifi,
        keywords: const ['health', 'panel'],
        onInvoke: () => openHealthPanel(HealthPanelKind.network),
      ),
      PulseCommand(
        id: 'health.disk',
        title: 'Open Disk panel',
        icon: LucideIcons.hardDrive,
        keywords: const ['health', 'panel', 'storage'],
        onInvoke: () => openHealthPanel(HealthPanelKind.disk),
      ),
      PulseCommand(
        id: 'health.hardware',
        title: 'Open Hardware panel',
        icon: LucideIcons.thermometer,
        keywords: const ['health', 'panel', 'sensors'],
        onInvoke: () => openHealthPanel(HealthPanelKind.hardware),
      ),
      PulseCommand(
        id: 'settings.export',
        title: 'Export settings',
        icon: LucideIcons.download,
        keywords: const ['backup', 'json'],
        onInvoke: () {
          exportSettings();
        },
      ),
      PulseCommand(
        id: 'search.focus',
        title: 'Focus search',
        subtitle: 'Open command palette',
        icon: LucideIcons.search,
        keywords: const ['find', 'command'],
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
    final themeLabel = switch (
        context.select<SettingsController, String>((s) => s.themeMode)) {
      'light' => 'Light',
      'system' => 'same as Windows',
      _ => 'Dark',
    };

    // Do not watch IPC here — that rebuilt the entire page tree (and every
    // MouseRegion) on each connection tick. The status dot is isolated below.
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
                PulseTopBar(
                  selectedIndex: _index,
                  onSelected: _selectPage,
                  pages: _pageItems,
                  settingsPage: _settingsItem,
                  status: const _ServiceStatus(),
                  onOpenSearch: () => _openCommandPalette(),
                  onCycleTheme: () =>
                      context.read<SettingsController>().cycleThemeMode(),
                  themeLabel: themeLabel,
                ),
                const HistoryNotice(),
                Expanded(
                  child: PulseContentFrame(
                    // Keep every page Element alive. AnimatedSwitcher was
                    // fading through a transparent frame (canvas flash)
                    // and disposing Inventory on every leave.
                    child: ShellPageStack(index: _index, pages: _pages),
                  ),
                ),
                if (_pagesWithTimeBar.contains(_index))
                  _TimeBar(onTimeline: _index == PulseShellPages.timeline),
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
      case PulseShellPages.history:
        return HistoryPage(title: title);
      default:
        return SettingsPage(title: title);
    }
  }
}

/// The time bar, unless there is no past to show: without the service, with
/// one that does not record, or over an opened .evtx file.
class _TimeBar extends StatelessWidget {
  const _TimeBar({required this.onTimeline});

  final bool onTimeline;

  @override
  Widget build(BuildContext context) {
    final connected = context.select<PulseIpcClient, bool>(
      (c) => c.status.state == IpcConnectionState.connected,
    );
    final tooOld = context.select<MetricRecordingController, bool>(
      (c) => c.serviceTooOld,
    );
    final viewingFile = onTimeline &&
        context.select<EvtxImportController, bool>((c) => c.current != null);
    if (!connected || tooOld || viewingFile) return const SizedBox.shrink();
    return MomentBar(showsWindow: onTimeline);
  }
}

/// Top bar: a calm status dot for PulseService with one word beside it.
/// Rebuilds only when the connection state or service version changes.
class _ServiceStatus extends StatelessWidget {
  const _ServiceStatus();

  static const double _dotSize = 7;

  @override
  Widget build(BuildContext context) {
    final state = context.select<PulseIpcClient, IpcConnectionState>(
      (c) => c.status.state,
    );
    final version = context.select<PulseIpcClient, String>(
      (c) => c.status.serviceVersion,
    );
    final (word, status) = switch (state) {
      IpcConnectionState.connected => ('Watching', 'PulseService connected'),
      IpcConnectionState.connecting => (
          'Connecting',
          'Connecting to PulseService',
        ),
      IpcConnectionState.error => ('Offline', 'PulseService unavailable'),
      IpcConnectionState.disconnected => ('Offline', 'PulseService offline'),
    };
    final message = version.isEmpty ? status : '$status · v$version';
    return Tooltip(
      message: message,
      excludeFromSemantics: true,
      child: Semantics(
        label: message,
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConnectionDot(state: state, size: _dotSize),
            const SizedBox(width: 2),
            Text(
              word,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: PulseTokens.textSecondary,
                    fontWeight: FontWeight.w400,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
