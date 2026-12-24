import 'dart:async';

import 'package:flutter/foundation.dart';

import '../l10n/l10n.dart';
import '../logging/app_logger.dart';
import '../platform/pulse_deployment.dart';
import '../platform/pulse_service_launcher.dart';
import '../platform/pulse_service_scm.dart';
import '../presentation/utils/pulse_user_errors.dart';

/// Shared PulseService SCM lifecycle for Diagnostics + first-run recovery.
///
/// IPC connectivity stays in [PulseIpcClient]. This controller only manages
/// Windows service install/start/stop/restart and exposes human-readable copy.
///
/// Classic (GitHub/Inno): Repair / Install uses elevated `--install-start`.
/// Store (MSIX packaged): Windows owns registration via `desktop6:Service`;
/// Repair / Install and `--install-start` are never used.
class ServiceLifecycleController extends ChangeNotifier {
  ServiceLifecycleController({
    required this.logger,
    this._scm = const WindowsPulseServiceScm(),
    this._launcher = const WindowsPulseServiceLauncher(),
    this._deployment = const WindowsPulseDeployment(),
  });

  /// Exit code of PulseService.exe when Windows does not know the service.
  static const int _notInstalled = 2;

  final AppLogger logger;
  final PulseServiceScm _scm;
  final PulseServiceLauncher _launcher;
  final PulseDeployment _deployment;

  PulseServiceScmSnapshot _snapshot = const PulseServiceScmSnapshot(
    state: PulseServiceScmState.unknown,
  );
  bool actionBusy = false;
  LocalText? lastError;
  LocalText? lastSuccess;
  Timer? _pollTimer;
  bool _started = false;

  /// True when running under MSIX / Store package identity.
  bool get isPackagedMsix => _deployment.isPackagedMsix;

  PulseServiceScmState get state => _snapshot.state;
  PulseServiceScmSnapshot get snapshot => _snapshot;

  bool get canStart =>
      !actionBusy &&
      (state == PulseServiceScmState.stopped ||
          state == PulseServiceScmState.unknown);

  bool get canStop => !actionBusy && state == PulseServiceScmState.running;

  bool get canRestart => !actionBusy && state == PulseServiceScmState.running;

  /// Classic SCM only — Store packages never CreateService / --install-start.
  bool get canRepair =>
      !isPackagedMsix &&
      !actionBusy &&
      state == PulseServiceScmState.notInstalled;

  bool get isTransitioning =>
      state == PulseServiceScmState.startPending ||
      state == PulseServiceScmState.stopPending;

  /// Level-1 explanation for offline / recovery surfaces.
  String recoveryTitle(PulseLocalizations texts) => switch (state) {
        PulseServiceScmState.notInstalled => isPackagedMsix
            ? texts.serviceNotRegistered
            : texts.serviceNotInstalled,
        PulseServiceScmState.stopped => texts.serviceIsStopped,
        PulseServiceScmState.startPending => texts.serviceIsStarting,
        PulseServiceScmState.stopPending => texts.serviceIsStopping,
        PulseServiceScmState.running => texts.serviceIsRunning,
        PulseServiceScmState.unknown => texts.serviceIsUnknown,
      };

  String recoveryMessage(PulseLocalizations texts) => switch (state) {
        PulseServiceScmState.notInstalled => isPackagedMsix
            ? texts.serviceNotRegisteredNote
            : texts.serviceNotInstalledNote,
        PulseServiceScmState.stopped => texts.serviceIsStoppedNote,
        PulseServiceScmState.startPending => texts.serviceIsStartingNote,
        PulseServiceScmState.stopPending => texts.serviceIsStoppingNote,
        PulseServiceScmState.running => texts.serviceIsRunningNote,
        PulseServiceScmState.unknown => isPackagedMsix
            ? texts.serviceIsUnknownStoreNote
            : texts.serviceIsUnknownNote,
      };

  /// Null when there is nothing to do but wait.
  String? primaryActionLabel(PulseLocalizations texts) => switch (state) {
        PulseServiceScmState.notInstalled =>
          isPackagedMsix ? null : texts.serviceRepairInstall,
        PulseServiceScmState.stopped ||
        PulseServiceScmState.unknown =>
          texts.serviceStart,
        _ => null,
      };

  void startPolling({Duration interval = const Duration(seconds: 2)}) {
    if (_started) return;
    _started = true;
    refresh();
    _pollTimer = Timer.periodic(interval, (_) => refresh());
  }

  void stopPolling() {
    _started = false;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void refresh() {
    try {
      _snapshot = _scm.query();
      notifyListeners();
    } catch (e) {
      logger.warn('ServiceLifecycle', 'SCM query failed: $e');
      _snapshot = const PulseServiceScmSnapshot(
        state: PulseServiceScmState.unknown,
      );
      notifyListeners();
    }
  }

  Future<void> startService() => _runAction(
        label: 'start',
        action: () async {
          if (isPackagedMsix) {
            // Package owns CreateService; only start the declared service.
            if (state == PulseServiceScmState.notInstalled) {
              throw PulseServiceLaunchException(
                (texts) => texts.errorNotRegistered,
              );
            }
            return _elevated('--start');
          }
          if (state == PulseServiceScmState.notInstalled) {
            return _elevated('--install-start');
          }
          final code = await _elevated('--start');
          if (code == _notInstalled) {
            // Fall through to repair (classic only).
            return _elevated('--install-start');
          }
          return code;
        },
        successMessage: (texts) => texts.serviceStarted,
      );

  Future<void> stopService() => _runAction(
        label: 'stop',
        action: () => _elevated('--stop'),
        successMessage: (texts) => texts.serviceStopped,
      );

  Future<void> restartService() => _runAction(
        label: 'restart',
        action: () => _elevated('--restart'),
        successMessage: (texts) => texts.serviceRestarted,
      );

  Future<void> repairInstall() {
    if (isPackagedMsix) {
      return Future.error(
        PulseServiceLaunchException((texts) => texts.errorStoreInstall),
      );
    }
    return _runAction(
      label: 'install-start',
      action: () => _elevated('--install-start'),
      successMessage: (texts) => texts.serviceInstalled,
    );
  }

  /// Runs the recovery primary action for the current SCM state.
  Future<void> runPrimaryRecoveryAction() async {
    if (state == PulseServiceScmState.notInstalled) {
      if (isPackagedMsix) {
        throw PulseServiceLaunchException((texts) => texts.errorNotRegistered);
      }
      await repairInstall();
      return;
    }
    if (state == PulseServiceScmState.stopped ||
        state == PulseServiceScmState.unknown) {
      await startService();
    }
  }

  Future<int> _elevated(String args) => _launcher.runElevated(args);

  Future<void> _runAction({
    required String label,
    required Future<int> Function() action,
    required LocalText successMessage,
  }) async {
    if (actionBusy) {
      throw StateError('Another service action is already running.');
    }
    actionBusy = true;
    lastError = null;
    lastSuccess = null;
    notifyListeners();
    logger.info('ServiceLifecycle', 'Begin $label');
    try {
      final code = await action();
      refresh();
      if (code != 0) {
        logger.warn('ServiceLifecycle', '$label failed exit=$code');
        throw PulseServiceLaunchException(_messageForExitCode(code, label));
      }
      lastSuccess = successMessage;
      logger.info('ServiceLifecycle', '$label succeeded');
      // Poll briefly so pending → running transitions refresh the UI.
      for (var i = 0; i < 8; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        refresh();
        if (state == PulseServiceScmState.running ||
            state == PulseServiceScmState.stopped ||
            state == PulseServiceScmState.notInstalled) {
          break;
        }
      }
    } on PulseServiceLaunchException catch (e) {
      lastError = e.message;
      logger.warn('ServiceLifecycle', '$label launch error: $e');
      rethrow;
    } catch (e) {
      lastError = PulseUserErrors.fromObject(e);
      rethrow;
    } finally {
      actionBusy = false;
      refresh();
      notifyListeners();
    }
  }

  LocalText _messageForExitCode(int code, String label) {
    if (code != _notInstalled) {
      return (texts) => texts.errorServiceAction(label, '$code');
    }
    return isPackagedMsix
        ? (texts) => texts.errorNotRegistered
        : (texts) => texts.errorNotInstalled;
  }

  @override
  void dispose() {
    stopPolling();
    super.dispose();
  }
}
