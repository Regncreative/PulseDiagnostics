import 'dart:collection';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../app/theme/pulse_theme.dart';
import '../../l10n/l10n.dart';
import '../../l10n/numbers.dart';
import 'health_view_models.dart';
import 'widgets/process_inventory/app_group_engine.dart';
import 'widgets/process_inventory/process_display_name.dart';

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
String formatResource(
  PulseLocalizations texts,
  HealthPanelKind kind,
  double value,
) =>
    switch (kind) {
      HealthPanelKind.memory => formatMemorySize(texts, value.round()),
      HealthPanelKind.disk => formatDiskRate(texts, value),
      HealthPanelKind.network => formatThroughputBps(texts, value),
      _ => formatCpuPercent(texts, value),
    };

/// The units of the charts.
enum ChartUnit {
  percent,
  gigabytes,
  megabytesPerSecond,
  gigabytesPerSecond,
  megabitsPerSecond,
  gigabitsPerSecond;

  /// How the unit is written behind a number.
  String nameIn(PulseLocalizations texts) => switch (this) {
        ChartUnit.percent => '%',
        ChartUnit.gigabytes => texts.dataUnit('GB'),
        ChartUnit.megabytesPerSecond =>
          texts.bytesPerSecond(texts.dataUnit('MB')),
        ChartUnit.gigabytesPerSecond =>
          texts.bytesPerSecond(texts.dataUnit('GB')),
        ChartUnit.megabitsPerSecond => texts.bitsPerSecond('M'),
        ChartUnit.gigabitsPerSecond => texts.bitsPerSecond('G'),
      };
}

/// The value at the top edge of a chart, always written beside it.
class ChartMaximum {
  const ChartMaximum(this.value, this.amount, this.unit);

  static const percent = ChartMaximum(100, 100, ChartUnit.percent);

  /// Disk and network have no natural maximum that keeps everyday use visible,
  /// so their charts use the lowest of these steps that covers the highest
  /// value of the last minutes ([HealthViewState.historyLimit]).
  static const List<ChartMaximum> _diskSteps = [
    ChartMaximum(10 * _bytesPerMegabyte, 10, ChartUnit.megabytesPerSecond),
    ChartMaximum(50 * _bytesPerMegabyte, 50, ChartUnit.megabytesPerSecond),
    ChartMaximum(200 * _bytesPerMegabyte, 200, ChartUnit.megabytesPerSecond),
    ChartMaximum(500 * _bytesPerMegabyte, 500, ChartUnit.megabytesPerSecond),
    ChartMaximum(1 * _bytesPerGigabyte, 1, ChartUnit.gigabytesPerSecond),
    ChartMaximum(2 * _bytesPerGigabyte, 2, ChartUnit.gigabytesPerSecond),
    ChartMaximum(5 * _bytesPerGigabyte, 5, ChartUnit.gigabytesPerSecond),
    ChartMaximum(10 * _bytesPerGigabyte, 10, ChartUnit.gigabytesPerSecond),
  ];

  static const List<ChartMaximum> _networkSteps = [
    ChartMaximum(10 * _bytesPerMegabit, 10, ChartUnit.megabitsPerSecond),
    ChartMaximum(100 * _bytesPerMegabit, 100, ChartUnit.megabitsPerSecond),
    ChartMaximum(1000 * _bytesPerMegabit, 1, ChartUnit.gigabitsPerSecond),
    ChartMaximum(2500 * _bytesPerMegabit, 2.5, ChartUnit.gigabitsPerSecond),
    ChartMaximum(10000 * _bytesPerMegabit, 10, ChartUnit.gigabitsPerSecond),
  ];

  /// Installed memory; without it a chart cannot say what is much.
  factory ChartMaximum.memory(double installed) => ChartMaximum(
        math.max(installed, 1),
        (installed / _bytesPerGigabyte).roundToDouble(),
        ChartUnit.gigabytes,
      );

  static ChartMaximum disk(double highest) => _step(_diskSteps, highest);

  static ChartMaximum network(double highest) => _step(_networkSteps, highest);

  static ChartMaximum _step(List<ChartMaximum> steps, double highest) =>
      steps.firstWhere((s) => s.value >= highest, orElse: () => steps.last);

  /// In the unit of the values the chart shows.
  final double value;

  /// [value] in [unit]; 0 when it is not known.
  final double amount;
  final ChartUnit unit;

  bool get isKnown => amount > 0;

  /// For example `32 GB`; empty when it is not known.
  String labelIn(PulseLocalizations texts) => switch (unit) {
        _ when !isKnown => '',
        ChartUnit.percent => texts.asPercent(amount),
        _ => '${amountIn(texts)} ${unit.nameIn(texts)}',
      };

  String amountIn(PulseLocalizations texts) =>
      texts.decimal(amount, amount == amount.roundToDouble() ? 0 : 1);
}

/// What System Health shows for a resource: its value now with the last
/// seconds, or the value of a recorded minute.
class ResourceReading {
  const ResourceReading._({
    required this.texts,
    required this.kind,
    required this.number,
    required this.unit,
    required this.detail,
    required this.maximum,
    this.history = const [],
  });

  /// A minute PulseService recorded. [value] is null when it did not, or when
  /// Windows reported none.
  factory ResourceReading.recorded(
    PulseLocalizations texts, {
    required HealthPanelKind kind,
    required double? value,
    required double? highest,
    required ChartMaximum maximum,
  }) {
    final (number, unit) = switch (kind) {
      _ when value == null => (kUnavailableDash, null),
      HealthPanelKind.memory => (
          texts.decimal(value / _bytesPerGigabyte, 1),
          ChartUnit.gigabytes,
        ),
      HealthPanelKind.disk => (
          _short(texts, value / _bytesPerMegabyte),
          ChartUnit.megabytesPerSecond,
        ),
      HealthPanelKind.network => (
          _short(texts, value / _bytesPerMegabit),
          ChartUnit.megabitsPerSecond,
        ),
      _ => (texts.decimal(value), ChartUnit.percent),
    };
    return ResourceReading._(
      texts: texts,
      kind: kind,
      number: number,
      unit: unit,
      detail: switch (kind) {
        _ when value == null => '',
        HealthPanelKind.memory => maximum.isKnown
            ? texts.valueInUse(texts.asPercent(value * 100 / maximum.value))
            : '',
        _ => highest == null
            ? ''
            : texts.valueHighest(formatResource(texts, kind, highest)),
      },
      maximum: maximum,
    );
  }

  /// The language of what the reading says.
  final PulseLocalizations texts;
  final HealthPanelKind kind;

  /// Current value without its unit, or a dash when Windows reports none.
  final String number;

  /// Null when Windows reports no value.
  final ChartUnit? unit;

  /// One short addition, for example the clock speed.
  final String detail;

  /// The last [historySeconds] seconds, oldest first, in the unit of
  /// [maximum]. Empty for a recorded minute and when Windows reports no value.
  final List<double> history;
  final ChartMaximum maximum;

  /// What stands before [number]: some languages write the percent sign there.
  String get sign =>
      unit == ChartUnit.percent && texts.startsWithPercentSign ? '%' : '';

  /// What stands behind [number]: its unit and what it is measured against,
  /// such as `GB of 32`.
  String get unitAndMaximum {
    final unit = this.unit;
    if (unit == null || sign.isNotEmpty) return '';
    final name = unit.nameIn(texts);
    // A percentage says by itself what it is measured against.
    if (unit == ChartUnit.percent || !maximum.isKnown) return name;
    return maximum.unit == unit
        ? texts.unitOfMaximum(name, maximum.amountIn(texts))
        : texts.unitOfOtherMaximum(name, maximum.labelIn(texts));
  }

  /// [number] with its unit, without what it is measured against.
  String get value => switch (unit) {
        null => number,
        ChartUnit.percent => texts.percentValue(number),
        final unit => '$number ${unit.nameIn(texts)}',
      };

  /// Writes a value of [history] or of an app with its unit.
  String format(double value) => formatResource(texts, kind, value);

  static const int historySeconds = 60;

  /// The five resources now. [highestDisk] and [highestNetwork] are the
  /// highest recorded values, so that a chart keeps its scale when a past
  /// moment is picked.
  static List<ResourceReading> all(
    PulseLocalizations texts,
    HealthViewState view, {
    double highestDisk = 0,
    double highestNetwork = 0,
  }) =>
      [
        for (final kind in kChartedResources)
          ResourceReading.of(
            texts,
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
    PulseLocalizations texts,
    HealthPanelKind kind,
    HealthViewState view, {
    double recordedHighest = 0,
  }) {
    final s = view.sample;
    ResourceReading reading({
      required bool available,
      required double value,
      required String Function(double) number,
      required ChartUnit unit,
      required String detail,
      required List<double> history,
      required ChartMaximum maximum,
    }) =>
        ResourceReading._(
          texts: texts,
          kind: kind,
          number: available ? number(value) : kUnavailableDash,
          unit: available ? unit : null,
          detail: available ? detail : '',
          history: available
              ? recentHistory(history, max: historySeconds)
              : const [],
          maximum: maximum,
        );

    switch (kind) {
      case HealthPanelKind.cpu:
        return reading(
          available: s != null && s.hasCpuPercent,
          value: s?.cpuPercent ?? 0,
          number: texts.decimal,
          unit: ChartUnit.percent,
          detail: s != null && s.hasCpuCurrentMhz
              ? formatMhz(texts, s.cpuCurrentMhz)
              : '',
          history: view.cpuHistory,
          maximum: ChartMaximum.percent,
        );
      case HealthPanelKind.gpu:
        return reading(
          available: s != null && s.hasGpuPercent,
          value: s?.gpuPercent ?? 0,
          number: texts.decimal,
          unit: ChartUnit.percent,
          detail: s != null && s.hasGpuTempC
              ? formatTempC(texts, true, s.gpuTempC)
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
          number: (gb) => texts.decimal(gb, 1),
          unit: ChartUnit.gigabytes,
          detail: total > 0
              ? texts.valueInUse(texts.asPercent(used * 100 / total))
              : '',
          history: [
            for (final gb in recentHistory(view.memoryHistory,
                max: historySeconds))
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
          number: (value) => _short(texts, value),
          unit: ChartUnit.megabytesPerSecond,
          detail: [
            texts.valueRead(_short(texts, read / _bytesPerMegabyte)),
            texts.valueWritten(_short(texts, write / _bytesPerMegabyte)),
          ].join(' · '),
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
          number: (value) => _short(texts, value),
          unit: ChartUnit.megabitsPerSecond,
          detail: [
            texts.valueDown(_short(texts, down / _bytesPerMegabit)),
            texts.valueUp(_short(texts, up / _bytesPerMegabit)),
          ].join(' · '),
          history: history,
          maximum: ChartMaximum.network(
            math.max(_highest(history), recordedHighest),
          ),
        );
      case HealthPanelKind.hardware:
        throw ArgumentError.value(kind, 'kind', 'has no chart');
    }
  }

  static String _short(PulseLocalizations texts, double value) =>
      texts.decimal(value, value >= 100 ? 0 : 1);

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

  /// What a page calls the app: the programs of Windows and the sums have a
  /// name in every language.
  String nameIn(PulseLocalizations texts) => switch (id) {
        otherUsersId => texts.appsOfOtherUsers,
        everythingElseId => texts.appsEverythingElse,
        _ => ProcessDisplayNames.windowsProgram(texts, id) ?? name,
      };

  /// [id] of what other people signed in to this PC use.
  static const String otherUsersId = 'other-users';

  /// [id] of what is left of a total.
  static const String everythingElseId = 'everything-else';

  /// The app that uses the most of [kind], and whether that is most of what
  /// is in use. Null when no app is known by name.
  static ({AppUsage app, bool isMost})? topUserOf(
    List<AppUsage> apps,
    HealthPanelKind kind,
  ) {
    final users = ranked(apps, kind);
    if (users.isEmpty || users.first.isRest) return null;
    final all = users.fold(0.0, (sum, app) => sum + app.shares[kind]!);
    return (
      app: users.first,
      isMost: users.first.shares[kind]! * 2 > all,
    );
  }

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
