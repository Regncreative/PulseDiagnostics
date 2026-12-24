import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../application/moment_controller.dart';
import '../../application/timeline_window_controller.dart';
import '../../features/history/widgets/history_chart.dart';
import '../../features/history/widgets/resource_chips.dart';
import '../../features/explanations/explanation_translations.dart';
import '../../features/timeline/timeline_activity.dart';
import '../../l10n/dates.dart';
import '../../l10n/l10n.dart';
import '../components/pulse_page_headline.dart';
import '../components/pulse_segmented_control.dart';
import '../health/health_view_models.dart';
import '../utils/pulse_formatters.dart';

/// What the window of the Timeline is called in a sentence.
String windowInWords(
  PulseLocalizations texts,
  TimelineWindowController window,
) {
  if (window.endsNow && window.customRange == null) {
    return texts.windowLastHours(window.span.duration.inHours);
  }
  final (from, to) = windowBounds(texts, window);
  return texts.windowBetween(from, to);
}

/// `20:14` and `22:14`, with the dates when it is not one day.
(String from, String to) windowBounds(
  PulseLocalizations texts,
  TimelineWindowController window,
) {
  final from = DateTime.fromMillisecondsSinceEpoch(window.fromUnixMs);
  final to = DateTime.fromMillisecondsSinceEpoch(window.toUnixMs);
  final today = window.moment.clock();
  final label = DateUtils.isSameDay(from, today) && DateUtils.isSameDay(to, today)
      ? PulseFormatters.clockTime
      : texts.dateAndTime;
  return (label(from), label(to));
}

/// Top of the Timeline: one sentence about the picked moment or, at now,
/// about the window, and how much time the page shows.
class TimelineHeadline extends StatelessWidget {
  const TimelineHeadline({
    super.key,
    required this.summary,
    required this.onCustomRange,
  });

  final TimelineActivitySummary summary;
  final VoidCallback onCustomRange;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final sentence = context
        .watch<MomentController>()
        .sentence(texts, context.explanations);
    final window = context.watch<TimelineWindowController>();
    return PulsePageHeadline(
      title: sentence?.title ?? summary.headline(texts),
      detail: sentence?.detail ?? summary.detail(texts),
      actions: [
        PulseSegmentedControl<TimelineSpan?>(
          segments: [
            for (final span in TimelineSpan.values)
              PulseSegment(
                value: span,
                label: texts.spanHours(span.duration.inHours),
              ),
            PulseSegment(value: null, label: texts.timelineDates),
          ],
          selected: window.customRange == null ? window.span : null,
          onChanged: (span) =>
              span == null ? onCustomRange() : window.setSpan(span),
        ),
      ],
    );
  }
}

/// The resource buttons and the big chart of the window.
class TimelineChart extends StatelessWidget {
  const TimelineChart({super.key});

  static const double _height = 266;
  static const double _heightLow = 196;

  /// Windows lower than this get the lower chart, so the lists keep room.
  static const double _lowWindow = 880;

  @override
  Widget build(BuildContext context) {
    final moment = context.watch<MomentController>();
    final window = context.watch<TimelineWindowController>();
    final texts = context.l10n;
    final (from, to) = windowBounds(texts, window);
    final low = MediaQuery.sizeOf(context).height < _lowWindow;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResourceChips(
          selected: moment.resource,
          onSelected: moment.selectResource,
          history: moment.history,
          point: moment.point,
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: low ? _heightLow : _height,
          child: HistoryChart(
            history: window.history,
            fromUnixMs: window.fromUnixMs,
            toUnixMs: window.toUnixMs,
            resource: moment.resource,
            events: window.problems,
            pickedUnixMs: moment.pickedUnixMs,
            onPick: moment.pick,
            onOpenEvent: moment.openEventAt,
            semanticLabel: texts.timelineChartLabel(
              moment.resource.titleIn(texts),
              from,
              to,
            ),
          ),
        ),
      ],
    );
  }
}
