import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../features/history/metric_history_view.dart';
import '../features/timeline/timeline_catch_up.dart';
import '../features/timeline/timeline_display.dart';
import '../ipc/pulse_ipc_client.dart';
import '../logging/app_logger.dart';
import '../presentation/utils/pulse_user_errors.dart';
import 'moment_controller.dart';
import 'timeline_session_controller.dart';

/// How much time the Timeline shows at once.
enum TimelineSpan {
  oneHour(Duration(hours: 1), '1 hour'),
  twoHours(Duration(hours: 2), '2 hours'),
  sixHours(Duration(hours: 6), '6 hours'),
  oneDay(Duration(hours: 24), '24 hours');

  const TimelineSpan(this.duration, this.label);

  final Duration duration;
  final String label;
}

typedef TimeRange = ({int fromUnixMs, int toUnixMs});

/// The part of the past the Timeline shows, with its recorded values and
/// events (ADR-018 B3).
///
/// The window ends now and moves on with the clock. Picking a moment outside
/// it moves it there; picking one inside leaves it where it is.
class TimelineWindowController extends ChangeNotifier {
  TimelineWindowController({
    required this.ipc,
    required this.session,
    required this.moment,
    required this.logger,
  }) {
    _place();
    session.addListener(_onSession);
    moment.addListener(_onMoment);
    moment.library.addListener(notifyListeners);
  }

  /// Enough points for the widest chart.
  static const int _maxPoints = 1440;

  final PulseIpcClient ipc;
  final TimelineSessionController session;
  final MomentController moment;
  final AppLogger logger;

  TimelineSpan _span = TimelineSpan.twoHours;
  TimeRange? _custom;

  /// The window ends now, although a moment in it may be picked.
  bool _follows = true;
  late TimeRange _range;

  /// What was asked for, whether it is there yet or not.
  TimeRange? _requested;
  bool _requestedFollowing = false;
  TimelineSnapshot? _loaded;
  MetricHistory? _ownHistory;
  bool _loading = false;
  String? _error;
  int _serial = 0;
  bool _visible = false;

  TimelineSpan get span => _span;

  /// The dates the user chose instead of a [span].
  TimeRange? get customRange => _custom;

  int get fromUnixMs => _range.fromUnixMs;
  int get toUnixMs => _range.toUnixMs;

  /// Whether new events belong in the window.
  bool get endsNow => switch (_custom) {
        null => _follows,
        final custom =>
          custom.toUnixMs > moment.clock().millisecondsSinceEpoch,
      };

  bool get loading => _loading;

  /// Why events of the window may be missing, in words for the user.
  String? get error => _error;

  /// The window holds more events than PulseService sends at once; the older
  /// ones are missing.
  bool get truncated => _loaded?.truncated ?? false;

  /// The recorded values of the window. Null until loaded.
  MetricHistory? get history {
    final strip = moment.history;
    if (strip != null &&
        fromUnixMs >= strip.fromUnixMs &&
        toUnixMs <= strip.toUnixMs) {
      return strip;
    }
    return _ownHistory;
  }

  bool contains(TimelineEvent event) =>
      event.timestampUnixMs >= fromUnixMs &&
      (endsNow || event.timestampUnixMs < toUnixMs);

  /// The events of the window, newest first: those Windows logged before, and
  /// what came live since.
  List<TimelineEvent> get events => _events ??= mergeNewestFirst(
        session.events.where(contains).toList(),
        [...?_loaded?.events.where(contains)],
      ).events;

  List<TimelineEvent>? _events;
  List<TimelineEvent>? _problems;

  @override
  void notifyListeners() {
    _events = null;
    _problems = null;
    super.notifyListeners();
  }

  /// The warnings and worse of [events], without the types the user hid.
  List<TimelineEvent> get problems => _problems ??= [
        for (final event in events)
          if (severityRank(event.severity) >= severityRank(Severity.warning) &&
              !moment.library.isHiddenType(event))
            event,
      ];

  /// Gaps of the live list in this window that loading it has not closed.
  List<TimelineMissedRange> get missedRanges {
    final loaded = _loaded;
    return [
      for (final range in session.missedRanges)
        if (range.toUnixMs >= fromUnixMs &&
            (endsNow || range.fromUnixMs < toUnixMs) &&
            (loaded == null ||
                loaded.truncated ||
                range.fromUnixMs < loaded.fromUnixMs ||
                range.toUnixMs > loaded.toUnixMs))
          range,
    ];
  }

  void setSpan(TimelineSpan span) {
    if (_span == span && _custom == null) return;
    _span = span;
    _custom = null;
    final picked = moment.pickedUnixMs;
    _follows = picked == null || _fitsLiveWindow(picked);
    _place(recenter: true);
    _changed();
  }

  void setCustomRange(DateTime from, DateTime to) {
    _custom = (
      fromUnixMs: from.millisecondsSinceEpoch,
      toUnixMs: to.millisecondsSinceEpoch,
    );
    _range = _custom!;
    _changed();
  }

  /// Called by the shell when the Timeline shows or hides.
  void setPageVisible(bool visible) {
    if (_visible == visible) return;
    _visible = visible;
    // Live events may have been off while another page was open.
    if (visible) unawaited(reload());
  }

  /// Reads the window from Windows' logs again.
  Future<void> reload() async {
    if (ipc.status.state != IpcConnectionState.connected) return;
    final serial = ++_serial;
    final range = _range;
    _requested = range;
    _requestedFollowing = endsNow;
    _loading = true;
    _error = null;
    notifyListeners();
    final from = DateTime.fromMillisecondsSinceEpoch(range.fromUnixMs);
    // The minute that is not over yet is not in [range].
    final to = endsNow
        ? moment.clock()
        : DateTime.fromMillisecondsSinceEpoch(range.toUnixMs);
    final needsHistory = range.fromUnixMs < moment.fromUnixMs ||
        range.toUnixMs > moment.toUnixMs;
    try {
      final events = await ipc.getTimelineRange(from: from, to: to);
      final history = !needsHistory
          ? null
          : await ipc.getMetricHistory(
              from: from,
              to: DateTime.fromMillisecondsSinceEpoch(range.toUnixMs),
              maxPoints: _maxPoints,
              includePowerPeriods: true,
            );
      if (serial != _serial) return;
      _loaded = events
        ..fromUnixMs = from.millisecondsSinceEpoch
        ..toUnixMs = to.millisecondsSinceEpoch;
      _ownHistory = history;
    } catch (e) {
      if (serial != _serial) return;
      logger.warn('TimelineWindow', 'Loading the window failed: $e');
      // An older service has no ranges; the session's events still show.
      if (!moment.recording.serviceTooOld) {
        _error = PulseUserErrors.fromObject(e);
      }
    }
    _loading = false;
    notifyListeners();
  }

  void _onSession() {
    final hadEvents = _sessionHadEvents;
    _sessionHadEvents = session.events.isNotEmpty;
    // Settings > Clear the Timeline, or a new connection.
    if (hadEvents && !_sessionHadEvents) _loaded = null;
    notifyListeners();
  }

  bool _sessionHadEvents = false;

  void _onMoment() {
    final before = (_range, endsNow, moment.history);
    _place();
    if (before == (_range, endsNow, _shownStrip)) return;
    _changed();
  }

  MetricHistory? _shownStrip;

  void _changed() {
    _shownStrip = moment.history;
    notifyListeners();
    if (_visible && !_isLoaded) unawaited(reload());
  }

  /// Whether the events of the window were asked for already.
  bool get _isLoaded {
    final requested = _requested;
    if (requested == null || requested.fromUnixMs > fromUnixMs) return false;
    if (_requestedFollowing) {
      // What came later came live; a fixed window inside is covered as well.
      return endsNow || !truncated;
    }
    return !endsNow &&
        requested.toUnixMs >= toUnixMs &&
        (requested == _range || !truncated);
  }

  bool _fitsLiveWindow(int unixMs) =>
      unixMs >= _liveEnd - _span.duration.inMilliseconds;

  /// The end of the last complete minute.
  int get _liveEnd {
    final now = moment.clock().millisecondsSinceEpoch;
    // The strip knows which minute is already recorded.
    return moment.followsClock ? moment.toUnixMs : now - now % kMsPerMinute;
  }

  void _place({bool recenter = false}) {
    final picked = moment.pickedUnixMs;
    if (_custom case final custom?) {
      if (picked == null ||
          (picked >= custom.fromUnixMs && picked < custom.toUnixMs)) {
        return;
      }
      _custom = null;
    }
    final spanMs = _span.duration.inMilliseconds;
    if (picked == null) {
      _follows = true;
    } else if (_follows && !_fitsLiveWindow(picked)) {
      _follows = false;
    }
    if (_follows) {
      _range = (fromUnixMs: _liveEnd - spanMs, toUnixMs: _liveEnd);
      return;
    }
    final inside = picked! >= _range.fromUnixMs && picked < _range.toUnixMs;
    if (inside && !recenter) return;
    final to = math.min(picked + spanMs ~/ 2, moment.toUnixMs);
    _range = (fromUnixMs: to - spanMs, toUnixMs: to);
  }

  @override
  void dispose() {
    session.removeListener(_onSession);
    moment.removeListener(_onMoment);
    moment.library.removeListener(notifyListeners);
    super.dispose();
  }
}
