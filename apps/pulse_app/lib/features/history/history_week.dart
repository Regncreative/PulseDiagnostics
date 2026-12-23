import 'package:pulse_protocol/pulse_wire.dart';

import '../../presentation/health/health_sentence.dart';
import '../../presentation/health/health_view_models.dart';
import '../../presentation/utils/pulse_formatters.dart';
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
  String get countLabel => problemCount > 0
      ? _counted(problemCount, 'problem')
      : warningCount > 0
          ? _counted(warningCount, 'warning')
          : 'No problems';

  String get recordedLabel => recordedMinutes == 0
      ? 'Nothing recorded'
      : '${PulseFormatters.hoursAndMinutes(recordedMinutes)} recorded';

  /// How long a processor or graphics card has to be busy to be worth a
  /// sentence.
  static const int _busyMinutes = 30;

  /// The day in a sentence. Fixed rules, the first match wins.
  late final String sentence = () {
    if (groups.firstOrNull case final worst?) {
      final time = PulseFormatters.clockTime(
        DateTime.fromMillisecondsSinceEpoch(worst.latest.timestampUnixMs),
      );
      final others = isProblem(worst.latest)
          ? problemCount - worst.count
          : warningCount - worst.count;
      final kind = isProblem(worst.latest) ? 'problem' : 'warning';
      return [
        worst.count == 1
            ? '${worst.latest.displayTitle} at $time'
            : '${worst.latest.displayTitle}, ${worst.count} times',
        if (others > 0) ', and ${_counted(others, 'more $kind')}',
        '.',
      ].join();
    }
    if (recordedMinutes == 0) {
      final oldest = history.oldestUnixMs;
      if (oldest == 0 || toUnixMs <= oldest) {
        return 'Pulse was not recording yet.';
      }
      final minutesOff = historyGaps(
        history,
        fromUnixMs: fromUnixMs,
        toUnixMs: toUnixMs,
      )
          .where(
            (gap) =>
                gap.reason == HistoryGapReason.off ||
                gap.reason == HistoryGapReason.asleep,
          )
          .fold(0, (sum, gap) => sum + gap.toUnixMs - gap.fromUnixMs);
      return minutesOff * 2 > toUnixMs - fromUnixMs
          ? 'Your PC was asleep or off.'
          : 'Nothing was recorded.';
    }
    final busy = history.minutesPerPoint *
        history.points
            .where(
              (point) => [
                point.average(HealthPanelKind.cpu),
                point.average(HealthPanelKind.gpu),
              ].any((used) => (used ?? 0) >= HealthSentence.busyPercent),
            )
            .length;
    return busy >= _busyMinutes
        ? 'Your PC was busy for ${PulseFormatters.hoursAndMinutes(busy)}.'
        : 'A quiet day.';
  }();
}

/// The recorded days, today first.
class HistoryWeek {
  HistoryWeek(this.days);

  final List<HistoryDay> days;

  int get _problems => days.fold(0, (sum, day) => sum + day.problemCount);
  int get _warnings => days.fold(0, (sum, day) => sum + day.warningCount);
  String get _period => 'in the last ${days.length} days';

  late final String title = () {
    if (_problems == 0) {
      return _warnings == 0
          ? 'All was quiet $_period.'
          : 'No problems $_period.';
    }
    final isComplete = days.every((day) => day.isComplete);
    return 'Windows reported ${isComplete ? '' : 'more than '}'
        '${_counted(_problems, 'problem')} $_period.';
  }();

  /// What happened most, or how many warnings there were.
  late final String detail = () {
    if (_problems == 0) {
      return _warnings == 0
          ? 'No warnings and no errors.'
          : '${_counted(_warnings, 'warning')}, no errors.';
    }
    final byTitle = <String, int>{};
    for (final day in days) {
      for (final group in day.groups) {
        if (!isProblem(group.latest)) continue;
        final title = group.latest.displayTitle;
        byTitle[title] = (byTitle[title] ?? 0) + group.count;
      }
    }
    final most = byTitle.entries.reduce((a, b) => b.value > a.value ? b : a);
    if (_problems == 1) return '${most.key}.';
    return most.value == 1
        ? 'Each of them happened once.'
        : 'Most often: ${most.key}, ${most.value} times.';
  }();
}

String _counted(int count, String what) =>
    count == 1 ? '1 $what' : '$count ${what}s';
