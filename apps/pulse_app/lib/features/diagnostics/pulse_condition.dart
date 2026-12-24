import 'dart:math' as math;

import 'package:pulse_protocol/pulse_constants.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../application/metric_recording_controller.dart';
import '../../ipc/pulse_ipc_client.dart';
import '../../l10n/dates.dart';
import '../../l10n/l10n.dart';
import '../../l10n/numbers.dart';
import '../../platform/pulse_service_scm.dart';
import '../../presentation/health/health_view_models.dart';
import '../../presentation/utils/pulse_formatters.dart';
import '../../presentation/utils/pulse_user_errors.dart';
import '../inventory/inventory_words.dart';
import 'pulse_measurements.dart';

/// What Pulse wants to stay within (AGENTS.md, architecture doc 01).
abstract final class PulseLimits {
  static const int windowBytes = 150 * 1024 * 1024;
  static const int answerMs = 50;
  static const double fps = 60;
  static const Duration start = Duration(seconds: 1);
}

/// The way of an event from Windows to the eyes of the user.
enum PulseStepId { windows, service, connection, window }

/// How a step does, the best first.
enum PulseStepState {
  works,

  /// Works, but something about it is missing or late.
  impaired,

  /// Nothing gets past it.
  broken,

  /// Not known, because it was not asked yet or a step before it is broken.
  unknown,
}

/// One step with the number that says most about it.
class PulseStep {
  const PulseStep({
    required this.id,
    required this.name,
    required this.role,
    required this.state,
    required this.number,
    this.unit = '',
    required this.caption,
    required this.facts,
    this.details = const [],
  });

  final PulseStepId id;
  final String name;

  /// What it does, in one sentence.
  final String role;
  final PulseStepState state;

  /// [kUnavailableDash] while it is not known.
  final String number;
  final String unit;
  final String caption;

  /// What everyone may want to know.
  final List<(String name, String value)> facts;

  /// The rest, for a bug report or a developer.
  final List<(String name, String value)> details;
}

/// One value Pulse wants to keep low, or high.
class PulseLimit {
  const PulseLimit({
    required this.name,
    required this.value,
    required this.limit,
    required this.fraction,
    this.isExceeded = false,
  });

  final String name;

  /// [kUnavailableDash] while it is not measured.
  final String value;
  final String limit;

  /// Of the bar, 0 to 1; null while it is not measured.
  final double? fraction;
  final bool isExceeded;
}

/// [PulseMeasurements] in words: whether Pulse works, and what does not.
class PulseCondition {
  PulseCondition(
    this.texts,
    this.measured, {
    DateTime? now,
    this.lastEventTitle,
  }) : _now = now ?? DateTime.now();

  final PulseLocalizations texts;
  final PulseMeasurements measured;
  final DateTime _now;

  /// The last live event in the language of [texts], where it is known. The
  /// service only has its English title.
  final String? lastEventTitle;

  DiagnosticsSnapshot? get _service => measured.service;
  IpcStatus get _ipc => measured.ipc;

  late final ({PulseStepState state, String title, String detail}) summary =
      _summary();

  late final List<PulseStep> steps = [
    _windowsStep(),
    _serviceStep(),
    _connectionStep(),
    _windowStep(),
  ];

  // ─── The sentence ─────────────────────────────────────────────────────────

  ({PulseStepState state, String title, String detail}) _summary() {
    if (!measured.isConnected) return _whyNotConnected();
    final service = _service;
    if (service == null) {
      final error = measured.serviceError;
      return error == null
          ? (
              state: PulseStepState.unknown,
              title: texts.conditionAsking,
              detail: texts.conditionMoment,
            )
          : (
              state: PulseStepState.broken,
              title: texts.conditionSilent,
              detail: error(texts),
            );
    }
    if (service.stageEventLog == _stageFailed) {
      return (
        state: PulseStepState.broken,
        title: texts.conditionCannotRead,
        detail: texts.conditionCannotReadNote,
      );
    }
    final problem = _connectionProblem(service) ?? _historyProblem;
    if (problem != null) {
      return (
        state: PulseStepState.impaired,
        title: problem.title,
        detail: problem.why,
      );
    }
    return (
      state: PulseStepState.works,
      title: texts.conditionNormal,
      detail: service.liveSubscribed
          ? texts.conditionNormalNote
          : measured.wantsLiveUpdates
              ? texts.conditionResting
              : texts.conditionLiveOff,
    );
  }

  ({PulseStepState state, String title, String detail}) _whyNotConnected() {
    if (_ipc.state == IpcConnectionState.connecting) {
      return (
        state: PulseStepState.unknown,
        title: texts.conditionConnecting,
        detail: texts.conditionMoment,
      );
    }
    final (state, title, detail) = switch (measured.serviceState) {
      PulseServiceScmState.stopped => (
          PulseStepState.broken,
          texts.conditionStopped,
          texts.conditionStoppedNote,
        ),
      PulseServiceScmState.notInstalled => (
          PulseStepState.broken,
          texts.conditionNotInstalled,
          texts.conditionNotInstalledNote,
        ),
      PulseServiceScmState.startPending => (
          PulseStepState.unknown,
          texts.conditionStarting,
          texts.conditionStartingNote,
        ),
      PulseServiceScmState.stopPending => (
          PulseStepState.unknown,
          texts.conditionStopping,
          texts.conditionStoppingNote,
        ),
      PulseServiceScmState.running => (
          PulseStepState.broken,
          texts.conditionNoAnswer,
          texts.conditionNoAnswerRuns,
        ),
      PulseServiceScmState.unknown || null => (
          PulseStepState.broken,
          texts.conditionNoAnswer,
          texts.conditionNoAnswerUnknown,
        ),
    };
    return (state: state, title: title, detail: detail);
  }

  /// PulseService numbers its stages 0 works, 1 waits, 2 failed.
  static const int _stageFailed = 2;

  ({String title, String why})? _connectionProblem(
    DiagnosticsSnapshot service,
  ) {
    final lost = service.liveEventsDropped;
    if (lost > 0) {
      return (
        title: texts.conditionLost(lost, _count(lost)),
        why: texts.conditionLostNote,
      );
    }
    final waiting = service.liveQueueDepth;
    // Half full is where PulseService calls it pressure.
    if (service.liveQueueCapacity > 0 &&
        waiting > service.liveQueueCapacity / 2) {
      return (
        title: texts.conditionBehind,
        why: texts.conditionBehindNote(_count(waiting)),
      );
    }
    return null;
  }

  ({String title, String why})? get _historyProblem {
    final recording = measured.recording;
    final problem =
        recording == null ? null : recordingProblemText(texts, recording);
    return problem == null
        ? null
        : (title: texts.conditionHistory, why: problem);
  }

  // ─── The steps ────────────────────────────────────────────────────────────

  /// Of a step that only the service knows about.
  PulseStepState _ofService(PulseStepState Function(DiagnosticsSnapshot service) state) {
    final service = _service;
    return !measured.isConnected || service == null
        ? PulseStepState.unknown
        : state(service);
  }

  PulseStep _windowsStep() {
    final service = _service;
    final recording = measured.recording;
    final logs = service == null || service.liveChannel.isEmpty
        ? const <String>[]
        : service.liveChannel.split(',');
    final networkError = service?.networkEtwLastError ?? '';
    return PulseStep(
      id: PulseStepId.windows,
      name: 'Windows',
      role: texts.chainWindowsRole,
      state: _ofService(
        (service) => service.stageEventLog == _stageFailed
            ? PulseStepState.broken
            : _historyProblem != null
                ? PulseStepState.impaired
                : PulseStepState.works,
      ),
      number: _known(service, (s) => _count(s.liveEventsPushed)),
      unit: service == null
          ? ''
          : texts.chainEventsUnit(service.liveEventsPushed),
      caption: service == null || service.serviceStartUnixMs <= 0
          ? texts.chainReadSinceStart
          : texts.chainReadSince(_when(service.serviceStartUnixMs)),
      facts: [
        (
          texts.chainListening,
          _known(
            service,
            (s) => switch (logs.length) {
              0 => texts.chainListeningNothing,
              1 => texts.chainListeningLog(logs.single),
              final count => texts.chainListeningLogs(count),
            },
          ),
        ),
        (
          texts.chainLastEvent,
          _known(
            service,
            (s) => s.lastLiveEventUnixMs > 0
                ? _when(s.lastLiveEventUnixMs)
                : texts.chainNoEventYet,
          ),
        ),
        (texts.chainLost, _known(service, (s) => _count(s.liveEventsDropped))),
        (
          texts.chainUsageRead,
          _known(
            service,
            (s) => switch (s.healthSampleRateHz) {
              <= 0 => texts.chainNotNow,
              < 1 && final hz => texts.chainEverySeconds((1 / hz).round()),
              _ => texts.chainEverySecond,
            },
          ),
        ),
        if (measured.recordingNeedsUpdate)
          (texts.pageHistory, texts.chainHistoryOldService)
        else if (recording != null)
          (
            texts.pageHistory,
            _historyProblem != null
                ? texts.chainHistoryProblem
                : recording.enabled
                    ? texts.chainHistoryRecorded
                    : texts.gapOff,
          ),
      ],
      details: [
        if (logs.length > 1) (texts.chainLogs, logs.join(', ')),
        if (service != null) ...[
          if (service.lastLiveEventTitle.isNotEmpty)
            (
              texts.chainLastEvent,
              lastEventTitle ?? service.lastLiveEventTitle,
            ),
          (
            texts.chainListenedAgain,
            _times(service.liveSubscriberReconnects),
          ),
          (
            texts.chainNetworkPerApp,
            networkError.isNotEmpty
                ? networkError
                : service.networkEtwRunning
                    ? texts.chainIsRead
                    : texts.chainIsNotRead,
          ),
        ],
        if (recording != null) ...[
          (
            texts.chainHistorySize,
            formatBytesBinary(texts, recording.fileBytes),
          ),
          if (_historyProblem case final problem?) ...[
            (
              texts.chainProblemSince(_when(recording.problemSinceUnixMs)),
              [
                problem.why,
                if (recording.problemDetail.isNotEmpty) recording.problemDetail,
              ].join(' '),
            ),
          ],
        ],
      ],
    );
  }

  PulseStep _serviceStep() {
    final service = _service;
    return PulseStep(
      id: PulseStepId.service,
      name: texts.chainService,
      role: texts.chainServiceRole,
      state: switch (measured.serviceState) {
        PulseServiceScmState.stopped ||
        PulseServiceScmState.notInstalled when !measured.isConnected =>
          PulseStepState.broken,
        _ => _ofService((_) => PulseStepState.works),
      },
      number: _known(
        service,
        (s) => _uptime(Duration(milliseconds: s.serviceUptimeMs)),
      ),
      caption: texts.chainServiceUptime,
      facts: [
        (
          texts.partProcessor,
          _known(
            service,
            (s) => s.hasCpuPercent
                ? texts.asPercent(s.cpuPercent, 1)
                : texts.chainMeasuring,
          ),
        ),
        (
          texts.partMemory,
          _known(service, (s) => formatMemorySize(texts, s.workingSetBytes)),
        ),
        (texts.factVersion, _known(service, (s) => s.serviceVersion)),
        (
          texts.factStarts,
          _known(
            service,
            (s) => serviceStart(texts, s.scmStartupType.toLowerCase()),
          ),
        ),
        (
          texts.columnProcess,
          _known(
            service,
            (s) => texts.chainProcessValue('${s.servicePid}', s.threadCount),
          ),
        ),
      ],
      details: [
        if (service != null) ...[
          if (service.serviceStartUnixMs > 0)
            (texts.chainStarted, _when(service.serviceStartUnixMs)),
          (texts.chainWindowsState, _windowsState(service.scmState)),
          (texts.chainRunMode, _runMode(service.runMode)),
          (texts.processHandles, _count(service.handleCount)),
          (texts.chainWindowsConnected, _count(service.connectedClients)),
          (texts.chainBuild, service.buildVersion),
          (texts.chainCommit, service.gitCommit),
          (texts.factFile, service.executablePath),
          if (service.hasPathsMatch)
            (
              texts.chainInstalledOne,
              service.pathsMatch
                  ? texts.valueYes
                  : texts.chainInstalledElsewhere(service.installPath),
            ),
          ('SHA-256', service.binarySha256),
        ],
      ],
    );
  }

  int? get _answerMs => _ipc.lastPingLatencyMs ?? measured.snapshotMs;

  PulseStep _connectionStep() {
    final service = _service;
    final answerMs = measured.isConnected ? _answerMs : null;
    final average = _ipc.avgPingLatencyMs;
    return PulseStep(
      id: PulseStepId.connection,
      name: texts.factConnection,
      role: texts.chainConnectionRole,
      state: switch (_ipc.state) {
        IpcConnectionState.connected => _ofService(
            (service) => _connectionProblem(service) == null
                ? PulseStepState.works
                : PulseStepState.impaired,
          ),
        IpcConnectionState.connecting => PulseStepState.unknown,
        IpcConnectionState.disconnected ||
        IpcConnectionState.error =>
          PulseStepState.broken,
      },
      number: answerMs == null ? kUnavailableDash : _milliseconds(answerMs),
      unit: answerMs == null ? '' : 'ms',
      caption: texts.chainAnswerTime,
      facts: [
        (
          texts.chainToService,
          _known(service, (s) => _messages(s.ipcMessagesReceived)),
        ),
        (
          texts.chainToWindow,
          _known(service, (s) => _messages(s.ipcMessagesSent)),
        ),
        (texts.detailsErrors, _known(service, (s) => _count(s.ipcErrors))),
        (texts.chainConnectedAgain, _times(_ipc.reconnectCount)),
        (
          texts.chainProtocol,
          texts.inventoryVersion(
            '${service?.protocolVersion ?? kProtocolVersion}',
          ),
        ),
      ],
      details: [
        if (_ipc.lastError.isNotEmpty)
          (
            texts.chainLastProblem,
            PulseUserErrors.fromMessage(_ipc.lastError)(texts),
          ),
        if (average != null) (texts.chainUsualAnswer, _tenths(average)),
        if (measured.snapshotMs case final ms?)
          (texts.chainFullAnswer, texts.chainMilliseconds(_milliseconds(ms))),
        if (service != null) ...[
          (
            texts.chainDataToService,
            formatBytesBinary(texts, service.ipcBytesReceived),
          ),
          (
            texts.chainDataToWindow,
            formatBytesBinary(texts, service.ipcBytesSent),
          ),
          if (service.hasIpcMessagesPerSec)
            (
              texts.chainMessagesPerSecond,
              texts.decimal(service.ipcMessagesPerSec, 1),
            ),
          if (service.hasIpcBytesPerSec)
            (
              texts.chainDataPerSecond,
              formatBytesBinary(texts, service.ipcBytesPerSec.round()),
            ),
          (
            texts.chainWaiting,
            texts.chainWaitingValue(
              _count(service.liveQueueDepth),
              _count(service.liveQueueCapacity),
            ),
          ),
        ],
        (
          texts.chainAsked,
          texts.chainAskedValue(
            _count(_ipc.messagesSent),
            _count(_ipc.messagesFailed),
          ),
        ),
        (texts.chainPipe, kPipeName),
        for (final event in measured.reconnects.reversed.take(_mostReconnects))
          (texts.chainLostAt(_when(event.unixMs)), _lostReason(event.reason)),
      ],
    );
  }

  static const int _mostReconnects = 6;

  PulseStep _windowStep() {
    final window = measured.window;
    final fps = window.fps;
    return PulseStep(
      id: PulseStepId.window,
      name: texts.chainWindow,
      role: texts.chainWindowRole,
      state: PulseStepState.works,
      number: fps == null ? kUnavailableDash : _count(fps.round()),
      unit: fps == null ? '' : texts.chainPicturesUnit,
      caption: fps == null
          ? texts.chainNotMeasuredYet
          : texts.chainSmooth('${PulseLimits.fps.round()}'),
      facts: [
        (
          texts.partMemory,
          window.rssBytes == null
              ? kUnavailableDash
              : formatMemorySize(texts, window.rssBytes!),
        ),
        (texts.chainPictureTime, _tenths(window.frameMs)),
        if (window.eventsReceived case final received?)
          (texts.chainEventsReceived, _count(received)),
        if (window.eventsPerMinute case final perMinute?)
          (texts.chainEventsLastMinute, _count(perMinute.round())),
        (texts.factVersion, kAppVersion),
      ],
      details: [
        (texts.chainPictureThinking, _tenths(window.buildMs)),
        (texts.chainPictureDrawing, _tenths(window.rasterMs)),
        (
          texts.chainOpening,
          texts.chainOpeningNote(PulseLimits.start.inSeconds),
        ),
      ],
    );
  }

  // ─── The limits ───────────────────────────────────────────────────────────

  late final List<PulseLimit> limits = [
    _limit(
      name: texts.limitWindowMemory,
      limit: texts.limitAt(
        formatMemorySize(texts, PulseLimits.windowBytes),
      ),
      measured: measured.window.rssBytes?.toDouble(),
      text: (bytes) => formatMemorySize(texts, bytes.round()),
      fraction: (bytes) => bytes / PulseLimits.windowBytes,
      isExceeded: (bytes) => bytes >= PulseLimits.windowBytes,
    ),
    _limit(
      name: texts.limitServiceProcessor,
      limit: texts.limitNearZero,
      measured: _service?.hasCpuPercent ?? false ? _service!.cpuPercent : null,
      text: (percent) => texts.asPercent(percent, 1),
      fraction: (percent) => percent / 100,
    ),
    _limit(
      name: texts.limitAnswerTime,
      limit: texts.limitAt(
        texts.chainMilliseconds('${PulseLimits.answerMs}'),
      ),
      measured: measured.isConnected ? _answerMs?.toDouble() : null,
      text: (ms) => texts.chainMilliseconds(_milliseconds(ms.round())),
      fraction: (ms) => ms / PulseLimits.answerMs,
      isExceeded: (ms) => ms >= PulseLimits.answerMs,
    ),
    _limit(
      name: texts.limitDrawing,
      limit: texts.limitAtLeast('${PulseLimits.fps.round()}'),
      measured: measured.window.fps,
      text: (fps) => texts.limitPictures(_count(fps.round())),
      fraction: (fps) => fps / PulseLimits.fps,
      isExceeded: (fps) => fps < PulseLimits.fps,
    ),
  ];

  /// What [limits] say together.
  String get limitsSentence {
    final exceeded = limits.where((limit) => limit.isExceeded).length;
    if (limits.every((limit) => limit.fraction == null)) {
      return texts.limitsUnknown;
    }
    return exceeded == 0 ? texts.limitsKept : texts.limitsPassed(exceeded);
  }

  static PulseLimit _limit({
    required String name,
    required String limit,
    required double? measured,
    required String Function(double value) text,
    required double Function(double value) fraction,
    bool Function(double value)? isExceeded,
  }) =>
      PulseLimit(
        name: name,
        limit: limit,
        value: measured == null ? kUnavailableDash : text(measured),
        fraction: measured == null ? null : fraction(measured).clamp(0, 1),
        isExceeded: measured != null && (isExceeded?.call(measured) ?? false),
      );

  // ─── Words ────────────────────────────────────────────────────────────────

  String _known(
    DiagnosticsSnapshot? service,
    String Function(DiagnosticsSnapshot service) text,
  ) =>
      service == null ? kUnavailableDash : orDash(text(service));

  String _count(int value) => texts.grouped(math.max(0, value));

  String _messages(int count) => texts.chainMessages(count, _count(count));

  String _times(int count) =>
      texts.chainTimes(math.max(0, count), _count(count));

  String _milliseconds(int ms) => ms <= 0 ? '<1' : _count(ms);

  String _tenths(double? ms) => ms == null
      ? kUnavailableDash
      : texts.chainMilliseconds(texts.decimal(ms, 1));

  /// PulseService says how Windows sees it in these words.
  String _windowsState(String state) => switch (state) {
        'Running' => texts.stateRunning,
        'Stopped' => texts.stateStopped,
        'Paused' => texts.statePaused,
        'StartPending' || 'ContinuePending' => texts.stateStarting,
        'StopPending' => texts.stateStopping,
        'PausePending' => texts.statePausing,
        'Unknown' => texts.valueUnknown,
        _ => state,
      };

  String _runMode(String mode) => switch (mode) {
        // Not translated: what the service sends
        'Windows Service' => texts.chainRunModeService,
        'Console' => texts.chainRunModeConsole,
        _ => mode,
      };

  String _lostReason(String reason) => switch (reason) {
        IpcReconnectEvent.afterError => texts.chainRecovered,
        IpcReconnectEvent.afterDisconnect => texts.chainReconnected,
        _ => PulseUserErrors.fromMessage(reason)(texts),
      };

  /// `22:03` today, else `16 Dec 22:03`.
  String _when(int unixMs) {
    final time = DateTime.fromMillisecondsSinceEpoch(unixMs);
    return time.year == _now.year &&
            time.month == _now.month &&
            time.day == _now.day
        ? PulseFormatters.clockTime(time)
        : texts.dateAndTime(time);
  }

  /// `9h 1m`, `3d 4h` or `40s`.
  String _uptime(Duration time) {
    final days = time.inDays;
    final hours = time.inHours.remainder(Duration.hoursPerDay);
    final minutes = time.inMinutes.remainder(Duration.minutesPerHour);
    if (days > 0) return texts.chainUptimeDays(days, hours);
    if (hours > 0) return texts.uptimeHours(hours, minutes);
    if (minutes > 0) return texts.uptimeMinutes(minutes);
    return texts.chainUptimeSeconds(time.inSeconds);
  }
}
