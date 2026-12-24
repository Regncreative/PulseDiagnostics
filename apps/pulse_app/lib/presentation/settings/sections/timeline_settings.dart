import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/settings_controller.dart';
import '../../../application/timeline_library_controller.dart';
import '../../../application/timeline_session_controller.dart';
import '../../../features/explanations/explanation_translations.dart';
import '../../../l10n/l10n.dart';
import '../../components/pulse_button.dart';
import '../../components/pulse_segmented_control.dart';
import '../../components/pulse_switch.dart';
import '../../components/pulse_two_columns.dart';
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
    final texts = context.l10n;
    return SettingsFrame(
      title: settings.liveMonitoringEnabled
          ? texts.timelineTitle(settings.maxStoredEvents)
          : texts.timelineTitleOff,
      detail: texts.timelineDetail,
      choices: choices,
      body: PulseTwoColumns(
        main: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PulseHeading(texts.eventsGroup),
            const SizedBox(height: 14),
            SettingRow(
              name: texts.liveTitle,
              detail: texts.liveNote,
              control: PulseSwitch(
                label: texts.liveTitle,
                value: settings.liveMonitoringEnabled,
                onChanged: (on) => _setLive(context, settings, on),
              ),
            ),
            SettingRow(
              name: texts.followTitle,
              detail: texts.followNote,
              control: PulseSwitch(
                label: texts.followTitle,
                value: settings.autoScroll,
                onChanged: settings.setAutoScroll,
              ),
            ),
            SettingRow(
              name: texts.amountTitle,
              detail: texts.amountNote,
              control: PulseSegmentedControl<int>(
                segments: [
                  for (final amount in _amounts)
                    PulseSegment(
                      value: amount,
                      label: texts.eventCount(amount),
                    ),
                ],
                selected: nearestChoice(settings.maxStoredEvents, _amounts),
                onChanged: settings.setMaxStoredEvents,
              ),
            ),
            SettingRow(
              name: texts.atStartTitle,
              detail: texts.atStartNote(settings.startupSnapshotSize),
              control: SettingSlider(
                name: texts.atStartSlider,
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
        PulseSnack.error(context, PulseUserErrors.fromObject(e)(context.l10n));
      }
    }
  }

  List<Widget> _hidden(BuildContext context) {
    final texts = context.l10n;
    final library = context.watch<TimelineLibraryController>();
    final hidden = library.hiddenEventTypes;
    return [
      PulseHeading(texts.hiddenGroup),
      const SizedBox(height: 14),
      if (hidden.isEmpty)
        SettingNote(
          name: texts.hiddenNone,
          detail: texts.hiddenNoneNote,
        ),
      for (final type in hidden)
        SettingRow(
          name: type.nameIn(texts, context.explanations),
          detail: texts.hiddenSource(type.provider, type.eventId),
          control: PulseButton(
            label: texts.hiddenShowAgain,
            variant: PulseButtonVariant.secondary,
            dense: true,
            onPressed: () => library.showEventType(type.key),
          ),
        ),
      Divider(height: 1, color: PulseTokens.stroke),
    ];
  }
}
