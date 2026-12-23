import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../app/theme/pulse_theme.dart';
import '../utils/pulse_formatters.dart';
import 'health_view_models.dart';
import 'widgets/process_inventory/app_group_engine.dart';

/// The five resources with a chart, in the order they appear everywhere.
const List<HealthPanelKind> kChartedResources = [
  HealthPanelKind.cpu,
  HealthPanelKind.memory,
  HealthPanelKind.disk,
  HealthPanelKind.network,
  HealthPanelKind.gpu,
];

const double _bytesPerMegabyte = 1024 * 1024;
const double _bytesPerGigabyte = 1024 * 1024 * 1024;

/// Network speeds are decimal bits, as adapters and providers state them.
const double _bytesPerMegabit = 1000 * 1000 / 8;

/// The fixed chart color of a resource, whatever its load.
Color resourceColor(HealthPanelKind kind) => switch (kind) {
      HealthPanelKind.cpu => PulseTokens.resources.cpu,
      HealthPanelKind.memory => PulseTokens.resources.memory,
      HealthPanelKind.disk => PulseTokens.resources.disk,
      HealthPanelKind.network => PulseTokens.resources.network,
      HealthPanelKind.gpu => PulseTokens.resources.gpu,
      HealthPanelKind.hardware => PulseTokens.textTertiary,
    };

/// Writes a value of a chart or of an app with its unit.
String formatResource(HealthPanelKind kind, double value) => switch (kind) {
      HealthPanelKind.memory => formatMemorySize(value.round()),
      HealthPanelKind.disk => formatDiskRate(value),
      HealthPanelKind.network => formatThroughputBps(value),
      _ => formatCpuPercent(value),
    };

/// The resource in a sentence, for example `the graphics card`.
String resourceInWords(HealthPanelKind kind) => switch (kind) {
      HealthPanelKind.cpu => 'the processor',
      HealthPanelKind.memory => 'the memory',
      HealthPanelKind.disk => 'the disk',
      HealthPanelKind.network => 'the network',
      HealthPanelKind.gpu => 'the graphics card',
      HealthPanelKind.hardware => 'the hardware',
    };

/// The value at the top edge of a chart, always written beside it.
class ChartMaximum {
  const ChartMaximum(this.value, this.label);

  static const percent = ChartMaximum(100, '100%');

  /// Disk and network have no natural maximum that keeps everyday use visible,
  /// so their charts use the lowest of these steps that covers the highest
  /// value of the last minutes ([HealthViewState.historyLimit]).
  static const List<ChartMaximum> _diskSteps = [
    ChartMaximum(10 * _bytesPerMegabyte, '10 MB/s'),
    ChartMaximum(50 * _bytesPerMegabyte, '50 MB/s'),
    ChartMaximum(200 * _bytesPerMegabyte, '200 MB/s'),
    ChartMaximum(500 * _bytesPerMegabyte, '500 MB/s'),
    ChartMaximum(1 * _bytesPerGigabyte, '1 GB/s'),
    ChartMaximum(2 * _bytesPerGigabyte, '2 GB/s'),
    ChartMaximum(5 * _bytesPerGigabyte, '5 GB/s'),
    ChartMaximum(10 * _bytesPerGigabyte, '10 GB/s'),
  ];

  static const List<ChartMaximum> _networkSteps = [
    ChartMaximum(10 * _bytesPerMegabit, '10 Mbps'),
    ChartMaximum(100 * _bytesPerMegabit, '100 Mbps'),
    ChartMaximum(1000 * _bytesPerMegabit, '1 Gbps'),
    ChartMaximum(2500 * _bytesPerMegabit, '2.5 Gbps'),
    ChartMaximum(10000 * _bytesPerMegabit, '10 Gbps'),
  ];

  /// Installed memory; without it a chart cannot say what is much.
  factory ChartMaximum.memory(double installed) => ChartMaximum(
        math.max(installed, 1),
        installed > 0
            ? '${(installed / _bytesPerGigabyte).toStringAsFixed(0)} GB'
            : '',
      );

  static ChartMaximum disk(double highest) => _step(_diskSteps, highest);

  static ChartMaximum network(double highest) => _step(_networkSteps, highest);

  static ChartMaximum _step(List<ChartMaximum> steps, double highest) =>
      steps.firstWhere((s) => s.value >= highest, orElse: () => steps.last);

  final double value;
  final String label;
}

/// What one column of System Health shows for a resource: its value now with
/// the last seconds, or a recorded minute with the minutes before it.
class ResourceReading {
  const ResourceReading({
    required this.kind,
    required this.number,
    required this.unit,
    required this.detail,
    required this.history,
    required this.maximum,
    this.recordedUnixMs,
  });

  /// A minute PulseService recorded. [value] is null when it did not, or when
  /// Windows reported none.
  factory ResourceReading.recorded({
    required HealthPanelKind kind,
    required double? value,
    required double? highest,
    required List<double?> history,
    required ChartMaximum maximum,
    required int unixMs,
  }) {
    final (number, unit) = value == null
        ? (kUnavailableDash, '')
        : switch (kind) {
            HealthPanelKind.memory => (
                (value / _bytesPerGigabyte).toStringAsFixed(1),
                'GB',
              ),
            HealthPanelKind.disk => (_short(value / _bytesPerMegabyte), 'MB/s'),
            HealthPanelKind.network => (
                _short(value / _bytesPerMegabit),
                'Mbps',
              ),
            _ => (_whole(value), '%'),
          };
    return ResourceReading(
      kind: kind,
      number: number,
      unit: unit,
      detail: switch (kind) {
        _ when value == null => '',
        HealthPanelKind.memory => maximum.label.isEmpty
            ? ''
            : '${_whole(value * 100 / maximum.value)}% in use',
        _ => highest == null ? '' : 'Highest ${formatResource(kind, highest)}',
      },
      history: history,
      maximum: maximum,
      recordedUnixMs: unixMs,
    );
  }

  final HealthPanelKind kind;

  /// Current value without its unit, or a dash when Windows reports none.
  final String number;
  final String unit;

  /// One short addition, for example the clock speed.
  final String detail;

  /// At most [historyLength] values up to this one, oldest first, in the unit
  /// of [maximum]: one a second, or one a minute of a recorded time. Null is a
  /// minute without a value; empty when Windows reports none.
  final List<double?> history;
  final ChartMaximum maximum;

  /// Start of the recorded minute, or null for now.
  final int? recordedUnixMs;

  bool get isNow => recordedUnixMs == null;

  /// What the left edge of the chart is called.
  String get startLabel => switch (recordedUnixMs) {
        null => '$historyLength seconds ago',
        _ => _clock(historyLength - 1),
      };

  /// What the right edge of the chart is called.
  String get endLabel => isNow ? 'Now' : _clock(0);

  /// When the value [stepsAgo] before the last one was measured.
  String timeOf(int stepsAgo) => !isNow
      ? 'at ${_clock(stepsAgo)}'
      : stepsAgo == 0
          ? 'now'
          : '$stepsAgo s ago';

  String _clock(int minutesAgo) => PulseFormatters.clockTime(
        DateTime.fromMillisecondsSinceEpoch(recordedUnixMs!)
            .subtract(Duration(minutes: minutesAgo)),
      );

  /// Writes a value of [history] or of an app with its unit.
  String format(double value) => formatResource(kind, value);

  static const int historyLength = 60;

  /// The five resources now. [highestDisk] and [highestNetwork] are the
  /// highest recorded values, so that a chart keeps its scale when a past
  /// moment is picked.
  static List<ResourceReading> all(
    HealthViewState view, {
    double highestDisk = 0,
    double highestNetwork = 0,
  }) =>
      [
        for (final kind in kChartedResources)
          ResourceReading.of(
            kind,
            view,
            recordedHighest: switch (kind) {
              HealthPanelKind.disk => highestDisk,
              HealthPanelKind.network => highestNetwork,
              _ => 0,
            },
          ),
      ];

  factory ResourceReading.of(
    HealthPanelKind kind,
    HealthViewState view, {
    double recordedHighest = 0,
  }) {
    final s = view.sample;
    ResourceReading reading({
      required bool available,
      required double value,
      required String Function(double) number,
      required String unit,
      required String detail,
      required List<double> history,
      required ChartMaximum maximum,
    }) =>
        ResourceReading(
          kind: kind,
          number: available ? number(value) : kUnavailableDash,
          unit: available ? unit : '',
          detail: available ? detail : '',
          history: available
              ? recentHistory(history, max: historyLength)
              : const [],
          maximum: maximum,
        );

    switch (kind) {
      case HealthPanelKind.cpu:
        return reading(
          available: s != null && s.hasCpuPercent,
          value: s?.cpuPercent ?? 0,
          number: _whole,
          unit: '%',
          detail: s != null && s.hasCpuCurrentMhz
              ? formatMhz(s.cpuCurrentMhz)
              : '',
          history: view.cpuHistory,
          maximum: ChartMaximum.percent,
        );
      case HealthPanelKind.gpu:
        return reading(
          available: s != null && s.hasGpuPercent,
          value: s?.gpuPercent ?? 0,
          number: _whole,
          unit: '%',
          detail: s != null && s.hasGpuTempC
              ? formatTempC(true, s.gpuTempC)
              : '',
          history: view.gpuHistory,
          maximum: ChartMaximum.percent,
        );
      case HealthPanelKind.memory:
        final total = (s?.memoryTotalBytes ?? 0).toDouble();
        final used = (s?.memoryUsedBytes ?? 0).toDouble();
        return reading(
          available: total > 0,
          value: used / _bytesPerGigabyte,
          number: (gb) => gb.toStringAsFixed(1),
          unit: 'GB',
          detail: total > 0 ? '${_whole(used * 100 / total)}% in use' : '',
          history: [
            for (final gb in recentHistory(view.memoryHistory,
                max: historyLength))
              gb * _bytesPerGigabyte,
          ],
          maximum: ChartMaximum.memory(total),
        );
      case HealthPanelKind.disk:
        final read = s != null && s.hasDiskReadBps ? s.diskReadBps : 0.0;
        final write = s != null && s.hasDiskWriteBps ? s.diskWriteBps : 0.0;
        final history = [
          for (final mb in view.diskHistory) mb * _bytesPerMegabyte,
        ];
        return reading(
          available: s != null && (s.hasDiskReadBps || s.hasDiskWriteBps),
          value: (read + write) / _bytesPerMegabyte,
          number: _short,
          unit: 'MB/s',
          detail: 'Read ${_short(read / _bytesPerMegabyte)}'
              ' · Write ${_short(write / _bytesPerMegabyte)}',
          history: history,
          maximum: ChartMaximum.disk(
            math.max(_highest(history), recordedHighest),
          ),
        );
      case HealthPanelKind.network:
        final down = s != null && s.hasNetDownloadBps ? s.netDownloadBps : 0.0;
        final up = s != null && s.hasNetUploadBps ? s.netUploadBps : 0.0;
        final history = [
          for (final (i, value) in view.downloadHistory.indexed)
            value + (i < view.uploadHistory.length ? view.uploadHistory[i] : 0),
        ];
        return reading(
          available: s != null && (s.hasNetDownloadBps || s.hasNetUploadBps),
          value: (down + up) / _bytesPerMegabit,
          number: _short,
          unit: 'Mbps',
          detail: 'Down ${_short(down / _bytesPerMegabit)}'
              ' · Up ${_short(up / _bytesPerMegabit)}',
          history: history,
          maximum: ChartMaximum.network(
            math.max(_highest(history), recordedHighest),
          ),
        );
      case HealthPanelKind.hardware:
        throw ArgumentError.value(kind, 'kind', 'has no chart');
    }
  }

  static String _whole(double value) => value.toStringAsFixed(0);

  static String _short(double value) =>
      value.toStringAsFixed(value >= 100 ? 0 : 1);

  static double _highest(List<double> values) => values.fold(0.0, math.max);
}

/// Average use of the five resources by one process or app, in the units of
/// the charts. A resource nobody reported is missing, not zero.
class ResourceShares {
  const ResourceShares(this._values);

  factory ResourceShares.sum(Iterable<ResourceShares> parts) {
    final total = <HealthPanelKind, double>{};
    for (final part in parts) {
      part._values.forEach((kind, value) {
        total[kind] = (total[kind] ?? 0) + value;
      });
    }
    return ResourceShares(total);
  }

  final Map<HealthPanelKind, double> _values;

  double? operator [](HealthPanelKind kind) => _values[kind];
}

/// One process with its averages.
class ProcessUsage {
  const ProcessUsage({required this.entry, required this.shares});

  final HealthProcessEntry entry;
  final ResourceShares shares;
}

/// One app (all processes of one executable) with its averages.
class AppUsage {
  const AppUsage({
    required this.id,
    required this.name,
    required this.shares,
    this.isRest = false,
  });

  /// Lowercase file name of the executable ([ProcessAppGroup.id]).
  final String id;
  final String name;
  final ResourceShares shares;

  /// Not an app but the sum of all that are not listed by name.
  final bool isRest;

  /// [apps] that use [kind], the heaviest first and sums last.
  static List<T> ranked<T extends AppUsage>(
    List<T> apps,
    HealthPanelKind kind,
  ) {
    final users = [
      for (final app in apps)
        if ((app.shares[kind] ?? 0) > 0) app,
    ];
    users.sort((a, b) {
      if (a.isRest != b.isRest) return a.isRest ? 1 : -1;
      final byUse = b.shares[kind]!.compareTo(a.shares[kind]!);
      return byUse != 0
          ? byUse
          : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return users;
  }
}

/// An app that is running now, with its processes.
class RunningApp extends AppUsage {
  RunningApp({
    required this.group,
    required super.shares,
    required this.members,
  }) : super(id: group.id, name: group.displayName);

  final ProcessAppGroup group;
  final List<ProcessUsage> members;
}

/// Averages the use of every process over the last few seconds, so that lists
/// ordered by use stay readable instead of reshuffling with every sample.
class AppUsageAverager {
  /// Samples averaged; one arrives per second.
  static const int window = 5;

  /// A process is its PID and start time: Windows reuses PIDs.
  final ListQueue<Map<(int, int), ResourceShares>> _samples = ListQueue();

  void add(Iterable<HealthProcessEntry> entries) {
    _samples.addLast({for (final e in entries) _key(e): _read(e)});
    while (_samples.length > window) {
      _samples.removeFirst();
    }
  }

  void clear() => _samples.clear();

  /// [groups] with the averages of the processes [entryOf] knows.
  List<RunningApp> usageOf(
    List<ProcessAppGroup> groups,
    HealthProcessEntry? Function(int pid) entryOf,
  ) {
    return [
      for (final group in groups)
        () {
          final members = [
            for (final pid in group.memberPids)
              if (entryOf(pid) case final entry?)
                ProcessUsage(entry: entry, shares: _average(_key(entry))),
          ];
          return RunningApp(
            group: group,
            shares: ResourceShares.sum(members.map((m) => m.shares)),
            members: members,
          );
        }(),
    ];
  }

  /// Average over the samples that have a value, so an app that has just
  /// started is not shown with a fraction of what it uses.
  ResourceShares _average((int, int) key) {
    final samples = [for (final sample in _samples) ?sample[key]];
    final average = <HealthPanelKind, double>{};
    for (final kind in kChartedResources) {
      final values = [for (final sample in samples) ?sample[kind]];
      if (values.isEmpty) continue;
      average[kind] = values.reduce((a, b) => a + b) / values.length;
    }
    return ResourceShares(average);
  }

  static (int, int) _key(HealthProcessEntry e) =>
      (e.pid, e.hasCreateTime ? e.createTimeUnixMs : 0);

  static ResourceShares _read(HealthProcessEntry e) => ResourceShares({
        if (e.hasCpuPercent) HealthPanelKind.cpu: e.cpuPercent,
        if (e.hasMemoryBytes) HealthPanelKind.memory: e.memoryBytes.toDouble(),
        if (e.hasDiskBps) HealthPanelKind.disk: e.diskBps,
        if (e.hasNetBps) HealthPanelKind.network: e.netBps,
        if (e.hasGpuPercent) HealthPanelKind.gpu: e.gpuPercent,
      });
}
