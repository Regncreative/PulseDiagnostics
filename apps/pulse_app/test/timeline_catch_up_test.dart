import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/connection_controller.dart';
import 'package:pulse/application/evtx_import_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/timeline_library_controller.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/features/timeline/widgets/timeline_event_details.dart';
import 'package:pulse/features/timeline/widgets/timeline_missed_range_row.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/presentation/timeline/timeline_page.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/history_providers.dart';

/// Events logged before the test starts: older than any moment the test
/// stops live monitoring, so a snapshot that reaches them covers a gap.
final _longAgo = DateTime.now().subtract(const Duration(hours: 1));

/// Longer than a new row waits before it fades in.
const _rowEntrance = Duration(seconds: 1);

/// Newest first, as PulseService orders a snapshot.
int _newestFirst(TimelineEvent a, TimelineEvent b) {
  final byTime = b.timestampUnixMs.compareTo(a.timestampUnixMs);
  return byTime != 0 ? byTime : b.recordId.compareTo(a.recordId);
}

/// Windows and PulseService as the app sees them. Windows keeps logging; the
/// service pushes an event live only between StartLiveMonitoring and
/// StopLiveMonitoring (EvtSubscribeToFutureEvents sends nothing older), and a
/// snapshot reads the newest events of the logs, as EvtQuery does.
class _FakeEventLog extends NoHistoryIpc {
  _FakeEventLog({int oldEvents = 1}) {
    for (var i = 0; i < oldEvents; i++) {
      logLongAgo('old-$i', minutesAfter: i);
    }
  }

  final _live = StreamController<TimelineEvent>.broadcast(sync: true);
  final List<TimelineEvent> _log = [];
  int _lastRecordId = 0;
  int _lastLoggedUnixMs = 0;
  final requests = <String>[];
  bool live = false;
  bool startFails = false;
  bool snapshotFails = false;

  /// Whether the service is older than GetTimelineSnapshot.singleChannel. It
  /// ignores that field, as it does every field it does not know.
  bool isOlderService = false;

  /// How many events fit into one answer. PulseService leaves out the oldest
  /// ones and lowers [TimelineSnapshot.requestedLimit] to what it sends.
  int eventsPerAnswer = 500;

  /// Answers the next snapshot request late when set.
  Completer<void>? snapshotGate;

  /// Runs once, after the service has read the next snapshot and before its
  /// answer is back.
  void Function()? afterSnapshotRead;

  @override
  Stream<TimelineEvent> get liveEvents => _live.stream;

  void connect() => debugSetStatusForTest(
        const IpcStatus(state: IpcConnectionState.connected),
      );

  void disconnect() {
    live = false;
    debugSetStatusForTest(
      const IpcStatus(state: IpcConnectionState.disconnected),
    );
  }

  /// An event Windows logged before the test started.
  void logLongAgo(String id, {int minutesAfter = 0, String channel = 'System'}) {
    _log.add(
      TimelineEvent(
        eventId: id,
        title: 'Old event ${id.substring(id.indexOf('-') + 1)}',
        channel: channel,
        recordId: ++_lastRecordId,
        timestampUnixMs: _longAgo
            .add(Duration(minutes: minutesAfter))
            .millisecondsSinceEpoch,
      ),
    );
  }

  /// Windows logs an event now. Each one a millisecond after the last, so the
  /// expected order does not depend on how fast the test runs.
  void log(String id, {String channel = 'System'}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    _lastLoggedUnixMs = now > _lastLoggedUnixMs ? now : _lastLoggedUnixMs + 1;
    final event = TimelineEvent(
      eventId: id,
      title: 'Event $id',
      channel: channel,
      recordId: ++_lastRecordId,
      timestampUnixMs: _lastLoggedUnixMs,
    );
    _log.add(event);
    if (live) _live.add(event);
  }

  /// For one log, its newest events. For 'System' without [singleChannel],
  /// which stands for every log Pulse follows, what CollectLatestMulti returns:
  /// the newest events of each, at most a fair share of [limit] (16 or more),
  /// then the newest [limit].
  @override
  Future<TimelineSnapshot> getTimelineSnapshot({
    int limit = 100,
    String channel = 'System',
    bool singleChannel = false,
  }) async {
    requests.add(singleChannel ? 'snapshot $channel' : 'snapshot');
    final one = channel != 'System' || (singleChannel && !isOlderService);
    final gate = snapshotGate;
    snapshotGate = null;
    await gate?.future;
    if (snapshotFails) throw TimeoutException('GetTimelineSnapshot');
    final channels = one ? {channel} : _log.map((e) => e.channel).toSet();
    final perChannel = (limit / channels.length).ceil().clamp(16, limit);
    final events = [
      for (final name in channels)
        ...(_log.where((e) => e.channel == name).toList()..sort(_newestFirst))
            .take(perChannel),
    ]..sort(_newestFirst);
    final afterRead = afterSnapshotRead;
    afterSnapshotRead = null;
    afterRead?.call();
    final sent = events.take(limit).take(eventsPerAnswer).toList();
    return TimelineSnapshot(
      events: sent,
      channel: channels.join(','),
      requestedLimit: sent.length < events.length ? sent.length : limit,
    );
  }

  @override
  Future<void> startLiveMonitoring({String channel = 'System'}) async {
    requests.add('start');
    if (startFails) throw StateError('StartLiveMonitoring refused');
    live = true;
  }

  @override
  Future<void> stopLiveMonitoring() async {
    requests.add('stop');
    live = false;
  }
}

List<String> _ids(TimelineSessionController session) =>
    session.events.map((e) => e.eventId).toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeEventLog service;
  late SettingsController settings;
  late TimelineSessionController session;

  void createSession({int oldEvents = 1}) {
    service = _FakeEventLog(oldEvents: oldEvents);
    session = TimelineSessionController(
      ipc: service,
      settings: settings,
      logger: AppLogger(),
    );
  }

  Future<void> start({int oldEvents = 1}) async {
    createSession(oldEvents: oldEvents);
    session.attach();
    service.connect();
    await pumpEventQueue();
    expect(service.live, isTrue);
  }

  /// Another page is open while [whileAway] runs.
  Future<void> leaveAndReturn(void Function() whileAway) async {
    await session.setPageVisible(false);
    await pumpEventQueue();
    expect(service.live, isFalse, reason: 'live rests on other pages');
    whileAway();
    await session.setPageVisible(true);
    await pumpEventQueue();
  }

  /// [oldSystem] old events in System and [oldApplication] in Application, then
  /// [away] new ones in each of [busyLogs] while another page is open, with the ids
  /// `<log>-<number>`. A catch-up reads the newest 250 of a log: 500 events,
  /// shared between two. [quietLog] is one more log, with one old event.
  Future<void> startWithBusyLogs(
    Map<String, String> busyLogs, {
    int away = 260,
    int oldSystem = 5,
    int oldApplication = 5,
    String? quietLog,
  }) async {
    await settings.setStartupSnapshotSize(20);
    await start(oldEvents: oldSystem);
    for (var i = 0; i < oldApplication; i++) {
      service.logLongAgo('old-app-$i', minutesAfter: i, channel: 'Application');
    }
    if (quietLog != null) service.logLongAgo('old-quiet', channel: quietLog);
    await session.reloadSnapshot();
    await leaveAndReturn(() {
      for (var i = 0; i < away; i++) {
        for (final MapEntry(key: log, value: id) in busyLogs.entries) {
          service.log('$id-$i', channel: log);
        }
      }
    });
    service.requests.clear();
  }

  Future<void> startWithBusyApplicationLog({
    int away = 260,
    int oldApplication = 5,
  }) =>
      startWithBusyLogs(
        {'Application': 'app'},
        away: away,
        oldApplication: oldApplication,
      );

  Future<void> startWithBusySystemLog({int away = 260}) =>
      startWithBusyLogs({'System': 'sys'}, away: away);

  Future<void> pumpTimeline(WidgetTester tester, {double height = 1000}) async {
    tester.view.physicalSize = Size(1400, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final logger = AppLogger();
    await settings.completeWelcome();
    final library = TimelineLibraryController(logger: logger);
    await library.load();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PulseIpcClient>.value(value: service),
          ChangeNotifierProvider.value(
            value: ConnectionController(ipc: service, logger: logger),
          ),
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: session),
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider.value(
            value: EvtxImportController(logger: logger),
          ),
          ...historyProviders(
            ipc: service,
            session: session,
            library: library,
            // The events of these tests span more than a day.
            onWindow: (window) => window.setCustomRange(
              _longAgo.subtract(const Duration(days: 1)),
              DateTime.now().add(const Duration(days: 1)),
            ),
          ),
        ],
        child: MaterialApp(
          theme: PulseTheme.dark(),
          home: const Scaffold(body: TimelinePage(title: 'Timeline')),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = SettingsController(logger: AppLogger());
    await settings.load();
  });

  tearDown(() => session.dispose());

  test('events logged while another page was open show on return', () async {
    await start();
    service.log('before');

    await leaveAndReturn(() {
      service
        ..log('away-1')
        ..log('away-2');
    });
    service.log('after');

    expect(_ids(session), ['after', 'away-2', 'away-1', 'before', 'old-0']);
    expect(session.missedRanges, isEmpty);
  });

  test('the events stay on screen while the missed ones load', () async {
    await start();
    await session.setPageVisible(false);
    await pumpEventQueue();
    service.log('away');

    final gate = service.snapshotGate = Completer<void>();
    unawaited(session.setPageVisible(true));
    await pumpEventQueue();
    expect(service.requests.last, 'snapshot');
    expect(session.loadingSnapshot, isFalse);
    expect(_ids(session), ['old-0']);

    gate.complete();
    await pumpEventQueue();
    expect(_ids(session), ['away', 'old-0']);
  });

  test('live starts before the snapshot, so nothing falls between them',
      () async {
    await start();
    await session.setPageVisible(false);
    await pumpEventQueue();
    service.log('away');

    final gate = service.snapshotGate = Completer<void>();
    unawaited(session.setPageVisible(true));
    await pumpEventQueue();
    // Logged after live started and before the snapshot is answered: it comes
    // live and is in the snapshot too, and shows once.
    service.log('while loading');
    gate.complete();
    await pumpEventQueue();

    expect(service.requests, ['start', 'snapshot', 'stop', 'start', 'snapshot']);
    expect(_ids(session), ['while loading', 'away', 'old-0']);
  });

  test('the list keeps at most Max stored events, newest first', () async {
    await settings.setMaxStoredEvents(50);
    await start(oldEvents: 50);

    await leaveAndReturn(() {
      for (var i = 0; i < 5; i++) {
        service.log('away-$i');
      }
    });

    expect(session.events, hasLength(50));
    expect(_ids(session).take(6), [
      'away-4', 'away-3', 'away-2', 'away-1', 'away-0', 'old-49', //
    ]);
  });

  test('while scrolled down, the missed events count as new', () async {
    await start();
    session.setStickToTop(false);

    await leaveAndReturn(() {
      service
        ..log('away-1')
        ..log('away-2');
    });

    expect(session.pendingNewCount, 2);
  });

  test('a catch-up reads more than the startup snapshot', () async {
    await settings.setStartupSnapshotSize(20);
    await start();

    await leaveAndReturn(() {
      for (var i = 0; i < 100; i++) {
        service.log('away-$i');
      }
    });

    expect(_ids(session), [for (var i = 99; i >= 0; i--) 'away-$i', 'old-0']);
    expect(session.missedRanges, isEmpty);
  });

  test('a catch-up adds what was missed, not older events', () async {
    await settings.setStartupSnapshotSize(20);
    await start(oldEvents: 60);
    session.setStickToTop(false);

    await leaveAndReturn(() => service.log('away'));

    expect(_ids(session), [
      'away', for (var i = 59; i >= 40; i--) 'old-$i', //
    ]);
    expect(session.pendingNewCount, 1);
  });

  test('more missed events than one snapshot holds are not hidden', () async {
    await settings.setMaxStoredEvents(2000);
    await start();

    await leaveAndReturn(() {
      for (var i = 0; i < 510; i++) {
        service.log('away-$i');
      }
    });

    expect(_ids(session).first, 'away-509');
    expect(_ids(session), contains('away-10'));
    expect(_ids(session), isNot(contains('away-9')));
    final missed = session.missedRanges.single;
    expect(missed.toUnixMs, session.events[499].timestampUnixMs);
    expect(missed.fromUnixMs, lessThan(missed.toUnixMs));
  });

  test('a busy log is checked on its own', () async {
    // The service shares a snapshot between logs, so a quiet log's old events
    // do not prove that a busy one was read far enough back.
    await startWithBusyApplicationLog();

    expect(_ids(session), containsAll(['app-259', 'app-10', 'old-4']));
    expect(_ids(session), isNot(contains('app-9')));
    final missed = session.missedRanges.single;
    expect(missed.log, 'Application');
    expect(
      missed.toUnixMs,
      session.events.firstWhere((e) => e.eventId == 'app-10').timestampUnixMs,
    );
  });

  test('loading the missed events reads the log that was cut off, alone',
      () async {
    await startWithBusyApplicationLog();
    final before = _ids(session);

    expect(await session.loadMissedEvents(), isTrue);

    expect(service.requests, ['snapshot Application']);
    expect(session.missedRanges, isEmpty);
    expect(session.loadingMissedEvents, isFalse);
    expect(_ids(session), containsAll([...before, 'app-9', 'app-0']));
    expect(_ids(session).toSet(), hasLength(session.events.length));
    expect(session.events, List.of(session.events)..sort(_newestFirst));
    expect(session.pendingNewCount, 0);
  });

  test('loading the missed events closes a gap in the System log', () async {
    await startWithBusySystemLog();
    expect(session.missedRanges.single.log, 'System');
    expect(_ids(session), isNot(contains('sys-9')));

    expect(await session.loadMissedEvents(), isTrue);

    expect(service.requests, ['snapshot System']);
    expect(session.missedRanges, isEmpty);
    expect(_ids(session), containsAll(['sys-259', 'sys-9', 'sys-0', 'old-4']));
    expect(session.events, List.of(session.events)..sort(_newestFirst));
  });

  test('a gap in System larger than one read stays, with what is left of it',
      () async {
    await settings.setMaxStoredEvents(2000);
    await startWithBusySystemLog(away: 600);

    expect(await session.loadMissedEvents(), isFalse);

    // The newest 500 of the 600.
    expect(_ids(session), contains('sys-100'));
    expect(_ids(session), isNot(contains('sys-99')));
    expect(session.missedRanges.single.log, 'System');
    expect(
      session.missedRanges.single.toUnixMs,
      session.events.firstWhere((e) => e.eventId == 'sys-100').timestampUnixMs,
    );
  });

  test('each log that was cut off is read alone, System too', () async {
    // A third of a snapshot for each log: 167 events.
    await startWithBusyLogs(
      {'System': 'sys', 'Application': 'app'},
      away: 200,
      quietLog: 'Setup',
    );
    expect(session.missedRanges, hasLength(2));

    expect(await session.loadMissedEvents(), isTrue);

    expect(
      service.requests,
      unorderedEquals(['snapshot System', 'snapshot Application']),
    );
    expect(session.missedRanges, isEmpty);
    expect(_ids(session), containsAll(['sys-0', 'app-0']));
  });

  group('with a PulseService that cannot read System alone', () {
    test('a gap in System stays', () async {
      await startWithBusySystemLog();
      service.isOlderService = true;
      final before = session.missedRanges.single;

      // Its answer has fewer events than asked for. Of System alone that would
      // mean the whole log, but it holds only a share of every log.
      expect(await session.loadMissedEvents(), isFalse);

      expect(service.requests, ['snapshot System']);
      final missed = session.missedRanges.single;
      expect(missed.log, 'System');
      expect(missed.fromUnixMs, before.fromUnixMs);
      expect(missed.toUnixMs, before.toUnixMs);
      expect(_ids(session), isNot(contains('sys-9')));
    });

    test('a gap in another log still closes', () async {
      await startWithBusyApplicationLog();
      service.isOlderService = true;

      expect(await session.loadMissedEvents(), isTrue);

      expect(session.missedRanges, isEmpty);
      expect(_ids(session), contains('app-0'));
    });
  });

  test('loading the missed events adds no older ones of that log', () async {
    // The log alone reaches back past the gap, to events the Timeline did not
    // load at the start.
    await startWithBusyApplicationLog(oldApplication: 40);
    final before = _ids(session);
    expect(before, isNot(contains('old-app-0')));

    expect(await session.loadMissedEvents(), isTrue);

    expect(
      _ids(session).toSet().difference(before.toSet()),
      {for (var i = 0; i < 10; i++) 'app-$i'},
    );
  });

  test('loading the missed events of System adds no older ones', () async {
    await startWithBusyLogs({'System': 'sys'}, oldSystem: 40);
    final before = _ids(session);
    expect(before, isNot(contains('old-0')));

    expect(await session.loadMissedEvents(), isTrue);

    expect(service.requests, ['snapshot System']);
    expect(
      _ids(session).toSet().difference(before.toSet()),
      {for (var i = 0; i < 10; i++) 'sys-$i'},
    );
  });

  test('loading the missed events keeps the events of other logs', () async {
    await startWithBusyApplicationLog(oldApplication: 40);
    final others = [
      for (final event in session.events)
        if (event.channel != 'Application') event.eventId,
    ];
    expect(others, isNotEmpty);
    // Room for the 10 that are missing, and no more.
    await settings.setMaxStoredEvents(session.events.length + 10);

    expect(await session.loadMissedEvents(), isTrue);

    expect(_ids(session), containsAll([...others, 'app-0']));
  });

  test('reading every log for the missed events adds no older ones', () async {
    await settings.setStartupSnapshotSize(20);
    await start(oldEvents: 60);
    service.snapshotFails = true;
    await leaveAndReturn(() => service.log('away'));
    service.snapshotFails = false;
    final before = _ids(session);
    service.requests.clear();

    expect(await session.loadMissedEvents(), isTrue);

    expect(service.requests, ['snapshot']);
    expect(_ids(session), ['away', ...before]);
  });

  test('a gap too large for one read stays, with what is left of it',
      () async {
    await settings.setMaxStoredEvents(2000);
    await startWithBusyApplicationLog(away: 600);

    expect(await session.loadMissedEvents(), isFalse);

    // The newest 500 of the 600.
    expect(_ids(session), contains('app-100'));
    expect(_ids(session), isNot(contains('app-99')));
    expect(
      session.missedRanges.single.toUnixMs,
      session.events.firstWhere((e) => e.eventId == 'app-100').timestampUnixMs,
    );
  });

  test('an answer cut short by its size does not pass for the whole log',
      () async {
    await startWithBusyApplicationLog();
    service.eventsPerAnswer = 255;

    expect(await session.loadMissedEvents(), isFalse);

    // The newest 255 of the 260: fewer than asked for, but not all there is.
    expect(_ids(session), contains('app-5'));
    expect(_ids(session), isNot(contains('app-4')));
    expect(session.missedRanges.single.log, 'Application');
    expect(
      session.missedRanges.single.toUnixMs,
      session.events.firstWhere((e) => e.eventId == 'app-5').timestampUnixMs,
    );

    service.eventsPerAnswer = 500;
    expect(await session.loadMissedEvents(), isTrue);
    expect(_ids(session), contains('app-0'));
  });

  test('a catch-up cut short by its size says what may be missing', () async {
    await start();
    service.eventsPerAnswer = 30;

    await leaveAndReturn(() {
      for (var i = 0; i < 40; i++) {
        service.log('away-$i');
      }
    });

    expect(_ids(session), contains('away-10'));
    expect(_ids(session), isNot(contains('away-9')));
    expect(
      session.missedRanges.single.toUnixMs,
      session.events.firstWhere((e) => e.eventId == 'away-10').timestampUnixMs,
    );
  });

  test('a failed load keeps the gap and says so', () async {
    await startWithBusyApplicationLog();
    final before = _ids(session);
    service.snapshotFails = true;

    await expectLater(session.loadMissedEvents(), throwsA(isA<TimeoutException>()));

    expect(session.missedRanges, hasLength(1));
    expect(session.loadingMissedEvents, isFalse);
    expect(_ids(session), before);
  });

  test('what a failed catch-up missed can be loaded', () async {
    await start();
    service.snapshotFails = true;
    await leaveAndReturn(() => service.log('away'));
    service.snapshotFails = false;

    expect(await session.loadMissedEvents(), isTrue);
    expect(_ids(session), ['away', 'old-0']);
    expect(session.missedRanges, isEmpty);
  });

  test('clearing the Timeline while missed events load keeps it clear',
      () async {
    await startWithBusyApplicationLog();
    final gate = service.snapshotGate = Completer<void>();
    final load = session.loadMissedEvents();
    await session.clearTimeline();
    gate.complete();
    await load;
    expect(session.events, isEmpty);
  });

  test('the next catch-up closes the gap a failed one left', () async {
    await start();
    service.snapshotFails = true;
    await leaveAndReturn(() => service.log('away-1'));
    expect(session.missedRanges, hasLength(1));
    service.snapshotFails = false;

    await leaveAndReturn(() => service.log('away-2'));

    expect(_ids(session), ['away-2', 'away-1', 'old-0']);
    expect(session.missedRanges, isEmpty);
  });

  test('a reload that does not cover the gap does not hide it', () async {
    await startWithBusyApplicationLog();
    await session.reloadSnapshot();
    // A new list with the 16 newest of Application, and older System events:
    // more is missing now than before.
    expect(_ids(session), containsAll(['app-244', 'old-4']));
    expect(_ids(session), isNot(contains('app-243')));
    expect(
      session.missedRanges.single.toUnixMs,
      session.events.firstWhere((e) => e.eventId == 'app-244').timestampUnixMs,
    );
  });

  test('a reload that covers the gap closes it', () async {
    await start();
    service.snapshotFails = true;
    await leaveAndReturn(() => service.log('away'));
    service.snapshotFails = false;
    expect(session.missedRanges, hasLength(1));

    await session.reloadSnapshot();
    expect(_ids(session), ['away', 'old-0']);
    expect(session.missedRanges, isEmpty);
  });

  test('a list that ends above the gap has none', () async {
    await settings.setStartupSnapshotSize(20);
    await settings.setMaxStoredEvents(2000);
    await start();
    await leaveAndReturn(() {
      for (var i = 0; i < 510; i++) {
        service.log('away-$i');
      }
    });
    expect(session.missedRanges, hasLength(1));

    await session.reloadSnapshot();
    expect(_ids(session).last, 'away-490');
    expect(session.missedRanges, isEmpty);
  });

  test('a snapshot that reaches back before the gap misses nothing',
      () async {
    await start(oldEvents: 5);
    for (var i = 0; i < 5; i++) {
      service.logLongAgo('old-app-$i', minutesAfter: i, channel: 'Application');
    }
    await session.reloadSnapshot();

    await leaveAndReturn(() {
      for (var i = 0; i < 18; i++) {
        service.log('app-$i', channel: 'Application');
      }
    });

    expect(session.events, hasLength(28));
    expect(session.missedRanges, isEmpty);
  });

  test('a failed catch-up says what may be missing', () async {
    await start();
    service.snapshotFails = true;

    await leaveAndReturn(() => service.log('away'));

    expect(session.loadError, isNull);
    expect(_ids(session), ['old-0']);
    expect(session.missedRanges, hasLength(1));
    // Live works: what happens from now on shows.
    service.log('after');
    expect(_ids(session), ['after', 'old-0']);
  });

  test('when live does not start, the next return loads what came since',
      () async {
    await start();
    service.startFails = true;

    await leaveAndReturn(() => service.log('away-1'));
    expect(service.live, isFalse);
    expect(_ids(session), ['away-1', 'old-0']);

    await session.setPageVisible(false);
    service.log('away-2');
    service.startFails = false;
    await session.setPageVisible(true);
    await pumpEventQueue();

    expect(service.live, isTrue);
    expect(_ids(session), ['away-2', 'away-1', 'old-0']);
  });

  test('with notifications on, live never stopped: nothing to load',
      () async {
    await settings.setSystemNotifications(true);
    await start();

    await session.setPageVisible(false);
    await pumpEventQueue();
    service.log('away');
    await session.setPageVisible(true);
    await pumpEventQueue();

    expect(service.requests, ['start', 'snapshot']);
    expect(_ids(session), ['away', 'old-0']);
  });

  test('with Live Monitoring turned off, nothing loads on its own', () async {
    await start();
    await settings.setLiveMonitoringEnabled(false);
    await session.applyLiveMonitoringPreference();
    await session.setPageVisible(false);
    service.log('away');

    await session.setPageVisible(true);
    await pumpEventQueue();

    expect(service.requests, ['start', 'snapshot', 'stop']);
    expect(_ids(session), ['old-0']);
  });

  test('a snapshot loaded on another page is caught up on return', () async {
    // PulseService restarted while another page was open: the new
    // connection loads a snapshot, and live rests until the Timeline is back.
    createSession();
    await session.setPageVisible(false);
    session.attach();
    service.connect();
    await pumpEventQueue();
    expect(service.requests, ['snapshot']);
    service.log('away');

    await session.setPageVisible(true);
    await pumpEventQueue();

    expect(_ids(session), ['away', 'old-0']);
  });

  group('while the first snapshot loads', () {
    /// Connects, and runs [afterRead] once the service has read the snapshot:
    /// what Windows logs from then on is not in it.
    Future<void> connectAnd(void Function() afterRead) async {
      service.afterSnapshotRead = afterRead;
      session.attach();
      service.connect();
      await pumpEventQueue();
    }

    test('events logged at start-up show, once and newest first', () async {
      createSession();
      final gate = service.snapshotGate = Completer<void>();
      session.attach();
      service.connect();
      await pumpEventQueue();
      expect(session.loadingSnapshot, isTrue);
      // Comes live and is in the snapshot too.
      service
        ..log('before the read')
        ..afterSnapshotRead = () => service
          ..log('after the read-1')
          ..log('after the read-2');
      gate.complete();
      await pumpEventQueue();
      service.log('later');

      expect(_ids(session), [
        'later', 'after the read-2', 'after the read-1', 'before the read',
        'old-0', //
      ]);
      expect(service.requests, ['start', 'snapshot']);
      expect(session.missedRanges, isEmpty);
    });

    test('events logged during a reconnect show', () async {
      await start();
      service.disconnect();
      await pumpEventQueue();
      service.log('offline');

      await connectAnd(() => service.log('reconnecting'));

      expect(_ids(session), ['reconnecting', 'offline', 'old-0']);
      expect(session.missedRanges, isEmpty);
    });

    test('a refresh keeps what comes live meanwhile', () async {
      await start();
      service.afterSnapshotRead = () => service.log('refreshing');

      await session.reloadSnapshot();

      expect(_ids(session), ['refreshing', 'old-0']);
      expect(service.requests, ['start', 'snapshot', 'snapshot']);
    });

    test('the list keeps at most Max stored events', () async {
      await settings.setMaxStoredEvents(50);
      createSession(oldEvents: 50);

      await connectAnd(() => service
        ..log('new-1')
        ..log('new-2'));

      expect(session.events, hasLength(50));
      expect(_ids(session).take(3), ['new-2', 'new-1', 'old-49']);
      expect(_ids(session).last, 'old-2');
    });

    test('with Live Monitoring turned off, only the snapshot loads', () async {
      await settings.setLiveMonitoringEnabled(false);
      createSession();

      await connectAnd(() {});

      expect(service.requests, ['snapshot']);
      expect(session.liveActive, isFalse);
      expect(_ids(session), ['old-0']);
    });

    test('when live does not start, the next return loads what came since',
        () async {
      createSession();
      service.startFails = true;
      await connectAnd(() => service.log('missed'));

      expect(service.requests, ['start', 'snapshot']);
      expect(session.loadError, isNull);
      expect(_ids(session), ['old-0']);

      service.startFails = false;
      await leaveAndReturn(() {});
      expect(_ids(session), ['missed', 'old-0']);
    });

    test('when it fails, Retry loads everything', () async {
      createSession();
      service.snapshotFails = true;
      session.attach();
      service.connect();
      await pumpEventQueue();
      expect(session.loadError, isNotNull);
      expect(session.loadingSnapshot, isFalse);
      service
        ..log('failed')
        ..snapshotFails = false
        ..afterSnapshotRead = () => service.log('retrying');

      await session.reloadSnapshot();

      expect(session.loadError, isNull);
      expect(_ids(session), ['retrying', 'failed', 'old-0']);
      expect(service.requests, ['start', 'snapshot', 'snapshot']);
    });

    test('leaving the page and coming back misses nothing', () async {
      createSession();

      await connectAnd(() {
        unawaited(session.setPageVisible(false));
        expect(service.live, isFalse);
        service.log('away');
        unawaited(session.setPageVisible(true));
      });

      expect(service.live, isTrue);
      expect(_ids(session), ['away', 'old-0']);
      expect(session.missedRanges, isEmpty);
    });
  });

  testWidgets('the Timeline keeps its place and selection while catching up',
      (tester) async {
    createSession(oldEvents: 40);
    session.attach();
    service.connect();
    await pumpTimeline(tester);

    await tester.tap(find.text('Old event 39'));
    await tester.pumpAndSettle();
    final list = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    list.position.jumpTo(300);
    await tester.pumpAndSettle();

    await session.setPageVisible(false);
    await tester.pump();
    service
      ..log('away-1')
      ..log('away-2');
    final gate = service.snapshotGate = Completer<void>();
    unawaited(session.setPageVisible(true));
    await tester.pump();

    // Loading: the events stay where they were, not a loading placeholder.
    expect(list.position.pixels, 300);

    gate.complete();
    await tester.pumpAndSettle();

    expect(_ids(session).take(2), ['away-2', 'away-1']);
    expect(list.position.pixels, 300);
    expect(find.text('2 new events'), findsOneWidget);
    list.position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TimelineEventDetails>(find.byType(TimelineEventDetails))
          .event
          .eventId,
      'old-39',
    );
  });

  group('the row where events may be missing', () {
    final row = find.byType(TimelineMissedRangeRow);

    double top(WidgetTester tester, Finder finder) =>
        tester.getTopLeft(finder).dy;

    /// The row is below [above] and above [below].
    void expectRowBetween(WidgetTester tester, String above, String below) {
      expect(row, findsOneWidget);
      expect(top(tester, row), greaterThan(top(tester, find.text(above))));
      expect(top(tester, row), lessThan(top(tester, find.text(below))));
    }

    /// Outside the fake clock of testWidgets, which pumpEventQueue needs.
    Future<void> pumpWithGap(
      WidgetTester tester, {
      Future<void> Function()? startSession,
    }) async {
      await tester.runAsync(startSession ?? startWithBusyApplicationLog);
      // Tall enough to build every row.
      await pumpTimeline(tester, height: 40000);
    }

    testWidgets('sits where the gap is, also after new events',
        (tester) async {
      await pumpWithGap(tester);
      expectRowBetween(tester, 'Event app-10', 'Old event 4');
      expect(find.textContaining('may be missing'), findsOneWidget);
      expect(find.textContaining('the Application log'), findsOneWidget);

      service
        ..log('new-1')
        ..log('new-2', channel: 'Application');
      await tester.pumpAndSettle();
      expect(top(tester, find.text('Event new-2')),
          lessThan(top(tester, find.text('Event app-259'))));
      expectRowBetween(tester, 'Event app-10', 'Old event 4');
    });

    testWidgets('keeps its place while searching', (tester) async {
      await pumpWithGap(tester);
      await tester.tap(find.byTooltip('Search events'));
      await tester.pumpAndSettle();

      Future<void> search(String text) async {
        await tester.enterText(find.byType(TextField).first, text);
        await tester.pumpAndSettle(const Duration(milliseconds: 500));
      }

      await search('EVENT APP-25');
      expect(find.text('Event app-26'), findsNothing);
      expect(top(tester, row), greaterThan(top(tester, find.text('Event app-25'))));

      await search('OLD EVENT 3');
      expect(find.text('Event app-25'), findsNothing);
      expect(top(tester, row), lessThan(top(tester, find.text('Old event 3'))));

      // Nothing found, but it may be among the missing ones.
      await search('no such event');
      expect(find.text('Clear filters'), findsWidgets);
      expect(row, findsOneWidget);
    });

    testWidgets('goes once Refresh has closed the gap', (tester) async {
      await pumpWithGap(tester);
      final gate = service.snapshotGate = Completer<void>();
      await tester.tap(find.descendant(of: row, matching: find.text('Refresh')));
      await tester.pump();
      expect(session.loadingMissedEvents, isTrue);
      expect(row, findsOneWidget);
      expect(find.text('Event app-10'), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();
      await tester.pump(_rowEntrance);
      expect(row, findsNothing);
      expect(top(tester, find.text('Event app-0')),
          lessThan(top(tester, find.text('Old event 4'))));
    });

    testWidgets('goes once Refresh has closed a gap in System', (tester) async {
      await pumpWithGap(tester, startSession: startWithBusySystemLog);
      expectRowBetween(tester, 'Event sys-10', 'Old event 4');
      expect(find.textContaining('the System log'), findsOneWidget);

      await tester.tap(find.descendant(of: row, matching: find.text('Refresh')));
      await tester.pumpAndSettle();
      await tester.pump(_rowEntrance);
      expect(row, findsNothing);
      expect(find.text('Event sys-0'), findsOneWidget);
    });

    testWidgets('stays when an older service cannot read System alone',
        (tester) async {
      await pumpWithGap(tester, startSession: startWithBusySystemLog);
      service.isOlderService = true;
      await tester.tap(find.descendant(of: row, matching: find.text('Refresh')));
      await tester.pumpAndSettle();
      expectRowBetween(tester, 'Event sys-10', 'Old event 4');
      expect(find.textContaining('still missing'), findsOneWidget);
    });

    testWidgets('stays and says why when Refresh fails', (tester) async {
      await pumpWithGap(tester);
      service.snapshotFails = true;
      await tester.tap(find.descendant(of: row, matching: find.text('Refresh')));
      await tester.pumpAndSettle();
      expect(row, findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });
}
