import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/metric_recording_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/presentation/history/history_notice.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Keeps the switch of an imaginary PulseService.
class _FakeIpc extends PulseIpcClient {
  MetricRecording state = MetricRecording(
    enabled: true,
    oldestUnixMs: 1000,
    fileBytes: 4096,
    retentionDays: 7,
  );
  bool tooOld = false;
  bool refuse = false;

  void connect() => debugSetStatusForTest(
        const IpcStatus(state: IpcConnectionState.connected),
      );

  @override
  Future<MetricRecording> getMetricRecording() async {
    if (tooOld) {
      throw const MetricHistoryUnavailable('Unsupported message', '');
    }
    return state;
  }

  @override
  Future<MetricRecording> setMetricRecording({
    required bool enabled,
    bool deleteHistory = false,
  }) async {
    if (refuse) return state;
    return state = MetricRecording(
      enabled: enabled,
      oldestUnixMs: deleteHistory ? 0 : state.oldestUnixMs,
      retentionDays: 7,
    );
  }
}

void main() {
  late _FakeIpc ipc;
  late MetricRecordingController controller;
  late SettingsController settings;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final logger = AppLogger();
    settings = SettingsController(logger: logger);
    await settings.load();
    ipc = _FakeIpc();
    controller = MetricRecordingController(ipc: ipc, logger: logger);
  });

  test('asks as soon as the service connects', () async {
    expect(controller.recording, isNull);
    ipc.connect();
    await pumpEventQueue();
    expect(controller.recording?.enabled, isTrue);
    expect(controller.serviceTooOld, isFalse);
  });

  test('says when the service does not know the history', () async {
    ipc.tooOld = true;
    ipc.connect();
    await pumpEventQueue();
    expect(controller.serviceTooOld, isTrue);
    expect(controller.recording, isNull);
  });

  test('turns off, deletes, and reports what did not work', () async {
    ipc.connect();
    await pumpEventQueue();
    expect(await controller.change(enabled: false), isNull);
    expect(controller.recording!.enabled, isFalse);
    expect(controller.historyDeletions, 0);

    expect(await controller.change(enabled: true, deleteHistory: true), isNull);
    expect(controller.recording!.oldestUnixMs, 0);
    expect(controller.historyDeletions, 1);

    ipc.refuse = true;
    expect(await controller.change(enabled: false), isNotNull);
    expect(controller.recording!.enabled, isTrue);
  });

  test('every problem except none has words for the user', () {
    for (final problem in RecordingProblem.values) {
      final text = recordingProblemText(
        englishTexts,
        MetricRecording(problem: problem),
      );
      expect(text == null, problem == RecordingProblem.none);
    }
  });

  group('the first notice', () {
    Future<void> show(WidgetTester tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider.value(value: controller),
          ],
          child: MaterialApp(
            theme: PulseTheme.dark(),
            home: const Scaffold(body: Column(children: [HistoryNotice()])),
          ),
        ),
      );
      ipc.connect();
      await tester.pumpAndSettle();
    }

    testWidgets('is shown until the user says OK', (tester) async {
      await show(tester);
      expect(find.text('Pulse now remembers the last 7 days.'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.byType(Icon), findsNothing);
      expect(settings.historyNoticeSeen, isTrue);
      expect(ipc.state.enabled, isTrue);
    });

    testWidgets('can turn recording off and delete', (tester) async {
      await show(tester);
      await tester.tap(find.text('Turn off'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Turn off and delete'));
      await tester.pumpAndSettle();
      expect(ipc.state.enabled, isFalse);
      expect(ipc.state.oldestUnixMs, 0);
      expect(settings.historyNoticeSeen, isTrue);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('stays when the user cancels', (tester) async {
      await show(tester);
      await tester.tap(find.text('Turn off'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(ipc.state.enabled, isTrue);
      expect(find.text('Turn off'), findsOneWidget);
    });

    testWidgets('is not shown while nothing is recorded', (tester) async {
      ipc.state = MetricRecording(retentionDays: 7);
      await show(tester);
      expect(find.byType(Icon), findsNothing);
    });
  });
}
