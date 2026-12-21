import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../app/dev_flags.dart';
import '../features/timeline/mock_timeline_events.dart';
import '../ipc/pulse_ipc_client.dart';
import '../logging/app_logger.dart';
import '../presentation/utils/pulse_user_errors.dart';
import 'settings_controller.dart';

/// Shared Timeline session so Diagnostics tools can clear / restart live.
///
/// The one place that turns live monitoring on and off in the service. Two
/// things need it: the Timeline while it is the open page, and notifications
/// for critical events (BackgroundModeController), on any page and with the
/// window in the tray. It stays off when neither does, so PulseService can rest.
class TimelineSessionController extends ChangeNotifier {
  TimelineSessionController({
    required this.ipc,
    required this.settings,
    required this.logger,
  }) {
    ipc.addListener(_onIpc);
    settings.addListener(_onSettings);
    _liveSub = ipc.liveEvents.listen(_onLiveEvent);
  }

  final PulseIpcClient ipc;
  final SettingsController settings;
  final AppLogger logger;

  List<TimelineEvent> _events = const [];
  List<TimelineEvent> get events => _events;

  bool _liveActive = false;
  bool get liveActive => _liveActive;

  bool _loadingSnapshot = false;
  bool get loadingSnapshot => _loadingSnapshot;

  String? _loadError;
  String? get loadError => _loadError;

  int _pendingNewCount = 0;
  int get pendingNewCount => _pendingNewCount;

  bool stickToTop = true;
  int _clientLiveReceived = 0;
  int get clientLiveReceived => _clientLiveReceived;
  final List<DateTime> _recentLiveTimestamps = [];
  TimelineEvent? _lastLiveEvent;
  TimelineEvent? get lastLiveEvent => _lastLiveEvent;

  IpcConnectionState? _lastState;
  StreamSubscription<TimelineEvent>? _liveSub;
  int _fetchGeneration = 0;
  bool _started = false;

  /// Connection epoch that last successfully applied a snapshot (or mocked).
  /// Used so startup / visibility / Retry all converge on [reloadSnapshot].
  int _snapshotEpoch = -1;
  int _connectionEpoch = 0;

  /// Whether the Timeline is the open page.
  bool _pageVisible = true;
  bool get pageVisible => _pageVisible;

  /// Events arrived while another page was open; listeners have not been told.
  bool _hasUnseenChanges = false;

  /// The request that turns live monitoring on or off, while one is running.
  Future<void>? _liveSync;
  int _liveSyncEpoch = -1;

  bool get _isConnected => ipc.status.state == IpcConnectionState.connected;

  /// Notifications for critical events are made from live events.
  bool get _notificationsNeedLive =>
      settings.systemNotifications && !settings.notificationsPaused;

  bool get _liveNeeded =>
      settings.liveMonitoringEnabled &&
      (_pageVisible || _notificationsNeedLive);

  double get clientEventsPerMinute {
    final cutoff = DateTime.now().subtract(const Duration(minutes: 1));
    _recentLiveTimestamps.removeWhere((t) => t.isBefore(cutoff));
    return _recentLiveTimestamps.length.toDouble();
  }

  /// Wire IPC after construction. Safe to call once.
  ///
  /// Always uses [reloadSnapshot] when already connected — same path as Retry —
  /// so a handshake that completed before/during attach cannot leave the
  /// Timeline empty.
  void attach() {
    if (_started) return;
    _started = true;
    _syncConnection(forceSnapshotIfConnected: true);
  }

  /// Tells the session whether the Timeline is the open page.
  Future<void> setPageVisible(bool visible) async {
    if (_pageVisible == visible) return;
    _pageVisible = visible;
    if (visible && _hasUnseenChanges) {
      _hasUnseenChanges = false;
      notifyListeners();
    }
    // Becoming visible: same path as Retry / startup — never start live alone.
    if (visible && _isConnected && _needsSnapshot) {
      await reloadSnapshot();
      return;
    }
    unawaited(_syncLiveOrLog());
  }

  /// Asks the service for live events when something needs them, and stops them
  /// when nothing does. Throws if the service refuses or does not answer.
  ///
  /// One run at a time: callers that arrive meanwhile share it, and it checks
  /// again after each answer, because the page or a setting may have changed
  /// while the request waited. A run belongs to its connection. After a
  /// reconnect a new one starts, as the service never answers the old request.
  Future<void> _syncLive() {
    final running = _liveSync;
    if (running != null && _liveSyncEpoch == _connectionEpoch) return running;
    final epoch = _connectionEpoch;
    late final Future<void> run;
    run = _runLiveSync(epoch).whenComplete(() {
      if (identical(_liveSync, run)) _liveSync = null;
    });
    _liveSyncEpoch = epoch;
    return _liveSync = run;
  }

  Future<void> _runLiveSync(int epoch) async {
    bool sameConnection() => _isConnected && epoch == _connectionEpoch;
    while (sameConnection() && _liveNeeded != _liveActive) {
      final turnOn = _liveNeeded;
      if (turnOn) {
        await ipc.startLiveMonitoring();
      } else {
        try {
          await ipc.stopLiveMonitoring();
        } catch (e) {
          logger.warn('TimelineSession', 'Live stop failed: $e');
        }
      }
      if (!sameConnection()) return;
      _liveActive = turnOn;
      notifyListeners();
    }
  }

  /// [_syncLive] for callers with no one to show an error to.
  Future<void> _syncLiveOrLog() async {
    try {
      await _syncLive();
    } catch (e) {
      logger.warn('TimelineSession', 'Live start failed: $e');
    }
  }

  void setStickToTop(bool value) {
    if (stickToTop == value) return;
    stickToTop = value;
    if (value) _pendingNewCount = 0;
    notifyListeners();
  }

  void clearPending() {
    if (_pendingNewCount == 0) return;
    _pendingNewCount = 0;
    notifyListeners();
  }

  Future<void> clearTimeline() async {
    _events = const [];
    _pendingNewCount = 0;
    _lastLiveEvent = null;
    // Allow the next ensure/reload to fetch again for this connection.
    _snapshotEpoch = -1;
    notifyListeners();
    logger.info('TimelineSession', 'Timeline cleared');
  }

  Future<void> restartLiveMonitoring() async {
    if (!_isConnected) {
      throw StateError('Service is offline — cannot restart live monitoring.');
    }
    try {
      await ipc.stopLiveMonitoring();
    } catch (_) {
      // Best-effort stop.
    }
    if (!settings.liveMonitoringEnabled) {
      _liveActive = false;
      notifyListeners();
      return;
    }
    await ipc.startLiveMonitoring();
    _liveActive = true;
    notifyListeners();
    logger.info('TimelineSession', 'Live monitoring restarted');
  }

  /// Applies the Live Monitoring setting now and throws if that fails, so
  /// Settings can tell the user.
  Future<void> applyLiveMonitoringPreference() => _syncLive();

  /// Historical snapshot + optional live subscribe.
  ///
  /// Startup, attach, tab-visible, and the Retry button all call this.
  Future<void> reloadSnapshot() async {
    if (kUseMockTimeline) {
      _events = mockTimelineEvents();
      _loadError = null;
      _loadingSnapshot = false;
      _snapshotEpoch = _connectionEpoch;
      notifyListeners();
      return;
    }
    if (!_isConnected) return;

    final epoch = _connectionEpoch;
    final gen = ++_fetchGeneration;
    _loadingSnapshot = true;
    _loadError = null;
    notifyListeners();
    try {
      final snap = await ipc.getTimelineSnapshot(
        limit: settings.startupSnapshotSize,
      );
      if (gen != _fetchGeneration) return;
      _events = List<TimelineEvent>.from(snap.events);
      _trim();
      _loadingSnapshot = false;
      _loadError = null;
      _snapshotEpoch = epoch;
      notifyListeners();
      logger.info(
        'TimelineSession',
        'Snapshot loaded events=${_events.length} epoch=$epoch',
      );
    } catch (e) {
      if (gen != _fetchGeneration) return;
      _loadingSnapshot = false;
      _loadError = PulseUserErrors.fromObject(e);
      notifyListeners();
      logger.warn('TimelineSession', 'Snapshot failed: $e');
      // Notifications do not need the Timeline's history.
      if (_notificationsNeedLive) await _syncLiveOrLog();
      return;
    }
    // Only now: the service answers one request of a client at a time, so this
    // can wait for seconds behind the first health snapshot while the loaded
    // events are already on screen. A failure leaves them in place.
    await _syncLiveOrLog();
  }

  bool get _needsSnapshot =>
      _snapshotEpoch != _connectionEpoch && !_loadingSnapshot;

  void _onLiveEvent(TimelineEvent event) {
    if (kUseMockTimeline) return;
    if (event.eventId.isNotEmpty &&
        _events.any((e) => e.eventId == event.eventId)) {
      return;
    }
    _clientLiveReceived++;
    _lastLiveEvent = event;
    _recentLiveTimestamps.add(DateTime.now());
    final stick = stickToTop && settings.autoScroll;
    _events = [event, ..._events];
    _trim();
    _liveActive = true;
    if (!stick) _pendingNewCount += 1;
    if (_pageVisible) {
      notifyListeners();
    } else {
      // Live only for notifications: do not redraw a page nobody sees.
      _hasUnseenChanges = true;
    }
  }

  void _trim() {
    final max = settings.maxStoredEvents;
    if (_events.length > max) {
      _events = _events.sublist(0, max);
    }
  }

  void _onSettings() {
    _trim();
    notifyListeners();
    // Notifications may have been turned on, off or paused. Does nothing for
    // unrelated settings; a snapshot that is loading does this at its end.
    if (!_loadingSnapshot) unawaited(_syncLiveOrLog());
  }

  void _onIpc() {
    _syncConnection(forceSnapshotIfConnected: false);
  }

  void _syncConnection({required bool forceSnapshotIfConnected}) {
    final state = ipc.status.state;
    final previous = _lastState;
    final stateChanged = previous != state;

    if (!forceSnapshotIfConnected && !stateChanged) {
      return;
    }

    if (stateChanged) {
      _lastState = state;
    }

    if (state == IpcConnectionState.connected) {
      final becameConnected = previous != IpcConnectionState.connected;
      if (becameConnected) {
        _connectionEpoch++;
        _snapshotEpoch = -1;
        // The service knows nothing about the previous connection.
        _liveActive = false;
      }
      // Startup attach and connection edge share Retry's [reloadSnapshot].
      if (becameConnected ||
          (forceSnapshotIfConnected && _needsSnapshot)) {
        unawaited(reloadSnapshot());
      }
      return;
    }

    if (state == IpcConnectionState.disconnected ||
        state == IpcConnectionState.error) {
      _liveActive = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _liveSub?.cancel();
    ipc.removeListener(_onIpc);
    settings.removeListener(_onSettings);
    super.dispose();
  }
}
