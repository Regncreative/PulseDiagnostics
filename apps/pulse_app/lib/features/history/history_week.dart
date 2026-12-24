import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/dates.dart';
import '../../l10n/l10n.dart';
import '../../presentation/health/health_sentence.dart';
import '../../presentation/health/health_view_models.dart';
import '../../presentation/utils/pulse_formatters.dart';
import '../explanations/explanation_translations.dart';
import '../timeline/timeline_display.dart';
import 'metric_history_view.dart';

/// Events of a day with the same title.
class DayEvent {
  const DayEvent(this.latest, this.count);

  final TimelineEvent latest;
  final int count;
}

/// One local day of the recorded week (ADR-018 B3).
class HistoryDay {
  HistoryDay({
    required this.date,
    required this.history,
    required this.events,
    this.isComplete = true,
  });

  /// Midnight at its start.
  final DateTime date;

  /// Its recorded values, with the scale and power periods of the week.
  final MetricHistory history;

  /// Its warnings, errors and critical events, newest first, without the types
  /// the user hid.
  final List<TimelineEvent> events;

  /// Windows logged more events than PulseService sends for a day when false.
  final bool isComplete;

  /// Midnight at its end; a day with a clock change is not 24 hours long.
  DateTime get end => DateTime(date.year, date.month, date.day + 1);

  int get fromUnixMs => date.millisecondsSinceEpoch;
  int get toUnixMs => end.millisecondsSinceEpoch;

  late final int problemCount =
      events.where(isProblem).length;
  int get warningCount => events.length - problemCount;

  int get recordedMinutes => history.points.length * history.minutesPerPoint;

  /// The events, those with the same title as one: the worst first, then the
  /// latest.
  late final List<DayEvent> groups = () {
    final byTitle = <String, List<TimelineEvent>>{};
    for (final event in events) {
      byTitle.putIfAbsent(event.displayTitle, () => []).add(event);
    }
    return [
      for (final same in byTitle.values) DayEvent(same.first, same.length),
    ]..sort((a, b) {
        final bySeverity = severityRank(b.latest.severity)
            .compareTo(severityRank(a.latest.severity));
        return bySeverity != 0
            ? bySeverity
            : b.latest.timestampUnixMs.compareTo(a.latest.timestampUnixMs);
      });
  }();

  /// `2 problems`, `3 warnings` or `No problems`.
  String countIn(PulseLocalizations texts) => problemCount > 0
      ? texts.countProblems(problemCount)
      : warningCount > 0
          ? texts.countWarnings(warningCount)
          : texts.countNoProblems;

  String recordedIn(PulseLocalizations texts) => recordedMinutes == 0
      ? texts.dayNothingRecorded
      : texts.dayRecorded(texts.hoursAndMinutes(recordedMinutes));

  /// How long a processor or graphics card has to be busy to be worth a
  /// sentence.
  static const int _worthTelling = 30;

  late final int _busyMinutes = history.minutesPerPoint *
      history.points
          .where(
            (point) => [
              point.average(HealthPanelKind.cpu),
              point.average(HealthPanelKind.gpu),
            ].any((used) => (used ?? 0) >= HealthSentence.busyPercent),
          )
          .length;

  late final bool _wasMostlyOff = historyGaps(
        history,
        fromUnixMs: fromUnixMs,
        toUnixMs: toUnixMs,
      )
          .where(
            (gap) =>
                gap.reason == HistoryGapReason.off ||
                gap.reason == HistoryGapReason.asleep,
          )
          .fold(0, (sum, gap) => sum + gap.toUnixMs - gap.fromUnixMs) *
      2 >
      toUnixMs - fromUnixMs;

  /// The day in a sentence. Fixed rules, the first match wins.
  String sentenceIn(
    PulseLocalizations texts,
    ExplanationTranslations explanations,
  ) {
    if (groups.firstOrNull case final worst?) {
      final title = explanations.eventTitle(worst.latest);
      final event = worst.count == 1
          ? texts.dayEvent(
              title,
              PulseFormatters.clockTime(
                DateTime.fromMillisecondsSinceEpoch(
                  worst.latest.timestampUnixMs,
                ),
              ),
            )
          : texts.dayEvents(title, worst.count);
      final (others, sentence) = isProblem(worst.latest)
          ? (problemCount - worst.count, texts.dayMoreProblems)
          : (warningCount - worst.count, texts.dayMoreWarnings);
      return others == 0 ? '$event.' : sentence(others, event);
    }
    if (recordedMinutes == 0) {
      final oldest = history.oldestUnixMs;
      if (oldest == 0 || toUnixMs <= oldest) return texts.dayBeforeRecording;
      return _wasMostlyOff ? texts.dayAsleepOrOff : texts.dayNoRecord;
    }
    return _busyMinutes >= _worthTelling
        ? texts.dayBusy(texts.hoursAndMinutes(_busyMinutes))
        : texts.dayQuiet;
  }
}

/// The recorded days, today first.
class HistoryWeek {
  HistoryWeek(this.days);

  final List<HistoryDay> days;

  int get _problems => days.fold(0, (sum, day) => sum + day.problemCount);
  int get _warnings => days.fold(0, (sum, day) => sum + day.warningCount);

  String titleIn(PulseLocalizations texts) {
    if (_problems == 0) {
      return _warnings == 0
          ? texts.weekQuiet(days.length)
          : texts.weekNoProblems(days.length);
    }
    final when = texts.windowLastDays(days.length);
    return days.every((day) => day.isComplete)
        ? texts.timelineProblems(_problems, when)
        : texts.weekMoreThanProblems(_problems, when);
  }

  /// The problem that happened most often. Counted by the English title, which
  /// is the same for all of a kind.
  late final DayEvent _mostFrequent = () {
    final byTitle = <String, DayEvent>{};
    for (final day in days) {
      for (final group in day.groups) {
        if (!isProblem(group.latest)) continue;
        byTitle.update(
          group.latest.displayTitle,
          (same) => DayEvent(same.latest, same.count + group.count),
          ifAbsent: () => group,
        );
      }
    }
    return byTitle.values.reduce((a, b) => b.count > a.count ? b : a);
  }();

  /// What happened most, or how many warnings there were.
  String detailIn(
    PulseLocalizations texts,
    ExplanationTranslations explanations,
  ) {
    if (_problems == 0) {
      return _warnings == 0
          ? texts.weekNoWarnings
          : texts.weekWarnings(_warnings);
    }
    final title = explanations.eventTitle(_mostFrequent.latest);
    if (_problems == 1) return '$title.';
    return _mostFrequent.count == 1
        ? texts.weekEachOnce
        : texts.weekMost(title, _mostFrequent.count);
  }
}
