import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse_protocol/pulse_wire.dart';

const int kMinuteMs = 60 * 1000;

/// 16 December, 22:14 local time: "now" of the invented recordings.
final DateTime kRecordedNow = DateTime(2026, 12, 16, 22, 14);

int at(int hour, int minute, {int day = 16}) =>
    DateTime(2026, 12, day, hour, minute).millisecondsSinceEpoch;

TimelineEvent recordedEvent(
  int unixMs,
  String title, {
  int severity = Severity.error,
}) =>
    TimelineEvent(
      eventId: '$title-$unixMs',
      timestampUnixMs: unixMs,
      severity: severity,
      title: title,
      summary: '$title, explained.',
    );

/// A PulseService that recorded invented minutes and events.
class RecordedIpc extends PulseIpcClient {
  /// Minutes in which nothing was recorded.
  bool Function(int unixMs) isMissing = (_) => false;
  MetricPoint Function(int unixMs) pointAt = (unixMs) => MetricPoint(
        startUnixMs: unixMs,
        cpu: 50,
        memory: 4096,
        disk: 1000,
        network: 1000,
        gpu: 20,
      );
  List<PowerPeriod> powerPeriods = [];
  List<TimelineEvent> events = [];
  List<MinuteAppUsage> apps = [];
  MetricRecording recording = MetricRecording(
    enabled: true,
    oldestUnixMs: at(0, 0, day: 10),
    fileBytes: 4096,
    retentionDays: 7,
  );

  final List<({DateTime from, DateTime to, bool power})> historyRequests = [];
  final List<int> appRequests = [];

  void connect() => debugSetStatusForTest(
        const IpcStatus(state: IpcConnectionState.connected),
      );

  @override
  Future<void> startLiveMonitoring({String channel = 'System'}) async {}

  @override
  Future<void> stopLiveMonitoring() async {}

  @override
  Future<TimelineSnapshot> getTimelineSnapshot({
    int limit = 100,
    String channel = 'System',
    bool singleChannel = false,
  }) async =>
      TimelineSnapshot(channel: channel, requestedLimit: limit);

  @override
  Future<MetricRecording> getMetricRecording() async => recording;

  @override
  Future<MetricRecording> setMetricRecording({
    required bool enabled,
    bool deleteHistory = false,
  }) async {
    if (deleteHistory) isMissing = (_) => true;
    return recording = MetricRecording(
      enabled: enabled,
      oldestUnixMs: deleteHistory ? 0 : recording.oldestUnixMs,
      retentionDays: recording.retentionDays,
    );
  }

  @override
  Future<MetricHistory> getMetricHistory({
    required DateTime from,
    required DateTime to,
    required int maxPoints,
    bool includePowerPeriods = false,
  }) async {
    historyRequests.add((from: from, to: to, power: includePowerPeriods));
    final fromMs = from.millisecondsSinceEpoch;
    final toMs = to.millisecondsSinceEpoch;
    return MetricHistory(
      fromUnixMs: fromMs,
      toUnixMs: toMs,
      minutesPerPoint: 1,
      points: [
        for (var t = fromMs; t < toMs; t += kMinuteMs)
          if (!isMissing(t) &&
              !powerPeriods.any((p) => t >= p.startUnixMs && t < p.endUnixMs))
            pointAt(t),
      ],
      powerPeriods: [
        if (includePowerPeriods)
          for (final p in powerPeriods)
            if (p.startUnixMs < toMs && p.endUnixMs > fromMs) p,
      ],
      oldestUnixMs: recording.oldestUnixMs,
      highestDisk: 50 * 1024 * 1024,
      highestNetwork: 5 * 1000 * 1000,
      installedMemory: 32 * 1024 * 1024 * 1024,
    );
  }

  @override
  Future<MinuteApps> getMinuteApps(DateTime minute) async {
    appRequests.add(minute.millisecondsSinceEpoch);
    return MinuteApps(
      minuteUnixMs: minute.millisecondsSinceEpoch,
      recorded: true,
      apps: apps,
    );
  }

  @override
  Future<TimelineSnapshot> getTimelineRange({
    required DateTime from,
    required DateTime to,
    int limit = 500,
    bool problemsOnly = false,
  }) async {
    final found = [
      for (final e in events)
        if (e.timestampUnixMs >= from.millisecondsSinceEpoch &&
            e.timestampUnixMs < to.millisecondsSinceEpoch &&
            (!problemsOnly || e.severity >= Severity.warning))
          e,
    ]..sort((a, b) => b.timestampUnixMs.compareTo(a.timestampUnixMs));
    return TimelineSnapshot(
      events: found.take(limit).toList(),
      truncated: found.length > limit,
    );
  }
}
