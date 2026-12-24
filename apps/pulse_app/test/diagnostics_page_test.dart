import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/client_frame_metrics.dart';
import 'package:pulse/application/diagnostics_controller.dart';
import 'package:pulse/application/metric_recording_controller.dart';
import 'package:pulse/application/service_lifecycle_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/features/diagnostics/pulse_condition.dart';
import 'package:pulse/features/diagnostics/pulse_measurements.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/platform/pulse_service_scm.dart';
import 'package:pulse/presentation/diagnostics/diagnostics_page.dart';
import 'package:pulse_protocol/pulse_constants.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshots/sample_data.dart';
import 'support/app_fonts.dart';
import 'support/recorded_day.dart';

final _now = DateTime(2026, 12, 23, 21, 54);
const _connected = IpcStatus(
  state: IpcConnectionState.connected,
  lastPingLatencyMs: 2,
);

DiagnosticsSnapshot _sample([void Function(DiagnosticsSnapshot)? change]) {
  final snapshot = sampleDiagnostics(_now, '1.7.0');
  change?.call(snapshot);
  return snapshot;
}

PulseCondition _condition({
  PulseLocalizations? texts,
  IpcStatus ipc = _connected,
  DiagnosticsSnapshot? service,
  bool hasService = true,
  String? serviceError,
  PulseServiceScmState? serviceState,
  WindowMeasurements window = const WindowMeasurements(),
  MetricRecording? recording,
  bool wantsLiveUpdates = true,
  List<IpcReconnectEvent> reconnects = const [],
}) =>
    PulseCondition(
      texts ?? englishTexts,
      PulseMeasurements(
        ipc: ipc,
        service: hasService ? service ?? _sample() : null,
        serviceError: serviceError == null ? null : (_) => serviceError,
        serviceState: serviceState,
        window: window,
        recording: recording,
        wantsLiveUpdates: wantsLiveUpdates,
        reconnects: reconnects,
      ),
      now: _now,
    );

String _fact(PulseCondition condition, PulseStepId id, String name) {
  final step = condition.steps.firstWhere((step) => step.id == id);
  return [...step.facts, ...step.details]
      .firstWhere((fact) => fact.$1 == name)
      .$2;
}

class _Scm implements PulseServiceScm {
  _Scm(this.state);

  final PulseServiceScmState state;

  @override
  PulseServiceScmSnapshot query() => PulseServiceScmSnapshot(state: state);
}

class _DiagnosticsIpc extends RecordedIpc {
  int pings = 0;
  int restarts = 0;
  int testEvents = 0;
  String? error;

  /// While set, the service has not answered yet.
  Completer<void>? answer;

  @override
  Future<DiagnosticsSnapshot> getDiagnosticsSnapshot() async {
    await answer?.future;
    return error == null ? _sample() : throw StateError(error!);
  }

  @override
  Future<Pong> ping() async {
    pings++;
    debugSetStatusForTest(status.copyWith(lastPingLatencyMs: 3));
    return Pong(nonce: 1);
  }

  @override
  Future<void> restartConnection() async => restarts++;

  @override
  Future<void> injectDiagnosticsTestEvent() async => testEvents++;
}

void main() {
  setUpAll(loadAppFonts);

  group('condition', () {
    List<PulseStepState> states(PulseCondition condition) =>
        [for (final step in condition.steps) step.state];

    test('all is well', () {
      final condition = _condition(
        window: const WindowMeasurements(
          fps: 243.4,
          frameMs: 4.1,
          rssBytes: 118 * 1024 * 1024,
        ),
        recording: MetricRecording(enabled: true, fileBytes: 4096),
      );
      expect(condition.summary.title, 'Pulse is working normally.');
      expect(
        condition.summary.detail,
        'Every step from Windows to this window answers.',
      );
      expect(states(condition).toSet(), {PulseStepState.works});
      expect(
        [for (final step in condition.steps) '${step.number} ${step.unit}'],
        ['37 events', '9h 1m ', '2 ms', '243 pictures a second'],
      );
      expect(condition.steps.first.caption, 'read since 12:53');
      expect(_fact(condition, PulseStepId.windows, 'Last event'), '21:51');
      expect(_fact(condition, PulseStepId.windows, 'History'), 'Is recorded');
      expect(_fact(condition, PulseStepId.service, 'Starts'), 'With Windows');
      expect(
        _fact(condition, PulseStepId.service, 'File'),
        contains('PulseService.exe'),
      );
      expect(condition.limitsSentence, 'Within its own limits');
      expect(
        [for (final limit in condition.limits) limit.value],
        ['118 MB', '0.2%', '2 ms', '243 a second'],
      );
    });

    test('the line ends at a service that does not run', () {
      final condition = _condition(
        ipc: const IpcStatus(state: IpcConnectionState.disconnected),
        hasService: false,
        serviceState: PulseServiceScmState.stopped,
      );
      expect(condition.summary.title, 'The Pulse service is stopped.');
      expect(states(condition), [
        PulseStepState.unknown,
        PulseStepState.broken,
        PulseStepState.broken,
        PulseStepState.works,
      ]);
      expect(condition.steps.first.number, '—');
      expect(condition.limitsSentence, 'Not measured yet');
    });

    test('says what can be done when the service runs but is not heard', () {
      final condition = _condition(
        ipc: const IpcStatus(
          state: IpcConnectionState.error,
          lastPingLatencyMs: 2,
        ),
        hasService: false,
        serviceState: PulseServiceScmState.running,
      );
      expect(condition.summary.title, 'The Pulse service does not answer.');
      expect(condition.summary.detail, contains('Connect again'));
      expect(
        condition.steps[2].number,
        '—',
        reason: 'the last answer was before',
      );
    });

    test('names the first thing that is wrong', () {
      final failed = _condition(
        service: _sample(
          (s) => s
            ..stageEventLog = 2
            ..liveSubscribed = false
            ..liveEventsDropped = 3,
        ),
      );
      expect(failed.summary.title, 'Pulse cannot read new events.');
      expect(failed.summary.state, PulseStepState.broken);

      final lost = _condition(service: _sample((s) => s.liveEventsDropped = 1));
      expect(
        lost.summary.title,
        'Pulse works, but one event got lost on the way.',
      );
      expect(lost.steps[2].state, PulseStepState.impaired);

      final behind = _condition(
        service: _sample((s) => s.liveQueueDepth = s.liveQueueCapacity - 1),
      );
      expect(behind.summary.title, 'Pulse works, but this window is behind.');

      final history = _condition(
        recording: MetricRecording(
          enabled: true,
          problem: RecordingProblem.cannotWrite,
          problemSinceUnixMs: _now.millisecondsSinceEpoch,
        ),
      );
      expect(
        history.summary.title,
        'Pulse works, but the history has a problem.',
      );
      expect(history.steps.first.state, PulseStepState.impaired);
      expect(
        _fact(history, PulseStepId.windows, 'Problem since 21:54'),
        contains('disk is full'),
      );
    });

    test('not listening is no problem when nothing needs it', () {
      final service = _sample(
        (s) => s
          ..liveSubscribed = false
          ..liveChannel = ''
          ..stageEventLog = 1
          ..stageCollector = 1,
      );
      final resting = _condition(service: service);
      expect(resting.summary.title, 'Pulse is working normally.');
      expect(resting.summary.detail, contains('Timeline is open'));
      expect(
        _fact(resting, PulseStepId.windows, 'Listening to'),
        'Nothing right now',
      );
      final off = _condition(service: service, wantsLiveUpdates: false);
      expect(off.summary.detail, contains('Live updates are off'));
    });

    test('values that are missing stay missing', () {
      final asking = _condition(hasService: false);
      expect(asking.summary.state, PulseStepState.unknown);
      expect(asking.steps[1].number, '—');
      final silent = _condition(hasService: false, serviceError: 'Too slow.');
      expect(silent.summary.detail, 'Too slow.');
      expect(silent.steps[3].caption, 'not measured yet');
    });

    test('limits that are passed are counted', () {
      final condition = _condition(
        ipc: const IpcStatus(
          state: IpcConnectionState.connected,
          lastPingLatencyMs: PulseLimits.answerMs,
        ),
        window: const WindowMeasurements(
          fps: 31,
          rssBytes: PulseLimits.windowBytes * 2,
        ),
      );
      expect(condition.limitsSentence, 'Outside 3 of its limits');
      expect(
        [for (final limit in condition.limits) limit.isExceeded],
        [true, false, true, true],
      );
      expect(condition.limits.first.fraction, 1);
      expect(condition.summary.state, PulseStepState.works);
    });

    test('several logs are counted, their names are details', () {
      final condition = _condition(
        service: _sample((s) => s.liveChannel = 'System,Application,Setup'),
      );
      expect(_fact(condition, PulseStepId.windows, 'Listening to'), '3 logs');
      expect(
        _fact(condition, PulseStepId.windows, 'Logs'),
        'System, Application, Setup',
      );
    });
  });

  group('in Turkish', () {
    setUpAll(initializeDateFormatting);
    final turkish = lookupPulseLocalizations(const Locale('tr'));

    test('sentences, numbers and units follow the language', () {
      final condition = _condition(
        texts: turkish,
        window: const WindowMeasurements(
          fps: 243.4,
          frameMs: 4.1,
          rssBytes: 118 * 1024 * 1024,
        ),
        recording: MetricRecording(enabled: true, fileBytes: 4096),
      );
      expect(condition.summary.title, 'Pulse normal çalışıyor.');
      expect(
        [for (final step in condition.steps) '${step.number} ${step.unit}'],
        ['37 olay', '9 sa 1 dk ', '2 ms', '243 kare/sn'],
      );
      expect(condition.steps.first.caption, '12:53 sonrasında okunan');
      expect(
        [for (final limit in condition.limits) limit.value],
        ['118 MB', '%0,2', '2 ms', 'saniyede 243'],
      );
      expect(
        _fact(condition, PulseStepId.window, 'Bir karenin süresi'),
        '4,1 ms',
      );
      expect(
        _fact(condition, PulseStepId.service, "Windows'taki durumu"),
        'Çalışıyor',
      );
      expect(
        _fact(condition, PulseStepId.service, 'Çalışma biçimi'),
        'Windows hizmeti',
      );
    });

    test('numbers have their word', () {
      final lost = _condition(
        texts: turkish,
        service: _sample((s) => s.liveEventsDropped = 1200),
      );
      expect(
        lost.summary.title,
        'Pulse çalışıyor ama 1.200 olay yolda kayboldu.',
      );
      expect(
        _condition(
          texts: turkish,
          window: const WindowMeasurements(fps: 31),
        ).limitsSentence,
        'Bir sınırının dışında',
      );
    });

    test('says why the connection was lost', () {
      final condition = _condition(
        texts: turkish,
        reconnects: [
          IpcReconnectEvent(
            unixMs: _now.millisecondsSinceEpoch,
            reason: IpcReconnectEvent.afterDisconnect,
          ),
        ],
      );
      expect(
        _fact(condition, PulseStepId.connection, 'Kesildi: 21:54'),
        'Bağlantı kesildikten sonra yeniden bağlandı',
      );
    });
  });

  group('page', () {
    late _DiagnosticsIpc ipc;
    late DiagnosticsController diagnostics;

    Future<void> open(
      WidgetTester tester, {
      Size size = const Size(1440, 900),
      double textScale = 1,
      bool showsAllDetails = false,
      PulseServiceScmState serviceState = PulseServiceScmState.running,
      IpcStatus status = const IpcStatus(state: IpcConnectionState.connected),
      String? error,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({
        'diagnostics.show_advanced': showsAllDetails,
      });
      final logger = AppLogger();
      ipc = _DiagnosticsIpc()
        ..error = error
        ..debugSetStatusForTest(status);
      final settings = SettingsController(logger: logger);
      await settings.load();
      final timeline = TimelineSessionController(
        ipc: ipc,
        settings: settings,
        logger: logger,
      );
      final frameMetrics = ClientFrameMetrics();
      diagnostics = DiagnosticsController(
        ipc: ipc,
        timeline: timeline,
        settings: settings,
        logger: logger,
        frameMetrics: frameMetrics,
      );
      addTearDown(diagnostics.dispose);
      addTearDown(timeline.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PulseIpcClient>.value(value: ipc),
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider.value(value: timeline),
            ChangeNotifierProvider.value(value: diagnostics),
            ChangeNotifierProvider.value(value: frameMetrics),
            ChangeNotifierProvider(
              create: (_) => MetricRecordingController(ipc: ipc, logger: logger),
            ),
            ChangeNotifierProvider(
              create: (_) => ServiceLifecycleController(
                logger: logger,
                scm: _Scm(serviceState),
              )..refresh(),
            ),
          ],
          child: MaterialApp(
            theme: PulseTheme.dark(),
            builder: (context, child) => MediaQuery.withClampedTextScaling(
              minScaleFactor: textScale,
              maxScaleFactor: textScale,
              child: child!,
            ),
            home: const Scaffold(body: DiagnosticsPage(title: 'Diagnostics')),
          ),
        ),
      );
      diagnostics.startPolling();
      await tester.pumpAndSettle();
      // The timer would outlive the test.
      diagnostics.stopPolling();
    }

    testWidgets('shows the way and measures the answer', (tester) async {
      await open(tester);
      expect(find.text('Pulse is working normally.'), findsOneWidget);
      for (final name in [
        'Windows',
        'Pulse service',
        'Connection',
        'This window',
      ]) {
        expect(find.text(name), findsOneWidget);
      }
      expect(ipc.pings, 1);
      expect(find.text('3 ms'), findsWidgets);
      expect(find.text('Restart'), findsOneWidget);
      expect(find.text('Stop'), findsOneWidget);
    });

    testWidgets('details open in their column, or all by the settings',
        (tester) async {
      await open(tester);
      expect(find.text('Commit'), findsNothing);
      expect(find.text(kPipeName), findsNothing);
      await tester.tap(find.text('All details').at(1));
      await tester.pumpAndSettle();
      expect(find.text('Handles'), findsOneWidget);
      expect(find.text(kPipeName), findsNothing);
      await tester.tap(find.text('Fewer details'));
      await tester.pumpAndSettle();
      expect(find.text('Handles'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await open(tester, showsAllDetails: true);
      expect(find.text('Handles'), findsOneWidget);
      expect(find.text(kPipeName), findsOneWidget);
      expect(find.text('All details'), findsNothing);
    });

    testWidgets('the developer tools and buttons do what they say',
        (tester) async {
      await open(tester);
      await tester.tap(find.text('Developer tools'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send a test event'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(ipc.testEvents, 1);
      expect(find.text('The test event is in the Timeline.'), findsOneWidget);

      await tester.tap(find.text('Connect again'));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(ipc.restarts, 1);

      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await tester.tap(find.text('Copy everything'));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(copied, contains('Service version: 1.7.0'));
    });

    testWidgets('without the service it can be started from its column',
        (tester) async {
      await open(
        tester,
        serviceState: PulseServiceScmState.stopped,
        status: const IpcStatus(state: IpcConnectionState.disconnected),
      );
      expect(find.text('The Pulse service is stopped.'), findsOneWidget);
      expect(find.text('Start'), findsOneWidget);
      expect(find.text('Stop'), findsNothing);
      expect(ipc.pings, 0);
      await tester.tap(find.text('Developer tools'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send a test event'));
      await tester.pumpAndSettle();
      expect(ipc.testEvents, 0, reason: 'nobody would answer');
    });

    testWidgets('a service that fails to answer is said', (tester) async {
      await open(tester, error: 'broken');
      expect(
        find.text('The service does not say how it is doing.'),
        findsOneWidget,
      );
    });

    testWidgets('an error from before the connection is not shown after it',
        (tester) async {
      // Settings asks once when Pulse starts, before the connection stands.
      await open(
        tester,
        status: const IpcStatus(state: IpcConnectionState.connecting),
      );
      expect(diagnostics.snapshotError, isNotNull);

      final answer = ipc.answer = Completer<void>();
      ipc.debugSetStatusForTest(_connected);
      final asked = diagnostics.refresh();
      await tester.pump();
      expect(
        find.text('Asking the service how it is doing.'),
        findsOneWidget,
      );
      expect(
        find.text('The service does not say how it is doing.'),
        findsNothing,
      );

      answer.complete();
      await asked;
      await tester.pumpAndSettle();
      expect(find.text('Pulse is working normally.'), findsOneWidget);
    });

    testWidgets('an error of the service stays while the connection stands',
        (tester) async {
      await open(tester, error: 'broken');
      // The answer to a ping changes the status without a new connection.
      ipc.debugSetStatusForTest(ipc.status.copyWith(lastPingLatencyMs: 7));
      await tester.pumpAndSettle();
      expect(
        find.text('The service does not say how it is doing.'),
        findsOneWidget,
      );
    });

    testWidgets('fits the smallest window and large text', (tester) async {
      for (final scale in [1.0, 1.3]) {
        await open(
          tester,
          size: const Size(1200, 800),
          textScale: scale,
          showsAllDetails: true,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });
}
