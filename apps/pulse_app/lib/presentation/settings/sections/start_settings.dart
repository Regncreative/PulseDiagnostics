import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/alert_state_engine.dart';
import '../../../application/settings_controller.dart';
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
    final settings = context.watch<SettingsController>();
    final isPaused =
        settings.systemNotifications && settings.notificationsPaused;
    return SettingsFrame(
      title: settings.backgroundMode
          ? 'Pulse stays when you close its window.'
          : 'Pulse ends when you close its window.',
      detail: settings.backgroundMode
          ? 'You find it beside the clock of Windows.'
          : 'Its service goes on watching Windows either way.',
      choices: choices,
      body: PulseTwoColumns(
        main: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PulseHeading('Start'),
            const SizedBox(height: 14),
            SettingRow(
              name: 'Stay when the window is closed',
              detail: 'Pulse keeps an icon beside the clock and can still '
                  'tell you when something is wrong.',
              control: PulseSwitch(
                label: 'Stay when the window is closed',
                value: settings.backgroundMode,
                onChanged: settings.setBackgroundMode,
              ),
            ),
            SettingRow(
              name: 'Start with Windows',
              detail: 'When you sign in, without opening its window.',
              control: PulseSwitch(
                label: 'Start with Windows',
                value: settings.startWithWindows,
                onChanged: settings.setStartWithWindows,
              ),
            ),
            SettingRow(
              name: 'Welcome screen',
              detail: 'What Pulse shows when it starts for the first time.',
              control: PulseButton(
                label: 'Show it again',
                variant: PulseButtonVariant.secondary,
                onPressed: settings.resetOnboarding,
              ),
            ),
            Divider(height: 1, color: PulseTokens.stroke),
            const SizedBox(height: 30),
            const PulseHeading('Alerts'),
            const SizedBox(height: 14),
            SettingRow(
              name: 'Tell me when something is wrong',
              detail: 'As a notification of Windows. Nothing is sent anywhere.',
              control: PulseSwitch(
                label: 'Tell me when something is wrong',
                value: settings.systemNotifications,
                onChanged: settings.setSystemNotifications,
              ),
            ),
            if (isPaused)
              SettingRow(
                name: 'Alerts are paused',
                detail: 'You paused them from the icon beside the clock.',
                control: PulseButton(
                  label: 'Go on',
                  variant: PulseButtonVariant.secondary,
                  onPressed: () => settings.setNotificationsPaused(false),
                ),
              ),
            if (settings.systemNotifications)
              SettingRow(
                name: 'Wait before telling the same again',
                detail: 'Minutes between two alerts about one thing.',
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
          const PulseHeading('What Pulse tells you about'),
          const SizedBox(height: 14),
          for (final (name, detail) in [
            ('Processor', _limitWords),
            ('Memory', _limitWords),
            ('Disk', _limitWords),
            (
              'Critical events',
              settings.liveMonitoringEnabled
                  ? 'What Windows itself calls critical, except events you hid'
                  : 'Not now, because new events do not come in by themselves. '
                      'You turned that off for the Timeline.',
            ),
          ])
            SettingNote(name: name, detail: detail),
          Divider(height: 1, color: PulseTokens.stroke),
          if (!settings.systemNotifications) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: PulseLink(
                label: 'Turn alerts on',
                onPressed: () => settings.setSystemNotifications(true),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String get _limitWords =>
      'At ${_limits.criticalPercent.round()}% or more for '
      '${_limits.sustainDuration.inSeconds} seconds';
}
