import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/features/timeline/timeline_catch_up.dart';
import 'package:pulse/features/timeline/timeline_incident_engine.dart';
import 'package:pulse/features/timeline/timeline_query.dart';
import 'package:pulse_protocol/pulse_wire.dart';

void main() {
  group('withMissedRanges', () {
    TimelineLoneEventItem at(int ms) => TimelineLoneEventItem(
          TimelineEvent(eventId: '$ms', timestampUnixMs: ms),
        );

    /// Times of the events, and [from..to] of the rows.
    List<String> layout(
      List<int> events,
      List<TimelineMissedRange> ranges, {
      Set<String> pinned = const {},
    }) =>
        [
          for (final item in withMissedRanges(
            [for (final ms in events) at(ms)],
            ranges,
            isPinned: (e) => pinned.contains(e.eventId),
          ))
            switch (item) {
              TimelineLoneEventItem(:final event) => event.eventId,
              TimelineMissedRangeItem(:final fromUnixMs, :final toUnixMs) =>
                '[$fromUnixMs..$toUnixMs]',
              TimelineIncidentItem() => 'incident',
            },
        ];

    TimelineMissedRange range(int from, int to, [String log = '']) =>
        TimelineMissedRange(fromUnixMs: from, toUnixMs: to, log: log);

    test('puts the row above the first event older than what is complete', () {
      expect(layout([90, 70, 50, 20], [range(30, 70)]),
          ['90', '70', '[30..70]', '50', '20']);
      expect(layout([90, 80], [range(30, 70)]), ['90', '80', '[30..70]']);
      expect(layout([20, 10], [range(30, 70)]), ['[30..70]', '20', '10']);
      expect(layout([], [range(30, 70)]), ['[30..70]']);
    });

    test('keeps pinned events above it', () {
      expect(layout([10, 90, 20], [range(30, 70)], pinned: {'10'}),
          ['10', '90', '[30..70]', '20']);
      expect(layout([10, 20], [range(30, 70)], pinned: {'10'}),
          ['10', '[30..70]', '20']);
    });

    test('gives one gap one row, whatever the number of logs', () {
      final items = withMissedRanges(
        [at(90), at(50), at(20)],
        [range(30, 70, 'System'), range(30, 40, 'Application')],
        isPinned: (_) => false,
      );
      final row = items[1] as TimelineMissedRangeItem;
      expect(row.toUnixMs, 70);
      expect(row.logs, {'System', 'Application'});
      expect(items, hasLength(4));
    });

    test('joins gaps with nothing between them, and only those', () {
      expect(layout([90, 10], [range(60, 70), range(30, 40)]),
          ['90', '[30..70]', '10']);
      expect(layout([90, 50, 10], [range(60, 70), range(30, 40)]),
          ['90', '[60..70]', '50', '[30..40]', '10']);
    });
  });

  group('missedRangesOf', () {
    TimelineEvent event(int ms, String log) =>
        TimelineEvent(channel: log, timestampUnixMs: ms);

    test('a full read that reaches back in no log may miss any log', () {
      final read = [event(90, 'System'), event(80, 'Application')];
      final missed = missedRangesOf(read, sinceUnixMs: 50, limit: 2).single;
      expect(missed.log, isEmpty);
      expect(missed.toUnixMs, 90);
    });

    test('a log read alone to its end misses nothing', () {
      final read = [event(90, 'Setup'), event(80, 'Setup')];
      expect(
        missedRangesOf(read, sinceUnixMs: 50, limit: 3, log: 'Setup'),
        isEmpty,
      );
      expect(
        missedRangesOf(read, sinceUnixMs: 50, limit: 2, log: 'Setup')
            .single
            .toUnixMs,
        80,
      );
    });
  });

  test('only events a range may lack count as missed', () {
    TimelineEvent event(String id, int ms, String log) =>
        TimelineEvent(eventId: id, channel: log, timestampUnixMs: ms);
    final read = [
      event('system', 90, 'System'),
      event('app', 80, 'application'),
      event('system-old', 60, 'System'),
      event('app-old', 40, 'Application'),
    ];
    List<String> missedIn(List<TimelineMissedRange> ranges) =>
        [for (final e in eventsMissedIn(read, ranges)) e.eventId];

    const any = TimelineMissedRange(fromUnixMs: 80, toUnixMs: 100);
    const app =
        TimelineMissedRange(fromUnixMs: 50, toUnixMs: 85, log: 'Application');
    expect(missedIn([any]), ['system', 'app']);
    expect(missedIn([app]), ['app']);
    expect(missedIn([any, app]), ['system', 'app']);
    expect(missedIn(const []), isEmpty);
  });

  test('a filter shows a gap only if it could match what is missing', () {
    bool shown(TimelineQuery query, {String log = 'Application'}) =>
        query.mayMatchBetween(100, 200, log: log);

    expect(shown(const TimelineQuery()), isTrue);
    expect(shown(const TimelineQuery(searchQuery: 'explorer')), isTrue);
    expect(shown(const TimelineQuery(channel: 'application')), isTrue);
    expect(shown(const TimelineQuery(channel: 'System')), isFalse);
    expect(shown(const TimelineQuery(channel: 'System'), log: ''), isTrue);
    expect(
      shown(const TimelineQuery(source: TimelineSourceFilter.system)),
      isFalse,
    );
    TimelineQuery custom(int from, int to) => TimelineQuery(
          dateRange: TimelineDateRangeFilter.custom,
          customFromUnixMs: from,
          customToUnixMs: to,
        );
    expect(shown(custom(150, 160)), isTrue);
    expect(shown(custom(201, 300)), isFalse);
    expect(shown(custom(0, 99)), isFalse);
    const minute = 60 * 1000;
    expect(
      shown(const TimelineQuery(
        dateRange: TimelineDateRangeFilter.last15Minutes,
        nowUnixMs: 200 + 16 * minute,
      )),
      isFalse,
    );
  });
}
