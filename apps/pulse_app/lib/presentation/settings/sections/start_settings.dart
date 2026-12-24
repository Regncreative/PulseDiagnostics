import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/alert_state_engine.dart';
import '../../../application/settings_controller.dart';
import '../../../l10n/l10n.dart';
import '../../components/pulse_button.dart';
import '../../components/pulse_link.dart';
import '../../components/pulse_segmented_control.dart';
import '../../components/pulse_switch.dart';
import '../../components/pulse_two_columns.dart';
import '../widgets/settings_frame.dart';

/// When Pulse runs, and when it speaks up.
class StartSettings extends StatelessWidget {
  const StartSettings({super.key, required this.choices});

  static const List<int> _waitMinutes = [5, 15, 30, 60];
  static const AlertThresholds _limits = AlertThresholds();

  final Widget choices;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final settings = context.watch<SettingsController>();
    final isPaused =
        settings.systemNotifications && settings.notificationsPaused;
    return SettingsFrame(
      title: settings.backgroundMode
          ? texts.startStaysTitle
          : texts.startEndsTitle,
      detail: settings.backgroundMode
          ? texts.startStaysDetail
          : texts.startEndsDetail,
      choices: choices,
      body: PulseTwoColumns(
        main: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PulseHeading(texts.startGroup),
            const SizedBox(height: 14),
            SettingRow(
              name: texts.stayTitle,
              detail: texts.stayNote,
              control: PulseSwitch(
                label: texts.stayTitle,
                value: settings.backgroundMode,
                onChanged: settings.setBackgroundMode,
              ),
            ),
            SettingRow(
              name: texts.startWithWindowsTitle,
              detail: texts.startWithWindowsNote,
              control: PulseSwitch(
                label: texts.startWithWindowsTitle,
                value: settings.startWithWindows,
                onChanged: settings.setStartWithWindows,
              ),
            ),
            SettingRow(
              name: texts.welcomeTitle,
              detail: texts.welcomeNote,
              control: PulseButton(
                label: texts.welcomeAction,
                variant: PulseButtonVariant.secondary,
                onPressed: settings.resetOnboarding,
              ),
            ),
            Divider(height: 1, color: PulseTokens.stroke),
            const SizedBox(height: 30),
            PulseHeading(texts.alertsGroup),
            const SizedBox(height: 14),
            SettingRow(
              name: texts.alertsTitle,
              detail: texts.alertsNote,
              control: PulseSwitch(
                label: texts.alertsTitle,
                value: settings.systemNotifications,
                onChanged: settings.setSystemNotifications,
              ),
            ),
            if (isPaused)
              SettingRow(
                name: texts.alertsPausedTitle,
                detail: texts.alertsPausedNote,
                control: PulseButton(
                  label: texts.alertsPausedAction,
                  variant: PulseButtonVariant.secondary,
                  onPressed: () => settings.setNotificationsPaused(false),
                ),
              ),
            if (settings.systemNotifications)
              SettingRow(
                name: texts.alertsWaitTitle,
                detail: texts.alertsWaitNote,
                control: PulseSegmentedControl<int>(
                  segments: [
                    for (final minutes in _waitMinutes)
                      PulseSegment(value: minutes, label: '$minutes'),
                  ],
                  selected: nearestChoice(
                    settings.notificationCooldownMinutes,
                    _waitMinutes,
                  ),
                  onChanged: settings.setNotificationCooldownMinutes,
                ),
              ),
            Divider(height: 1, color: PulseTokens.stroke),
          ],
        ),
        side: [
          PulseHeading(texts.alertsAboutGroup),
          const SizedBox(height: 14),
          for (final (name, detail) in [
            (texts.alertsProcessor, _limitWords(texts)),
            (texts.panelMemory, _limitWords(texts)),
            (texts.panelDisk, _limitWords(texts)),
            (
              texts.alertsCritical,
              settings.liveMonitoringEnabled
                  ? texts.alertsCriticalNote
                  : texts.alertsCriticalOffNote,
            ),
          ])
            SettingNote(name: name, detail: detail),
          Divider(height: 1, color: PulseTokens.stroke),
          if (!settings.systemNotifications) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: PulseLink(
                label: texts.alertsTurnOn,
                onPressed: () => settings.setSystemNotifications(true),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _limitWords(PulseLocalizations texts) =>
      texts.alertsLimitNote(
        _limits.criticalPercent.round(),
        _limits.sustainDuration.inSeconds,
      );
}
