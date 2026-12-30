import 'dart:async';

import 'package:pulse_protocol/pulse_wire.dart';

import '../ipc/pulse_ipc_client.dart';
import '../logging/app_logger.dart';
import '../presentation/health/health_view_models.dart';

/// Has PulseService send its readings every second for as long as Pulse is
/// connected and keeps those of the last minutes.
///
/// The alerts of the notification area need the readings although nobody has
/// opened System Health, and the charts of that page are filled when it opens.
class LiveHealthRecorder {
  LiveHealthRecorder({required this.ipc, required this.logger}) {
    _samples = ipc.healthUpdates.listen(
      (update) => view.applySample(update.sample),
    );
    ipc.addListener(_onIpcChanged);
    _onIpcChanged();
  }

  final PulseIpcClient ipc;
  final AppLogger logger;

  /// Emptied when the connection ends: a chart shows no gap.
  final HealthViewState view = HealthViewState();

  late final StreamSubscription<HealthUpdate> _samples;
  bool _connected = false;

  void dispose() {
    ipc.removeListener(_onIpcChanged);
    unawaited(_samples.cancel());
  }

  void _onIpcChanged() {
    final connected = ipc.status.state == IpcConnectionState.connected;
    if (connected == _connected) return;
    _connected = connected;
    if (connected) {
      unawaited(_start());
    } else {
      view.clear();
    }
  }

  Future<void> _start() async {
    try {
      await ipc.startHealthMonitoring();
    } catch (e) {
      logger.warn('LiveHealth', 'Could not start the live readings: $e');
    }
  }
}
