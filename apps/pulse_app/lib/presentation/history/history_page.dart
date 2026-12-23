import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../application/metric_recording_controller.dart';
import '../../application/moment_controller.dart';
import '../../application/shell_navigation.dart';
import '../../application/timeline_window_controller.dart';
import '../../application/week_history_controller.dart';
import '../../features/history/history_week.dart';
import '../../features/history/widgets/resource_chips.dart';
import '../../ipc/pulse_ipc_client.dart';
import '../components/pulse_app_bar.dart';
import '../components/pulse_button.dart';
import '../components/pulse_empty_state.dart';
import '../components/pulse_loading.dart';
import '../components/pulse_page_headline.dart';
import '../components/service_lifecycle_controls.dart';
import '../settings/settings_category.dart';
import '../utils/pulse_formatters.dart';
import 'history_day_row.dart';

/// The last seven days, one row each (ADR-018 B3): a sentence, the chosen
/// resource over the day with the problems above it, and how much there was.
/// The opened day lists its events; one of them opens on the Timeline.
class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final state = context.select<PulseIpcClient, IpcConnectionState>(
      (c) => c.status.state,
    );
    final recording = context.watch<MetricRecordingController>();
    final controller = context.watch<WeekHistoryController>();
    final week = controller.week;
    final offline = state == IpcConnectionState.disconnected ||
        state == IpcConnectionState.error;

    final Widget instead;
    if (offline) {
      instead =
          const ServiceOfflineRecovery(titleFallback: 'Ready when Windows is');
    } else if (recording.serviceTooOld) {
      instead = const PulseEmptyState(
        useBrandIllustration: true,
        title: 'PulseService must be updated',
        message: 'The PulseService on this PC is older than this Pulse and '
            'records no history. Install the current version of Pulse again '
            'to update it.',
      );
    } else if (week != null) {
      return _Week(week: week);
    } else if (controller.error case final error?) {
      instead = PulseEmptyState(
        useBrandIllustration: true,
        title: 'Could not load the history',
        message: error,
        actionLabel: 'Retry',
        onAction: controller.load,
      );
    } else {
      instead = const Center(child: PulseInlineSpinner(size: 28));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PulseAppBar(title: title),
        Expanded(child: instead),
      ],
    );
  }
}

class _Week extends StatelessWidget {
  const _Week({required this.week});

  final HistoryWeek week;

  void _openTimeline(BuildContext context) =>
      context.read<ShellNavigation>().open(PulseNavTarget.eventLogs);

  @override
  Widget build(BuildContext context) {
    final controller = context.read<WeekHistoryController>();
    final moment = context.watch<MomentController>();
    final recording = context.watch<MetricRecordingController>().recording;
    final isOff = recording != null && !recording.enabled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PulsePageHeadline(
          title: week.title,
          detail: isOff
              ? 'Recording is off, so only events are added to this page.'
              : [week.detail, ?_startNote].join(' '),
          actions: [
            if (isOff)
              PulseButton(
                label: 'Open Settings',
                variant: PulseButtonVariant.secondary,
                onPressed: () => context
                    .read<ShellNavigation>()
                    .openSettings(SettingsCategoryId.privacy),
              ),
          ],
        ),
        ResourceChips(
          selected: moment.resource,
          onSelected: moment.selectResource,
          showValues: false,
        ),
        const SizedBox(height: 14),
        Expanded(
          child: ListView.builder(
            itemCount: week.days.length,
            itemBuilder: (context, i) {
              final day = week.days[i];
              return HistoryDayRow(
                key: ValueKey(day.date),
                day: day,
                resource: moment.resource,
                open: controller.openDay == day.date,
                onToggle: () => controller.toggleDay(day.date),
                onPick: (unixMs) {
                  moment.pick(unixMs);
                  _openTimeline(context);
                },
                onOpenEvent: (event) {
                  moment.openEventAt(event);
                  _openTimeline(context);
                },
                onOpenDay: () {
                  moment.backToNow();
                  context
                      .read<TimelineWindowController>()
                      .setCustomRange(day.date, day.end);
                  _openTimeline(context);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  /// Says that a mostly empty page is a matter of time.
  String? get _startNote {
    final oldestUnixMs = week.days.first.history.oldestUnixMs;
    if (oldestUnixMs == 0) {
      return 'Pulse has just started recording. The history fills up from '
          'here.';
    }
    final started = DateTime.fromMillisecondsSinceEpoch(oldestUnixMs);
    if (started.isBefore(week.days.first.date)) return null;
    return 'Pulse started recording at ${PulseFormatters.clockTime(started)}. '
        'The history fills up from here.';
  }
}
