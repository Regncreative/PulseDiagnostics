import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../app/dev_flags.dart';
import '../features/timeline/mock_timeline_events.dart';
import '../features/timeline/timeline_catch_up.dart';
import '../features/timeline/timeline_query.dart' show sameChannel;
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
///
/// While it is off, Windows goes on logging and the service sends none of it
/// later. So live monitoring always starts before a snapshot is read. When the
/// Timeline is the open page again, the session catches up: it loads a snapshot
/// and merges in what the list does not have.
class TimelineSessionController extends ChangeNotifier {
  /// How late a live event may reach the app after Windows logged it. A
  /// catch-up must reach back this much before live monitoring stopped.
  static const _liveDeliveryMargin = Duration(seconds: 5);

  /// The most events PulseService returns for one snapshot (ipc_server.cpp).
  static const _maxSnapshotEvents = 500;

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

  /// How often live monitoring was asked to start or stop. Unchanged between
  /// two moments means that nothing interrupted it in between.
  int _liveRequests = 0;

  /// Live events that came since the last full snapshot was asked for, newest
  /// first. That snapshot may have been read before Windows logged them.
  List<TimelineEvent> _liveSinceSnapshotRequest = const [];

  /// From this moment (Unix ms) on, Windows may have logged events that the
  /// list does not have, because live monitoring was off. Null while live
  /// monitoring has covered everything since the list was loaded.
  int? _missedSinceUnixMs;

  /// The catch-up that is loading, while one is running.
  Future<void>? _catchUp;

  List<TimelineMissedRange> _missedRanges = const [];

  /// Times in which events may be missing from [events], one for each log: it
  /// logged more while live monitoring was off than a catch-up could load, or
  /// the catch-up failed. [loadMissedEvents] tries again.
  List<TimelineMissedRange> get missedRanges => _missedRanges;

  Future<bool>? _missedLoad;

  /// Whether [loadMissedEvents] is running.
  bool get loadingMissedEvents => _missedLoad != null;

  bool get _isConnected => ipc.status.state == IpcConnectionState.connected;

  int get _nowUnixMs => DateTime.now().millisecondsSinceEpoch;

  /// Whether the list follows the newest event rather than the user's place.
  bool get _followsNewest => stickToTop && settings.autoScroll;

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
    // Back after live monitoring was off: load what Windows logged meanwhile.
    if (visible && _canCatchUp) {
      await _catchUpMissedEvents();
      return;
    }
    unawaited(_syncLiveOrLog());
  }

  /// Notes that the list may lack what Windows logs from [unixMs] on. An
  /// earlier moment already noted stays.
  void _markMissedSince(int unixMs) {
    final noted = _missedSinceUnixMs;
    if (noted == null || unixMs < noted) _missedSinceUnixMs = unixMs;
  }

  /// A catch-up needs live monitoring to go on from it; with Live Monitoring
  /// turned off the user refreshes when they choose.
  bool get _canCatchUp =>
      _missedSinceUnixMs != null &&
      _isConnected &&
      settings.liveMonitoringEnabled &&
      !_loadingSnapshot &&
      _snapshotEpoch == _connectionEpoch &&
      !kUseMockTimeline;

  /// Merges what Windows logged while live monitoring was off into the list.
  ///
  /// The events stay on screen meanwhile ([loadingSnapshot] stays false), so
  /// the Timeline keeps its scroll position and selection. One run at a time;
  /// it goes on while the page was left and opened again during it.
  Future<void> _catchUpMissedEvents() {
    final running = _catchUp;
    if (running != null) return running;
    late final Future<void> run;
    run = _runCatchUps().whenComplete(() {
      if (identical(_catchUp, run)) _catchUp = null;
    });
    return _catchUp = run;
  }

  Future<void> _runCatchUps() async {
    while (_pageVisible && _canCatchUp) {
      if (!await _catchUpOnce()) return;
    }
  }

  /// One catch-up. Returns false when another one would not help now: it
  /// failed, was overtaken by a full reload, or live monitoring did not start.
  Future<bool> _catchUpOnce() async {
    final since = _missedSinceUnixMs!;
    final coveredFrom = since - _liveDeliveryMargin.inMilliseconds;
    final epoch = _connectionEpoch;
    final gen = ++_fetchGeneration;
    bool current() => gen == _fetchGeneration && epoch == _connectionEpoch;
    _missedSinceUnixMs = null;

    // Live first, then the snapshot: what Windows logs from now on comes live,
    // so nothing falls between the two. An event in both shows once.
    await _syncLiveOrLog();
    if (!current()) return false;
    final requestedAt = _nowUnixMs;
    var caughtUp = false;
    try {
      // As much as the service allows, not the startup size: a log gets only
      // its share of it, and a busy one soon logs more than a small share.
      final snap = await ipc.getTimelineSnapshot(limit: _maxSnapshotEvents);
      if (!current()) return false;
      final limit = _limitOf(snap, _maxSnapshotEvents);
      // The read reaches back further than the list may do. Only what was
      // missed belongs in it, now or before; older events are not new.
      final missedFrom = _missedRanges.fold(
        coveredFrom,
        (from, range) => math.min(from, range.fromUnixMs),
      );
      final merged = mergeNewestFirst(_events, [
        for (final event in snap.events)
          if (event.timestampUnixMs >= missedFrom) event,
      ]);
      final missed =
          missedRangesOf(snap.events, sinceUnixMs: coveredFrom, limit: limit);
      final before = _missedRanges;
      _missedRanges = [
        ...missed,
        for (final range in before)
          ...stillMissingOf(range, snap.events, limit: limit),
      ];
      if (missed.isNotEmpty) {
        logger.warn(
          'TimelineSession',
          'Catch-up incomplete: more events than the snapshot of $limit '
              'holds; may miss $missed',
        );
      }
      if (merged.added > 0 || missed.isNotEmpty || before.isNotEmpty) {
        _events = merged.events;
        if (!_followsNewest) _pendingNewCount += merged.added;
        _trim();
        _showChanges();
      }
      caughtUp = true;
      logger.info(
        'TimelineSession',
        'Caught up events=${merged.added} since=$since epoch=$epoch',
      );
    } catch (e) {
      if (!current()) return false;
      // Not loaded: say so rather than show a list that looks complete.
      _missedRanges = [
        TimelineMissedRange(fromUnixMs: coveredFrom, toUnixMs: requestedAt),
        ..._missedRanges,
      ];
      _trim();
      _showChanges();
      logger.warn('TimelineSession', 'Catch-up failed: $e');
    }
    if (_liveActive) return caughtUp;
    // Live did not start, or the page was left: Windows goes on logging what
    // the list will not get.
    _markMissedSince(requestedAt);
    return false;
  }

  /// The number of events [snap] could hold: PulseService may lower [asked].
  static int _limitOf(TimelineSnapshot snap, int asked) =>
      snap.requestedLimit > 0 ? snap.requestedLimit : asked;

  /// Loads what [missedRanges] lack into the list, and says whether nothing is
  /// missing any more. Throws if a log could not be read.
  ///
  /// A plain reload would not do: it gives each log the same small share again
  /// and drops the older events. This reads only the logs that were cut off,
  /// each alone and as far back as the service allows. A range that is still
  /// not covered stays, with what is left of it.
  Future<bool> loadMissedEvents() {
    final running = _missedLoad;
    if (running != null) return running;
    final run = _loadMissedEvents().whenComplete(() {
      _missedLoad = null;
      _showChanges();
    });
    _missedLoad = run;
    _showChanges();
    return run;
  }

  Future<bool> _loadMissedEvents() async {
    Object? failure;
    Future<void> read(String log) async {
      try {
        await _readMissedLog(log);
      } catch (e) {
        failure ??= e;
        logger.warn('TimelineSession', 'Loading missed events failed: $e');
      }
    }

    // Every log at once first when it is not known which ones were cut off.
    if (_missedRanges.any((r) => r.log.isEmpty)) await read('');
    final cutOff = {
      for (final range in _missedRanges)
        if (range.log.isNotEmpty) range.log,
    };
    for (final log in cutOff) {
      await read(log);
    }
    if (failure case final error?) throw error;
    return _missedRanges.isEmpty;
  }

  /// Reads the newest events of [log], or of every log when empty, and merges
  /// them into the list.
  Future<void> _readMissedLog(String log) async {
    if (!_isConnected) throw StateError('Service is offline.');
    final epoch = _connectionEpoch;
    final before = _missedRanges.toSet();
    final snap = log.isEmpty
        ? await ipc.getTimelineSnapshot(limit: _maxSnapshotEvents)
        : await ipc.getTimelineSnapshot(
            limit: _maxSnapshotEvents,
            channel: log,
            singleChannel: true,
          );
    // Cleared, or loaded anew over another connection: not this list's events.
    if (epoch != _connectionEpoch || epoch != _snapshotEpoch) return;
    // An older PulseService cannot read System alone and answers with a share
    // of every log. That is no proof that it read System far enough back.
    final readLog = sameChannel(snap.channel, log) ? log : '';
    if (log.isNotEmpty && readLog.isEmpty) {
      logger.warn(
        'TimelineSession',
        'Asked PulseService for $log alone, but it read ${snap.channel}; '
            'it may be older than this app',
      );
    }
    final merged = mergeNewestFirst(_events, snap.events);
    _events = merged.events;
    _missedRanges = [
      for (final range in _missedRanges)
        // Another log, or a gap noted while this read was running.
        if ((readLog.isNotEmpty && !sameChannel(range.log, readLog)) ||
            !before.contains(range))
          range
        else
          ...stillMissingOf(
            range,
            snap.events,
            limit: _limitOf(snap, _maxSnapshotEvents),
            log: readLog,
          ),
    ];
    _trim();
    _showChanges();
    logger.info(
      'TimelineSession',
      'Loaded missed events=${merged.added} '
          'log=${readLog.isEmpty ? '*' : readLog} '
          'still missing=${_missedRanges.length}',
    );
  }

  /// Redraws the Timeline, or remembers to while another page is open.
  void _showChanges() {
    if (_pageVisible) {
      notifyListeners();
    } else {
      _hasUnseenChanges = true;
    }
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
      _liveRequests++;
      if (turnOn) {
        await ipc.startLiveMonitoring();
      } else {
        // From here on Windows logs what the list will not get.
        _markMissedSince(_nowUnixMs);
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
    _missedSinceUnixMs = null;
    _missedRanges = const [];
    // Allow the next ensure/reload to fetch again for this connection.
    _snapshotEpoch = -1;
    notifyListeners();
    logger.info('TimelineSession', 'Timeline cleared');
  }

  Future<void> restartLiveMonitoring() async {
    if (!_isConnected) {
      throw StateError('Service is offline — cannot restart live monitoring.');
    }
    _markMissedSince(_nowUnixMs);
    _liveRequests++;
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

  /// Live monitoring, if something needs it, and the historical snapshot.
  ///
  /// Startup, attach, tab-visible, and the Retry button all call this.
  ///
  /// Live is asked for first: what Windows logs after the service has read the
  /// snapshot then comes live, so nothing falls between the two. An event in
  /// both shows once.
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
    final requestedAt = _nowUnixMs;
    _loadingSnapshot = true;
    _loadError = null;
    _liveSinceSnapshotRequest = const [];
    notifyListeners();
    // Not awaited: the service answers the requests of a client in order, so
    // live is on before it reads the snapshot. Waiting here would let another
    // request in between, such as the first health snapshot, which can take
    // seconds, and the events would show that much later.
    final liveSynced = _syncLiveOrLog();
    final liveRequests = _liveRequests;
    try {
      final snap = await ipc.getTimelineSnapshot(
        limit: settings.startupSnapshotSize,
      );
      if (gen != _fetchGeneration) return;
      _events =
          mergeNewestFirst(_liveSinceSnapshotRequest, snap.events).events;
      // A new list. A gap noted before is closed only if this snapshot covers
      // it; [_trim] drops it if the list now ends above it.
      _missedSinceUnixMs = null;
      _missedRanges = [
        for (final range in _missedRanges)
          ...stillMissingOf(
            range,
            snap.events,
            limit: _limitOf(snap, settings.startupSnapshotSize),
            replacesList: true,
          ),
      ];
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
      return;
    }
    await liveSynced;
    // The page or a setting changed meanwhile: wait for that request too.
    if (_liveSync != null) await _syncLiveOrLog();
    if (gen != _fetchGeneration || epoch != _connectionEpoch) return;
    if (_liveActive && liveRequests == _liveRequests) return;
    // Loaded on another page, or live did not start, or it was interrupted
    // meanwhile: the list lacks what Windows logged since, until a catch-up.
    _markMissedSince(requestedAt);
    if (_liveActive) await _catchUpMissedEvents();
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
    final follow = _followsNewest;
    _events = [event, ..._events];
    if (_loadingSnapshot) {
      _liveSinceSnapshotRequest = [event, ..._liveSinceSnapshotRequest];
    }
    _trim();
    _liveActive = true;
    if (!follow) _pendingNewCount += 1;
    // Live only for notifications: do not redraw a page nobody sees.
    _showChanges();
  }

  void _trim() {
    final max = settings.maxStoredEvents;
    if (_events.length > max) {
      _events = _events.sublist(0, max);
    }
    if (_missedRanges.isEmpty) return;
    // Nothing older than a range: the list ends there, so it has no gap.
    _missedRanges = [
      for (final range in _missedRanges)
        if (_events.isNotEmpty &&
            _events.last.timestampUnixMs < range.toUnixMs)
          range,
    ];
  }

  void _onSettings() {
    _trim();
    notifyListeners();
    // Notifications may have been turned on, off or paused. Does nothing for
    // unrelated settings.
    unawaited(_syncLiveOrLog());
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
