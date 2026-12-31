import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/hardware_words.dart';
import '../../l10n/l10n.dart';
import '../../l10n/numbers.dart';
import '../utils/pulse_formatters.dart';

/// UI models for System Health — values come only from IPC samples.

/// Detail panel kinds for interactive System Health (TASK-007.2).
enum HealthPanelKind { cpu, memory, gpu, disk, network, hardware }

extension HealthPanelKindX on HealthPanelKind {
  String get title => titleIn(englishTexts);

  String titleIn(PulseLocalizations texts) => switch (this) {
        HealthPanelKind.cpu => texts.panelCpu,
        HealthPanelKind.memory => texts.panelMemory,
        HealthPanelKind.gpu => texts.panelGpu,
        HealthPanelKind.disk => texts.panelDisk,
        HealthPanelKind.network => texts.panelNetwork,
        HealthPanelKind.hardware => texts.panelHardware,
      };
}

/// Overall system posture for the top System Status card (TASK-007.1).
enum SystemStatusLevel { healthy, attention, critical }

const String kUnavailableDash = '—';

String formatBytesBinary(
  PulseLocalizations texts,
  int bytes, {
  int fractionDigits = 1,
}) {
  if (bytes <= 0) return '0 ${texts.dataUnit('B')}';
  final binary = PulseFormatters.binaryUnits;
  final base = binary ? 1024.0 : 1000.0;
  final units = binary
      ? const ['B', 'KiB', 'MiB', 'GiB', 'TiB', 'PiB']
      : const ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= base && unit < units.length - 1) {
    value /= base;
    unit++;
  }
  final name = texts.dataUnit(units[unit]);
  if (unit == 0) return '${value.round()} $name';
  return '${texts.decimal(value, fractionDigits)} $name';
}

/// Task Manager–style memory sizes for the Memory panel.
///
/// - Below 1024 MB → `MB` (0–1 decimals)
/// - 1024 MB and above → `X.XX GB`
String formatMemorySize(PulseLocalizations texts, int bytes) {
  final megabytes = texts.dataUnit('MB');
  if (bytes <= 0) return '0 $megabytes';
  final mb = bytes / (1024.0 * 1024.0);
  if (mb < 1024.0) {
    return '${texts.decimal(mb, mb >= 100 ? 0 : 1)} $megabytes';
  }
  final gb = mb / 1024.0;
  return '${texts.decimal(gb, 2)} ${texts.dataUnit('GB')}';
}

String formatThroughputBps(PulseLocalizations texts, double bytesPerSec) {
  if (bytesPerSec < 0) bytesPerSec = 0;
  // Prefer Mbps for network hero; still accurate for disk.
  final bitsPerSec = bytesPerSec * 8.0;
  if (bitsPerSec >= 1e6) {
    return '${texts.decimal(bitsPerSec / 1e6, 1)} ${texts.bitsPerSecond('M')}';
  }
  if (bitsPerSec >= 1e3) {
    return '${texts.decimal(bitsPerSec / 1e3)} ${texts.bitsPerSecond('K')}';
  }
  return '${texts.decimal(bitsPerSec)} ${texts.bitsPerSecond('')}';
}

String formatCpuPercent(PulseLocalizations texts, double pct) {
  if (pct < 0) pct = 0;
  return texts.asPercent(pct, 1);
}

String formatDiskRate(PulseLocalizations texts, double bytesPerSec) {
  return formatTransferRate(texts, bytesPerSec);
}

/// Transfer rate for Disk / Network columns (never raw byte counters).
String formatTransferRate(PulseLocalizations texts, double bytesPerSec) {
  if (bytesPerSec < 0) bytesPerSec = 0;
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytesPerSec;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = unit == 0 || value >= 100 ? 0 : 1;
  final name = texts.bytesPerSecond(texts.dataUnit(units[unit]));
  return '${texts.decimal(value, digits)} $name';
}

String formatUptime(PulseLocalizations texts, int uptimeMs) {
  if (uptimeMs <= 0) return kUnavailableDash;
  var seconds = uptimeMs ~/ 1000;
  final days = seconds ~/ 86400;
  seconds %= 86400;
  final hours = seconds ~/ 3600;
  seconds %= 3600;
  final minutes = seconds ~/ 60;
  if (days > 0) return texts.uptimeDays(days, hours, minutes);
  if (hours > 0) return texts.uptimeHours(hours, minutes);
  return texts.uptimeMinutes(minutes);
}

String formatTempC(PulseLocalizations texts, bool has, double value) {
  if (!has) return texts.notSupported;
  if (PulseFormatters.temperatureCelsius) {
    return '${value.toStringAsFixed(0)} °C';
  }
  final fahrenheit = value * 9 / 5 + 32;
  return '${fahrenheit.toStringAsFixed(0)} °F';
}

String formatMhz(PulseLocalizations texts, num mhz) {
  if (mhz <= 0) return kUnavailableDash;
  return '${mhz.toStringAsFixed(0)} MHz'; // Not translated: a unit
}

/// Plain string field — dash when empty/whitespace-only.
String orDash(String? value) {
  final t = value?.trim() ?? '';
  return t.isEmpty ? kUnavailableDash : t;
}

/// [orDash] for a word PulseService sends about hardware.
String wordOrDash(PulseLocalizations texts, String? word) =>
    texts.hardwareWord(orDash(word));

/// Thousands-grouped integer counter, dash when unavailable.
String formatCount(PulseLocalizations texts, bool has, int value) =>
    has ? texts.grouped(value) : kUnavailableDash;

/// Size counter (e.g. GPU VRAM used) — dash when the driver never reported it.
String formatBytesOrDash(
  PulseLocalizations texts,
  bool has,
  int bytes, {
  int fractionDigits = 1,
}) {
  if (!has) return kUnavailableDash;
  return formatBytesBinary(texts, bytes, fractionDigits: fractionDigits);
}

/// Percentage counter that is usually always computable (net/CPU/mem) —
/// dash when unavailable rather than "not supported".
String formatPercentOrDash(
  PulseLocalizations texts,
  bool has,
  double value, {
  int decimals = 1,
}) {
  if (!has) return kUnavailableDash;
  return texts.percentValueInDetails(texts.decimal(value, decimals));
}

/// Vendor-dependent sensor/engine telemetry (GPU per-engine util, clocks,
/// fan, power draw) — many drivers never expose these, so use the same
/// "Not supported" wording as temperature rather than a bare dash.
String formatPercentOrNotSupported(
  PulseLocalizations texts,
  bool has,
  double value, {
  int decimals = 1,
}) {
  if (!has) return texts.notSupported;
  return texts.percentValueInDetails(texts.decimal(value, decimals));
}

String formatMhzOrNotSupported(PulseLocalizations texts, bool has, double mhz) {
  if (!has) return texts.notSupported;
  return formatMhz(texts, mhz);
}

String formatRpm(PulseLocalizations texts, bool has, double rpm) {
  if (!has) return texts.notSupported;
  return texts.revolutionsPerMinute(texts.decimal(rpm));
}

String formatPowerOnHours(PulseLocalizations texts, bool has, int hours) {
  if (!has) return texts.notSupported;
  if (hours < 24) return texts.durationHours(hours);
  final days = hours ~/ 24;
  final rem = hours % 24;
  if (rem == 0) return texts.powerOnDays(days);
  return texts.powerOnDaysAndHours(days, rem);
}

String formatSmartHealth(PulseLocalizations texts, bool has, bool ok) {
  if (!has) return texts.notSupported;
  return ok ? texts.driveHealthy : texts.driveWarning;
}

/// NVMe Critical Warning bits (NVMe base specification, SMART / Health
/// Information log; NVME_CRITICAL_WARNING in nvme.h), in plain language.
List<String> nvmeCriticalWarnings(PulseLocalizations texts, int bits) => [
      for (final (bit, reason) in [
        (0x01, texts.driveReasonSpare),
        (0x02, texts.driveReasonTemperature),
        (0x04, texts.driveReasonReliability),
        (0x08, texts.driveReasonReadOnly),
        (0x10, texts.driveReasonBackup),
      ])
        if (bits & bit != 0) reason,
    ];

/// "OK", "Warning: …" or "Not supported" for one physical disk.
String formatDiskHealthStatus(PulseLocalizations texts, HealthDiskHealth disk) {
  if (!disk.hasFailurePredicted) return texts.notSupported;
  if (!disk.failurePredicted) return texts.driveHealthy;
  final reasons = disk.hasCriticalWarning
      ? nvmeCriticalWarnings(texts, disk.criticalWarning)
      : const <String>[];
  if (reasons.isEmpty) return texts.driveWarningPredicted;
  return texts.driveWarningReasons(reasons.join('; '));
}

/// Capacity of all local fixed drives together (issue #29).
///
/// The service's diskTotalBytes / diskUsedBytes describe only the system
/// drive; that stays right for "is the system drive full?", but the Disk
/// panel shows every local drive.
class LocalStorageTotals {
  const LocalStorageTotals({
    required this.totalBytes,
    required this.usedBytes,
    required this.driveCount,
  });

  final int totalBytes;
  final int usedBytes;
  final int driveCount;

  int get freeBytes => totalBytes > usedBytes ? totalBytes - usedBytes : 0;
  double get usedPercent => usedBytes * 100.0 / totalBytes;
}

/// Sums the fixed volumes the service marks for the summary. Null when none
/// report a capacity.
LocalStorageTotals? localStorageTotals(HealthSample? sample) {
  var total = 0;
  var used = 0;
  var count = 0;
  for (final volume in sample?.volumes ?? const <HealthVolume>[]) {
    if (!volume.includedInSummary || !volume.hasCapacity) continue;
    if (volume.totalBytes <= 0) continue;
    total += volume.totalBytes;
    used += volume.usedBytes;
    count++;
  }
  if (count == 0) return null;
  return LocalStorageTotals(
    totalBytes: total,
    usedBytes: used,
    driveCount: count,
  );
}

/// One line per hardware GPU in the GPU panel (issue #9).
class GpuAdapterSummary {
  const GpuAdapterSummary({
    required this.name,
    required this.usage,
    required this.memory,
    required this.isPrimary,
  });

  final String name;

  /// "12.0 %", or a dash when Windows reports no engine load for it.
  final String usage;

  /// "Dedicated 3.0 GiB of 12.0 GiB · Shared 0.2 GiB of 15.8 GiB"; empty
  /// when nothing is known.
  final String memory;

  /// The GPU the rest of the panel describes.
  final bool isPrimary;
}

/// Every hardware GPU the service reported, in Windows' adapter order.
/// Empty when it reported none (services before 1.5 send no list).
List<GpuAdapterSummary> gpuAdapterSummaries(
  PulseLocalizations texts,
  HealthSample? sample,
) {
  final gpus = sample?.gpus ?? const <HealthGpuAdapter>[];
  return [
    for (var index = 0; index < gpus.length; index++)
      GpuAdapterSummary(
        name: _gpuDisplayName(texts, gpus[index], index),
        usage: formatPercentOrDash(
          texts,
          gpus[index].hasPercent,
          gpus[index].percent,
        ),
        memory: [
          _gpuMemoryPart(
            texts,
            texts.gpuDedicated,
            gpus[index].hasDedicatedUsed,
            gpus[index].dedicatedUsedBytes,
            gpus[index].dedicatedTotalBytes,
          ),
          _gpuMemoryPart(
            texts,
            texts.gpuShared,
            gpus[index].hasSharedUsed,
            gpus[index].sharedUsedBytes,
            gpus[index].sharedTotalBytes,
          ),
        ].whereType<String>().join(' · '),
        isPrimary: gpus[index].isPrimary,
      ),
  ];
}

String _gpuDisplayName(
  PulseLocalizations texts,
  HealthGpuAdapter gpu,
  int index,
) {
  final name = gpu.name.trim();
  if (name.isNotEmpty) return name;
  final vendor = gpu.vendor.trim();
  return vendor.isNotEmpty
      ? texts.gpuOfVendor(vendor)
      : texts.gpuNumbered('${index + 1}');
}

/// "Dedicated 3.0 GiB of 12.0 GiB", "Dedicated 12.0 GiB" when usage is not
/// reported, or null when neither is known.
String? _gpuMemoryPart(
  PulseLocalizations texts,
  String label,
  bool hasUsed,
  int usedBytes,
  int totalBytes,
) {
  if (hasUsed && totalBytes > 0) {
    return texts.gpuMemoryOf(
      label,
      formatBytesBinary(texts, usedBytes),
      formatBytesBinary(texts, totalBytes),
    );
  }
  if (hasUsed) {
    return texts.gpuMemoryUsed(label, formatBytesBinary(texts, usedBytes));
  }
  if (totalBytes > 0) return '$label ${formatBytesBinary(texts, totalBytes)}';
  return null;
}

/// Section title for one physical disk, e.g. "Disk 2 · Samsung SSD 980 · NVMe".
String diskHealthTitle(PulseLocalizations texts, HealthDiskHealth disk) => [
      texts.driveTitle('${disk.index}'),
      if (disk.model.trim().isNotEmpty) disk.model.trim(),
      if (disk.bus.trim().isNotEmpty) disk.bus.trim(),
    ].join(' · ');

/// Rows for one physical disk. Values a drive does not report are left out,
/// except health and temperature, which say "Not supported".
List<HealthSpecRowData> diskHealthRows(
  PulseLocalizations texts,
  HealthDiskHealth disk,
) => [
      (texts.driveHealth, formatDiskHealthStatus(texts, disk)),
      (texts.detailsTemperature, formatTempC(texts, disk.hasTempC, disk.tempC)),
      if (disk.hasPercentageUsed)
        (
          texts.driveWear,
          texts.driveWearUsed(texts.asPercent(disk.percentageUsed)),
        ),
      if (disk.hasAvailableSpare)
        (
          texts.driveSpare,
          texts.driveSpareLeft(
            texts.asPercent(disk.availableSpare),
            texts.asPercent(disk.availableSpareThreshold),
          ),
        ),
      if (disk.hasPowerOnHours)
        (
          texts.detailsPowerOnTime,
          formatPowerOnHours(texts, true, disk.powerOnHours),
        ),
      if (disk.hasUnsafeShutdowns)
        (texts.driveUnsafeShutdowns, '${disk.unsafeShutdowns}'),
      if (disk.hasMediaErrors) (texts.driveMediaErrors, '${disk.mediaErrors}'),
      if (disk.hasBytesRead)
        (texts.detailsDataRead, formatBytesBinary(texts, disk.bytesRead)),
      if (disk.hasBytesWritten)
        (texts.detailsDataWritten, formatBytesBinary(texts, disk.bytesWritten)),
    ];

/// (label, value) pair for [diskHealthRows].
typedef HealthSpecRowData = (String, String);

/// Resizable BAR: Windows has no documented query for it, so the service
/// never reports it. "Unknown", not "Not supported", so it is not read as
/// "this GPU lacks Resizable BAR" (issue #31).
String formatResizableBar(PulseLocalizations texts, bool has, bool enabled) {
  if (!has) return texts.valueUnknown;
  return enabled ? texts.valueEnabled : texts.valueDisabled;
}

/// Boolean configuration flag — dash when not queried.
String formatBoolOrDash(PulseLocalizations texts, bool has, bool value) {
  if (!has) return kUnavailableDash;
  return value ? texts.valueYes : texts.valueNo;
}

/// State of a hardware feature — dash when not queried.
String formatEnabledOrDash(PulseLocalizations texts, bool has, bool value) {
  if (!has) return kUnavailableDash;
  return value ? texts.valueEnabled : texts.valueDisabled;
}

/// Boolean capability flag rendered as Supported/Not supported.
String formatSupportOrDash(PulseLocalizations texts, bool has, bool value) {
  if (!has) return kUnavailableDash;
  return value ? texts.valueSupported : texts.notSupported;
}

/// Network adapter link speed reported in bits/sec.
String formatLinkSpeedBps(PulseLocalizations texts, bool has, int bps) {
  if (!has || bps <= 0) return kUnavailableDash;
  if (bps >= 1000000000) {
    final gbps = bps / 1000000000;
    return '${texts.decimal(gbps, gbps >= 10 ? 0 : 1)} '
        '${texts.bitsPerSecond('G')}';
  }
  if (bps >= 1000000) {
    return '${texts.decimal(bps / 1000000)} ${texts.bitsPerSecond('M')}';
  }
  if (bps >= 1000) {
    return '${texts.decimal(bps / 1000)} ${texts.bitsPerSecond('K')}';
  }
  return '$bps ${texts.bitsPerSecond('')}';
}

/// Absolute date/time for DHCP lease timestamps.
String formatUnixMsDateTime(bool has, int ms) {
  if (!has || ms <= 0) return kUnavailableDash;
  final dt = DateTime.fromMillisecondsSinceEpoch(ms);
  String pad2(int v) => v.toString().padLeft(2, '0');
  return '${dt.year}-${pad2(dt.month)}-${pad2(dt.day)} ${pad2(dt.hour)}:${pad2(dt.minute)}';
}

/// Elapsed connection duration (net adapter "connected for").
String formatConnectionDuration(PulseLocalizations texts, bool has, int ms) {
  if (!has || ms <= 0) return kUnavailableDash;
  return formatUptime(texts, ms);
}

/// Disk rotation rate — RPM value of 1 is the documented ATA IDENTIFY DEVICE
/// sentinel for "non-rotating media" (SSD), per ATA/ATAPI Command Set spec.
String formatRotationRate(PulseLocalizations texts, bool has, int rpm) {
  if (!has || rpm <= 0) return kUnavailableDash;
  if (rpm == 1) return texts.driveNoRotation;
  return texts.revolutionsPerMinute('$rpm');
}

/// Primary metric shown next to a process name in the detail panel.
String formatProcessPrimaryMetric(
  PulseLocalizations texts,
  HealthProcessEntry entry,
  HealthPanelKind kind,
) {
  switch (kind) {
    case HealthPanelKind.cpu:
      return entry.hasCpuPercent
          ? formatPercentOrDash(texts, true, entry.cpuPercent)
          : kUnavailableDash;
    case HealthPanelKind.memory:
      return entry.hasMemoryBytes
          ? formatMemorySize(texts, entry.memoryBytes)
          : kUnavailableDash;
    case HealthPanelKind.gpu:
      return entry.hasGpuPercent
          ? formatPercentOrDash(texts, true, entry.gpuPercent)
          : kUnavailableDash;
    case HealthPanelKind.disk:
      return entry.hasDiskBps
          ? formatDiskRate(texts, entry.diskBps)
          : kUnavailableDash;
    case HealthPanelKind.network:
      return entry.hasNetBps
          ? formatThroughputBps(texts, entry.netBps)
          : kUnavailableDash;
    case HealthPanelKind.hardware:
      return kUnavailableDash;
  }
}

/// Optional secondary column in the detail process list (CPU shows memory).
String? formatProcessSecondaryMetric(
  PulseLocalizations texts,
  HealthProcessEntry entry,
  HealthPanelKind kind,
) {
  switch (kind) {
    case HealthPanelKind.cpu:
      return entry.hasMemoryBytes
          ? formatBytesBinary(texts, entry.memoryBytes)
          : null;
    case HealthPanelKind.memory:
      return entry.hasCpuPercent
          ? formatPercentOrDash(texts, true, entry.cpuPercent)
          : null;
    case HealthPanelKind.gpu:
    case HealthPanelKind.disk:
    case HealthPanelKind.network:
    case HealthPanelKind.hardware:
      return null;
  }
}

/// The resource in the second column of the detail process list, if any.
HealthPanelKind? processSecondaryColumn(HealthPanelKind kind) => switch (kind) {
      HealthPanelKind.cpu => HealthPanelKind.memory,
      HealthPanelKind.memory => HealthPanelKind.cpu,
      _ => null,
    };

/// Last [max] samples from a rolling buffer.
List<double> recentHistory(List<double> full, {int max = 60}) {
  if (full.length <= max) return List<double>.from(full);
  return full.sublist(full.length - max);
}

SystemStatusLevel deriveSystemStatus(HealthSample? sample) {
  if (sample == null) return SystemStatusLevel.healthy;
  final memPct = sample.memoryTotalBytes > 0
      ? sample.memoryUsedBytes * 100.0 / sample.memoryTotalBytes
      : 0.0;
  final diskPct = sample.diskTotalBytes > 0
      ? sample.diskUsedBytes * 100.0 / sample.diskTotalBytes
      : 0.0;
  final cpuPct = sample.hasCpuPercent ? sample.cpuPercent : 0.0;

  if (diskPct >= 95 || memPct >= 95 || cpuPct >= 95) {
    return SystemStatusLevel.critical;
  }
  if (diskPct >= 85 || memPct >= 80 || cpuPct >= 85) {
    return SystemStatusLevel.attention;
  }
  return SystemStatusLevel.healthy;
}

/// Rolling history + latest static/live view models.
class HealthViewState {
  HealthViewState();

  /// ~5 minutes at 1 Hz; the charts of the page show the last minute.
  static const int historyLimit = 300;

  HealthStaticInfo? info;
  HealthSample? sample;

  final List<double> cpuHistory = [];
  final List<double> memoryHistory = [];
  final List<double> gpuHistory = [];
  final List<double> diskHistory = [];
  final List<double> downloadHistory = [];
  final List<double> uploadHistory = [];

  /// Per-core CPU % series; length tracks [HealthSample.cpuCorePercent].
  final List<List<double>> coreHistories = [];

  /// Per-engine GPU utilization histories — only populated once the driver
  /// has reported the corresponding counter at least once.
  final List<double> gpu3dHistory = [];
  final List<double> gpuComputeHistory = [];
  final List<double> gpuCopyHistory = [];
  final List<double> gpuDecodeHistory = [];
  final List<double> gpuEncodeHistory = [];
  final List<double> gpuVideoProcessingHistory = [];

  /// VRAM usage histories in GB — same "only if ever reported" rule.
  final List<double> gpuDedicatedUsedHistory = [];
  final List<double> gpuSharedUsedHistory = [];

  void applySnapshot(HealthSnapshot snapshot) {
    info = snapshot.info;
    // Live readings are newer, and one more would shift the charts.
    if (sample == null) applySample(snapshot.sample);
  }

  /// Forgets everything, for when the connection to PulseService ends.
  void clear() {
    info = null;
    sample = null;
    for (final series in [
      cpuHistory,
      memoryHistory,
      gpuHistory,
      diskHistory,
      downloadHistory,
      uploadHistory,
      coreHistories,
      gpu3dHistory,
      gpuComputeHistory,
      gpuCopyHistory,
      gpuDecodeHistory,
      gpuEncodeHistory,
      gpuVideoProcessingHistory,
      gpuDedicatedUsedHistory,
      gpuSharedUsedHistory,
    ]) {
      series.clear();
    }
  }

  void applySample(HealthSample next) {
    sample = next;
    _push(cpuHistory, next.hasCpuPercent ? next.cpuPercent : null);
    final memGb = next.memoryTotalBytes > 0
        ? next.memoryUsedBytes / (1024 * 1024 * 1024)
        : null;
    _push(memoryHistory, memGb);
    _push(gpuHistory, next.hasGpuPercent ? next.gpuPercent : null);
    // Disk activity as combined read+write MB/s for sparkline scale.
    if (next.hasDiskReadBps || next.hasDiskWriteBps) {
      final combined = (next.hasDiskReadBps ? next.diskReadBps : 0) +
          (next.hasDiskWriteBps ? next.diskWriteBps : 0);
      _push(diskHistory, combined / (1024 * 1024));
    } else {
      _push(diskHistory, null);
    }
    _push(
      downloadHistory,
      next.hasNetDownloadBps ? next.netDownloadBps : null,
    );
    _push(
      uploadHistory,
      next.hasNetUploadBps ? next.netUploadBps : null,
    );
    _syncCoreHistories(next.cpuCorePercent);

    if (next.hasGpuUtil3d) _push(gpu3dHistory, next.gpuUtil3d);
    if (next.hasGpuUtilCompute) _push(gpuComputeHistory, next.gpuUtilCompute);
    if (next.hasGpuUtilCopy) _push(gpuCopyHistory, next.gpuUtilCopy);
    if (next.hasGpuUtilVideoDecode) {
      _push(gpuDecodeHistory, next.gpuUtilVideoDecode);
    }
    if (next.hasGpuUtilVideoEncode) {
      _push(gpuEncodeHistory, next.gpuUtilVideoEncode);
    }
    if (next.hasGpuUtilVideoProcessing) {
      _push(gpuVideoProcessingHistory, next.gpuUtilVideoProcessing);
    }
    if (next.hasGpuDedicatedUsed) {
      _push(
        gpuDedicatedUsedHistory,
        next.gpuDedicatedUsedBytes / (1024 * 1024 * 1024),
      );
    }
    if (next.hasGpuSharedUsed) {
      _push(
        gpuSharedUsedHistory,
        next.gpuSharedUsedBytes / (1024 * 1024 * 1024),
      );
    }
  }

  void _push(List<double> series, double? value) {
    series.add(value ?? 0);
    while (series.length > historyLimit) {
      series.removeAt(0);
    }
  }

  void _syncCoreHistories(List<double> cores) {
    while (coreHistories.length < cores.length) {
      coreHistories.add(<double>[]);
    }
    while (coreHistories.length > cores.length) {
      coreHistories.removeLast();
    }
    for (var i = 0; i < cores.length; i++) {
      _push(coreHistories[i], cores[i]);
    }
  }
}
