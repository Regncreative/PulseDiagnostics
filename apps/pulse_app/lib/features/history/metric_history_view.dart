import 'package:pulse_protocol/pulse_wire.dart';

import '../../presentation/health/health_view_models.dart';
import '../../presentation/health/resource_usage.dart';

const double _bytesPerMegabyte = 1024 * 1024;

/// CPU and GPU arrive in tenths of a percent.
const double _tenthsPerPercent = 10;

/// Recorded values in the units of the charts: percent, bytes or bytes/s.
extension RecordedValues on MetricPoint {
  double? average(HealthPanelKind kind) => _toChart(
        kind,
        switch (kind) {
          HealthPanelKind.cpu => cpu,
          HealthPanelKind.memory => memory,
          HealthPanelKind.disk => disk,
          HealthPanelKind.network => network,
          HealthPanelKind.gpu => gpu,
          HealthPanelKind.hardware => null,
        },
      );

  double? highest(HealthPanelKind kind) => _toChart(
        kind,
        switch (kind) {
          HealthPanelKind.cpu => cpuMax,
          HealthPanelKind.memory => memoryMax,
          HealthPanelKind.disk => diskMax,
          HealthPanelKind.network => networkMax,
          HealthPanelKind.gpu => gpuMax,
          HealthPanelKind.hardware => null,
        },
      );

  static double? _toChart(HealthPanelKind kind, int? value) => value == null
      ? null
      : switch (kind) {
          HealthPanelKind.cpu ||
          HealthPanelKind.gpu =>
            value / _tenthsPerPercent,
          HealthPanelKind.memory => value * _bytesPerMegabyte,
          _ => value.toDouble(),
        };
}

extension RecordedAppValues on MinuteAppUsage {
  double value(HealthPanelKind kind) => switch (kind) {
        HealthPanelKind.cpu => cpu / _tenthsPerPercent,
        HealthPanelKind.memory => memory * _bytesPerMegabyte,
        HealthPanelKind.disk => disk.toDouble(),
        HealthPanelKind.network => network.toDouble(),
        HealthPanelKind.gpu => gpu / _tenthsPerPercent,
        HealthPanelKind.hardware => 0,
      };
}

/// The top edge of every chart of [history]: the same for each day and page,
/// because it comes from the whole recorded week (ADR-018 B5).
ChartMaximum historyMaximum(HealthPanelKind kind, MetricHistory? history) =>
    switch (kind) {
      HealthPanelKind.memory =>
        ChartMaximum.memory((history?.installedMemory ?? 0).toDouble()),
      HealthPanelKind.disk =>
        ChartMaximum.disk((history?.highestDisk ?? 0).toDouble()),
      HealthPanelKind.network =>
        ChartMaximum.network((history?.highestNetwork ?? 0).toDouble()),
      _ => ChartMaximum.percent,
    };

/// Why a stretch of a chart is empty.
enum HistoryGapReason {
  off,

  /// Also a shutdown with fast startup, which Windows logs as sleep.
  asleep,

  /// Before the first recorded minute.
  beforeRecording,

  /// PulseService did not run, recording was off or the PC lost power.
  notRecorded,
}

/// A time without recorded values.
class HistoryGap {
  const HistoryGap(this.fromUnixMs, this.toUnixMs, this.reason);

  final int fromUnixMs;
  final int toUnixMs;
  final HistoryGapReason reason;

  bool contains(int unixMs) => unixMs >= fromUnixMs && unixMs < toUnixMs;

  @override
  String toString() => '$fromUnixMs-$toUnixMs ${reason.name}';
}

const int kMsPerMinute = 60 * 1000;

/// Shorter rests around an off or asleep period belong to it: starting Windows
/// and the service takes a while.
const int _shortRestMs = 5 * kMsPerMinute;

/// Times between [fromUnixMs] and [toUnixMs] without a recorded value, oldest
/// first, each with its reason.
List<HistoryGap> historyGaps(
  MetricHistory history, {
  required int fromUnixMs,
  required int toUnixMs,
}) {
  final gaps = <HistoryGap>[];
  final pointMs = history.minutesPerPoint * kMsPerMinute;
  var coveredTo = fromUnixMs;
  void missing(int from, int to) {
    if (to - from >= kMsPerMinute) _explain(history, from, to, gaps);
  }

  for (final point in history.points) {
    final start = point.startUnixMs;
    if (start + pointMs <= fromUnixMs) continue;
    if (start >= toUnixMs) break;
    missing(coveredTo, start);
    coveredTo = start + pointMs;
  }
  missing(coveredTo, toUnixMs);
  return gaps;
}

/// Splits one empty stretch into the periods Windows logged and the rest.
void _explain(
  MetricHistory history,
  int from,
  int to,
  List<HistoryGap> gaps,
) {
  final oldest = history.oldestUnixMs;
  final restReason = oldest == 0 || to <= oldest
      ? HistoryGapReason.beforeRecording
      : HistoryGapReason.notRecorded;
  final periods = [
    for (final p in history.powerPeriods)
      if (p.startUnixMs < to && p.endUnixMs > from) p,
  ];
  var at = from;
  for (final (i, period) in periods.indexed) {
    var start = period.startUnixMs < at ? at : period.startUnixMs;
    var end = period.endUnixMs > to ? to : period.endUnixMs;
    if (start - at > _shortRestMs) {
      gaps.add(HistoryGap(at, start, restReason));
    } else {
      start = at;
    }
    final next = i + 1 < periods.length ? periods[i + 1].startUnixMs : to;
    if (next - end <= _shortRestMs) end = next;
    if (end <= start) continue;
    gaps.add(
      HistoryGap(
        start,
        end,
        period.state == PowerState.off
            ? HistoryGapReason.off
            : HistoryGapReason.asleep,
      ),
    );
    at = end;
  }
  if (to > at) gaps.add(HistoryGap(at, to, restReason));
}

/// The recorded point that covers [unixMs], or null.
MetricPoint? recordedPointAt(MetricHistory history, int unixMs) {
  final pointMs = history.minutesPerPoint * kMsPerMinute;
  var low = 0;
  var high = history.points.length - 1;
  while (low <= high) {
    final middle = (low + high) ~/ 2;
    final point = history.points[middle];
    if (unixMs < point.startUnixMs) {
      high = middle - 1;
    } else if (unixMs >= point.startUnixMs + pointMs) {
      low = middle + 1;
    } else {
      return point;
    }
  }
  return null;
}
