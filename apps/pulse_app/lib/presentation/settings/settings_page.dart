import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:pulse_protocol/pulse_constants.dart';

import '../../application/assistant_controller.dart';
import '../../application/diagnostics_controller.dart';
import '../../application/settings_controller.dart';
import '../../application/shell_navigation.dart';
import '../../application/timeline_library_controller.dart';
import '../../application/timeline_session_controller.dart';
import '../../application/update_check_controller.dart';
import '../../app/theme/pulse_theme.dart';
import '../../assistant/local_ai_http.dart';
import '../../features/explanations/explanation_translations.dart';
import '../../ipc/pulse_ipc_client.dart';
import '../../l10n/l10n.dart';
import '../../platform/browser.dart';
import '../../platform/local_ai_token_store.dart';
import '../../platform/pulse_deployment.dart';
import '../components/pulse_app_bar.dart';
import '../components/pulse_badge.dart';
import '../components/pulse_button.dart';
import '../components/pulse_card.dart';
import '../components/pulse_section_header.dart';
import '../utils/pulse_formatters.dart';
import '../utils/pulse_snack.dart';
import '../utils/pulse_user_errors.dart';
import 'settings_category.dart';

/// Choices for the number of events kept in memory.
const _timelineCaps = [500, 2000, 10000, 50000, 100000];

/// Choices for the minutes between two notifications of one alert.
const _cooldownMinutes = [5, 15, 30, 60];

/// Snaps a stored value onto one of the [choices] of a dropdown.
int _nearest(int value, List<int> choices) => choices.reduce(
  (best, choice) =>
      (value - choice).abs() < (value - best).abs() ? choice : best,
);

extension on SettingsCategoryId {
  String label(PulseLocalizations texts) => switch (this) {
        SettingsCategoryId.general => texts.settingsGeneral,
        SettingsCategoryId.appearance => texts.settingsAppearance,
        SettingsCategoryId.background => texts.settingsBackground,
        SettingsCategoryId.systemHealth => texts.pageHealth,
        SettingsCategoryId.timeline => texts.pageTimeline,
        SettingsCategoryId.diagnostics => texts.pageDiagnostics,
        SettingsCategoryId.performance => texts.settingsPerformance,
        SettingsCategoryId.privacy => texts.settingsPrivacy,
        SettingsCategoryId.updates => texts.settingsUpdates,
        SettingsCategoryId.developer => texts.settingsDeveloper,
      };

  String note(PulseLocalizations texts) => switch (this) {
        SettingsCategoryId.general => texts.settingsGeneralNote,
        SettingsCategoryId.appearance => texts.settingsAppearanceNote,
        SettingsCategoryId.background => texts.settingsBackgroundNote,
        SettingsCategoryId.systemHealth => texts.settingsHealthNote,
        SettingsCategoryId.timeline => texts.settingsTimelineNote,
        SettingsCategoryId.diagnostics => texts.settingsDiagnosticsNote,
        SettingsCategoryId.performance => texts.settingsPerformanceNote,
        SettingsCategoryId.privacy => texts.settingsPrivacyNote,
        SettingsCategoryId.updates => texts.settingsUpdatesNote,
        SettingsCategoryId.developer => texts.settingsDeveloperNote,
      };

  IconData get icon => switch (this) {
        SettingsCategoryId.general => LucideIcons.settings,
        SettingsCategoryId.appearance => LucideIcons.palette,
        SettingsCategoryId.background => LucideIcons.panelBottom,
        SettingsCategoryId.systemHealth => LucideIcons.heartPulse,
        SettingsCategoryId.timeline => LucideIcons.listOrdered,
        SettingsCategoryId.diagnostics => LucideIcons.bug,
        SettingsCategoryId.performance => LucideIcons.gauge,
        SettingsCategoryId.privacy => LucideIcons.shieldCheck,
        SettingsCategoryId.updates => LucideIcons.download,
        SettingsCategoryId.developer => LucideIcons.codeXml,
      };
}

String _themeName(PulseLocalizations texts, String mode) => switch (mode) {
  'light' => texts.themeLight,
  'dark' => texts.themeDark,
  _ => texts.themeSystem,
};

String _accentName(PulseLocalizations texts, String preset) =>
    switch (preset) {
      'blue' => texts.accentBlue,
      'green' => texts.accentGreen,
      'purple' => texts.accentPurple,
      'orange' => texts.accentOrange,
      'custom' => texts.accentCustom,
      _ => texts.accentLime,
    };

String _performanceName(PulseLocalizations texts, String mode) =>
    switch (mode) {
      'performance' => texts.performancePerformance,
      'battery' => texts.performanceBattery,
      _ => texts.performanceBalanced,
    };

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.title});

  final String title;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  SettingsCategoryId _category = SettingsCategoryId.general;
  late final TextEditingController _customHexController;
  ShellNavigation? _shellNav;

  @override
  void initState() {
    super.initState();
    _customHexController = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(context.read<DiagnosticsController>().refresh());
      final settings = context.read<SettingsController>();
      _syncHexField(settings.customAccentArgb);
      try {
        _shellNav = context.read<ShellNavigation>();
        _shellNav!.addListener(_onShellNavigation);
        _onShellNavigation();
      } on ProviderNotFoundException {
        // Isolated widget tests may omit ShellNavigation.
      }
    });
  }

  @override
  void dispose() {
    _shellNav?.removeListener(_onShellNavigation);
    _customHexController.dispose();
    super.dispose();
  }

  void _onShellNavigation() {
    final nav = _shellNav;
    if (nav == null || !mounted) return;
    final category = nav.pendingSettingsCategory;
    if (category == null) return;
    setState(() => _category = category);
    nav.consumeSettingsCategory();
  }

  void _syncHexField(int argb) {
    final hex = (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
    if (_customHexController.text.toUpperCase() != hex) {
      _customHexController.text = hex;
    }
  }

  void _snack(BuildContext context, String message, {bool error = false}) {
    if (error) {
      PulseSnack.error(context, PulseUserErrors.fromMessage(message));
    } else {
      PulseSnack.success(context, message);
    }
  }

  /// Confirms a changed setting as "Animations: On".
  void _snackSet(BuildContext context, String setting, String value) =>
      _snack(context, '$setting: $value');

  void _snackSwitch(BuildContext context, String setting, bool on) {
    final texts = context.l10n;
    _snackSet(context, setting, on ? texts.stateOn : texts.stateOff);
  }

  Future<void> _confirm(
    BuildContext context, {
    required String title,
    required String body,
    required Future<void> Function() onConfirm,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: PulseTokens.surfaceElevated,
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.l10n.actionCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.l10n.actionConfirm),
          ),
        ],
      ),
    );
    if (ok == true) {
      await onConfirm();
      if (context.mounted) _snack(context, context.l10n.messageDone);
    }
  }

  int? _parseHexColor(String raw) {
    var s = raw.trim();
    if (s.startsWith('#')) s = s.substring(1);
    if (s.length == 8) s = s.substring(2);
    if (s.length != 6) return null;
    final value = int.tryParse(s, radix: 16);
    if (value == null) return null;
    return 0xFF000000 | value;
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final texts = context.l10n;
    final state = context.select<PulseIpcClient, IpcConnectionState>(
      (c) => c.status.state,
    );
    final settings = context.watch<SettingsController>();
    final ipc = context.watch<PulseIpcClient>();
    final diag = context.watch<DiagnosticsController>();
    final timeline = context.watch<TimelineSessionController>();
    final serviceVersion = ipc.status.serviceVersion.isEmpty
        ? '—'
        : ipc.status.serviceVersion;
    final windows = [
      if (diag.snapshot != null) ...[
        diag.snapshot!.windowsEdition,
        diag.snapshot!.windowsVersion,
      ],
    ].where((s) => s.trim().isNotEmpty).join(' ');
    final windowsLabel = windows.isNotEmpty
        ? windows
        : (state == IpcConnectionState.connected
            ? texts.aboutWindowsLoading
            : texts.aboutWindowsOffline);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PulseAppBar(
          title: widget.title,
          connectionState: state,
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              PulseTokens.pagePadX,
              16,
              PulseTokens.pagePadX,
              PulseTokens.pagePadBottom,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 200,
                  child: _CategoryRail(
                    selected: _category,
                    onSelect: (c) => setState(() => _category = c),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(right: 4),
                    children: [
                      PulseSectionHeader(
                        title: _category.label(texts),
                        subtitle: _category.note(texts),
                      ),
                      const SizedBox(height: PulseTokens.spaceMd),
                      ..._buildCategoryContent(
                        context,
                        category: _category,
                        settings: settings,
                        timeline: timeline,
                        diag: diag,
                        serviceVersion: serviceVersion,
                        windowsLabel: windowsLabel,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildCategoryContent(
    BuildContext context, {
    required SettingsCategoryId category,
    required SettingsController settings,
    required TimelineSessionController timeline,
    required DiagnosticsController diag,
    required String serviceVersion,
    required String windowsLabel,
  }) {
    final texts = context.l10n;
    return switch (category) {
      SettingsCategoryId.general => [
          _SettingsGroup(
            title: texts.languageGroup,
            children: [
              _SettingsRow(
                icon: LucideIcons.languages,
                title: texts.languageTitle,
                subtitle: texts.languageNote,
                trailing: DropdownButton<String>(
                  value: settings.language,
                  underline: const SizedBox.shrink(),
                  items: [
                    DropdownMenuItem(
                      value: SettingsController.systemLanguage,
                      child: Text(texts.languageSystem),
                    ),
                    // Each language by its own name, so it can be found
                    // whatever language the app is in.
                    for (final locale in PulseLocalizations.supportedLocales)
                      DropdownMenuItem(
                        value: locale.languageCode,
                        child: Text(
                          lookupPulseLocalizations(locale).languageName,
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) unawaited(settings.setLanguage(v));
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: PulseTokens.spaceMd),
          _SettingsGroup(
            title: texts.onboardingGroup,
            children: [
              _SettingsRow(
                icon: LucideIcons.sparkles,
                title: texts.onboardingTitle,
                subtitle: texts.onboardingNote,
                trailing: PulseButton(
                  label: texts.actionReset,
                  icon: LucideIcons.rotateCcw,
                  variant: PulseButtonVariant.secondary,
                  onPressed: () => _confirm(
                    context,
                    title: texts.onboardingConfirmTitle,
                    body: texts.onboardingConfirmBody,
                    onConfirm: settings.resetOnboarding,
                  ),
                ),
              ),
            ],
          ),
        ],
      SettingsCategoryId.appearance => [
          _SettingsGroup(
            title: texts.themeGroup,
            children: [
              _SettingsRow(
                icon: LucideIcons.moon,
                title: texts.themeTitle,
                subtitle: texts.themeNote,
                trailing: SegmentedButton<String>(
                  segments: [
                    for (final mode in const ['system', 'light', 'dark'])
                      ButtonSegment(
                        value: mode,
                        label: Text(_themeName(texts, mode)),
                      ),
                  ],
                  selected: {settings.themeMode},
                  onSelectionChanged: (s) async {
                    await settings.setThemeMode(s.first);
                    if (context.mounted) {
                      _snackSet(
                        context,
                        texts.themeGroup,
                        _themeName(texts, s.first),
                      );
                    }
                  },
                  style: ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: PulseTokens.spaceMd),
          _SettingsGroup(
            title: texts.accentGroup,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final preset in [
                      ('lime', PulseThemeData.accentForPreset('lime', Theme.of(context).brightness)),
                      ('blue', PulseThemeData.accentForPreset('blue', Theme.of(context).brightness)),
                      ('green', PulseThemeData.accentForPreset('green', Theme.of(context).brightness)),
                      ('purple', PulseThemeData.accentForPreset('purple', Theme.of(context).brightness)),
                      ('orange', PulseThemeData.accentForPreset('orange', Theme.of(context).brightness)),
                    ])
                      _AccentChip(
                        label: _accentName(texts, preset.$1),
                        color: preset.$2,
                        selected: settings.accentPreset == preset.$1,
                        onTap: () async {
                          await settings.setAccentPreset(preset.$1);
                          if (context.mounted) {
                            _snackSet(
                              context,
                              texts.accentGroup,
                              _accentName(texts, preset.$1),
                            );
                          }
                        },
                      ),
                    _AccentChip(
                      label: texts.accentCustom,
                      color: Color(settings.customAccentArgb),
                      selected: settings.accentPreset == 'custom',
                      onTap: () async {
                        await settings.setAccentPreset('custom');
                        _syncHexField(settings.customAccentArgb);
                        if (context.mounted) {
                          _snackSet(
                            context,
                            texts.accentGroup,
                            texts.accentCustom,
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
              if (settings.accentPreset == 'custom') ...[
                const SoftDivider(indent: 16),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Color(settings.customAccentArgb),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: PulseTokens.stroke),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _customHexController,
                          decoration: InputDecoration(
                            labelText: texts.accentHexLabel,
                            hintText: '60CDFF',
                            prefixText: '#',
                            isDense: true,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9a-fA-F]'),
                            ),
                            LengthLimitingTextInputFormatter(6),
                          ],
                          onSubmitted: (raw) async {
                            final argb = _parseHexColor(raw);
                            if (argb == null) {
                              if (context.mounted) {
                                _snack(
                                  context,
                                  texts.accentHexInvalid,
                                  error: true,
                                );
                              }
                              return;
                            }
                            await settings.setCustomAccentArgb(argb);
                            if (context.mounted) {
                              _snackSet(
                                context,
                                texts.accentGroup,
                                texts.accentCustom,
                              );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      PulseButton(
                        label: texts.actionApply,
                        variant: PulseButtonVariant.secondary,
                        onPressed: () async {
                          final argb =
                              _parseHexColor(_customHexController.text);
                          if (argb == null) {
                            _snack(
                              context,
                              texts.accentHexInvalid,
                              error: true,
                            );
                            return;
                          }
                          await settings.setCustomAccentArgb(argb);
                          if (context.mounted) {
                            _snackSet(
                              context,
                              texts.accentGroup,
                              texts.accentCustom,
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: PulseTokens.spaceMd),
          _SettingsGroup(
            title: texts.densityGroup,
            children: [
              _SettingsRow(
                icon: LucideIcons.minimize2,
                title: texts.compactTitle,
                subtitle: texts.compactNote,
                trailing: Switch(
                  value: settings.compactMode,
                  onChanged: (v) async {
                    await settings.setCompactMode(v);
                    if (context.mounted) {
                      _snackSwitch(context, texts.compactTitle, v);
                    }
                  },
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.type,
                title: texts.textSizeTitle,
                subtitle: texts.multiplier(settings.textScale),
                trailing: _PrefDoubleSlider(
                  value: settings.textScale,
                  min: 0.9,
                  max: 1.3,
                  divisions: 8,
                  labelBuilder: texts.multiplier,
                  onCommit: (v) async {
                    await settings.setTextScale(v);
                    if (context.mounted) {
                      _snackSet(
                        context,
                        texts.textSizeTitle,
                        texts.multiplier(v),
                      );
                    }
                  },
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.sparkles,
                title: texts.animationsTitle,
                subtitle: settings.performanceMode == 'battery'
                    ? texts.animationsBatteryNote
                    : texts.animationsNote,
                trailing: Switch(
                  value: settings.animationsEnabled,
                  onChanged: settings.performanceMode == 'battery'
                      ? null
                      : (v) async {
                          await settings.setAnimationsEnabled(v);
                          if (context.mounted) {
                            _snackSwitch(context, texts.animationsTitle, v);
                          }
                        },
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.gauge,
                title: texts.animationSpeedTitle,
                subtitle: texts.multiplier(settings.animationSpeed),
                trailing: _PrefDoubleSlider(
                  value: settings.animationSpeed,
                  min: 0.5,
                  max: 1.5,
                  divisions: 20,
                  labelBuilder: texts.multiplier,
                  onCommit: (v) async {
                    await settings.setAnimationSpeed(v);
                    if (context.mounted) {
                      _snackSet(
                        context,
                        texts.animationSpeedTitle,
                        texts.multiplier(v),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      SettingsCategoryId.background => [
          _SettingsGroup(
            title: texts.trayGroup,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  texts.trayIntro,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: PulseTokens.textSecondary,
                        height: 1.4,
                      ),
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.panelBottom,
                title: texts.backgroundModeTitle,
                subtitle: texts.backgroundModeNote,
                trailing: Switch(
                  value: settings.backgroundMode,
                  onChanged: (v) async {
                    await settings.setBackgroundMode(v);
                    if (context.mounted) {
                      _snackSwitch(context, texts.backgroundModeTitle, v);
                    }
                  },
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.power,
                title: texts.startWithWindowsTitle,
                subtitle: texts.startWithWindowsNote,
                trailing: Switch(
                  value: settings.startWithWindows,
                  onChanged: (v) async {
                    await settings.setStartWithWindows(v);
                    if (context.mounted) {
                      _snackSwitch(context, texts.startWithWindowsTitle, v);
                    }
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Text(
                  texts.trayServiceNote,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: PulseTokens.textTertiary,
                        height: 1.4,
                      ),
                ),
              ),
            ],
          ),
          _SettingsGroup(
            title: texts.notificationsGroup,
            children: [
              _SettingsRow(
                icon: LucideIcons.bell,
                title: texts.notificationsTitle,
                subtitle: texts.notificationsNote,
                trailing: Switch(
                  value: settings.systemNotifications,
                  onChanged: (v) async {
                    await settings.setSystemNotifications(v);
                    if (context.mounted) {
                      _snackSwitch(context, texts.notificationsTitle, v);
                    }
                  },
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.timer,
                title: texts.cooldownTitle,
                subtitle: texts.cooldownNote(
                  settings.notificationCooldownMinutes,
                ),
                trailing: DropdownButton<int>(
                  value: _nearest(
                    settings.notificationCooldownMinutes,
                    _cooldownMinutes,
                  ),
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final minutes in _cooldownMinutes)
                      DropdownMenuItem(
                        value: minutes,
                        child: Text(texts.minutes(minutes)),
                      ),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    await settings.setNotificationCooldownMinutes(v);
                    if (context.mounted) {
                      _snackSet(
                        context,
                        texts.cooldownTitle,
                        texts.minutes(v),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      SettingsCategoryId.systemHealth => [
          _SettingsGroup(
            title: texts.unitsGroup,
            children: [
              _SettingsRow(
                icon: LucideIcons.binary,
                title: texts.byteUnitsTitle,
                subtitle: settings.byteUnitBinary
                    ? texts.byteUnitsBinary
                    : texts.byteUnitsDecimal,
                trailing: Switch(
                  value: settings.byteUnitBinary,
                  onChanged: (v) async {
                    await settings.setByteUnitBinary(v);
                    if (context.mounted) {
                      _snackSet(
                        context,
                        texts.byteUnitsTitle,
                        v ? texts.byteUnitsBinary : texts.byteUnitsDecimal,
                      );
                    }
                  },
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.thermometer,
                title: texts.temperatureTitle,
                subtitle: settings.temperatureCelsius
                    ? texts.temperatureCelsius
                    : texts.temperatureFahrenheit,
                trailing: Switch(
                  value: settings.temperatureCelsius,
                  onChanged: (v) async {
                    await settings.setTemperatureCelsius(v);
                    if (context.mounted) {
                      _snackSet(
                        context,
                        texts.temperatureTitle,
                        v
                            ? texts.temperatureCelsius
                            : texts.temperatureFahrenheit,
                      );
                    }
                  },
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.clock,
                title: texts.clockTitle,
                subtitle: settings.clock24h ? texts.clock24 : texts.clock12,
                trailing: Switch(
                  value: settings.clock24h,
                  onChanged: (v) async {
                    await settings.setClock24h(v);
                    if (context.mounted) {
                      _snackSet(
                        context,
                        texts.clockTitle,
                        v ? texts.clock24 : texts.clock12,
                      );
                    }
                  },
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.activity,
                title: texts.sampleRateTitle,
                subtitle: texts.sampleRateNote,
                trailing: const PulseBadge(
                  label: '~1 Hz',
                  compact: true,
                ),
              ),
            ],
          ),
        ],
      SettingsCategoryId.timeline => [
          _SettingsGroup(
            title: texts.bufferGroup,
            children: [
              _SettingsRow(
                icon: LucideIcons.listOrdered,
                title: texts.maxEventsTitle,
                subtitle: texts.maxEventsNote(settings.maxStoredEvents),
                trailing: DropdownButton<int>(
                  value: _nearest(settings.maxStoredEvents, _timelineCaps),
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final cap in _timelineCaps)
                      DropdownMenuItem(
                        value: cap,
                        child: Text(texts.eventCount(cap)),
                      ),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    await settings.setMaxStoredEvents(v);
                    if (context.mounted) {
                      _snackSet(
                        context,
                        texts.maxEventsTitle,
                        texts.eventCount(v),
                      );
                    }
                  },
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.download,
                title: texts.snapshotTitle,
                subtitle: texts.snapshotNote(settings.startupSnapshotSize),
                trailing: _PrefSlider(
                  value: settings.startupSnapshotSize,
                  min: 20,
                  max: 500,
                  divisions: 48,
                  onCommit: (v) async {
                    await settings.setStartupSnapshotSize(v);
                    await timeline.reloadSnapshot();
                    if (context.mounted) {
                      _snackSet(
                        context,
                        texts.snapshotTitle,
                        texts.eventCount(v),
                      );
                    }
                  },
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.arrowDownToLine,
                title: texts.autoScrollTitle,
                subtitle: texts.autoScrollNote,
                trailing: Switch(
                  value: settings.autoScroll,
                  onChanged: (v) async {
                    await settings.setAutoScroll(v);
                    if (context.mounted) {
                      _snackSwitch(context, texts.autoScrollTitle, v);
                    }
                  },
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.radio,
                title: texts.liveMonitoringTitle,
                subtitle: texts.liveMonitoringNote,
                trailing: Switch(
                  value: settings.liveMonitoringEnabled,
                  onChanged: (v) async {
                    await settings.setLiveMonitoringEnabled(v);
                    try {
                      await timeline.applyLiveMonitoringPreference();
                      if (context.mounted) {
                        _snackSwitch(context, texts.liveMonitoringTitle, v);
                      }
                    } catch (e) {
                      if (context.mounted) {
                        _snack(
                          context,
                          texts.messageFailed('$e'),
                          error: true,
                        );
                      }
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: PulseTokens.spaceMd),
          const _HiddenEventTypesGroup(),
        ],
      SettingsCategoryId.diagnostics => [
          _SettingsGroup(
            title: texts.loggingGroup,
            children: [
              _SettingsRow(
                icon: LucideIcons.bug,
                title: texts.debugLoggingTitle,
                subtitle: texts.debugLoggingNote,
                trailing: Switch(
                  value: settings.debugLogging,
                  onChanged: (v) async {
                    await settings.setDebugLogging(v);
                    if (context.mounted) {
                      _snackSwitch(context, texts.debugLoggingTitle, v);
                    }
                  },
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.layers,
                title: texts.advancedTitle,
                subtitle: texts.advancedNote,
                trailing: Switch(
                  value: settings.showAdvancedDiagnostics,
                  onChanged: (v) async {
                    await settings.setShowAdvancedDiagnostics(v);
                    if (context.mounted) {
                      _snackSwitch(context, texts.advancedTitle, v);
                    }
                  },
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.fileText,
                title: texts.exportLogsTitle,
                subtitle: settings.exportDirectory.isEmpty
                    ? texts.exportLogsNoteDefault
                    : texts.exportLogsNoteCustom,
                trailing: PulseButton(
                  label: texts.actionExport,
                  icon: LucideIcons.download,
                  variant: PulseButtonVariant.secondary,
                  onPressed: () async {
                    try {
                      final saved = await diag.exportLogsOnly();
                      if (context.mounted) {
                        _snack(context, texts.messageSavedTo(saved.path));
                      }
                    } catch (e) {
                      if (context.mounted) {
                        _snack(
                          context,
                          texts.messageFailed('$e'),
                          error: true,
                        );
                      }
                    }
                  },
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.rotateCcw,
                title: texts.resetCountersTitle,
                subtitle: texts.resetCountersNote,
                trailing: PulseButton(
                  label: texts.actionReset,
                  icon: LucideIcons.eraser,
                  variant: PulseButtonVariant.secondary,
                  onPressed: () {
                    diag.resetClientCounters();
                    _snack(context, texts.resetCountersDone);
                  },
                ),
              ),
            ],
          ),
        ],
      SettingsCategoryId.performance => [
          _SettingsGroup(
            title: texts.performanceGroup,
            children: [
              _SettingsRow(
                icon: LucideIcons.gauge,
                title: texts.performanceTitle,
                subtitle: switch (settings.performanceMode) {
                  'performance' => texts.performancePerformanceNote,
                  'battery' => texts.performanceBatteryNote,
                  _ => texts.performanceBalancedNote,
                },
                trailing: DropdownButton<String>(
                  value: settings.performanceMode,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final mode in const [
                      'balanced',
                      'performance',
                      'battery',
                    ])
                      DropdownMenuItem(
                        value: mode,
                        child: Text(_performanceName(texts, mode)),
                      ),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    await settings.setPerformanceMode(v);
                    if (context.mounted) {
                      _snackSet(
                        context,
                        texts.performanceTitle,
                        _performanceName(texts, v),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      SettingsCategoryId.privacy => [
          _SettingsGroup(
            title: texts.localFirstTitle,
            children: [
              _SettingsRow(
                icon: LucideIcons.shieldCheck,
                title: texts.localFirstTitle,
                subtitle: texts.localFirstNote,
                trailing: Icon(
                  LucideIcons.check,
                  size: 18,
                  color: PulseTokens.success,
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.eyeOff,
                title: texts.noTelemetryTitle,
                subtitle: texts.noTelemetryNote,
                trailing: Icon(
                  LucideIcons.check,
                  size: 18,
                  color: PulseTokens.success,
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.userX,
                title: texts.maskTitle,
                subtitle: texts.maskNote,
                trailing: Switch(
                  value: settings.maskPersonalDataInExports,
                  onChanged: settings.setMaskPersonalDataInExports,
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.history,
                title: texts.clearHistoryTitle,
                subtitle: texts.clearHistoryNote,
                trailing: PulseButton(
                  label: texts.actionClear,
                  icon: LucideIcons.trash2,
                  variant: PulseButtonVariant.secondary,
                  onPressed: () => _confirm(
                    context,
                    title: texts.clearHistoryConfirmTitle,
                    body: texts.clearHistoryConfirmBody,
                    onConfirm: timeline.clearTimeline,
                  ),
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.slidersHorizontal,
                title: texts.resetAllTitle,
                subtitle: texts.resetAllNote,
                trailing: PulseButton(
                  label: texts.actionReset,
                  icon: LucideIcons.rotateCcw,
                  variant: PulseButtonVariant.secondary,
                  onPressed: () => _confirm(
                    context,
                    title: texts.resetAllConfirmTitle,
                    body: texts.resetAllConfirmBody,
                    onConfirm: () async {
                      final tokenStore = _assistantTokenStore(context);
                      await settings.resetAll();
                      tokenStore?.delete();
                      await timeline.applyLiveMonitoringPreference();
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: PulseTokens.spaceLg),
          const _AssistantConnectionGroup(),
        ],
      SettingsCategoryId.updates => [
          // The Store edition is updated by the Store.
          if (!const WindowsPulseDeployment().isPackagedMsix)
            const _UpdatesGroup(),
          _SettingsGroup(
            title: texts.aboutGroup,
            children: [
              _SettingsRow(
                icon: LucideIcons.info,
                title: texts.aboutAppVersion(kProductName),
                subtitle: kAppVersion,
                trailing: const PulseBadge(
                  label: 'Bootstrap',
                  tone: PulseBadgeTone.accent,
                  compact: true,
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.calendar,
                title: texts.aboutBuildDate,
                subtitle: SettingsController.buildDate,
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.server,
                title: texts.aboutServiceVersion,
                subtitle: serviceVersion,
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.hash,
                title: texts.aboutProtocolVersion,
                subtitle: '$kProtocolVersion',
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.monitor,
                title: texts.aboutWindowsVersion,
                subtitle: windowsLabel,
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.externalLink,
                title: texts.aboutReleases,
                subtitle: SettingsController.releasesUrl,
                trailing: IconButton(
                  tooltip: texts.aboutCopyUrl,
                  icon: const Icon(LucideIcons.copy, size: 16),
                  onPressed: () async {
                    await Clipboard.setData(
                      const ClipboardData(
                        text: SettingsController.releasesUrl,
                      ),
                    );
                    if (context.mounted) {
                      _snack(context, texts.aboutUrlCopied);
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      SettingsCategoryId.developer => [
          _SettingsGroup(
            title: texts.settingsDataGroup,
            children: [
              _SettingsRow(
                icon: LucideIcons.upload,
                title: texts.exportSettingsTitle,
                subtitle: texts.exportSettingsNote,
                trailing: PulseButton(
                  label: texts.actionExport,
                  icon: LucideIcons.download,
                  variant: PulseButtonVariant.secondary,
                  onPressed: () async {
                    try {
                      final saved = await settings.exportSettingsJson();
                      if (context.mounted) {
                        _snack(context, texts.messageSavedTo(saved.path));
                      }
                    } catch (e) {
                      if (context.mounted) {
                        _snack(
                          context,
                          texts.messageFailed('$e'),
                          error: true,
                        );
                      }
                    }
                  },
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.import,
                title: texts.importSettingsTitle,
                subtitle: texts.importSettingsNote,
                trailing: PulseButton(
                  label: texts.actionImport,
                  icon: LucideIcons.upload,
                  variant: PulseButtonVariant.secondary,
                  onPressed: () => _confirm(
                    context,
                    title: texts.importSettingsConfirmTitle,
                    body: texts.importSettingsConfirmBody,
                    onConfirm: () async {
                      await settings.importSettingsFromLastExport();
                      await timeline.applyLiveMonitoringPreference();
                    },
                  ),
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.folder,
                title: texts.exportFolderTitle,
                subtitle: settings.exportDirectory.isEmpty
                    ? texts.exportFolderDefault
                    : settings.exportDirectory,
                trailing: PulseButton(
                  label: settings.exportDirectory.isEmpty ? texts.actionSet : texts.actionClear,
                  variant: PulseButtonVariant.secondary,
                  onPressed: () async {
                    if (settings.exportDirectory.isNotEmpty) {
                      await settings.setExportDirectory('');
                      if (context.mounted) {
                        _snack(context, texts.exportFolderReset);
                      }
                      return;
                    }
                    final controller = TextEditingController();
                    final path = await showDialog<String>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        backgroundColor: PulseTokens.surfaceElevated,
                        title: Text(texts.exportFolderTitle),
                        content: TextField(
                          controller: controller,
                          decoration: const InputDecoration(
                            hintText: r'C:\path\to\exports',
                          ),
                          autofocus: true,
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: Text(texts.actionCancel),
                          ),
                          TextButton(
                            onPressed: () =>
                                Navigator.pop(ctx, controller.text.trim()),
                            child: Text(texts.actionSave),
                          ),
                        ],
                      ),
                    );
                    if (path != null && path.isNotEmpty) {
                      await settings.setExportDirectory(path);
                      if (context.mounted) {
                        _snack(context, texts.exportFolderSet);
                      }
                    }
                  },
                ),
              ),
              const SoftDivider(indent: 52),
              _SettingsRow(
                icon: LucideIcons.slidersHorizontal,
                title: texts.resetAllTitle,
                subtitle: texts.resetAllNote,
                trailing: PulseButton(
                  label: texts.actionReset,
                  icon: LucideIcons.rotateCcw,
                  variant: PulseButtonVariant.secondary,
                  onPressed: () => _confirm(
                    context,
                    title: texts.resetAllConfirmTitle,
                    body: texts.resetAllConfirmBody,
                    onConfirm: () async {
                      final tokenStore = _assistantTokenStore(context);
                      await settings.resetAll();
                      tokenStore?.delete();
                      await timeline.applyLiveMonitoringPreference();
                    },
                  ),
                ),
              ),
            ],
          ),
        ],
    };
  }
}

class _CategoryRail extends StatelessWidget {
  const _CategoryRail({
    required this.selected,
    required this.onSelect,
  });

  final SettingsCategoryId selected;
  final ValueChanged<SettingsCategoryId> onSelect;

  @override
  Widget build(BuildContext context) {
    return PulseCard(
      elevated: true,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ListView(
        children: [
          for (final category in SettingsCategoryId.values)
            _CategoryTile(
              category: category,
              selected: category == selected,
              onTap: () => onSelect(category),
            ),
        ],
      ),
    );
  }
}

class _CategoryTile extends StatefulWidget {
  const _CategoryTile({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final SettingsCategoryId category;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_CategoryTile> createState() => _CategoryTileState();
}

class _CategoryTileState extends State<_CategoryTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final bg = selected
        ? PulseTokens.accentSoft
        : _hover
            ? PulseTokens.surfaceHover
            : Colors.transparent;
    final fg = selected ? PulseTokens.accent : PulseTokens.textSecondary;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(PulseTokens.radiusMd),
        child: Semantics(
          button: true,
          selected: selected,
          child: InkWell(
            onTap: widget.onTap,
            onHover: (v) => setState(() => _hover = v),
            borderRadius: BorderRadius.circular(PulseTokens.radiusMd),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Row(
                children: [
                  Icon(widget.category.icon, size: 16, color: fg),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.category.label(context.l10n),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontSize: 13,
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.w500,
                            color: selected
                                ? PulseTokens.textPrimary
                                : PulseTokens.textSecondary,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AccentChip extends StatelessWidget {
  const _AccentChip({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(PulseTokens.radiusPill),
        child: AnimatedContainer(
          duration: PulseTokens.motionFast,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? PulseTokens.accentSoft : PulseTokens.surfaceHover,
            borderRadius: BorderRadius.circular(PulseTokens.radiusPill),
            border: Border.all(
              color: selected ? PulseTokens.accent : PulseTokens.stroke,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: PulseTokens.strokeStrong),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// GitHub edition: check for a newer release and open its page.
class _UpdatesGroup extends StatelessWidget {
  const _UpdatesGroup();

  String _statusText(PulseLocalizations texts, UpdateCheckController updates) {
    final checked = updates.lastCheckedAt?.toLocal();
    String withTime(String status) => checked == null
        ? status
        : '$status '
              '${texts.updateLastChecked(checked, PulseFormatters.clockTime(checked))}';
    return switch (updates.status) {
      UpdateCheckStatus.idle => withTime(texts.updateIdle),
      UpdateCheckStatus.checking => texts.updateChecking,
      UpdateCheckStatus.upToDate => withTime(texts.updateLatest(kAppVersion)),
      UpdateCheckStatus.available => texts.updateAvailable(
        updates.latest!.version,
        kAppVersion,
      ),
      UpdateCheckStatus.failed => updates.error ?? texts.updateFailed,
    };
  }

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final updates = context.watch<UpdateCheckController>();
    final settings = context.watch<SettingsController>();
    final latest = updates.latest;
    return _SettingsGroup(
      title: texts.settingsUpdates,
      children: [
        _SettingsRow(
          icon: updates.status == UpdateCheckStatus.available
              ? LucideIcons.circleArrowUp
              : LucideIcons.refreshCw,
          title: updates.status == UpdateCheckStatus.available
              ? texts.updateAvailableTitle
              : texts.updateCheckTitle,
          subtitle: _statusText(texts, updates),
          trailing: updates.status == UpdateCheckStatus.available &&
                  latest != null
              ? PulseButton(
                  label: texts.updateReleaseNotes,
                  icon: LucideIcons.externalLink,
                  onPressed: () {
                    if (!openPulseGitHubPage(latest.pageUrl)) {
                      PulseSnack.error(
                        context,
                        texts.updateBrowserFailed('${latest.pageUrl}'),
                      );
                    }
                  },
                )
              : PulseButton(
                  label: texts.updateCheckAction,
                  variant: PulseButtonVariant.secondary,
                  loading: updates.status == UpdateCheckStatus.checking,
                  onPressed: updates.check,
                ),
        ),
        const SoftDivider(indent: 52),
        _SettingsRow(
          icon: LucideIcons.calendarClock,
          title: texts.updateAutomaticTitle,
          subtitle: texts.updateAutomaticNote,
          trailing: Switch(
            value: settings.checkUpdatesAutomatically,
            onChanged: (value) async {
              await settings.setCheckUpdatesAutomatically(value);
              if (value) await updates.checkAutomaticallyIfDue();
            },
          ),
        ),
      ],
    );
  }
}

/// The Assistant's token store, or null in widget tests without one.
LocalAiTokenStore? _assistantTokenStore(BuildContext context) {
  try {
    return context.read<AssistantController>().tokenStore;
  } on ProviderNotFoundException {
    return null;
  }
}

/// Ports and the optional LM Studio API key for the local Assistant.
///
/// The address is fixed to 127.0.0.1: diagnostic data never leaves this PC,
/// so there is deliberately no field for another host.
class _AssistantConnectionGroup extends StatefulWidget {
  const _AssistantConnectionGroup();

  @override
  State<_AssistantConnectionGroup> createState() =>
      _AssistantConnectionGroupState();
}

class _AssistantConnectionGroupState extends State<_AssistantConnectionGroup> {
  late final TextEditingController _ollamaPort;
  late final TextEditingController _lmStudioPort;
  bool _hasToken = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsController>();
    _ollamaPort =
        TextEditingController(text: '${settings.assistantOllamaPort}');
    _lmStudioPort =
        TextEditingController(text: '${settings.assistantLmStudioPort}');
    _hasToken = _assistantTokenStore(context)?.read() != null;
  }

  @override
  void dispose() {
    _ollamaPort.dispose();
    _lmStudioPort.dispose();
    super.dispose();
  }

  void _refreshAssistant() {
    try {
      context.read<AssistantController>().unawaitedRefresh();
    } on ProviderNotFoundException {
      // Isolated widget tests may omit the Assistant.
    }
  }

  Future<void> _savePort(
    TextEditingController controller,
    Future<bool> Function(int port) save,
    int current,
  ) async {
    final port = int.tryParse(controller.text.trim());
    final saved = port != null && await save(port);
    if (!mounted) return;
    if (!saved) {
      controller.text = '$current';
      PulseSnack.error(
        context,
        context.l10n.assistantPortInvalid(
          LocalAiLoopback.minPort,
          LocalAiLoopback.maxPort,
        ),
      );
      return;
    }
    PulseSnack.success(context, context.l10n.assistantPortSaved);
    _refreshAssistant();
  }

  Future<void> _addToken() async {
    final store = _assistantTokenStore(context);
    if (store == null) return;
    final texts = context.l10n;
    final controller = TextEditingController();
    final token = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: PulseTokens.surfaceElevated,
        title: Text(texts.assistantKeyTitle),
        content: TextField(
          controller: controller,
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
          autofocus: true,
          decoration: InputDecoration(
            hintText: texts.assistantKeyHint,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(texts.actionCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(texts.actionSave),
          ),
        ],
      ),
    );
    controller.dispose();
    if (token == null || token.isEmpty || !mounted) return;
    if (!store.write(token)) {
      PulseSnack.error(
        context,
        context.l10n.assistantKeySaveFailed,
      );
      return;
    }
    setState(() => _hasToken = true);
    PulseSnack.success(context, context.l10n.assistantKeySaved);
    _refreshAssistant();
  }

  void _removeToken() {
    final store = _assistantTokenStore(context);
    if (store == null) return;
    if (!store.delete()) {
      PulseSnack.error(
        context,
        context.l10n.assistantKeyRemoveFailed,
      );
      return;
    }
    setState(() => _hasToken = false);
    PulseSnack.success(context, context.l10n.assistantKeyRemoved);
    _refreshAssistant();
  }

  Widget _portField(
    TextEditingController controller,
    Future<bool> Function(int port) save,
    int current,
  ) {
    return SizedBox(
      width: 160,
      child: TextField(
        controller: controller,
        decoration: const InputDecoration(
          prefixText: '127.0.0.1 : ',
          isDense: true,
        ),
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(5),
        ],
        onSubmitted: (_) => _savePort(controller, save, current),
        onTapOutside: (_) {
          if (controller.text.trim() != '$current') {
            unawaited(_savePort(controller, save, current));
          }
          FocusManager.instance.primaryFocus?.unfocus();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final settings = context.watch<SettingsController>();
    return _SettingsGroup(
      title: texts.pageAssistant,
      children: [
        _SettingsRow(
          icon: LucideIcons.lock,
          title: texts.assistantLocalTitle,
          subtitle: texts.assistantLocalNote,
          trailing: Icon(
            LucideIcons.check,
            size: 18,
            color: PulseTokens.success,
          ),
        ),
        const SoftDivider(indent: 52),
        _SettingsRow(
          icon: LucideIcons.bot,
          title: texts.assistantPortTitle('Ollama'),
          subtitle: texts.assistantPortNote(
            LocalAiLoopback.ollamaDefaultPort,
          ),
          trailing: _portField(
            _ollamaPort,
            settings.setAssistantOllamaPort,
            settings.assistantOllamaPort,
          ),
        ),
        const SoftDivider(indent: 52),
        _SettingsRow(
          icon: LucideIcons.bot,
          title: texts.assistantPortTitle('LM Studio'),
          subtitle: texts.assistantPortNote(
            LocalAiLoopback.lmStudioDefaultPort,
          ),
          trailing: _portField(
            _lmStudioPort,
            settings.setAssistantLmStudioPort,
            settings.assistantLmStudioPort,
          ),
        ),
        const SoftDivider(indent: 52),
        _SettingsRow(
          icon: LucideIcons.keyRound,
          title: texts.assistantKeyTitle,
          subtitle: _hasToken
              ? texts.assistantKeySavedNote
              : texts.assistantKeyMissingNote,
          trailing: _hasToken
              ? PulseButton(
                  label: texts.actionRemove,
                  icon: LucideIcons.trash2,
                  variant: PulseButtonVariant.secondary,
                  onPressed: _removeToken,
                )
              : PulseButton(
                  label: texts.assistantKeyAdd,
                  icon: LucideIcons.plus,
                  variant: PulseButtonVariant.secondary,
                  onPressed: _addToken,
                ),
        ),
      ],
    );
  }
}

/// Event types hidden from the Timeline, each with a way back (issue #25).
class _HiddenEventTypesGroup extends StatelessWidget {
  const _HiddenEventTypesGroup();

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final library = context.watch<TimelineLibraryController>();
    final hidden = library.hiddenEventTypes;
    return _SettingsGroup(
      title: texts.hiddenGroup,
      children: [
        if (hidden.isEmpty)
          _SettingsRow(
            icon: LucideIcons.eyeOff,
            title: texts.hiddenEmptyTitle,
            subtitle: texts.hiddenEmptyNote,
          ),
        for (final (index, type) in hidden.indexed) ...[
          if (index > 0) const SoftDivider(indent: 52),
          _SettingsRow(
            icon: LucideIcons.eyeOff,
            title: type.nameIn(texts, context.explanations),
            subtitle: '${type.provider} · ${texts.eventId(type.eventId)}',
            trailing: PulseButton(
              label: texts.hiddenShowAgain,
              icon: LucideIcons.eye,
              variant: PulseButtonVariant.secondary,
              onPressed: () => library.showEventType(type.key),
            ),
          ),
        ],
      ],
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            context.l10n.upperCase(title),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  letterSpacing: 0.7,
                  fontSize: 11,
                  color: PulseTokens.textTertiary,
                ),
          ),
        ),
        PulseCard(
          elevated: true,
          padding: EdgeInsets.zero,
          child: Column(children: children),
        ),
      ],
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stackTrailing =
              trailing != null && constraints.maxWidth < 440;
          final label = Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                ),
              ],
            ),
          );
          final iconWell = Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: PulseTokens.surfaceHover,
              borderRadius: BorderRadius.circular(PulseTokens.radiusIconWell),
            ),
            child: Icon(icon, size: 18, color: PulseTokens.textSecondary),
          );

          if (stackTrailing) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    iconWell,
                    const SizedBox(width: 14),
                    label,
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: trailing!,
                ),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              iconWell,
              const SizedBox(width: 14),
              label,
              if (trailing != null) ...[
                const SizedBox(width: 12),
                trailing!,
              ],
            ],
          );
        },
      ),
    );
  }
}

class _PrefSlider extends StatefulWidget {
  const _PrefSlider({
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onCommit,
  });

  final int value;
  final int min;
  final int max;
  final int divisions;
  final ValueChanged<int> onCommit;

  @override
  State<_PrefSlider> createState() => _PrefSliderState();
}

class _PrefSliderState extends State<_PrefSlider> {
  late double _local;

  @override
  void initState() {
    super.initState();
    _local = widget.value.toDouble();
  }

  @override
  void didUpdateWidget(covariant _PrefSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _local = widget.value.toDouble();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 168,
      child: Slider(
        value: _local.clamp(widget.min.toDouble(), widget.max.toDouble()),
        min: widget.min.toDouble(),
        max: widget.max.toDouble(),
        divisions: widget.divisions,
        label: '${_local.round()}',
        onChanged: (v) => setState(() => _local = v),
        onChangeEnd: (v) => widget.onCommit(v.round()),
      ),
    );
  }
}

class _PrefDoubleSlider extends StatefulWidget {
  const _PrefDoubleSlider({
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onCommit,
    required this.labelBuilder,
  });

  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onCommit;
  final String Function(double) labelBuilder;

  @override
  State<_PrefDoubleSlider> createState() => _PrefDoubleSliderState();
}

class _PrefDoubleSliderState extends State<_PrefDoubleSlider> {
  late double _local;

  @override
  void initState() {
    super.initState();
    _local = widget.value;
  }

  @override
  void didUpdateWidget(covariant _PrefDoubleSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _local = widget.value;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 168,
      child: Slider(
        value: _local.clamp(widget.min, widget.max),
        min: widget.min,
        max: widget.max,
        divisions: widget.divisions,
        label: widget.labelBuilder(_local),
        onChanged: (v) => setState(() => _local = v),
        onChangeEnd: (v) => widget.onCommit(v),
      ),
    );
  }
}
