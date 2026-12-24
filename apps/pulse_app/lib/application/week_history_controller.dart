import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../features/history/history_week.dart';
import '../features/history/metric_history_view.dart';
import '../ipc/pulse_ipc_client.dart';
import '../l10n/l10n.dart';
import '../logging/app_logger.dart';
import '../presentation/utils/pulse_user_errors.dart';
import 'metric_recording_controller.dart';
import 'timeline_library_controller.dart';

/// Loads the recorded week for the History page (ADR-018 B3) while that page
/// is open.
class WeekHistoryController extends ChangeNotifier {
  WeekHistoryController({
    required this.ipc,
    required this.recording,
    required this.library,
    required this.logger,
    this.clock = DateTime.now,
  }) {
    recording.addListener(_onRecordingChanged);
    library.addListener(_onLibraryChanged);
    ipc.addListener(_onIpcChanged);
    _knownDeletions = recording.historyDeletions;
  }

  /// PulseService keeps this many days.
  static const int dayCount = 7;

  /// The most points PulseService sends at once: seven days of minutes.
  static const int _maxPoints = dayCount * 24 * 60;

  /// Only the last minutes of today change.
  static const Duration _refreshInterval = Duration(minutes: 5);

  final PulseIpcClient ipc;
  final MetricRecordingController recording;
  final TimelineLibraryController library;
  final AppLogger logger;
  final DateTime Function() clock;

  MetricHistory? _history;
  List<({DateTime date, List<TimelineEvent> events, bool isComplete})>
      _loadedDays = const [];
  HistoryWeek? _week;
  bool _loading = false;
  LocalText? _error;
  int _serial = 0;
  int _knownDeletions = 0;
  bool _visible = false;
  Timer? _timer;
  DateTime? _openDay;
  bool _openDayChosen = false;

  /// Null until loaded.
  HistoryWeek? get week => _week;
  bool get loading => _loading;

  /// Why loading failed, in words for the user.
  LocalText? get error => _error;

  /// The day that shows its events; today until the user picks another.
  DateTime? get openDay =>
      _openDayChosen ? _openDay : _week?.days.firstOrNull?.date;

  void toggleDay(DateTime date) {
    _openDay = openDay == date ? null : date;
    _openDayChosen = true;
    notifyListeners();
  }

  /// Called by the shell when the History page shows or hides.
  void setPageVisible(bool visible) {
    if (_visible == visible) return;
    _visible = visible;
    _timer?.cancel();
    if (!visible) return;
    unawaited(load());
    _timer = Timer.periodic(_refreshInterval, (_) => unawaited(load()));
  }

  Future<void> load() async {
    if (ipc.status.state != IpcConnectionState.connected ||
        recording.serviceTooOld) {
      return;
    }
    final serial = ++_serial;
    _loading = true;
    notifyListeners();
    final now = clock();
    final dates = [
      for (var ago = 0; ago < dayCount; ago++)
        DateTime(now.year, now.month, now.day - ago),
    ];
    final minute = now.millisecondsSinceEpoch;
    final end = DateTime.fromMillisecondsSinceEpoch(
      minute - minute % kMsPerMinute,
    );
    try {
      final (history, days) = await (
        ipc.getMetricHistory(
          from: dates.last,
          to: end,
          maxPoints: _maxPoints,
          includePowerPeriods: true,
        ),
        _loadProblems(dates, now),
      ).wait;
      if (serial != _serial) return;
      _history = history;
      _loadedDays = days;
      _error = null;
      _buildWeek();
    } on ParallelWaitError catch (e) {
      if (serial != _serial) return;
      final errors = e.errors as (AsyncError?, AsyncError?);
      final cause = (errors.$1 ?? errors.$2)!.error;
      logger.warn('WeekHistory', 'Loading the week failed: $cause');
      _error = PulseUserErrors.fromObject(cause);
    }
    _loading = false;
    notifyListeners();
  }

  /// The warnings and problems of each day. One request for the whole week is
  /// usually enough; days are asked for alone when it was not.
  Future<List<({DateTime date, List<TimelineEvent> events, bool isComplete})>>
      _loadProblems(List<DateTime> dates, DateTime now) async {
    final all = await ipc.getTimelineRange(
      from: dates.last,
      to: now,
      problemsOnly: true,
    );
    final days =
        <({DateTime date, List<TimelineEvent> events, bool isComplete})>[];
    for (final date in dates) {
      final end = DateTime(date.year, date.month, date.day + 1);
      final day = all.truncated
          ? await ipc.getTimelineRange(from: date, to: end, problemsOnly: true)
          : null;
      days.add((
        date: date,
        events: day?.events ??
            [
              for (final event in all.events)
                if (event.timestampUnixMs >= date.millisecondsSinceEpoch &&
                    event.timestampUnixMs < end.millisecondsSinceEpoch)
                  event,
            ],
        isComplete: !(day?.truncated ?? false),
      ));
    }
    return days;
  }

  void _buildWeek() {
    final history = _history;
    if (history == null) return;
    _week = HistoryWeek([
      for (final day in _loadedDays)
        HistoryDay(
          date: day.date,
          history: _slice(
            history,
            day.date.millisecondsSinceEpoch,
            DateTime(day.date.year, day.date.month, day.date.day + 1)
                .millisecondsSinceEpoch,
          ),
          events: [
            for (final event in day.events)
              if (!library.isHiddenType(event)) event,
          ],
          isComplete: day.isComplete,
        ),
    ]);
  }

  static MetricHistory _slice(MetricHistory week, int fromMs, int toMs) =>
      MetricHistory(
        fromUnixMs: fromMs,
        toUnixMs: toMs,
        minutesPerPoint: week.minutesPerPoint,
        points: [
          for (final point in week.points)
            if (point.startUnixMs >= fromMs && point.startUnixMs < toMs) point,
        ],
        powerPeriods: [
          for (final period in week.powerPeriods)
            if (period.startUnixMs < toMs && period.endUnixMs > fromMs) period,
        ],
        oldestUnixMs: week.oldestUnixMs,
        highestDisk: week.highestDisk,
        highestNetwork: week.highestNetwork,
        installedMemory: week.installedMemory,
      );

  void _onLibraryChanged() {
    _buildWeek();
    notifyListeners();
  }

  void _onRecordingChanged() {
    if (recording.historyDeletions != _knownDeletions) {
      _knownDeletions = recording.historyDeletions;
      _history = null;
      _week = null;
      if (_visible) unawaited(load());
    }
    notifyListeners();
  }

  IpcConnectionState _lastState = IpcConnectionState.disconnected;

  void _onIpcChanged() {
    final state = ipc.status.state;
    if (state == _lastState) return;
    _lastState = state;
    if (state == IpcConnectionState.connected && _visible) unawaited(load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    recording.removeListener(_onRecordingChanged);
    library.removeListener(_onLibraryChanged);
    ipc.removeListener(_onIpcChanged);
    super.dispose();
  }
}
