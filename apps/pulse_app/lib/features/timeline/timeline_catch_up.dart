/// Catching up with events the Timeline missed while live monitoring was off.
///
/// The service subscribes with EvtSubscribeToFutureEvents, so it never sends
/// what Windows logged while live monitoring was off. A snapshot reads the
/// newest events of each log instead; these helpers merge it into the events on
/// screen, tell which logs it did not read far enough back, and put a row where
/// that leaves a gap in the list.
library;

import 'dart:math' as math;

import 'package:pulse_protocol/pulse_wire.dart';

import 'timeline_display.dart';
import 'timeline_incident_engine.dart';
import 'timeline_query.dart';

/// A time in which an Event Log may have events the Timeline does not have.
class TimelineMissedRange {
  const TimelineMissedRange({
    required this.fromUnixMs,
    required this.toUnixMs,
    this.log = '',
  });

  /// Live monitoring was off from here on.
  final int fromUnixMs;

  /// The Timeline has every event of [log] from this moment on.
  final int toUnixMs;

  /// The Event Log that was not read far enough back. Empty when it may be any
  /// of them.
  final String log;

  @override
  String toString() =>
      'TimelineMissedRange($fromUnixMs..$toUnixMs ${log.isEmpty ? '*' : log})';
}

/// Whether [a] is newer than [b], in the order PulseService sorts a
/// snapshot: by time, then by record id.
bool _isNewer(TimelineEvent a, TimelineEvent b) {
  if (a.timestampUnixMs != b.timestampUnixMs) {
    return a.timestampUnixMs > b.timestampUnixMs;
  }
  return a.recordId > b.recordId;
}

/// [incoming] merged into [existing], both newest first.
///
/// Events already in [existing] (same event id) are left out, so an event that
/// came live and is also in a snapshot shows once. Each list keeps its own
/// order. [added] counts the events that were not there before.
({List<TimelineEvent> events, int added}) mergeNewestFirst(
  List<TimelineEvent> existing,
  List<TimelineEvent> incoming,
) {
  final known = {
    for (final e in existing)
      if (e.eventId.isNotEmpty) e.eventId,
  };
  final fresh = [
    for (final e in incoming)
      if (e.eventId.isEmpty || known.add(e.eventId)) e,
  ];
  if (fresh.isEmpty) return (events: existing, added: 0);

  final merged = <TimelineEvent>[];
  var i = 0;
  var j = 0;
  while (i < existing.length && j < fresh.length) {
    if (_isNewer(fresh[j], existing[i])) {
      merged.add(fresh[j++]);
    } else {
      merged.add(existing[i++]);
    }
  }
  merged
    ..addAll(existing.skip(i))
    ..addAll(fresh.skip(j));
  return (events: merged, added: fresh.length);
}

/// The events of [read] that [ranges] may lack.
///
/// A read reaches back as far as its limit allows, often past the gap it is
/// for. What is older was not missed: merged into the list, it would show as
/// new, and push the events of other logs off its end.
///
/// Events newer than a range stay in: the list has them already, and
/// [mergeNewestFirst] adds none twice. One it does not have was missed too.
List<TimelineEvent> eventsMissedIn(
  List<TimelineEvent> read,
  Iterable<TimelineMissedRange> ranges,
) =>
    [
      for (final event in read)
        if (ranges.any(
          (range) =>
              event.timestampUnixMs >= range.fromUnixMs &&
              (range.log.isEmpty ||
                  sameChannel(range.log, event.displayChannel)),
        ))
          event,
    ];

/// What reading the newest events left out of the time after [sinceUnixMs]:
/// one range for each log that was cut off, none when the read has it all.
///
/// [read] is a snapshot of [limit] events at most: of every log, or of [log]
/// alone. The service gives each log a share of a snapshot of every log, so a
/// busy one can be cut off while a quiet one reaches back hours. Each log is
/// therefore checked on its own: it is complete when its oldest event in [read]
/// is not newer than [sinceUnixMs]. A log that has no older events at all
/// (cleared meanwhile) looks cut off too; only reading it alone tells.
List<TimelineMissedRange> missedRangesOf(
  List<TimelineEvent> read, {
  required int sinceUnixMs,
  required int limit,
  String log = '',
}) {
  final oldestByLog = <String, TimelineEvent>{};
  for (final event in read) {
    if (event.timestampUnixMs <= 0) continue;
    final key = event.displayChannel.toLowerCase();
    final oldest = oldestByLog[key];
    if (oldest == null || event.timestampUnixMs < oldest.timestampUnixMs) {
      oldestByLog[key] = event;
    }
  }
  final cutOff = [
    for (final oldest in oldestByLog.values)
      if (oldest.timestampUnixMs > sinceUnixMs) oldest,
  ];
  if (cutOff.isEmpty) return const [];

  final full = read.length >= limit;
  // Fewer events than asked for: that was the whole log.
  if (log.isNotEmpty && !full) return const [];
  // Full without reaching back in any log: the events of a log that is not in
  // it at all may have been cut off too.
  if (log.isNotEmpty || (full && cutOff.length == oldestByLog.length)) {
    return [
      TimelineMissedRange(
        fromUnixMs: sinceUnixMs,
        toUnixMs: cutOff.map((e) => e.timestampUnixMs).reduce(math.max),
        log: log,
      ),
    ];
  }
  return [
    for (final oldest in cutOff)
      TimelineMissedRange(
        fromUnixMs: sinceUnixMs,
        toUnixMs: oldest.timestampUnixMs,
        log: oldest.displayChannel,
      ),
  ];
}

/// What is left of [range] after another read. Arguments as in
/// [missedRangesOf]. A range of any log becomes one for each log cut off.
///
/// With [replacesList] the events of [read] are the whole list from now on, so
/// what was loaded before no longer makes the range shorter.
List<TimelineMissedRange> stillMissingOf(
  TimelineMissedRange range,
  List<TimelineEvent> read, {
  required int limit,
  String log = '',
  bool replacesList = false,
}) =>
    [
      for (final left in missedRangesOf(
        read,
        sinceUnixMs: range.fromUnixMs,
        limit: limit,
        log: log,
      ))
        if (range.log.isEmpty ||
            left.log.isEmpty ||
            sameChannel(range.log, left.log))
          TimelineMissedRange(
            fromUnixMs: range.fromUnixMs,
            toUnixMs: replacesList
                ? left.toUnixMs
                : math.min(range.toUnixMs, left.toUnixMs),
            log: range.log.isEmpty ? left.log : range.log,
          ),
    ];

/// [items] with a row where each gap is: below everything the list has
/// completely, above the first event the gap may hide something from.
///
/// One catch-up can leave a range for several logs; that is one gap and gets
/// one row. So do gaps with nothing to show between them. Events [isPinned]
/// lists first, whatever their time, stay above the rows.
List<TimelineListItem> withMissedRanges(
  List<TimelineListItem> items,
  List<TimelineMissedRange> ranges, {
  required bool Function(TimelineEvent event) isPinned,
}) {
  if (ranges.isEmpty) return items;

  final gaps = <int, TimelineMissedRangeItem>{};
  for (final range in ranges) {
    final gap = TimelineMissedRangeItem(
      fromUnixMs: range.fromUnixMs,
      toUnixMs: range.toUnixMs,
      logs: {if (range.log.isNotEmpty) range.log},
    );
    gaps.update(range.fromUnixMs, gap.spanning, ifAbsent: () => gap);
  }

  final pinned =
      items.takeWhile((item) => _eventsOf(item).any(isPinned)).length;
  final rows = <int, TimelineMissedRangeItem>{};
  for (final gap in gaps.values) {
    var index = items.length;
    while (index > pinned && _newestOf(items[index - 1]) < gap.toUnixMs) {
      index--;
    }
    rows.update(index, gap.spanning, ifAbsent: () => gap);
  }
  return [
    for (var i = 0; i <= items.length; i++) ...[
      ?rows[i],
      if (i < items.length) items[i],
    ],
  ];
}

List<TimelineEvent> _eventsOf(TimelineListItem item) => switch (item) {
      TimelineLoneEventItem(:final event) => [event],
      TimelineIncidentItem(:final incident) => incident.events,
      TimelineMissedRangeItem() => const [],
    };

int _newestOf(TimelineListItem item) =>
    _eventsOf(item).fold(0, (at, e) => math.max(at, e.timestampUnixMs));
