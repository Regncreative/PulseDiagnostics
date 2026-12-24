import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/application/metric_recording_controller.dart';
import 'package:pulse/application/moment_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/timeline_library_controller.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/application/timeline_window_controller.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/recorded_day.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late RecordedIpc ipc;
  late MomentController moment;
  late TimelineWindowController window;

  DateTime day(int day) => DateTime(2026, 12, day);

  List<String> ids() => [for (final event in window.events) event.title];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final logger = AppLogger();
    ipc = RecordedIpc();
    final library = TimelineLibraryController(logger: logger);
    await library.load();
    final recording = MetricRecordingController(ipc: ipc, logger: logger);
    moment = MomentController(
      ipc: ipc,
      recording: recording,
      library: library,
      logger: logger,
      clock: () => kRecordedNow,
    );
    window = TimelineWindowController(
      ipc: ipc,
      session: TimelineSessionController(
        ipc: ipc,
        settings: SettingsController(logger: logger),
        logger: logger,
      ),
      moment: moment,
      logger: logger,
    );
    ipc.debugSetStatusForTest(
      const IpcStatus(state: IpcConnectionState.connected),
    );
  });

  tearDown(() {
    window.dispose();
    moment.dispose();
  });

  Future<void> show() async {
    moment.setPageVisible(true);
    window.setPageVisible(true);
    await pumpEventQueue();
  }

  test('shows the last 2 hours and follows the clock', () async {
    ipc.events = [
      recordedEvent(at(22, 10), 'now'),
      recordedEvent(at(20, 30), 'earlier'),
      recordedEvent(at(19, 0), 'too old'),
    ];
    await show();

    expect(window.endsNow, isTrue);
    expect(window.toUnixMs - window.fromUnixMs, 2 * 60 * kMinuteMs);
    expect(ids(), ['now', 'earlier']);
  });

  test('a longer span loads the events it adds', () async {
    ipc.events = [
      recordedEvent(at(22, 10), 'now'),
      recordedEvent(at(17, 0), 'afternoon'),
    ];
    await show();
    expect(ids(), ['now']);

    window.setSpan(TimelineSpan.sixHours);
    await pumpEventQueue();
    expect(ids(), ['now', 'afternoon']);
  });

  test('a moment inside leaves the window, one outside moves it', () async {
    await show();
    final from = window.fromUnixMs;

    moment.pick(at(21, 0));
    await pumpEventQueue();
    expect(window.fromUnixMs, from);
    expect(window.endsNow, isTrue);

    moment.pick(at(12, 0));
    await pumpEventQueue();
    expect(window.endsNow, isFalse);
    expect(window.fromUnixMs, at(11, 0));
    expect(window.toUnixMs, at(13, 0));

    moment.backToNow();
    await pumpEventQueue();
    expect(window.fromUnixMs, from);
    expect(window.endsNow, isTrue);
  });

  test('chosen dates hold until a moment outside them is picked', () async {
    await show();
    window.setCustomRange(day(14), day(15));
    await pumpEventQueue();
    expect(window.endsNow, isFalse);
    expect(window.customRange, isNotNull);

    moment.pick(at(9, 0));
    await pumpEventQueue();
    expect(window.customRange, isNull);
    expect(window.fromUnixMs, at(8, 0));
  });

  test('dates that reach past now take the live events', () {
    window.setCustomRange(day(16), day(17));
    expect(window.endsNow, isTrue);
  });

  test('counts warnings and worse as marks, without hidden types', () async {
    ipc.events = [
      recordedEvent(at(22, 0), 'error', severity: Severity.error)
        ..providerName = 'Application Error'
        ..winEventId = 1000,
      recordedEvent(at(21, 50), 'info', severity: Severity.info),
    ];
    await show();
    expect([for (final e in window.problems) e.title], ['error']);

    await moment.library.hideEventType(window.problems.single, title: 'x');
    expect(window.problems, isEmpty);
  });
}
