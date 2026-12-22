import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse_protocol/pulse_wire.dart';

/// A connected service whose answer to StartLiveMonitoring the test controls.
/// The real one can be seconds late: it waits behind earlier requests.
class _SlowLiveIpc extends PulseIpcClient {
  final liveStart = Completer<void>();
  int liveStops = 0;

  @override
  IpcStatus get status => const IpcStatus(state: IpcConnectionState.connected);

  @override
  Future<TimelineSnapshot> getTimelineSnapshot({
    int limit = 100,
    String channel = '',
    bool singleChannel = false,
  }) async =>
      TimelineSnapshot(
        events: [TimelineEvent(eventId: 'e1', title: 'Windows started')],
      );

  @override
  Future<void> startLiveMonitoring({String channel = 'System'}) =>
      liveStart.future;

  @override
  Future<void> stopLiveMonitoring() async => liveStops++;
}

void main() {
  late _SlowLiveIpc ipc;
  late TimelineSessionController session;

  setUp(() {
    ipc = _SlowLiveIpc();
    session = TimelineSessionController(
      ipc: ipc,
      settings: SettingsController(logger: AppLogger()),
      logger: AppLogger(),
    );
  });

  tearDown(() => session.dispose());

  test('loaded events show while live monitoring is still starting', () async {
    var shown = 0;
    session.addListener(() {
      if (!session.loadingSnapshot) shown = session.events.length;
    });

    unawaited(session.reloadSnapshot());
    await pumpEventQueue();

    expect(shown, 1);
    expect(session.liveActive, isFalse);

    ipc.liveStart.complete();
    await pumpEventQueue();
    expect(session.liveActive, isTrue);
    expect(ipc.liveStops, 0);
  });

  test('a failed live start keeps the loaded events', () async {
    unawaited(session.reloadSnapshot());
    await pumpEventQueue();
    ipc.liveStart.completeError(StateError('Service is offline'));
    await pumpEventQueue();

    expect(session.events, hasLength(1));
    expect(session.loadError, isNull);
    expect(session.liveActive, isFalse);
  });

  test('live stops again when the page was left while it was starting',
      () async {
    unawaited(session.reloadSnapshot());
    await pumpEventQueue();
    await session.setPageVisible(false);
    ipc.liveStart.complete();
    await pumpEventQueue();

    expect(ipc.liveStops, 1);
    expect(session.liveActive, isFalse);
  });
}
