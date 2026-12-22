import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// PulseService as the app sees it: pushes live events only between
/// StartLiveMonitoring and StopLiveMonitoring of the current connection.
class _FakeService extends PulseIpcClient {
  final _live = StreamController<TimelineEvent>.broadcast(sync: true);
  final requests = <String>[];
  bool live = false;
  bool snapshotFails = false;

  /// Answers a start request late when set.
  Completer<void>? startGate;

  @override
  Stream<TimelineEvent> get liveEvents => _live.stream;

  void connect() => debugSetStatusForTest(
        const IpcStatus(state: IpcConnectionState.connected),
      );

  void disconnect() {
    live = false;
    debugSetStatusForTest(
      const IpcStatus(state: IpcConnectionState.disconnected),
    );
  }

  /// A critical event happens in Windows.
  void criticalEvent(String id) {
    if (!live) return;
    _live.add(
      TimelineEvent(
        eventId: id,
        title: 'Windows restarted unexpectedly',
        severity: Severity.critical,
      ),
    );
  }

  @override
  Future<TimelineSnapshot> getTimelineSnapshot({
    int limit = 100,
    String channel = '',
    bool singleChannel = false,
  }) async {
    if (snapshotFails) throw TimeoutException('GetTimelineSnapshot');
    return TimelineSnapshot(
      events: [TimelineEvent(eventId: 'old', title: 'Windows started')],
    );
  }

  @override
  Future<void> startLiveMonitoring({String channel = 'System'}) async {
    requests.add('start');
    await startGate?.future;
    live = true;
  }

  @override
  Future<void> stopLiveMonitoring() async {
    requests.add('stop');
    live = false;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeService service;
  late SettingsController settings;
  late TimelineSessionController session;
  late List<String> received;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    service = _FakeService();
    settings = SettingsController(logger: AppLogger());
    await settings.load();
    session = TimelineSessionController(
      ipc: service,
      settings: settings,
      logger: AppLogger(),
    );
    // What BackgroundModeController listens to for its notifications.
    received = [];
    service.liveEvents.listen((event) => received.add(event.eventId));
  });

  tearDown(() => session.dispose());

  Future<void> start() async {
    session.attach();
    service.connect();
    await pumpEventQueue();
    expect(service.live, isTrue);
  }

  test('notifications get critical events while another page is open',
      () async {
    await settings.setSystemNotifications(true);
    await start();

    await session.setPageVisible(false);
    await pumpEventQueue();
    service.criticalEvent('c1');

    expect(received, ['c1']);
    expect(service.requests, ['start']);
  });

  test('without notifications, live monitoring rests on other pages',
      () async {
    await start();

    await session.setPageVisible(false);
    await pumpEventQueue();
    expect(service.live, isFalse);

    await session.setPageVisible(true);
    await pumpEventQueue();
    expect(service.live, isTrue);
    expect(service.requests, ['start', 'stop', 'start']);
  });

  test('turning notifications on, pausing and resuming them takes effect',
      () async {
    await start();
    await session.setPageVisible(false);
    await pumpEventQueue();
    expect(service.live, isFalse);

    await settings.setSystemNotifications(true);
    await pumpEventQueue();
    expect(service.live, isTrue);

    await settings.setNotificationsPaused(true);
    await pumpEventQueue();
    expect(service.live, isFalse);

    await settings.setNotificationsPaused(false);
    await pumpEventQueue();
    expect(service.live, isTrue);

    await settings.setSystemNotifications(false);
    await pumpEventQueue();
    expect(service.live, isFalse);
  });

  test('turning Live Monitoring off wins over notifications', () async {
    await settings.setSystemNotifications(true);
    await start();
    await session.setPageVisible(false);

    await settings.setLiveMonitoringEnabled(false);
    await session.applyLiveMonitoringPreference();
    expect(service.live, isFalse);

    await session.setPageVisible(true);
    await pumpEventQueue();
    expect(service.live, isFalse);
  });

  test('a service restart brings live monitoring back on any page', () async {
    await settings.setSystemNotifications(true);
    await start();
    await session.setPageVisible(false);

    service.disconnect();
    await pumpEventQueue();
    expect(session.liveActive, isFalse);
    service.connect();
    await pumpEventQueue();
    service.criticalEvent('after restart');

    expect(received, ['after restart']);
  });

  test('a request lost with the old connection does not block the new one',
      () async {
    await settings.setSystemNotifications(true);
    service.startGate = Completer<void>(); // never answered
    session.attach();
    service.connect();
    await pumpEventQueue();
    expect(service.requests, ['start']);

    service.disconnect();
    service.startGate = null;
    service.connect();
    await pumpEventQueue();

    expect(service.requests, ['start', 'start']);
    expect(service.live, isTrue);
    expect(session.liveActive, isTrue);
  });

  test('notifications do not depend on the Timeline having loaded', () async {
    await settings.setSystemNotifications(true);
    service.snapshotFails = true;
    session.attach();
    service.connect();
    await pumpEventQueue();

    expect(session.loadError, isNotNull);
    expect(service.live, isTrue);
  });

  test('events of a hidden Timeline do not redraw the app, then all show',
      () async {
    await settings.setSystemNotifications(true);
    await start();
    await session.setPageVisible(false);
    await pumpEventQueue();

    var notified = 0;
    session.addListener(() => notified++);
    service
      ..criticalEvent('c1')
      ..criticalEvent('c2');
    expect(notified, 0);

    await session.setPageVisible(true);
    await pumpEventQueue();
    expect(notified, greaterThan(0));
    expect(session.events.map((e) => e.eventId), ['c2', 'c1', 'old']);
  });
}
