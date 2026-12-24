// The invented week behind the charts of the screenshots: an evening of
// rendering, a night with the PC off, and quiet days before.

import 'dart:math' as math;

import 'package:pulse_protocol/pulse_wire.dart';

const int _minuteMs = 60 * 1000;
const int _hourMs = 60 * _minuteMs;
const int _dayMs = 24 * _hourMs;
const int _megabyte = 1024 * 1024;

/// Times in minutes before now, matching [sampleTimelineEvents].
const int _renderingSince = 85;
const int _renderingUntil = 9;
const int _driverRestart = 43;
const int _awakeSince = 124;
const int _asleepSince = 271;
const int _onSince = 14 * 60;
const int _offSince = 22 * 60;

/// Hours of rendering or playing on the days before, by days ago.
const _busyHours = {2: (3, 1), 3: (9, 4)};

int _minutesAgo(DateTime now, int unixMs) =>
    (now.millisecondsSinceEpoch - unixMs) ~/ _minuteMs;

List<PowerPeriod> samplePowerPeriods(DateTime now) {
  final nowMs = now.millisecondsSinceEpoch;
  PowerPeriod period(int from, int to, PowerState state, [int daysAgo = 0]) =>
      PowerPeriod(
        startUnixMs: nowMs - from * _minuteMs - daysAgo * _dayMs,
        endUnixMs: nowMs - to * _minuteMs - daysAgo * _dayMs,
        state: state,
      );
  return [
    for (var day = 7; day >= 0; day--)
      period(_offSince + (day * 37) % 50, _onSince - (day * 53) % 70,
          PowerState.off, day),
    period(_asleepSince, _awakeSince, PowerState.asleep),
  ];
}

/// A calm curve around [base] that looks the same on every run.
double _wave(int minute, double base, double swing) =>
    base +
    swing * (math.sin(minute / 3.1) + 0.7 * math.sin(minute / 1.7 + base)) / 1.7;

bool _isBusy(DateTime now, int unixMs) {
  final ago = _minutesAgo(now, unixMs);
  if (ago <= _renderingSince) return ago > _renderingUntil;
  final day = ago ~/ (24 * 60);
  final hours = _busyHours[day];
  if (hours == null) return false;
  final hour = (ago % (24 * 60)) / 60;
  return hour <= hours.$1 && hour >= hours.$2;
}

MetricPoint samplePoint(DateTime now, int unixMs) {
  final minute = unixMs ~/ _minuteMs;
  final ago = _minutesAgo(now, unixMs);
  final busy = _isBusy(now, unixMs);
  final restarted = ago == _driverRestart;
  double percent(double idle, double load) => busy
      ? _wave(minute, load, load * 0.12).clamp(0, 100)
      : _wave(minute, idle, idle * 0.3).clamp(0, 100);
  final gpu = restarted ? 4.0 : percent(5, 93);
  final cpu = percent(9, 38);
  final memory = busy ? 18.0 : 10.6 + 0.4 * math.sin(minute / 90);
  final disk = _wave(minute, busy ? 7.5 : 2.2, 1.6).clamp(0.1, 200);
  final network = _wave(minute, busy ? 3.1 : 1.1, 1.0).clamp(0.05, 100);
  return MetricPoint(
    startUnixMs: unixMs,
    cpu: (cpu * 10).round(),
    cpuMax: (math.min(100, cpu * 1.3) * 10).round(),
    memory: (memory * 1024).round(),
    memoryMax: (memory * 1024).round(),
    disk: (disk * _megabyte).round(),
    diskMax: (disk * 2 * _megabyte).round(),
    network: (network * _megabyte).round(),
    networkMax: (network * 1.4 * _megabyte).round(),
    gpu: (gpu * 10).round(),
    gpuMax: (math.min(100, gpu * 1.05) * 10).round(),
  );
}

MetricHistory sampleHistory(DateTime now, DateTime from, DateTime to) {
  final fromMs = from.millisecondsSinceEpoch;
  final toMs = to.millisecondsSinceEpoch;
  final periods = [
    for (final p in samplePowerPeriods(now))
      if (p.startUnixMs < toMs && p.endUnixMs > fromMs) p,
  ];
  final nowMs = now.millisecondsSinceEpoch;
  return MetricHistory(
    fromUnixMs: fromMs,
    toUnixMs: toMs,
    minutesPerPoint: 1,
    points: [
      for (var t = fromMs - fromMs % _minuteMs; t < toMs; t += _minuteMs)
        if (t >= fromMs &&
            t < nowMs - nowMs % _minuteMs &&
            !periods.any((p) => t >= p.startUnixMs - _minuteMs &&
                t < p.endUnixMs))
          samplePoint(now, t),
    ],
    powerPeriods: periods,
    oldestUnixMs: nowMs - 7 * _dayMs,
    highestDisk: 160 * _megabyte,
    highestNetwork: 11 * _megabyte,
    installedMemory: 32 * 1024 * _megabyte,
  );
}

/// Executable, and its share of CPU, memory, disk, network and GPU.
const _users = <(String, double, double, double, double, double)>[
  ('blender.exe', 0.72, 0.34, 0.62, 0.0, 0.93),
  ('chrome.exe', 0.11, 0.18, 0.05, 0.66, 0.022),
  ('dwm.exe', 0.01, 0.02, 0.0, 0.0, 0.013),
  ('Discord.exe', 0.02, 0.03, 0.01, 0.05, 0.01),
  ('explorer.exe', 0.01, 0.02, 0.02, 0.0, 0.004),
  ('Code.exe', 0.03, 0.08, 0.04, 0.01, 0.004),
  ('Spotify.exe', 0.01, 0.02, 0.0, 0.08, 0.002),
  ('MsMpEng.exe', 0.04, 0.02, 0.12, 0.0, 0.0),
  ('OneDrive.exe', 0.01, 0.01, 0.08, 0.14, 0.0),
  ('Taskmgr.exe', 0.01, 0.01, 0.0, 0.0, 0.002),
];

MinuteApps sampleMinuteApps(DateTime now, int unixMs) {
  final total = samplePoint(now, unixMs);
  final busy = _isBusy(now, unixMs);
  // Without the renderer, the others share what is used.
  final (_, rendererCpu, rendererMemory, rendererDisk, _, rendererGpu) =
      _users.first;
  int part(int value, double share, double renderer) =>
      (value * (busy ? share : share / (1 - renderer))).round();
  return MinuteApps(
    minuteUnixMs: unixMs,
    recorded: true,
    apps: [
      for (final (name, cpu, memory, disk, network, gpu) in _users)
        if (busy || name != 'blender.exe')
          MinuteAppUsage(
            executable: name,
            cpu: part(total.cpu!, cpu, rendererCpu),
            memory: part(total.memory!, memory, rendererMemory),
            disk: part(total.disk!, disk, rendererDisk),
            network: (total.network! * network).round(),
            gpu: part(total.gpu!, gpu, rendererGpu),
          ),
    ],
  );
}

/// Warnings and problems of the days before those of [sampleTimelineEvents].
List<TimelineEvent> sampleEarlierEvents(DateTime now) {
  TimelineEvent event(
    Duration ago,
    int severity,
    String title,
    String summary,
  ) {
    final time = now.subtract(ago).millisecondsSinceEpoch;
    return TimelineEvent(
      eventId: 'earlier-$time',
      timestampUnixMs: time,
      severity: severity,
      channel: 'System',
      title: title,
      summary: summary,
    );
  }

  return [
    event(
      const Duration(days: 2, hours: 1, minutes: 40),
      Severity.error,
      'Discord Crashed',
      'Discord closed unexpectedly after a memory access error.',
    ),
    event(
      const Duration(days: 3, hours: 6),
      Severity.warning,
      'DNS Name Resolution Timed Out',
      'Windows timed out resolving a DNS name.',
    ),
    event(
      const Duration(days: 4, hours: 5, minutes: 20),
      Severity.critical,
      'Windows Restarted Unexpectedly',
      'Windows rebooted without cleanly shutting down first. This can happen '
          'after a crash, hang, or sudden power loss.',
    ),
  ];
}
