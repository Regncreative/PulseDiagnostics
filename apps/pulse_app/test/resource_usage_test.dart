import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/presentation/health/health_sentence.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse/presentation/health/resource_usage.dart';
import 'package:pulse/presentation/health/widgets/process_inventory/app_group_engine.dart';
import 'package:pulse/presentation/health/widgets/process_inventory/process_inventory_store.dart';
import 'package:pulse_protocol/pulse_wire.dart';

const _mb = 1024.0 * 1024;
const _gb = 1024 * 1024 * 1024;
const _mbit = 1000 * 1000 / 8;

HealthProcessEntry _process(
  int pid,
  String name, {
  double? cpu,
  int? memory,
  double? gpu,
  int startedAt = 1000,
}) =>
    HealthProcessEntry(
      pid: pid,
      name: name,
      hasCreateTime: true,
      createTimeUnixMs: startedAt,
      hasCpuPercent: cpu != null,
      cpuPercent: cpu ?? 0,
      hasMemoryBytes: memory != null,
      memoryBytes: memory ?? 0,
      hasGpuPercent: gpu != null,
      gpuPercent: gpu ?? 0,
    );

/// Feeds [samples] to an averager the way the page does.
List<RunningApp> _apps(List<List<HealthProcessEntry>> samples) {
  final store = ProcessInventoryStore();
  final usage = AppUsageAverager();
  for (final (i, sample) in samples.indexed) {
    store.applyUpdate(
      HealthProcessInventoryUpdate(seq: i, fullResync: true, upserts: sample),
    );
    usage.add(store.allEntries());
  }
  return usage.usageOf(AppGroupEngine.build(englishTexts, store), store.entry);
}

HealthSample _sample({
  double cpu = 5,
  double gpu = 5,
  int memoryPercent = 40,
  int diskPercent = 40,
}) =>
    HealthSample(
      hasCpuPercent: true,
      cpuPercent: cpu,
      hasGpuPercent: true,
      gpuPercent: gpu,
      memoryUsedBytes: memoryPercent * _gb,
      memoryTotalBytes: 100 * _gb,
      diskUsedBytes: diskPercent * _gb,
      diskTotalBytes: 100 * _gb,
      uptimeMs: const Duration(hours: 9, minutes: 2).inMilliseconds,
    );

HealthSentence _sentence(
  HealthSample sample, [
  List<HealthProcessEntry> processes = const [],
]) {
  final view = HealthViewState();
  for (var i = 0; i < 10; i++) {
    view.applySample(sample);
  }
  return HealthSentence.of(englishTexts, view, _apps([processes]));
}

void main() {
  group('chart maximum', () {
    test('is the lowest step that covers the highest value', () {
      expect(ChartMaximum.disk(0).labelIn(englishTexts), '10 MB/s');
      expect(ChartMaximum.disk(10 * _mb).labelIn(englishTexts), '10 MB/s');
      expect(ChartMaximum.disk(10 * _mb + 1).labelIn(englishTexts), '50 MB/s');
      expect(ChartMaximum.disk(900 * _mb).labelIn(englishTexts), '1 GB/s');
      expect(ChartMaximum.disk(1e15).labelIn(englishTexts), '10 GB/s');
      expect(ChartMaximum.network(9 * _mbit).labelIn(englishTexts), '10 Mbps');
      expect(
        ChartMaximum.network(2400 * _mbit).labelIn(englishTexts),
        '2.5 Gbps',
      );
    });

    test('does not move with the current value of a percentage', () {
      final view = HealthViewState()..applySample(_sample(cpu: 3));
      final quiet = ResourceReading.of(englishTexts, HealthPanelKind.cpu, view);
      view.applySample(_sample(cpu: 97));
      final busy = ResourceReading.of(englishTexts, HealthPanelKind.cpu, view);
      expect(quiet.maximum.value, 100);
      expect(busy.maximum.value, 100);
      expect(busy.number, '97');
      expect(busy.unit, ChartUnit.percent);
    });
  });

  group('reading', () {
    test('covers the last minute only', () {
      final view = HealthViewState();
      for (var i = 0; i < 90; i++) {
        view.applySample(_sample(cpu: i.toDouble()));
      }
      final history = ResourceReading.of(
        englishTexts,
        HealthPanelKind.cpu,
        view,
      ).history;
      expect(history, hasLength(60));
      expect(history.last, 89);
    });

    test('memory ends at the installed memory', () {
      final view = HealthViewState()..applySample(_sample(memoryPercent: 42));
      final memory = ResourceReading.of(
        englishTexts,
        HealthPanelKind.memory,
        view,
      );
      expect(memory.number, '42.0');
      expect(memory.maximum.labelIn(englishTexts), '100 GB');
      expect(memory.maximum.value, 100.0 * _gb);
      expect(memory.history.single, closeTo(42.0 * _gb, 1));
    });

    test('says so when Windows reports nothing', () {
      final view = HealthViewState()..applySample(HealthSample());
      for (final reading in ResourceReading.all(englishTexts, view)) {
        expect(reading.number, kUnavailableDash, reason: reading.kind.title);
        expect(reading.unit, isNull);
        expect(reading.history, isEmpty);
      }
    });

    test('network adds both directions', () {
      final view = HealthViewState()
        ..applySample(
          HealthSample(
            hasNetDownloadBps: true,
            netDownloadBps: 20 * _mbit,
            hasNetUploadBps: true,
            netUploadBps: 5 * _mbit,
          ),
        );
      final network = ResourceReading.of(
        englishTexts,
        HealthPanelKind.network,
        view,
      );
      expect(network.number, '25.0');
      expect(network.detail, 'Down 20.0 · Up 5.0');
      expect(network.maximum.labelIn(englishTexts), '100 Mbps');
    });
  });

  group('apps', () {
    test('add up their processes and average the last samples', () {
      final apps = _apps([
        [_process(1, 'a.exe', cpu: 10), _process(2, 'a.exe', cpu: 2)],
        [_process(1, 'a.exe', cpu: 20), _process(2, 'a.exe', cpu: 4)],
      ]);
      expect(apps.single.shares[HealthPanelKind.cpu], 18);
      expect(apps.single.members, hasLength(2));
    });

    test('forget samples older than the window', () {
      final apps = _apps([
        [_process(1, 'a.exe', cpu: 100)],
        for (var i = 0; i < AppUsageAverager.window; i++)
          [_process(1, 'a.exe', cpu: 4)],
      ]);
      expect(apps.single.shares[HealthPanelKind.cpu], 4);
    });

    test('a new app is not shown with a fraction of its use', () {
      final apps = _apps([
        [],
        [],
        [_process(1, 'new.exe', memory: _gb)],
      ]);
      expect(apps.single.shares[HealthPanelKind.memory], _gb);
    });

    test('a reused PID starts from zero', () {
      final apps = _apps([
        [_process(7, 'old.exe', cpu: 90)],
        [_process(7, 'new.exe', cpu: 10, startedAt: 2000)],
      ]);
      expect(apps.single.shares[HealthPanelKind.cpu], 10);
    });

    test('rank by use and leave out those without any', () {
      final apps = _apps([
        [
          _process(1, 'small.exe', cpu: 1, gpu: 9),
          _process(2, 'big.exe', cpu: 30),
          _process(3, 'idle.exe', cpu: 0),
        ],
      ]);
      List<String> names(HealthPanelKind kind) =>
          [for (final app in AppUsage.ranked(apps, kind)) app.name];
      expect(names(HealthPanelKind.cpu), ['big', 'small']);
      expect(names(HealthPanelKind.gpu), ['small']);
      expect(apps.last.shares[HealthPanelKind.gpu], 9);
      expect(apps.first.shares[HealthPanelKind.gpu], isNull);
    });
  });

  group('sentence', () {
    test('before the first sample', () {
      expect(
        HealthSentence.of(englishTexts, HealthViewState(), const []).title,
        'Reading your PC…',
      );
    });

    test('a quiet PC', () {
      final sentence = _sentence(_sample());
      expect(sentence.title, 'Your PC is quiet.');
      expect(sentence.detail, contains('On for 9h 2m.'));
      expect(sentence.level, SystemStatusLevel.healthy);
    });

    test('names the app behind a busy graphics card', () {
      final sentence = _sentence(_sample(cpu: 40, gpu: 84), [
        _process(1, 'blender.exe', cpu: 3, gpu: 80),
        _process(2, 'dwm.exe', cpu: 30, gpu: 4),
      ]);
      expect(sentence.title, 'Your PC is busy.');
      expect(
        sentence.detail,
        'blender is using most of the graphics card (84% in use).',
      );
      expect(sentence.level, SystemStatusLevel.healthy);
    });

    test('says most only when it is true', () {
      final sentence = _sentence(_sample(cpu: 90), [
        _process(1, 'a.exe', cpu: 32),
        _process(2, 'b.exe', cpu: 30),
        _process(3, 'c.exe', cpu: 28),
      ]);
      expect(
        sentence.detail,
        'a is using more of the processor than any other app (90% in use).',
      );
    });

    test('works without a list of apps', () {
      expect(
        _sentence(_sample(cpu: 90)).detail,
        'The processor is at 90%.',
      );
    });

    test('one spike does not make a PC busy', () {
      final view = HealthViewState();
      for (var i = 0; i < 9; i++) {
        view.applySample(_sample());
      }
      view.applySample(_sample(cpu: 100));
      expect(
        HealthSentence.of(englishTexts, view, const []).title,
        'Your PC is quiet.',
      );
    });

    test('warns in the same bands as the tray icon', () {
      for (final (memory, disk) in [(80, 40), (95, 40), (40, 85), (40, 95)]) {
        final sample = _sample(memoryPercent: memory, diskPercent: disk);
        expect(
          _sentence(sample).level,
          deriveSystemStatus(sample),
          reason: 'memory $memory, disk $disk',
        );
      }
      final full = _sentence(_sample(diskPercent: 96));
      expect(full.title, 'Your disk is almost full.');
      expect(full.level, SystemStatusLevel.critical);
    });
  });

  test('a recorded minute says its value and what that is measured against', () {
    ResourceReading recorded(HealthPanelKind kind, double? value) =>
        ResourceReading.recorded(
          englishTexts,
          kind: kind,
          value: value,
          highest: value == null ? null : value * 2,
          maximum: kind == HealthPanelKind.memory
              ? ChartMaximum.memory(32.0 * _gb)
              : ChartMaximum.percent,
        );

    final cpu = recorded(HealthPanelKind.cpu, 40);
    expect('${cpu.number} ${cpu.unitAndMaximum}', '40 %');
    expect(cpu.detail, 'Highest 80.0%');

    final memory = recorded(HealthPanelKind.memory, 16.0 * _gb);
    expect('${memory.number} ${memory.unitAndMaximum}', '16.0 GB of 32');
    expect(memory.detail, '50% in use');

    final missing = recorded(HealthPanelKind.gpu, null);
    expect(missing.number, kUnavailableDash);
    expect(missing.detail, isEmpty);
    expect(missing.unitAndMaximum, isEmpty);
  });

  test('the live chart keeps the scale of the recorded week', () {
    final readings = ResourceReading.all(
      englishTexts,
      HealthViewState(),
      highestDisk: 160.0 * 1024 * 1024,
    );
    final disk =
        readings.firstWhere((r) => r.kind == HealthPanelKind.disk);
    expect(disk.maximum.labelIn(englishTexts), '200 MB/s');
  });
}
