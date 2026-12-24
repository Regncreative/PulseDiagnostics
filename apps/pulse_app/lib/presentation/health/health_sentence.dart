import 'package:pulse_protocol/pulse_wire.dart';

import 'health_view_models.dart';
import 'resource_usage.dart';

/// The sentence System Health starts with (ADR-018 B4): what the PC is doing
/// now and who is behind it. Fixed rules, the first match wins.
class HealthSentence {
  const HealthSentence(
    this.title,
    this.detail, {
    this.level = SystemStatusLevel.healthy,
    this.resource,
  });

  final String title;
  final String detail;
  final SystemStatusLevel level;

  /// What the sentence is about; null when nothing stands out.
  final HealthPanelKind? resource;

  /// Bands of the tray icon and alerts ([deriveSystemStatus]).
  static const double _almostFull = 95;
  static const double _diskLow = 85;

  /// From here on a load is worth a sentence, here and in the past.
  static const double busyPercent = 80;
  static const double workingPercent = 30;

  /// Seconds averaged for processor and graphics card, so the sentence does
  /// not change with every spike.
  static const int _smoothingSeconds = 10;

  factory HealthSentence.of(HealthViewState view, List<AppUsage> apps) {
    final sample = view.sample;
    if (sample == null) {
      return const HealthSentence(
        'Reading your PC…',
        'The first live values are on their way.',
      );
    }

    final disk = _percent(sample.diskUsedBytes, sample.diskTotalBytes);
    final memory = _percent(sample.memoryUsedBytes, sample.memoryTotalBytes);
    final cpu = sample.hasCpuPercent ? _average(view.cpuHistory) : 0.0;
    final gpu = sample.hasGpuPercent ? _average(view.gpuHistory) : 0.0;

    if (disk >= _almostFull) {
      return HealthSentence(
        'Your disk is almost full.',
        _diskSpace(sample),
        level: SystemStatusLevel.critical,
        resource: HealthPanelKind.disk,
      );
    }
    if (memory >= _almostFull) {
      return HealthSentence(
        'Memory is almost full.',
        topUser(HealthPanelKind.memory, memory, apps),
        level: SystemStatusLevel.critical,
        resource: HealthPanelKind.memory,
      );
    }
    final (busiest, load) = gpu > cpu
        ? (HealthPanelKind.gpu, gpu)
        : (HealthPanelKind.cpu, cpu);
    if (load >= busyPercent) {
      return HealthSentence(
        'Your PC is busy.',
        topUser(busiest, load, apps),
        resource: busiest,
      );
    }
    if (memory >= busyPercent) {
      return HealthSentence(
        'Memory is getting full.',
        topUser(HealthPanelKind.memory, memory, apps),
        level: SystemStatusLevel.attention,
        resource: HealthPanelKind.memory,
      );
    }
    if (disk >= _diskLow) {
      return HealthSentence(
        'Disk space is running low.',
        _diskSpace(sample),
        level: SystemStatusLevel.attention,
        resource: HealthPanelKind.disk,
      );
    }
    if (load >= workingPercent) {
      return HealthSentence(
        'Your PC is working.',
        topUser(busiest, load, apps),
        resource: busiest,
      );
    }
    final uptime = formatUptime(sample.uptimeMs);
    return HealthSentence(
      'Your PC is quiet.',
      uptime == kUnavailableDash
          ? 'Nothing is using much of it right now.'
          : 'Nothing is using much of it right now. On for $uptime.',
    );
  }

  /// Who uses most of [kind]. Says "most" only when that is true. With [past]
  /// it speaks of a recorded minute.
  static String topUser(
    HealthPanelKind kind,
    double percent,
    List<AppUsage> apps, {
    bool past = false,
  }) {
    final resource = resourceInWords(kind);
    final inUse = '${percent.toStringAsFixed(0)}% in use';
    final be = past ? 'was' : 'is';
    final users = AppUsage.ranked(apps, kind);
    if (users.isEmpty || users.first.isRest) {
      return '${resource[0].toUpperCase()}${resource.substring(1)} $be at '
          '${percent.toStringAsFixed(0)}%.';
    }
    final top = users.first;
    final all = users.fold(0.0, (sum, app) => sum + app.shares[kind]!);
    if (top.shares[kind]! * 2 > all) {
      return '${top.name} $be using most of $resource ($inUse).';
    }
    return '${top.name} $be using more of $resource than any other app '
        '($inUse).';
  }

  static String _diskSpace(HealthSample sample) {
    final free = sample.diskTotalBytes - sample.diskUsedBytes;
    return '${formatBytesBinary(free, fractionDigits: 0)} of '
        '${formatBytesBinary(sample.diskTotalBytes, fractionDigits: 0)} '
        'are free.';
  }

  static double _percent(int used, int total) =>
      total > 0 ? used * 100 / total : 0;

  static double _average(List<double> history) {
    final recent = recentHistory(history, max: _smoothingSeconds);
    return recent.isEmpty
        ? 0
        : recent.reduce((a, b) => a + b) / recent.length;
  }
}
