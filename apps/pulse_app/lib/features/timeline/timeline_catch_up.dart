/// Catching up with events the Timeline missed while live monitoring was off.
///
/// The service subscribes with EvtSubscribeToFutureEvents, so it never sends
/// what Windows logged while live monitoring was off. A snapshot reads the
/// newest events of each channel instead; these helpers merge it into the
/// events on screen and tell whether it reached back far enough.
library;

import 'package:pulse_protocol/pulse_wire.dart';

/// A time in which Windows may have logged events the Timeline does not have.
class TimelineMissedRange {
  const TimelineMissedRange({required this.fromUnixMs, required this.toUnixMs});

  /// Live monitoring was off from here on.
  final int fromUnixMs;

  /// The Timeline has every event logged after this moment.
  final int toUnixMs;

  @override
  String toString() => 'TimelineMissedRange($fromUnixMs..$toUnixMs)';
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

/// What a catch-up [snapshot] may have left out of the time after
/// [sinceUnixMs], or null when it has every event of that time.
///
/// The service gives each channel a share of the snapshot, so a busy channel
/// can be cut off while a quiet one reaches back hours. Each channel is
/// checked on its own: it is complete when its oldest event in the snapshot is
/// not newer than [sinceUnixMs]. A channel with no older events at all (a log
/// cleared while the page was away) is reported too, as nothing can tell it
/// apart from one that was cut off.
TimelineMissedRange? missedRangeOf(
  List<TimelineEvent> snapshot, {
  required int sinceUnixMs,
}) {
  final oldestByChannel = <String, int>{};
  for (final event in snapshot) {
    final at = event.timestampUnixMs;
    if (at <= 0) continue;
    final channel = event.channel.toLowerCase();
    final oldest = oldestByChannel[channel];
    if (oldest == null || at < oldest) oldestByChannel[channel] = at;
  }
  int? completeAfter;
  for (final oldest in oldestByChannel.values) {
    if (oldest > sinceUnixMs &&
        (completeAfter == null || oldest > completeAfter)) {
      completeAfter = oldest;
    }
  }
  if (completeAfter == null) return null;
  return TimelineMissedRange(fromUnixMs: sinceUnixMs, toUnixMs: completeAfter);
}
