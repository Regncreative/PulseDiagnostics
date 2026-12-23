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
  });

  final String title;
  final String detail;
  final SystemStatusLevel level;

  /// Bands of the tray icon and alerts ([deriveSystemStatus]).
  static const double _almostFull = 95;
  static const double _diskLow = 85;

  static const double _busy = 80;
  static const double _working = 30;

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
      );
    }
    if (memory >= _almostFull) {
      return HealthSentence(
        'Memory is almost full.',
        _topUser(HealthPanelKind.memory, memory, apps),
        level: SystemStatusLevel.critical,
      );
    }
    final (busiest, load) = gpu > cpu
        ? (HealthPanelKind.gpu, gpu)
        : (HealthPanelKind.cpu, cpu);
    if (load >= _busy) {
      return HealthSentence('Your PC is busy.', _topUser(busiest, load, apps));
    }
    if (memory >= _busy) {
      return HealthSentence(
        'Memory is getting full.',
        _topUser(HealthPanelKind.memory, memory, apps),
        level: SystemStatusLevel.attention,
      );
    }
    if (disk >= _diskLow) {
      return HealthSentence(
        'Disk space is running low.',
        _diskSpace(sample),
        level: SystemStatusLevel.attention,
      );
    }
    if (load >= _working) {
      return HealthSentence(
        'Your PC is working.',
        _topUser(busiest, load, apps),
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

  /// Who uses most of [kind]. Says "most" only when that is true.
  static String _topUser(
    HealthPanelKind kind,
    double percent,
    List<AppUsage> apps,
  ) {
    final resource = switch (kind) {
      HealthPanelKind.memory => 'the memory',
      HealthPanelKind.gpu => 'the graphics card',
      _ => 'the processor',
    };
    final inUse = '${percent.toStringAsFixed(0)}% in use';
    final users = AppUsage.ranked(apps, kind);
    if (users.isEmpty) {
      return '${resource[0].toUpperCase()}${resource.substring(1)} is at '
          '${percent.toStringAsFixed(0)}%.';
    }
    final top = users.first;
    final all = users.fold(0.0, (sum, app) => sum + app.shares[kind]!);
    if (top.shares[kind]! * 2 > all) {
      return '${top.name} is using most of $resource ($inUse).';
    }
    return '${top.name} is using more of $resource than any other app '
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
