import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/l10n.dart';
import 'timeline_display.dart';

/// Plain-language summary of what Windows reported in the time the Timeline
/// shows.
///
/// Built only from events Pulse holds; it never estimates counts it has not
/// seen, and says so when there are more.
class TimelineActivitySummary {
  const TimelineActivitySummary({
    required this.count,
    required this.problems,
    required this.warnings,
    required this.when,
    this.hasMore = false,
  });

  /// [when] is the time in a sentence: `in the last 2 hours`.
  factory TimelineActivitySummary.of(
    Iterable<TimelineEvent> events, {
    required String when,
    bool hasMore = false,
  }) {
    var count = 0;
    var problems = 0;
    var warnings = 0;
    for (final event in events) {
      count++;
      if (isProblem(event)) {
        problems++;
      } else if (event.severity == Severity.warning) {
        warnings++;
      }
    }
    return TimelineActivitySummary(
      count: count,
      problems: problems,
      warnings: warnings,
      when: when,
      hasMore: hasMore,
    );
  }

  final int count;

  /// Error and critical events.
  final int problems;
  final int warnings;
  final String when;

  /// Windows logged more in this time than Pulse has loaded.
  final bool hasMore;

  /// Level 1 sentence for the top of the page.
  String headline(PulseLocalizations texts) {
    if (problems > 0) return texts.timelineProblems(problems, when);
    if (warnings > 0) return texts.timelineMostlyQuiet(when);
    if (count > 0) return texts.timelineQuiet(when);
    return texts.timelineNothing(when);
  }

  /// Supporting sentence with the counts behind [headline].
  String detail(PulseLocalizations texts) {
    if (count == 0) return texts.timelineNothingNote;
    return [
      hasMore ? texts.countMoreThanEvents(count) : texts.countEvents(count),
      if (problems > 0) texts.countErrors(problems),
      if (warnings > 0) texts.countWarnings(warnings),
    ].join(' · ');
  }
}
