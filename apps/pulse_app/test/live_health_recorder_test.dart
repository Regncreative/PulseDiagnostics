import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/application/live_health_recorder.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse_protocol/pulse_wire.dart';

/// PulseService sends readings only on a connection that asked for them.
class _FakeService extends PulseIpcClient {
  final _health = StreamController<HealthUpdate>.broadcast(sync: true);
  int starts = 0;
  bool startFails = false;
  bool _sending = false;

  @override
  Stream<HealthUpdate> get healthUpdates => _health.stream;

  void become(IpcConnectionState state) {
    if (state != IpcConnectionState.connected) _sending = false;
    debugSetStatusForTest(IpcStatus(state: state));
  }

  void measure(double cpuPercent) {
    if (!_sending) return;
    _health.add(
      HealthUpdate(
        sample: HealthSample(hasCpuPercent: true, cpuPercent: cpuPercent),
      ),
    );
  }

  @override
  Future<void> startHealthMonitoring() async {
    starts++;
    if (startFails) throw TimeoutException('StartHealthMonitoring');
    _sending = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeService service;
  late LiveHealthRecorder recorder;

  setUp(() {
    service = _FakeService();
    recorder = LiveHealthRecorder(ipc: service, logger: AppLogger());
    addTearDown(recorder.dispose);
  });

  test('keeps the readings although no page is open', () {
    expect(service.starts, 0);
    service.become(IpcConnectionState.connecting);
    service.become(IpcConnectionState.connected);
    service.measure(10);
    service.measure(30);
    expect(service.starts, 1);
    expect(recorder.view.cpuHistory, [10, 30]);
    expect(recorder.view.sample!.cpuPercent, 30);
  });

  test('asks again after PulseService was restarted', () {
    service.become(IpcConnectionState.connected);
    service.measure(10);
    service.become(IpcConnectionState.disconnected);
    expect(recorder.view.sample, isNull);
    expect(recorder.view.cpuHistory, isEmpty);

    service.become(IpcConnectionState.connecting);
    service.become(IpcConnectionState.connected);
    service.measure(50);
    expect(service.starts, 2);
    expect(recorder.view.cpuHistory, [50]);
  });

  test('a service that does not answer does no harm', () async {
    service.startFails = true;
    service.become(IpcConnectionState.connected);
    await pumpEventQueue();
    expect(recorder.view.sample, isNull);

    service.startFails = false;
    service.become(IpcConnectionState.error);
    service.become(IpcConnectionState.connected);
    service.measure(20);
    expect(recorder.view.cpuHistory, [20]);
  });

  test('a snapshot adds no point to the charts of live readings', () {
    final snapshot = HealthSnapshot(
      info: HealthStaticInfo(cpuModel: 'Sample CPU'),
      sample: HealthSample(hasCpuPercent: true, cpuPercent: 99),
    );
    service.become(IpcConnectionState.connected);
    service.measure(10);
    recorder.view.applySnapshot(snapshot);
    expect(recorder.view.info!.cpuModel, 'Sample CPU');
    expect(recorder.view.cpuHistory, [10]);
  });
}
