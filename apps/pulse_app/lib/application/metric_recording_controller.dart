import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../ipc/pulse_ipc_client.dart';
import '../logging/app_logger.dart';
import '../presentation/utils/pulse_user_errors.dart';

/// Whether PulseService records the metric history, and the switch for it
/// (ADR-018 A4). The setting belongs to the PC, so it lives in the service.
class MetricRecordingController extends ChangeNotifier {
  MetricRecordingController({required this.ipc, required this.logger}) {
    ipc.addListener(_onIpcChanged);
    _onIpcChanged();
  }

  final PulseIpcClient ipc;
  final AppLogger logger;

  MetricRecording? _recording;
  bool _serviceTooOld = false;
  bool _changing = false;
  int _historyDeletions = 0;
  IpcConnectionState _lastState = IpcConnectionState.disconnected;

  /// Null until PulseService has answered.
  MetricRecording? get recording => _recording;

  /// The service does not know the metric history and must be updated.
  bool get serviceTooOld => _serviceTooOld;

  /// A change is on its way to the service.
  bool get changing => _changing;

  /// Goes up when the history was deleted: loaded parts of it are void.
  int get historyDeletions => _historyDeletions;

  Future<void> refresh() async {
    if (ipc.status.state != IpcConnectionState.connected) return;
    try {
      _apply(await ipc.getMetricRecording());
    } on MetricHistoryUnavailable catch (e) {
      logger.warn('MetricRecording', 'State not available: $e');
      if (e.serviceTooOld) {
        _serviceTooOld = true;
        _recording = null;
        notifyListeners();
      }
    } catch (e) {
      logger.warn('MetricRecording', 'State not available: $e');
    }
  }

  /// Turns recording on or off and, with [deleteHistory], deletes what is
  /// recorded. Returns null, or why it failed, in words for the user.
  Future<String?> change({
    required bool enabled,
    bool deleteHistory = false,
  }) async {
    _changing = true;
    notifyListeners();
    try {
      final result = await ipc.setMetricRecording(
        enabled: enabled,
        deleteHistory: deleteHistory,
      );
      logger.info(
        'MetricRecording',
        'Set enabled=${result.enabled} deleted=$deleteHistory '
            'problem=${result.problem.name}',
      );
      if (deleteHistory) _historyDeletions++;
      _apply(result);
      if (result.enabled != enabled ||
          (deleteHistory && result.oldestUnixMs != 0)) {
        return 'PulseService could not do that. '
            '${recordingProblemText(result) ?? 'Try again.'}';
      }
      return null;
    } catch (e) {
      logger.warn('MetricRecording', 'Change failed: $e');
      return PulseUserErrors.fromObject(e);
    } finally {
      _changing = false;
      notifyListeners();
    }
  }

  void _apply(MetricRecording recording) {
    _recording = recording;
    _serviceTooOld = false;
    notifyListeners();
  }

  void _onIpcChanged() {
    final state = ipc.status.state;
    if (state == _lastState) return;
    _lastState = state;
    if (state == IpcConnectionState.connected) unawaited(refresh());
  }

  @override
  void dispose() {
    ipc.removeListener(_onIpcChanged);
    super.dispose();
  }
}

/// Why nothing is being recorded although it should be, or null.
String? recordingProblemText(MetricRecording recording) =>
    switch (recording.problem) {
      RecordingProblem.none => null,
      RecordingProblem.unavailable =>
        'This version of Windows lacks a part that the history needs. '
            'Everything else works.',
      RecordingProblem.folderNotClosed =>
        'Pulse could not keep other users out of the history folder, so it '
            'does not record. An administrator can look at '
            r'%ProgramData%\Pulse\history.',
      RecordingProblem.cannotWrite =>
        'The history cannot be written right now, for example because the '
            'disk is full. Pulse tries again every 10 minutes.',
      RecordingProblem.olderDamaged =>
        'The older history was damaged and could not be read. Pulse started '
            'a new one.',
    };
