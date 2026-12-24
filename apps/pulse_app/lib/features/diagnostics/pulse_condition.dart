import 'dart:math' as math;

import 'package:pulse_protocol/pulse_constants.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../application/metric_recording_controller.dart';
import '../../l10n/dates.dart';
import '../../l10n/l10n.dart';
import '../../ipc/pulse_ipc_client.dart';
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
  PulseCondition(this.measured, {DateTime? now}) : _now = now ?? DateTime.now();

  final PulseMeasurements measured;
  final DateTime _now;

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
              title: 'Asking the service how it is doing.',
              detail: 'This takes a moment.',
            )
          : (
              state: PulseStepState.broken,
              title: 'The service does not say how it is doing.',
              detail: error,
            );
    }
    if (service.stageEventLog == _stageFailed) {
      return (
        state: PulseStepState.broken,
        title: 'Pulse cannot read new events.',
        detail: 'The service could not start listening to the logs of Windows. '
            'Developer tools can start it again.',
      );
    }
    final problem = _connectionProblem(service) ?? _historyProblem;
    if (problem != null) {
      return (
        state: PulseStepState.impaired,
        title: 'Pulse works, but ${problem.what}.',
        detail: problem.why,
      );
    }
    return (
      state: PulseStepState.works,
      title: 'Pulse is working normally.',
      detail: service.liveSubscribed
          ? 'Every step from Windows to this window answers.'
          : measured.wantsLiveUpdates
              ? 'It listens to new events again as soon as the Timeline is '
                  'open.'
              : 'Live updates are off, so it does not listen to new events.',
    );
  }

  ({PulseStepState state, String title, String detail}) _whyNotConnected() {
    if (_ipc.state == IpcConnectionState.connecting) {
      return (
        state: PulseStepState.unknown,
        title: 'Pulse is connecting to its service.',
        detail: 'This takes a moment.',
      );
    }
    final (state, title, detail) = switch (measured.serviceState) {
      PulseServiceScmState.stopped => (
          PulseStepState.broken,
          'The Pulse service is stopped.',
          'Without it there are no events, no usage and no history. Start it '
              'below.',
        ),
      PulseServiceScmState.notInstalled => (
          PulseStepState.broken,
          'The Pulse service is not installed.',
          'Pulse cannot read anything from Windows without it.',
        ),
      PulseServiceScmState.startPending => (
          PulseStepState.unknown,
          'The Pulse service is starting.',
          'This window connects by itself as soon as it runs.',
        ),
      PulseServiceScmState.stopPending => (
          PulseStepState.unknown,
          'The Pulse service is stopping.',
          'Events, usage and history stop until it runs again.',
        ),
      PulseServiceScmState.running => (
          PulseStepState.broken,
          'The Pulse service does not answer.',
          'It runs, but this window cannot reach it. Connect again, or restart '
              'the service.',
        ),
      PulseServiceScmState.unknown || null => (
          PulseStepState.broken,
          'The Pulse service does not answer.',
          'Windows does not say whether it runs. Start it, or connect again.',
        ),
    };
    return (state: state, title: title, detail: detail);
  }

  /// PulseService numbers its stages 0 works, 1 waits, 2 failed.
  static const int _stageFailed = 2;

  ({String what, String why})? _connectionProblem(DiagnosticsSnapshot service) {
    final lost = service.liveEventsDropped;
    if (lost > 0) {
      return (
        what: lost == 1
            ? 'one event got lost on the way'
            : '${_count(lost)} events got lost on the way',
        why: 'This window did not take them fast enough. Refresh in the '
            'Timeline reads them again.',
      );
    }
    final waiting = service.liveQueueDepth;
    // Half full is where PulseService calls it pressure.
    if (service.liveQueueCapacity > 0 &&
        waiting > service.liveQueueCapacity / 2) {
      return (
        what: 'this window is behind',
        why: '${_count(waiting)} messages of the service wait for it.',
      );
    }
    return null;
  }

  ({String what, String why})? get _historyProblem {
    final recording = measured.recording;
    final problem = recording == null ? null : recordingProblemText(englishTexts, recording);
    return problem == null
        ? null
        : (what: 'the history has a problem', why: problem);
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
      role: 'Writes its event logs. Pulse only reads them.',
      state: _ofService(
        (service) => service.stageEventLog == _stageFailed
            ? PulseStepState.broken
            : _historyProblem != null
                ? PulseStepState.impaired
                : PulseStepState.works,
      ),
      number: _known(service, (s) => _count(s.liveEventsPushed)),
      unit: switch (service?.liveEventsPushed) {
        null => '',
        1 => 'event',
        _ => 'events',
      },
      caption: service == null || service.serviceStartUnixMs <= 0
          ? 'read since the service started'
          : 'read since ${_when(service.serviceStartUnixMs)}',
      facts: [
        (
          'Listening to',
          _known(
            service,
            (s) => switch (logs.length) {
              0 => 'Nothing right now',
              1 => '${logs.single} log',
              final count => '$count logs',
            },
          ),
        ),
        (
          'Last event',
          _known(
            service,
            (s) => s.lastLiveEventUnixMs > 0
                ? _when(s.lastLiveEventUnixMs)
                : 'None yet',
          ),
        ),
        ('Lost on the way', _known(service, (s) => _count(s.liveEventsDropped))),
        (
          'Usage is read',
          _known(
            service,
            (s) => switch (s.healthSampleRateHz) {
              <= 0 => 'Not right now',
              < 1 && final hz => 'Every ${(1 / hz).round()} seconds',
              _ => 'Every second',
            },
          ),
        ),
        if (measured.recordingNeedsUpdate)
          ('History', 'Needs a newer service')
        else if (recording != null)
          (
            'History',
            _historyProblem != null
                ? 'Has a problem'
                : recording.enabled
                    ? 'Is recorded'
                    : 'Off',
          ),
      ],
      details: [
        if (logs.length > 1) ('Logs', logs.join(', ')),
        if (service != null) ...[
          if (service.lastLiveEventTitle.isNotEmpty)
            ('Last event', service.lastLiveEventTitle),
          (
            'Had to start listening again',
            _times(service.liveSubscriberReconnects),
          ),
          (
            'Network use per app',
            networkError.isNotEmpty
                ? networkError
                : service.networkEtwRunning
                    ? 'Is read'
                    : 'Not read right now',
          ),
        ],
        if (recording != null) ...[
          ('History on this PC', formatBytesBinary(englishTexts, recording.fileBytes)),
          if (_historyProblem case final problem?) ...[
            (
              'Problem since ${_when(recording.problemSinceUnixMs)}',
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
      name: 'Pulse service',
      role: 'Turns events into sentences and measures usage.',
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
      caption: 'running without a break',
      facts: [
        (
          'Processor',
          _known(
            service,
            (s) => s.hasCpuPercent
                ? '${s.cpuPercent.toStringAsFixed(1)}%'
                : 'Being measured',
          ),
        ),
        ('Memory', _known(service, (s) => formatMemorySize(englishTexts, s.workingSetBytes))),
        ('Version', _known(service, (s) => s.serviceVersion)),
        (
          'Starts',
          _known(
            service,
            (s) => serviceStart(englishTexts, s.scmStartupType.toLowerCase()),
          ),
        ),
        (
          'Process',
          _known(service, (s) => '${s.servicePid}, ${s.threadCount} threads'),
        ),
      ],
      details: [
        if (service != null) ...[
          if (service.serviceStartUnixMs > 0)
            ('Started', _when(service.serviceStartUnixMs)),
          ('State in Windows', service.scmState),
          ('Runs as', service.runMode),
          ('Handles', _count(service.handleCount)),
          ('Windows of Pulse connected', _count(service.connectedClients)),
          ('Build', service.buildVersion),
          ('Commit', service.gitCommit),
          ('File', service.executablePath),
          if (service.hasPathsMatch)
            (
              'Is the installed one',
              service.pathsMatch ? 'Yes' : 'No: ${service.installPath}',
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
      name: 'Connection',
      role: 'Carries the answers to this window. Never leaves the PC.',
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
      caption: 'for a question and its answer',
      facts: [
        (
          'To the service',
          _known(service, (s) => _messages(s.ipcMessagesReceived)),
        ),
        (
          'To this window',
          _known(service, (s) => _messages(s.ipcMessagesSent)),
        ),
        ('Errors', _known(service, (s) => _count(s.ipcErrors))),
        ('Connected again', _times(_ipc.reconnectCount)),
        (
          'Protocol',
          'Version ${service?.protocolVersion ?? kProtocolVersion}',
        ),
      ],
      details: [
        if (_ipc.lastError.isNotEmpty)
          ('Last problem', PulseUserErrors.fromMessage(_ipc.lastError)(englishTexts)),
        if (average != null) ('Usual answer', '${average.toStringAsFixed(1)} ms'),
        if (measured.snapshotMs case final ms?)
          ('Answer with all of this', '${_milliseconds(ms)} ms'),
        if (service != null) ...[
          ('Data to the service', formatBytesBinary(englishTexts, service.ipcBytesReceived)),
          ('Data to this window', formatBytesBinary(englishTexts, service.ipcBytesSent)),
          if (service.hasIpcMessagesPerSec)
            (
              'Messages a second',
              service.ipcMessagesPerSec.toStringAsFixed(1),
            ),
          if (service.hasIpcBytesPerSec)
            (
              'Data a second',
              formatBytesBinary(englishTexts, service.ipcBytesPerSec.round()),
            ),
          (
            'Waiting for this window',
            '${_count(service.liveQueueDepth)} of at most '
                '${_count(service.liveQueueCapacity)}',
          ),
        ],
        (
          'Asked by this window',
          '${_count(_ipc.messagesSent)}, ${_count(_ipc.messagesFailed)} '
              'without an answer',
        ),
        ('Pipe', kPipeName),
        for (final event in measured.reconnects.reversed.take(_mostReconnects))
          ('Lost ${_when(event.unixMs)}', event.reason),
      ],
    );
  }

  static const int _mostReconnects = 6;

  PulseStep _windowStep() {
    final window = measured.window;
    final fps = window.fps;
    return PulseStep(
      id: PulseStepId.window,
      name: 'This window',
      role: 'Draws what you see.',
      state: PulseStepState.works,
      number: fps == null ? kUnavailableDash : _count(fps.round()),
      unit: fps == null ? '' : 'pictures a second',
      caption: fps == null
          ? 'not measured yet'
          : 'are possible, smooth is ${PulseLimits.fps.round()} or more',
      facts: [
        (
          'Memory',
          window.rssBytes == null
              ? kUnavailableDash
              : formatMemorySize(englishTexts, window.rssBytes!),
        ),
        ('One picture takes', _tenths(window.frameMs)),
        if (window.eventsReceived case final received?)
          ('Events received', _count(received)),
        if (window.eventsPerMinute case final perMinute?)
          ('Events in the last minute', _count(perMinute.round())),
        ('Version', kAppVersion),
      ],
      details: [
        ('Thinking about a picture', _tenths(window.buildMs)),
        ('Drawing it', _tenths(window.rasterMs)),
        (
          'Start',
          'Not measured. Pulse wants to be open within '
              '${PulseLimits.start.inSeconds} second.',
        ),
      ],
    );
  }

  // ─── The limits ───────────────────────────────────────────────────────────

  late final List<PulseLimit> limits = [
    _limit(
      name: 'Window memory',
      limit: 'Limit ${formatMemorySize(englishTexts, PulseLimits.windowBytes)}',
      measured: measured.window.rssBytes?.toDouble(),
      text: (bytes) => formatMemorySize(englishTexts, bytes.round()),
      fraction: (bytes) => bytes / PulseLimits.windowBytes,
      isExceeded: (bytes) => bytes >= PulseLimits.windowBytes,
    ),
    _limit(
      name: 'Service processor',
      limit: 'Should stay near zero',
      measured: _service?.hasCpuPercent ?? false ? _service!.cpuPercent : null,
      text: (percent) => '${percent.toStringAsFixed(1)}%',
      fraction: (percent) => percent / 100,
    ),
    _limit(
      name: 'Answer time',
      limit: 'Limit ${PulseLimits.answerMs} ms',
      measured: measured.isConnected ? _answerMs?.toDouble() : null,
      text: (ms) => '${_milliseconds(ms.round())} ms',
      fraction: (ms) => ms / PulseLimits.answerMs,
      isExceeded: (ms) => ms >= PulseLimits.answerMs,
    ),
    _limit(
      name: 'Drawing',
      limit: 'At least ${PulseLimits.fps.round()}',
      measured: measured.window.fps,
      text: (fps) => '${_count(fps.round())} a second',
      fraction: (fps) => fps / PulseLimits.fps,
      isExceeded: (fps) => fps < PulseLimits.fps,
    ),
  ];

  /// What [limits] say together.
  String get limitsSentence {
    final exceeded = limits.where((limit) => limit.isExceeded).length;
    if (limits.every((limit) => limit.fraction == null)) {
      return 'Not measured yet';
    }
    return switch (exceeded) {
      0 => 'Within its own limits',
      1 => 'Outside one of its limits',
      _ => 'Outside $exceeded of its limits',
    };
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

  static String _count(int value) => formatCount(
    englishTexts,
    true,
    math.max(0, value),
  );

  static String _messages(int count) =>
      '${_count(count)} ${count == 1 ? 'message' : 'messages'}';

  static String _times(int count) => switch (count) {
        <= 0 => 'Never',
        1 => 'Once',
        _ => '${_count(count)} times',
      };

  static String _milliseconds(int ms) => ms <= 0 ? '<1' : _count(ms);

  static String _tenths(double? ms) =>
      ms == null ? kUnavailableDash : '${ms.toStringAsFixed(1)} ms';

  /// `22:03` today, else `16 Dec 22:03`.
  String _when(int unixMs) {
    final time = DateTime.fromMillisecondsSinceEpoch(unixMs);
    return time.year == _now.year &&
            time.month == _now.month &&
            time.day == _now.day
        ? PulseFormatters.clockTime(time)
        : englishTexts.dateAndTime(time);
  }

  /// `9h 1m`, `3d 4h` or `40s`.
  static String _uptime(Duration time) {
    final days = time.inDays;
    final hours = time.inHours.remainder(Duration.hoursPerDay);
    final minutes = time.inMinutes.remainder(Duration.minutesPerHour);
    if (days > 0) return '${days}d ${hours}h';
    if (hours > 0) return '${hours}h ${minutes}m';
    if (minutes > 0) return '${minutes}m';
    return '${time.inSeconds}s';
  }
}
