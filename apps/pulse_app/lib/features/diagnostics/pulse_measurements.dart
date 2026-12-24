import 'package:pulse_protocol/pulse_wire.dart';

import '../../ipc/pulse_ipc_client.dart';
import '../../l10n/l10n.dart';
import '../../platform/pulse_service_scm.dart';

/// How the window of Pulse draws, and what reached it.
class WindowMeasurements {
  const WindowMeasurements({
    this.fps,
    this.frameMs,
    this.buildMs,
    this.rasterMs,
    this.rssBytes,
    this.eventsReceived,
    this.eventsPerMinute,
  });

  /// How many pictures a second are possible at [frameMs] for one.
  final double? fps;
  final double? frameMs;
  final double? buildMs;
  final double? rasterMs;
  final int? rssBytes;
  final int? eventsReceived;
  final double? eventsPerMinute;
}

/// Everything Pulse knows about itself at one moment: plain data, so that a
/// report can take it to another isolate.
class PulseMeasurements {
  const PulseMeasurements({
    required this.ipc,
    this.service,
    this.serviceError,
    this.serviceState,
    this.snapshotMs,
    this.window = const WindowMeasurements(),
    this.recording,
    this.recordingNeedsUpdate = false,
    this.wantsLiveUpdates = true,
    this.reconnects = const [],
  });

  final IpcStatus ipc;

  /// What the service says about itself; null until it answers.
  final DiagnosticsSnapshot? service;

  /// Why [service] is missing.
  final LocalText? serviceError;

  /// What Windows says about the service; null when nobody asked.
  final PulseServiceScmState? serviceState;

  /// How long the service took to put [service] together, with the way back.
  final int? snapshotMs;
  final WindowMeasurements window;

  /// Null when it is not known.
  final MetricRecording? recording;

  /// The service is older than the history.
  final bool recordingNeedsUpdate;

  /// False when the user turned live updates off.
  final bool wantsLiveUpdates;
  final List<IpcReconnectEvent> reconnects;

  bool get isConnected => ipc.state == IpcConnectionState.connected;
}
