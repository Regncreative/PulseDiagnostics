import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../features/explanations/explanation_translations.dart';
import '../features/history/metric_history_view.dart';
import '../features/history/moment_sentence.dart';
import '../features/history/recorded_apps.dart';
import '../ipc/pulse_ipc_client.dart';
import '../l10n/l10n.dart';
import '../logging/app_logger.dart';
import '../presentation/health/health_view_models.dart';
import '../presentation/health/resource_usage.dart';
import '../presentation/utils/pulse_user_errors.dart';
import 'metric_recording_controller.dart';
import 'timeline_library_controller.dart';

/// The moment the user looks at, shared by Timeline, System Health and the
/// time bar (ADR-018 B3): **now**, or a picked minute.
///
/// Holds the 24 hours around it as recorded by PulseService, the problems and
/// warnings Windows logged in them, and the apps of the minute.
class MomentController extends ChangeNotifier {
  MomentController({
    required this.ipc,
    required this.recording,
    required this.library,
    required this.logger,
    this.clock = DateTime.now,
  }) {
    _toUnixMs = _lastFullMinuteEnd;
    ipc.addListener(_onIpcChanged);
    recording.addListener(_onRecordingChanged);
    library.addListener(_onLibraryChanged);
  }

  /// What the time bar shows.
  static const int stripMs = 24 * 60 * kMsPerMinute;

  /// Loaded before the strip, for the charts of a moment at its start.
  static const int _leadMs = 60 * kMsPerMinute;

  /// Loaded after it, for a moment at the end of a strip in the past.
  static const int _tailMs = 60 * kMsPerMinute;

  /// PulseService writes a minute with its next sample, up to 10 s after it.
  static const int _writtenAfterMs = 15 * 1000;

  /// Quick moves along the bar ask for the apps only once they pause.
  static const Duration _pickPause = Duration(milliseconds: 150);

  final PulseIpcClient ipc;
  final MetricRecordingController recording;
  final TimelineLibraryController library;
  final AppLogger logger;

  /// The current time; tests set their own.
  final DateTime Function() clock;

  HealthPanelKind _resource = HealthPanelKind.cpu;
  int? _pickedUnixMs;
  TimelineEvent? _openEvent;

  /// End of the strip while it does not follow the clock.
  int? _fixedEndUnixMs;
  late int _toUnixMs;
  MetricHistory? _history;
  List<TimelineEvent> _problems = const [];
  List<TimelineEvent> _shownProblems = const [];
  int? _appsUnixMs;
  List<AppUsage>? _apps;
  LocalText? _error;
  bool _visible = false;
  Timer? _minuteTimer;
  Timer? _pickTimer;
  int _loadSerial = 0;
  int _appsSerial = 0;
  int _knownDeletions = 0;
  bool _knownEnabled = false;
  IpcConnectionState _lastState = IpcConnectionState.disconnected;

  /// The resource that charts, time bar and lists show.
  HealthPanelKind get resource => _resource;

  /// Start of the picked minute, or null for now.
  int? get pickedUnixMs => _pickedUnixMs;
  bool get isNow => _pickedUnixMs == null;

  /// The event that was picked rather than a minute; the Timeline shows it
  /// opened.
  TimelineEvent? get openEvent => _openEvent;

  /// Whether the 24 hours end now, although a moment in them may be picked.
  bool get followsClock => _fixedEndUnixMs == null;

  /// Whether PulseService can tell about the past at all.
  bool get isAvailable =>
      ipc.status.state == IpcConnectionState.connected &&
      !recording.serviceTooOld;

  int get fromUnixMs => _toUnixMs - stripMs;
  int get toUnixMs => _toUnixMs;

  /// One point a minute from an hour before [fromUnixMs] to an hour after
  /// [toUnixMs], as far as that has passed. Null until loaded.
  MetricHistory? get history => _history;

  /// Warnings, errors and critical events of the 24 hours, newest first,
  /// without the types the user hid.
  List<TimelineEvent> get problems => _shownProblems;

  /// The minute whose apps the lists show: the picked one, or the last
  /// recorded one. Null when nothing is recorded.
  int? get appsUnixMs => _pickedUnixMs ?? _history?.points.lastOrNull?.startUnixMs;

  /// Apps of [appsUnixMs]; null while they load or when it was not recorded.
  List<AppUsage>? get apps => _appsUnixMs == appsUnixMs ? _apps : null;

  /// Totals of [appsUnixMs], or null when it was not recorded.
  MetricPoint? get point => switch ((_history, appsUnixMs)) {
        (final history?, final time?) => recordedPointAt(history, time),
        _ => null,
      };

  /// Why the 24 hours could not be loaded, in words for the user.
  LocalText? get error => _error;

  /// The picked moment in a sentence, or null for now or before loading.
  MomentSentence? sentence(
    PulseLocalizations texts,
    ExplanationTranslations explanations,
  ) =>
      switch ((_history, _pickedUnixMs)) {
        (final history?, final picked?) => MomentSentence.of(
            texts,
            explanations,
            unixMs: picked,
            now: clock(),
            history: history,
            events: problems,
            apps: apps ?? const [],
          ),
        _ => null,
      };

  void selectResource(HealthPanelKind kind) {
    if (_resource == kind) return;
    _resource = kind;
    notifyListeners();
  }

  /// Picks the minute that contains [unixMs]. A minute outside the 24 hours
  /// moves them.
  void pick(int unixMs) => _pick(unixMs, null);

  /// Opens [event] and picks its minute.
  void openEventAt(TimelineEvent event) => _pick(event.timestampUnixMs, event);

  void closeEvent() {
    if (_openEvent == null) return;
    _openEvent = null;
    notifyListeners();
  }

  void _pick(int unixMs, TimelineEvent? event) {
    final minute = _minuteOf(unixMs);
    if (minute >= _lastFullMinuteEnd || !isAvailable) {
      // Of this minute nothing is recorded yet.
      if (!isNow || _fixedEndUnixMs != null) backToNow();
      if (event == _openEvent) return;
      _openEvent = event;
      notifyListeners();
      return;
    }
    if (minute == _pickedUnixMs && event == _openEvent) return;
    _openEvent = event;
    if (minute == _pickedUnixMs) {
      notifyListeners();
      return;
    }
    _pickedUnixMs = minute;
    if (minute < fromUnixMs || minute >= toUnixMs) {
      _moveStrip(math.min(minute + stripMs ~/ 2, _lastFullMinuteEnd));
    } else {
      _pickTimer?.cancel();
      _pickTimer = Timer(_pickPause, () => unawaited(_loadApps()));
    }
    notifyListeners();
  }

  void backToNow() {
    if (isNow && _fixedEndUnixMs == null) return;
    _pickTimer?.cancel();
    _pickedUnixMs = null;
    _openEvent = null;
    if (_fixedEndUnixMs != null) {
      _fixedEndUnixMs = null;
      _moveStrip(null);
    } else {
      unawaited(_loadApps());
    }
    notifyListeners();
  }

  /// Moves the picked moment by [minutes]; past the last recorded minute it
  /// is now again.
  void step(int minutes) {
    final picked = _pickedUnixMs;
    if (picked == null) {
      if (minutes < 0) pick(toUnixMs + minutes * kMsPerMinute);
      return;
    }
    pick(picked + minutes * kMsPerMinute);
  }

  /// The nearest problem before or after the picked moment, or null.
  TimelineEvent? problemBefore() {
    final picked = _pickedUnixMs ?? toUnixMs;
    return problems
        .where((e) => _minuteOf(e.timestampUnixMs) < picked)
        .firstOrNull;
  }

  TimelineEvent? problemAfter() {
    final picked = _pickedUnixMs;
    if (picked == null) return null;
    return problems
        .where((e) => _minuteOf(e.timestampUnixMs) > picked)
        .lastOrNull;
  }

  void goToPreviousProblem() {
    if (problemBefore() case final event?) openEventAt(event);
  }

  /// The next problem; after the last one it is now again.
  void goToNextProblem() {
    if (problemAfter() case final event?) {
      openEventAt(event);
    } else {
      backToNow();
    }
  }

  /// Called by the shell when a page with the time bar shows or hides.
  void setPageVisible(bool visible) {
    if (_visible == visible) return;
    _visible = visible;
    _minuteTimer?.cancel();
    if (visible) {
      unawaited(refresh());
      _scheduleNextMinute();
    }
  }

  /// Loads the 24 hours anew.
  Future<void> refresh() async {
    if (!isAvailable) {
      // The window of the Timeline still moves on with the clock.
      final now = _lastFullMinuteEnd;
      if (_fixedEndUnixMs == null && _toUnixMs != now) {
        _toUnixMs = now;
        notifyListeners();
      }
      return;
    }
    final serial = ++_loadSerial;
    final to = _fixedEndUnixMs ?? _lastFullMinuteEnd;
    final historyTo = math.min(to + _tailMs, _lastFullMinuteEnd);
    final before = _history;
    // When the PC was off or asleep can only have changed if minutes are
    // missing since the last time: while it slept nothing was loaded.
    final samePower = before != null &&
        historyTo >= before.toUnixMs &&
        historyTo - before.toUnixMs <= 2 * kMsPerMinute;
    final from = to - stripMs;
    final end = DateTime.fromMillisecondsSinceEpoch(to);
    try {
      final (history, problems) = await (
        ipc.getMetricHistory(
          from: DateTime.fromMillisecondsSinceEpoch(from - _leadMs),
          to: DateTime.fromMillisecondsSinceEpoch(historyTo),
          maxPoints: (_leadMs + stripMs + _tailMs) ~/ kMsPerMinute,
          includePowerPeriods: !samePower,
        ),
        ipc.getTimelineRange(
          from: DateTime.fromMillisecondsSinceEpoch(from),
          to: end,
          problemsOnly: true,
        ),
      ).wait;
      if (serial != _loadSerial) return;
      if (samePower) history.powerPeriods = before.powerPeriods;
      _toUnixMs = to;
      _history = history;
      _setProblems(problems.events);
      _error = null;
      notifyListeners();
      await _loadApps();
    } on ParallelWaitError catch (e) {
      if (serial != _loadSerial) return;
      final errors = e.errors as (AsyncError?, AsyncError?);
      final cause = (errors.$1 ?? errors.$2)!.error;
      _error = PulseUserErrors.fromObject(cause);
      logger.warn('Moment', 'Loading 24 hours failed: $cause');
      notifyListeners();
    }
  }

  Future<void> _loadApps() async {
    final serial = ++_appsSerial;
    final time = appsUnixMs;
    final total = point;
    if (time == null || total == null) return;
    if (time == _appsUnixMs && _apps != null) return;
    try {
      final minute = await ipc.getMinuteApps(
        DateTime.fromMillisecondsSinceEpoch(time),
      );
      if (serial != _appsSerial) return;
      _appsUnixMs = time;
      _apps = recordedApps(minute, total);
      notifyListeners();
    } catch (e) {
      if (serial != _appsSerial) return;
      logger.warn('Moment', 'Loading the apps of a minute failed: $e');
    }
  }

  void _moveStrip(int? fixedEnd) {
    _fixedEndUnixMs = fixedEnd;
    _toUnixMs = fixedEnd ?? _lastFullMinuteEnd;
    _history = null;
    _setProblems(const []);
    unawaited(refresh());
  }

  void _setProblems(List<TimelineEvent> events) {
    _problems = events;
    _shownProblems = [
      for (final event in events)
        if (!library.isHiddenType(event)) event,
    ];
  }

  void _onLibraryChanged() {
    final before = _shownProblems.length;
    _setProblems(_problems);
    if (_shownProblems.length != before) notifyListeners();
  }

  int get _lastFullMinuteEnd => _minuteOf(clock().millisecondsSinceEpoch);

  static int _minuteOf(int unixMs) => unixMs - unixMs % kMsPerMinute;

  void _scheduleNextMinute() {
    final now = clock().millisecondsSinceEpoch;
    final next = _minuteOf(now - _writtenAfterMs) +
        kMsPerMinute +
        _writtenAfterMs;
    _minuteTimer = Timer(Duration(milliseconds: next - now), () {
      // Nobody sees a hidden window, for example in the tray.
      final state = WidgetsBinding.instance.lifecycleState;
      if (state != AppLifecycleState.hidden &&
          state != AppLifecycleState.paused) {
        unawaited(refresh());
      }
      _scheduleNextMinute();
    });
  }

  void _onIpcChanged() {
    final state = ipc.status.state;
    if (state == _lastState) return;
    _lastState = state;
    if (state == IpcConnectionState.connected && _visible) {
      unawaited(refresh());
    }
  }

  void _onRecordingChanged() {
    final enabled = recording.recording?.enabled ?? false;
    final deleted = recording.historyDeletions != _knownDeletions;
    if (!deleted && enabled == _knownEnabled) return;
    _knownDeletions = recording.historyDeletions;
    _knownEnabled = enabled;
    if (deleted) {
      _history = null;
      _apps = null;
      _appsUnixMs = null;
    }
    notifyListeners();
    if (_visible) unawaited(refresh());
  }

  @override
  void dispose() {
    _minuteTimer?.cancel();
    _pickTimer?.cancel();
    ipc.removeListener(_onIpcChanged);
    recording.removeListener(_onRecordingChanged);
    library.removeListener(_onLibraryChanged);
    super.dispose();
  }
}
