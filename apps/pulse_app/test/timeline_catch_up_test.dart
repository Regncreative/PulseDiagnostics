import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/connection_controller.dart';
import 'package:pulse/application/evtx_import_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/timeline_library_controller.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/features/timeline/widgets/timeline_details_panel.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/presentation/timeline/timeline_page.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Events logged before the test starts: older than any moment the test
/// stops live monitoring, so a snapshot that reaches them covers a gap.
final _longAgo = DateTime.now().subtract(const Duration(hours: 1));

/// Newest first, as PulseService orders a snapshot.
int _newestFirst(TimelineEvent a, TimelineEvent b) {
  final byTime = b.timestampUnixMs.compareTo(a.timestampUnixMs);
  return byTime != 0 ? byTime : b.recordId.compareTo(a.recordId);
}

/// Windows and PulseService as the app sees them. Windows keeps logging; the
/// service pushes an event live only between StartLiveMonitoring and
/// StopLiveMonitoring (EvtSubscribeToFutureEvents sends nothing older), and a
/// snapshot reads the newest events of the logs, as EvtQuery does.
class _FakeEventLog extends PulseIpcClient {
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

  /// Answers the next snapshot request late when set.
  Completer<void>? snapshotGate;

  @override
  Stream<TimelineEvent> get liveEvents => _live.stream;

  void connect() => debugSetStatusForTest(
        const IpcStatus(state: IpcConnectionState.connected),
      );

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

  /// What CollectLatestMulti returns: the newest events of each channel, at
  /// most a fair share of [limit] (16 or more) each, then the newest [limit].
  @override
  Future<TimelineSnapshot> getTimelineSnapshot({
    int limit = 100,
    String channel = '',
  }) async {
    requests.add('snapshot');
    final gate = snapshotGate;
    snapshotGate = null;
    await gate?.future;
    if (snapshotFails) throw TimeoutException('GetTimelineSnapshot');
    final channels = _log.map((e) => e.channel).toSet();
    final perChannel = (limit / channels.length).ceil().clamp(16, limit);
    final events = [
      for (final name in channels)
        ...(_log.where((e) => e.channel == name).toList()..sort(_newestFirst))
            .take(perChannel),
    ]..sort(_newestFirst);
    return TimelineSnapshot(
      events: events.take(limit).toList(),
      requestedLimit: limit,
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

  Future<void> start({int oldEvents = 1}) async {
    service = _FakeEventLog(oldEvents: oldEvents);
    session = TimelineSessionController(
      ipc: service,
      settings: settings,
      logger: AppLogger(),
    );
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

    expect(service.requests, ['snapshot', 'start', 'stop', 'start', 'snapshot']);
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

  test('more missed events than one snapshot holds are not hidden', () async {
    await settings.setStartupSnapshotSize(20);
    await start();

    await leaveAndReturn(() {
      for (var i = 0; i < 30; i++) {
        service.log('away-$i');
      }
    });

    expect(_ids(session).first, 'away-29');
    expect(_ids(session), isNot(contains('away-9')));
    final missed = session.missedRanges.single;
    expect(missed.toUnixMs, session.events[19].timestampUnixMs);
    expect(missed.fromUnixMs, lessThan(missed.toUnixMs));
  });

  test('a busy channel is checked on its own', () async {
    // The service shares a snapshot between channels, so a quiet channel's
    // old events do not prove that a busy one was read far enough back.
    await settings.setStartupSnapshotSize(20);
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

    // 16 of the 18 fit in Application's share; the snapshot still reaches
    // old System events.
    expect(_ids(session), containsAll(['app-17', 'app-2', 'old-4']));
    expect(_ids(session), isNot(contains('app-1')));
    expect(session.missedRanges, hasLength(1));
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

    expect(service.requests, ['snapshot', 'start']);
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

    expect(service.requests, ['snapshot', 'start', 'stop']);
    expect(_ids(session), ['old-0']);
  });

  test('a snapshot loaded on another page is caught up on return', () async {
    // PulseService restarted while another page was open: the new
    // connection loads a snapshot, and live rests until the Timeline is back.
    service = _FakeEventLog();
    session = TimelineSessionController(
      ipc: service,
      settings: settings,
      logger: AppLogger(),
    );
    await session.setPageVisible(false);
    session.attach();
    service.connect();
    await pumpEventQueue();
    expect(service.live, isFalse);
    service.log('away');

    await session.setPageVisible(true);
    await pumpEventQueue();

    expect(_ids(session), ['away', 'old-0']);
  });

  testWidgets('the Timeline keeps its place and selection while catching up',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final logger = AppLogger();
    await settings.completeWelcome();
    final library = TimelineLibraryController(logger: logger);
    await library.load();
    service = _FakeEventLog(oldEvents: 40);
    session = TimelineSessionController(
      ipc: service,
      settings: settings,
      logger: logger,
    );
    session.attach();
    service.connect();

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
        ],
        child: MaterialApp(
          theme: PulseTheme.dark(),
          home: const Scaffold(body: TimelinePage(title: 'Timeline')),
        ),
      ),
    );
    await tester.pumpAndSettle();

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
    expect(find.byType(TimelineDetailsPanel), findsOneWidget);
    expect(list.position.pixels, 300);

    gate.complete();
    await tester.pumpAndSettle();

    expect(_ids(session).take(2), ['away-2', 'away-1']);
    expect(list.position.pixels, 300);
    expect(
      tester
          .widget<TimelineDetailsPanel>(find.byType(TimelineDetailsPanel))
          .event
          .eventId,
      'old-39',
    );
    expect(find.text('2 new events'), findsOneWidget);
  });
}
