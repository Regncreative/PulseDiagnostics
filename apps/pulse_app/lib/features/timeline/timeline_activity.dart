import 'package:pulse_protocol/pulse_wire.dart';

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

  /// [when] ends the sentence: `in the last 2 hours`.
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
  String get headline {
    if (problems == 1) return 'Windows reported a problem $when.';
    if (problems > 1) return 'Windows reported $problems problems $when.';
    if (warnings > 0) return 'Windows was mostly quiet $when.';
    if (count > 0) return 'Windows was quiet $when.';
    return 'Windows reported nothing $when.';
  }

  /// Supporting sentence with the counts behind [headline].
  String get detail {
    if (count == 0) {
      return 'New events appear here as Windows logs them.';
    }
    return [
      '${hasMore ? 'More than ' : ''}${_plural(count, 'event', 'events')}',
      if (problems > 0) _plural(problems, 'error', 'errors'),
      if (warnings > 0) _plural(warnings, 'warning', 'warnings'),
    ].join(' · ');
  }

  static String _plural(int n, String one, String many) =>
      '$n ${n == 1 ? one : many}';
}
