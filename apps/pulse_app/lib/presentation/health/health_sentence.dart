import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/l10n.dart';
import '../../l10n/numbers.dart';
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

  factory HealthSentence.of(
    PulseLocalizations texts,
    HealthViewState view,
    List<AppUsage> apps,
  ) {
    final sample = view.sample;
    if (sample == null) {
      return HealthSentence(texts.healthReadingTitle, texts.healthReadingNote);
    }

    final disk = _percent(sample.diskUsedBytes, sample.diskTotalBytes);
    final memory = _percent(sample.memoryUsedBytes, sample.memoryTotalBytes);
    final cpu = sample.hasCpuPercent ? _average(view.cpuHistory) : 0.0;
    final gpu = sample.hasGpuPercent ? _average(view.gpuHistory) : 0.0;

    if (disk >= _almostFull) {
      return HealthSentence(
        texts.healthDiskFull,
        _diskSpace(texts, sample),
        level: SystemStatusLevel.critical,
        resource: HealthPanelKind.disk,
      );
    }
    if (memory >= _almostFull) {
      return HealthSentence(
        texts.healthMemoryFull,
        topUser(texts, HealthPanelKind.memory, memory, apps),
        level: SystemStatusLevel.critical,
        resource: HealthPanelKind.memory,
      );
    }
    final (busiest, load) = gpu > cpu
        ? (HealthPanelKind.gpu, gpu)
        : (HealthPanelKind.cpu, cpu);
    if (load >= busyPercent) {
      return HealthSentence(
        texts.healthBusy,
        topUser(texts, busiest, load, apps),
        resource: busiest,
      );
    }
    if (memory >= busyPercent) {
      return HealthSentence(
        texts.healthMemoryFilling,
        topUser(texts, HealthPanelKind.memory, memory, apps),
        level: SystemStatusLevel.attention,
        resource: HealthPanelKind.memory,
      );
    }
    if (disk >= _diskLow) {
      return HealthSentence(
        texts.healthDiskLow,
        _diskSpace(texts, sample),
        level: SystemStatusLevel.attention,
        resource: HealthPanelKind.disk,
      );
    }
    if (load >= workingPercent) {
      return HealthSentence(
        texts.healthWorking,
        topUser(texts, busiest, load, apps),
        resource: busiest,
      );
    }
    final uptime = formatUptime(texts, sample.uptimeMs);
    return HealthSentence(
      texts.healthQuiet,
      uptime == kUnavailableDash
          ? texts.healthQuietNote
          : texts.healthQuietNoteSince(uptime),
    );
  }

  /// Who uses most of [kind]. Says "most" only when that is true.
  static String topUser(
    PulseLocalizations texts,
    HealthPanelKind kind,
    double percent,
    List<AppUsage> apps,
  ) {
    final inUse = texts.asPercent(percent);
    return switch (AppUsage.topUserOf(apps, kind)) {
      null => texts.healthUsageAt(kind.name, inUse),
      (:final app, isMost: true) =>
        texts.healthUsageMost(app.nameIn(texts), kind.name, inUse),
      (:final app, isMost: false) =>
        texts.healthUsageMore(app.nameIn(texts), kind.name, inUse),
    };
  }

  static String _diskSpace(PulseLocalizations texts, HealthSample sample) {
    final free = sample.diskTotalBytes - sample.diskUsedBytes;
    return texts.healthDiskFree(
      formatBytesBinary(texts, free, fractionDigits: 0),
      formatBytesBinary(texts, sample.diskTotalBytes, fractionDigits: 0),
    );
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
