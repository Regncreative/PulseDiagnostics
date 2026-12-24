import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/features/explanations/explanation_translations.dart';
import 'package:pulse/features/history/metric_history_view.dart';
import 'package:pulse/features/history/moment_sentence.dart';
import 'package:pulse/features/history/recorded_apps.dart';
import 'package:pulse/features/history/time_axis.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse/presentation/health/resource_usage.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import 'support/recorded_day.dart';

void main() {
  late RecordedIpc ipc;

  setUp(() => ipc = RecordedIpc());

  Future<MetricHistory> load() => ipc.getMetricHistory(
        from: kRecordedNow.subtract(const Duration(hours: 24)),
        to: kRecordedNow,
        maxPoints: 1440,
        includePowerPeriods: true,
      );

  List<String> gapsOf(MetricHistory history) => [
        for (final gap in historyGaps(
          history,
          fromUnixMs: history.fromUnixMs,
          toUnixMs: history.toUnixMs,
        ))
          '${(gap.fromUnixMs - at(0, 0)) ~/ kMinuteMs}-'
              '${(gap.toUnixMs - at(0, 0)) ~/ kMinuteMs} ${gap.reason.name}',
      ];

  test('recorded values keep the units of the live charts', () {
    final point = MetricPoint(cpu: 934, memory: 2048, disk: 5, gpuMax: 1000);
    expect(point.average(HealthPanelKind.cpu), 93.4);
    expect(point.average(HealthPanelKind.memory), 2 * 1024 * 1024 * 1024);
    expect(point.average(HealthPanelKind.disk), 5);
    expect(point.average(HealthPanelKind.network), isNull);
    expect(point.highest(HealthPanelKind.gpu), 100);
  });

  test('chart maxima come from the week and the installed memory', () async {
    final history = await load();
    expect(historyMaximum(HealthPanelKind.memory, history).label, '32 GB');
    expect(historyMaximum(HealthPanelKind.gpu, history).label, '100%');
    expect(
      historyMaximum(HealthPanelKind.disk, history).value,
      greaterThanOrEqualTo(50 * 1024 * 1024),
    );
  });

  test('gaps name what Windows logged and swallow the start of Windows',
      () async {
    ipc
      ..powerPeriods = [
        PowerPeriod(
          startUnixMs: at(1, 0),
          endUnixMs: at(8, 0),
          state: PowerState.off,
        ),
        PowerPeriod(
          startUnixMs: at(12, 0),
          endUnixMs: at(13, 0),
          state: PowerState.asleep,
        ),
      ]
      // Windows needs three minutes until PulseService records again; at 12
      // recording was already off for an hour.
      ..isMissing = (t) =>
          (t >= at(8, 0) && t < at(8, 3)) || (t >= at(11, 0) && t < at(12, 0));
    expect(gapsOf(await load()), [
      '60-483 off',
      '660-720 notRecorded',
      '720-780 asleep',
    ]);
  });

  test('minutes before the first recording are named as such', () async {
    ipc
      ..recording.oldestUnixMs = at(9, 0)
      ..isMissing = (t) => t < at(9, 0);
    final history = await load();
    expect(historyGaps(history, fromUnixMs: at(0, 0), toUnixMs: at(10, 0)), [
      isA<HistoryGap>()
          .having((g) => g.reason, 'reason', HistoryGapReason.beforeRecording)
          .having((g) => g.toUnixMs, 'end', at(9, 0)),
    ]);
  });

  test('finds the point of a minute, not its neighbour', () async {
    ipc.isMissing = (t) => t == at(21, 47);
    final history = await load();
    expect(recordedPointAt(history, at(21, 46) + 59999)!.startUnixMs, at(21, 46));
    expect(recordedPointAt(history, at(21, 47)), isNull);
    expect(recordedPointAt(history, at(21, 48))!.startUnixMs, at(21, 48));
  });

  test('axis labels are round local times', () {
    List<String> labels(int from, int to, double width) => [
          for (final tick in timeTicks(
            englishTexts,
            fromUnixMs: from,
            toUnixMs: to,
            width: width,
            minSpacing: 100,
          ))
            tick.label,
        ];
    expect(labels(at(20, 14), at(22, 14), 720), [
      '20:20', '20:40', '21:00', '21:20', '21:40', '22:00', //
    ]);
    expect(
      labels(at(22, 14, day: 15), at(22, 14), 1066).take(3),
      ['00:00', '03:00', '06:00'],
    );
    expect(labels(at(0, 0, day: 14), at(0, 0), 400), [
      'Mon 14 Dec', '12:00', 'Tue 15 Dec', '12:00', 'Wed 16 Dec', //
    ]);
    expect(labels(at(1, 0), at(1, 0), 400), isEmpty);
  });

  group('recorded apps', () {
    final minute = MinuteApps(
      apps: [
        MinuteAppUsage(executable: 'Discord.exe', cpu: 100),
        MinuteAppUsage(executable: 'blender.exe', cpu: 300, gpu: 870),
      ],
      otherUsers: MinuteAppUsage(cpu: 50),
    );

    test('what is not named is still in the list', () {
      final apps = recordedApps(minute, MetricPoint(cpu: 600, gpu: 875));
      final cpu = AppUsage.ranked(apps, HealthPanelKind.cpu);
      expect(cpu.map((app) => app.name), [
        'blender', 'Discord', 'Everything else', "Other users' apps", //
      ]);
      expect(cpu[2].shares[HealthPanelKind.cpu], closeTo(15, 0.001));
      // Half a percent is what rounding leaves over, not an app.
      expect(
        AppUsage.ranked(apps, HealthPanelKind.gpu).map((app) => app.name),
        ['blender'],
      );
    });

    test('without totals only the named apps are listed', () {
      expect(recordedApps(minute, null).last.name, "Other users' apps");
    });
  });

  group('sentence', () {
    Future<MomentSentence> sentence(
      int unixMs, {
      List<AppUsage> apps = const [],
    }) async =>
        MomentSentence.of(
          englishTexts,
          ExplanationTranslations.english,
          unixMs: unixMs,
          now: kRecordedNow,
          history: await load(),
          events: ipc.events,
          apps: apps,
        );

    void busyGpu() => ipc.pointAt = (t) =>
        MetricPoint(startUnixMs: t, cpu: 330, memory: 18000, gpu: 930);

    test('an event wins, the load is told beside it', () async {
      busyGpu();
      ipc.events = [
        recordedEvent(
          at(21, 46),
          'The graphics driver restarted',
          severity: Severity.warning,
        ),
        recordedEvent(at(21, 47), 'Discord closed unexpectedly.'),
      ];
      final apps = [
        AppUsage(
          id: 'blender.exe',
          name: 'Blender',
          shares: const ResourceShares({HealthPanelKind.gpu: 87}),
        ),
      ];
      final said = await sentence(at(21, 46), apps: apps);
      expect(said.title, 'Discord closed unexpectedly at 21:47.');
      expect(
        said.detail,
        'Meanwhile: Blender was using most of the graphics card (93% in use).',
      );
      expect(said.severity, Severity.error);
      expect('${said.title} ${said.detail}', isNot(contains('because')));
    });

    test('without an event the load is told, then that all was quiet',
        () async {
      busyGpu();
      final busy = await sentence(at(21, 0));
      expect(busy.title, 'Your PC was busy at 21:00.');
      expect(busy.detail, 'The graphics card was at 93%.');

      ipc.pointAt = (t) => MetricPoint(startUnixMs: t, cpu: 400, gpu: 10);
      expect((await sentence(at(21, 0))).title,
          'Your PC was working at 21:00.');

      ipc.pointAt = (t) => MetricPoint(startUnixMs: t, cpu: 20, memory: 16000);
      expect((await sentence(at(21, 0))).title, 'All was quiet at 21:00.');
      expect(
        (await sentence(at(23, 0, day: 15))).title,
        'All was quiet at 23:00 on Tue 15 Dec.',
      );
    });

    test('an off PC and a missing minute are not called quiet', () async {
      ipc
        ..powerPeriods = [
          PowerPeriod(
            startUnixMs: at(23, 40, day: 15),
            endUnixMs: at(9, 10),
            state: PowerState.off,
          ),
        ]
        ..isMissing = (t) => t >= at(15, 0) && t < at(15, 30);
      final off = await sentence(at(3, 0));
      expect(off.title, 'Your PC was off at 03:00.');
      expect(off.detail, 'From 23:40 on Tue 15 Dec to 09:10.');

      final missing = await sentence(at(15, 10));
      expect(missing.title, 'Nothing was recorded at 15:10.');
      expect(missing.detail, contains('PulseService was not running'));

      ipc.recording.oldestUnixMs = at(16, 0);
      expect((await sentence(at(15, 10))).detail, contains('starts later'));
    });
  });
}
