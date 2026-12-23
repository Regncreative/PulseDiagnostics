import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/settings_controller.dart';
import '../../../application/timeline_library_controller.dart';
import '../../../application/timeline_session_controller.dart';
import '../../components/pulse_button.dart';
import '../../components/pulse_segmented_control.dart';
import '../../components/pulse_switch.dart';
import '../../components/pulse_two_columns.dart';
import '../../utils/pulse_formatters.dart';
import '../../utils/pulse_snack.dart';
import '../../utils/pulse_user_errors.dart';
import '../widgets/settings_frame.dart';

/// Which events the Timeline holds, and which it leaves out.
class TimelineSettings extends StatelessWidget {
  const TimelineSettings({super.key, required this.choices});

  static const List<int> _amounts = [500, 2000, 10000, 50000, 100000];
  static const double _startMin = 20;
  static const double _startMax = 500;
  static const double _startStep = 10;

  final Widget choices;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final amount = PulseFormatters.grouped(settings.maxStoredEvents);
    return SettingsFrame(
      title: settings.liveMonitoringEnabled
          ? 'The Timeline holds the newest $amount events.'
          : 'New events do not come in by themselves.',
      detail: 'They are copies. Windows keeps its own, so nothing is lost '
          'when they go.',
      choices: choices,
      body: PulseTwoColumns(
        main: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PulseHeading('Events'),
            const SizedBox(height: 14),
            SettingRow(
              name: 'Show new events as they happen',
              detail: 'Without this, they come with Refresh in the Timeline, and '
                  'no alert tells you about a critical one.',
              control: PulseSwitch(
                label: 'Show new events as they happen',
                value: settings.liveMonitoringEnabled,
                onChanged: (on) => _setLive(context, settings, on),
              ),
            ),
            SettingRow(
              name: 'Follow the newest',
              detail: 'The list moves up by itself when an event comes in.',
              control: PulseSwitch(
                label: 'Follow the newest',
                value: settings.autoScroll,
                onChanged: settings.setAutoScroll,
              ),
            ),
            SettingRow(
              name: 'How many events',
              detail: 'More of them need more memory.',
              control: PulseSegmentedControl<int>(
                segments: [
                  for (final amount in _amounts)
                    PulseSegment(
                      value: amount,
                      label: PulseFormatters.grouped(amount),
                    ),
                ],
                selected: nearestChoice(settings.maxStoredEvents, _amounts),
                onChanged: settings.setMaxStoredEvents,
              ),
            ),
            SettingRow(
              name: 'Loaded at the start',
              detail: 'The newest ${settings.startupSnapshotSize} events',
              control: SettingSlider(
                name: 'Events loaded at the start',
                value: settings.startupSnapshotSize.toDouble(),
                min: _startMin,
                max: _startMax,
                divisions: (_startMax - _startMin) ~/ _startStep,
                words: (value) => '${value.round()}',
                onChanged: (value) async {
                  final timeline = context.read<TimelineSessionController>();
                  await settings.setStartupSnapshotSize(value.round());
                  await timeline.reloadSnapshot();
                },
              ),
            ),
            Divider(height: 1, color: PulseTokens.stroke),
          ],
        ),
        side: _hidden(context),
      ),
    );
  }

  Future<void> _setLive(
    BuildContext context,
    SettingsController settings,
    bool on,
  ) async {
    final timeline = context.read<TimelineSessionController>();
    await settings.setLiveMonitoringEnabled(on);
    try {
      await timeline.applyLiveMonitoringPreference();
    } catch (e) {
      if (context.mounted) {
        PulseSnack.error(context, PulseUserErrors.fromObject(e));
      }
    }
  }

  List<Widget> _hidden(BuildContext context) {
    final library = context.watch<TimelineLibraryController>();
    final hidden = library.hiddenEventTypes;
    return [
      const PulseHeading('Events you hid'),
      const SizedBox(height: 14),
      if (hidden.isEmpty)
        const SettingNote(
          name: 'None',
          detail: 'To hide events you expect, open one in the Timeline and '
              'choose “Hide events like this”. They stay in reports.',
        ),
      for (final type in hidden)
        SettingRow(
          name: type.title.isEmpty
              ? '${type.provider} ${type.eventId}'
              : type.title,
          detail: '${type.provider}, event ${type.eventId}',
          control: PulseButton(
            label: 'Show again',
            variant: PulseButtonVariant.secondary,
            dense: true,
            onPressed: () => library.showEventType(type.key),
          ),
        ),
      Divider(height: 1, color: PulseTokens.stroke),
    ];
  }
}
