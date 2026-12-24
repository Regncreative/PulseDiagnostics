import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/l10n.dart';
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

class SystemStatusSummary {
  const SystemStatusSummary({
    required this.level,
    required this.title,
    required this.message,
  });

  final SystemStatusLevel level;
  final String title;
  final String message;
}

const String kUnavailableDash = '—';
const String kNotSupported = 'Not supported';

String formatBytesBinary(int bytes, {int fractionDigits = 1}) {
  if (bytes <= 0) return '0 B';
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
  if (unit == 0) return '${value.round()} ${units[unit]}';
  return '${value.toStringAsFixed(fractionDigits)} ${units[unit]}';
}

/// Task Manager–style memory sizes for the Memory panel.
///
/// - Below 1024 MB → `MB` (0–1 decimals)
/// - 1024 MB and above → `X.XX GB`
String formatMemorySize(int bytes) {
  if (bytes <= 0) return '0 MB';
  final mb = bytes / (1024.0 * 1024.0);
  if (mb < 1024.0) {
    if (mb >= 100) return '${mb.toStringAsFixed(0)} MB';
    if (mb >= 10) return '${mb.toStringAsFixed(1)} MB';
    return '${mb.toStringAsFixed(1)} MB';
  }
  final gb = mb / 1024.0;
  return '${gb.toStringAsFixed(2)} GB';
}

String formatThroughputBps(double bytesPerSec) {
  if (bytesPerSec < 0) bytesPerSec = 0;
  // Prefer Mbps for network hero; still accurate for disk.
  final bitsPerSec = bytesPerSec * 8.0;
  if (bitsPerSec >= 1e6) {
    return '${(bitsPerSec / 1e6).toStringAsFixed(1)} Mbps';
  }
  if (bitsPerSec >= 1e3) {
    return '${(bitsPerSec / 1e3).toStringAsFixed(0)} Kbps';
  }
  return '${bitsPerSec.toStringAsFixed(0)} bps';
}

String formatCpuPercent(double pct) {
  if (pct < 0) pct = 0;
  return '${pct.toStringAsFixed(1)}%';
}

String formatDiskRate(double bytesPerSec) {
  return formatTransferRate(bytesPerSec);
}

/// Transfer rate for Disk / Network columns (never raw byte counters).
String formatTransferRate(double bytesPerSec) {
  if (bytesPerSec < 0) bytesPerSec = 0;
  const units = ['B/s', 'KB/s', 'MB/s', 'GB/s', 'TB/s'];
  var value = bytesPerSec;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  if (unit == 0) return '${value.round()} ${units[unit]}';
  if (value >= 100) return '${value.round()} ${units[unit]}';
  if (value >= 10) {
    return '${value.toStringAsFixed(1)} ${units[unit]}';
  }
  return '${value.toStringAsFixed(1)} ${units[unit]}';
}

String formatUptime(int uptimeMs) {
  if (uptimeMs <= 0) return kUnavailableDash;
  var seconds = uptimeMs ~/ 1000;
  final days = seconds ~/ 86400;
  seconds %= 86400;
  final hours = seconds ~/ 3600;
  seconds %= 3600;
  final minutes = seconds ~/ 60;
  if (days > 0) return '${days}d ${hours}h ${minutes}m';
  if (hours > 0) return '${hours}h ${minutes}m';
  return '${minutes}m';
}

String formatTempC(bool has, double value) {
  if (!has) return kNotSupported;
  if (PulseFormatters.temperatureCelsius) {
    return '${value.toStringAsFixed(0)} °C';
  }
  final fahrenheit = value * 9 / 5 + 32;
  return '${fahrenheit.toStringAsFixed(0)} °F';
}

String formatMhz(num mhz) {
  if (mhz <= 0) return kUnavailableDash;
  return '${mhz.toStringAsFixed(0)} MHz';
}

/// Plain string field — dash when empty/whitespace-only.
String orDash(String? value) {
  final t = value?.trim() ?? '';
  return t.isEmpty ? kUnavailableDash : t;
}

/// Thousands-grouped integer counter, dash when unavailable.
String formatCount(bool has, int value) {
  if (!has) return kUnavailableDash;
  final s = value.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return buf.toString();
}

/// Size counter (e.g. GPU VRAM used) — dash when the driver never reported it.
String formatBytesOrDash(bool has, int bytes, {int fractionDigits = 1}) {
  if (!has) return kUnavailableDash;
  return formatBytesBinary(bytes, fractionDigits: fractionDigits);
}

/// Percentage counter that is usually always computable (net/CPU/mem) —
/// dash when unavailable rather than "not supported".
String formatPercentOrDash(bool has, double value, {int decimals = 1}) {
  if (!has) return kUnavailableDash;
  return '${value.toStringAsFixed(decimals)} %';
}

/// Vendor-dependent sensor/engine telemetry (GPU per-engine util, clocks,
/// fan, power draw) — many drivers never expose these, so use the same
/// "Not supported" wording as temperature rather than a bare dash.
String formatPercentOrNotSupported(bool has, double value, {int decimals = 1}) {
  if (!has) return kNotSupported;
  return '${value.toStringAsFixed(decimals)} %';
}

String formatMhzOrNotSupported(bool has, double mhz) {
  if (!has) return kNotSupported;
  return formatMhz(mhz);
}

String formatRpm(bool has, double rpm) {
  if (!has) return kNotSupported;
  return '${rpm.toStringAsFixed(0)} RPM';
}

String formatPowerOnHours(bool has, int hours) {
  if (!has) return kNotSupported;
  if (hours < 24) return '$hours h';
  final days = hours ~/ 24;
  final rem = hours % 24;
  if (rem == 0) return '$days d';
  return '$days d $rem h';
}

String formatSmartHealth(bool has, bool ok) {
  if (!has) return kNotSupported;
  return ok ? 'OK' : 'Warning';
}

/// NVMe Critical Warning bits (NVMe base specification, SMART / Health
/// Information log; NVME_CRITICAL_WARNING in nvme.h), in plain language.
const _nvmeCriticalWarnings = <int, String>{
  0x01: 'spare capacity is below its threshold',
  0x02: 'temperature is outside the safe range',
  0x04: 'reliability is degraded by media or internal errors',
  0x08: 'the drive has switched to read-only',
  0x10: 'the backup for its volatile memory failed',
};

List<String> nvmeCriticalWarnings(int bits) => [
      for (final entry in _nvmeCriticalWarnings.entries)
        if (bits & entry.key != 0) entry.value,
    ];

/// "OK", "Warning: …" or "Not supported" for one physical disk.
String formatDiskHealthStatus(HealthDiskHealth disk) {
  if (!disk.hasFailurePredicted) return kNotSupported;
  if (!disk.failurePredicted) return 'OK';
  final reasons = disk.hasCriticalWarning
      ? nvmeCriticalWarnings(disk.criticalWarning)
      : const <String>[];
  if (reasons.isEmpty) return 'Warning: the drive predicts a failure';
  return 'Warning: ${reasons.join('; ')}';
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

/// Shown under the GPU that the rest of the GPU panel describes.
const String kPrimaryGpuNote = 'The details on this page are for this GPU.';

/// Shown above the GPU process list: why its values add up to more than the
/// GPU uses. Pulse reads the same counters as Task Manager's Details tab.
/// Microsoft documents that memory shared across processes (for example
/// surfaces shared with dwm.exe) is counted against each of them, while the
/// adapter figure is the bytes consumed across all processes:
/// https://devblogs.microsoft.com/directx/gpus-in-the-task-manager/
const String kGpuProcessMemoryNote =
    'Like Task Manager, memory that processes share, for example with '
    'dwm.exe, is counted in each of them. These values can add up to more '
    'than the GPU uses; Dedicated Used under VRAM is the total.';

/// Every hardware GPU the service reported, in Windows' adapter order.
/// Empty when it reported none (services before 1.5 send no list).
List<GpuAdapterSummary> gpuAdapterSummaries(HealthSample? sample) {
  final gpus = sample?.gpus ?? const <HealthGpuAdapter>[];
  return [
    for (var index = 0; index < gpus.length; index++)
      GpuAdapterSummary(
        name: _gpuDisplayName(gpus[index], index),
        usage: formatPercentOrDash(gpus[index].hasPercent, gpus[index].percent),
        memory: [
          _gpuMemoryPart(
            'Dedicated',
            gpus[index].hasDedicatedUsed,
            gpus[index].dedicatedUsedBytes,
            gpus[index].dedicatedTotalBytes,
          ),
          _gpuMemoryPart(
            'Shared',
            gpus[index].hasSharedUsed,
            gpus[index].sharedUsedBytes,
            gpus[index].sharedTotalBytes,
          ),
        ].whereType<String>().join(' · '),
        isPrimary: gpus[index].isPrimary,
      ),
  ];
}

String _gpuDisplayName(HealthGpuAdapter gpu, int index) {
  final name = gpu.name.trim();
  if (name.isNotEmpty) return name;
  final vendor = gpu.vendor.trim();
  return vendor.isNotEmpty ? '$vendor GPU' : 'GPU ${index + 1}';
}

/// "Dedicated 3.0 GiB of 12.0 GiB", "Dedicated 12.0 GiB" when usage is not
/// reported, or null when neither is known.
String? _gpuMemoryPart(String label, bool hasUsed, int usedBytes, int totalBytes) {
  if (hasUsed && totalBytes > 0) {
    return '$label ${formatBytesBinary(usedBytes)} of ${formatBytesBinary(totalBytes)}';
  }
  if (hasUsed) return '$label ${formatBytesBinary(usedBytes)} used';
  if (totalBytes > 0) return '$label ${formatBytesBinary(totalBytes)}';
  return null;
}

/// Section title for one physical disk, e.g. "Disk 2 · Samsung SSD 980 · NVMe".
String diskHealthTitle(HealthDiskHealth disk) => [
      'Disk ${disk.index}',
      if (disk.model.trim().isNotEmpty) disk.model.trim(),
      if (disk.bus.trim().isNotEmpty) disk.bus.trim(),
    ].join(' · ');

/// Rows for one physical disk. Values a drive does not report are left out,
/// except health and temperature, which say "Not supported".
List<HealthSpecRowData> diskHealthRows(HealthDiskHealth disk) => [
      ('Health', formatDiskHealthStatus(disk)),
      ('Temperature', formatTempC(disk.hasTempC, disk.tempC)),
      if (disk.hasPercentageUsed) ('Wear', '${disk.percentageUsed}% used'),
      if (disk.hasAvailableSpare)
        (
          'Spare capacity',
          '${disk.availableSpare}% (warns below '
              '${disk.availableSpareThreshold}%)',
        ),
      if (disk.hasPowerOnHours)
        (
          'Power-on time',
          formatPowerOnHours(true, disk.powerOnHours),
        ),
      if (disk.hasUnsafeShutdowns)
        ('Unsafe shutdowns', '${disk.unsafeShutdowns}'),
      if (disk.hasMediaErrors) ('Media errors', '${disk.mediaErrors}'),
      if (disk.hasBytesRead)
        ('Total Data Read', formatBytesBinary(disk.bytesRead)),
      if (disk.hasBytesWritten)
        ('Total Data Written', formatBytesBinary(disk.bytesWritten)),
    ];

/// (label, value) pair for [diskHealthRows].
typedef HealthSpecRowData = (String, String);

/// Resizable BAR: Windows has no documented query for it, so the service
/// never reports it. "Unknown", not "Not supported", so it is not read as
/// "this GPU lacks Resizable BAR" (issue #31).
String formatResizableBar(bool has, bool enabled) {
  if (!has) return 'Unknown';
  return enabled ? 'Enabled' : 'Disabled';
}

const String kResizableBarHint =
    'Windows has no documented way to read this. The GPU maker’s control '
    'panel shows it (NVIDIA Control Panel → System Information).';

/// Boolean configuration flag (Yes/No style) — dash when not queried.
String formatBoolOrDash(bool has, bool value, {String yes = 'Yes', String no = 'No'}) {
  if (!has) return kUnavailableDash;
  return value ? yes : no;
}

/// Boolean capability flag rendered as Supported/Not supported.
String formatSupportOrDash(bool has, bool value) {
  if (!has) return kUnavailableDash;
  return value ? 'Supported' : 'Not supported';
}

/// Network adapter link speed reported in bits/sec.
String formatLinkSpeedBps(bool has, int bps) {
  if (!has || bps <= 0) return kUnavailableDash;
  if (bps >= 1000000000) {
    final gbps = bps / 1000000000;
    return '${gbps.toStringAsFixed(gbps >= 10 ? 0 : 1)} Gbps';
  }
  if (bps >= 1000000) return '${(bps / 1000000).toStringAsFixed(0)} Mbps';
  if (bps >= 1000) return '${(bps / 1000).toStringAsFixed(0)} Kbps';
  return '$bps bps';
}

/// Absolute date/time for DHCP lease timestamps.
String formatUnixMsDateTime(bool has, int ms) {
  if (!has || ms <= 0) return kUnavailableDash;
  final dt = DateTime.fromMillisecondsSinceEpoch(ms);
  String pad2(int v) => v.toString().padLeft(2, '0');
  return '${dt.year}-${pad2(dt.month)}-${pad2(dt.day)} ${pad2(dt.hour)}:${pad2(dt.minute)}';
}

/// Elapsed connection duration (net adapter "connected for").
String formatConnectionDuration(bool has, int ms) {
  if (!has || ms <= 0) return kUnavailableDash;
  return formatUptime(ms);
}

/// Disk rotation rate — RPM value of 1 is the documented ATA IDENTIFY DEVICE
/// sentinel for "non-rotating media" (SSD), per ATA/ATAPI Command Set spec.
String formatRotationRate(bool has, int rpm) {
  if (!has || rpm <= 0) return kUnavailableDash;
  if (rpm == 1) return 'Solid state (no rotation)';
  return '$rpm RPM';
}

/// Primary metric shown next to a process name in the detail panel.
String formatProcessPrimaryMetric(
  HealthProcessEntry entry,
  HealthPanelKind kind,
) {
  switch (kind) {
    case HealthPanelKind.cpu:
      return entry.hasCpuPercent
          ? '${entry.cpuPercent.toStringAsFixed(1)} %'
          : kUnavailableDash;
    case HealthPanelKind.memory:
      return entry.hasMemoryBytes
          ? formatMemorySize(entry.memoryBytes)
          : kUnavailableDash;
    case HealthPanelKind.gpu:
      return entry.hasGpuPercent
          ? '${entry.gpuPercent.toStringAsFixed(1)} %'
          : kUnavailableDash;
    case HealthPanelKind.disk:
      return entry.hasDiskBps
          ? formatDiskRate(entry.diskBps)
          : kUnavailableDash;
    case HealthPanelKind.network:
      return entry.hasNetBps
          ? formatThroughputBps(entry.netBps)
          : kUnavailableDash;
    case HealthPanelKind.hardware:
      return kUnavailableDash;
  }
}

/// Optional secondary column in the detail process list (CPU shows memory).
String? formatProcessSecondaryMetric(
  HealthProcessEntry entry,
  HealthPanelKind kind,
) {
  switch (kind) {
    case HealthPanelKind.cpu:
      return entry.hasMemoryBytes
          ? formatBytesBinary(entry.memoryBytes)
          : null;
    case HealthPanelKind.memory:
      return entry.hasCpuPercent
          ? '${entry.cpuPercent.toStringAsFixed(1)} %'
          : null;
    case HealthPanelKind.gpu:
    case HealthPanelKind.disk:
    case HealthPanelKind.network:
    case HealthPanelKind.hardware:
      return null;
  }
}

String processMetricColumnLabel(HealthPanelKind kind) => switch (kind) {
      HealthPanelKind.cpu => 'CPU',
      HealthPanelKind.memory => 'Memory',
      HealthPanelKind.gpu => 'GPU',
      HealthPanelKind.disk => 'Disk',
      HealthPanelKind.network => 'Network',
      HealthPanelKind.hardware => '',
    };

String? processSecondaryColumnLabel(HealthPanelKind kind) => switch (kind) {
      HealthPanelKind.cpu => 'Memory',
      HealthPanelKind.memory => 'CPU',
      HealthPanelKind.gpu ||
      HealthPanelKind.disk ||
      HealthPanelKind.network ||
      HealthPanelKind.hardware =>
        null,
    };

/// Last [max] samples from a rolling buffer.
List<double> recentHistory(List<double> full, {int max = 60}) {
  if (full.length <= max) return List<double>.from(full);
  return full.sublist(full.length - max);
}

SystemStatusSummary deriveSystemStatus(HealthSample? sample) {
  if (sample == null) {
    return const SystemStatusSummary(
      level: SystemStatusLevel.healthy,
      title: 'Healthy',
      message: 'Waiting for the first live sample.',
    );
  }

  final memPct = sample.memoryTotalBytes > 0
      ? sample.memoryUsedBytes * 100.0 / sample.memoryTotalBytes
      : 0.0;
  final diskPct = sample.diskTotalBytes > 0
      ? sample.diskUsedBytes * 100.0 / sample.diskTotalBytes
      : 0.0;
  final cpuPct = sample.hasCpuPercent ? sample.cpuPercent : 0.0;

  if (diskPct >= 95 || memPct >= 95 || cpuPct >= 95) {
    if (diskPct >= 95) {
      return const SystemStatusSummary(
        level: SystemStatusLevel.critical,
        title: 'Critical',
        message: 'Disk almost full.',
      );
    }
    if (memPct >= 95) {
      return const SystemStatusSummary(
        level: SystemStatusLevel.critical,
        title: 'Critical',
        message: 'Memory is nearly exhausted.',
      );
    }
    return const SystemStatusSummary(
      level: SystemStatusLevel.critical,
      title: 'Critical',
      message: 'CPU is under extreme load.',
    );
  }

  if (diskPct >= 85 || memPct >= 80 || cpuPct >= 85) {
    if (memPct >= 80) {
      return const SystemStatusSummary(
        level: SystemStatusLevel.attention,
        title: 'Attention',
        message: 'High memory usage detected.',
      );
    }
    if (diskPct >= 85) {
      return const SystemStatusSummary(
        level: SystemStatusLevel.attention,
        title: 'Attention',
        message: 'Disk space is running low.',
      );
    }
    return const SystemStatusSummary(
      level: SystemStatusLevel.attention,
      title: 'Attention',
      message: 'CPU usage is elevated.',
    );
  }

  return const SystemStatusSummary(
    level: SystemStatusLevel.healthy,
    title: 'Healthy',
    message: 'Everything looks normal.',
  );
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
    applySample(snapshot.sample);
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
