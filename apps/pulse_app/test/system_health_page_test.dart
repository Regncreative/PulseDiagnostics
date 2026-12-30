import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/health_navigation.dart';
import 'package:pulse/application/moment_controller.dart';
import 'package:pulse/application/process_details_loader.dart';
import 'package:pulse/application/service_lifecycle_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/timeline_library_controller.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/features/history/widgets/history_chart.dart';
import 'package:pulse/features/history/widgets/moment_rows.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse/presentation/health/system_health_page.dart';
import 'package:pulse/presentation/health/widgets/health_details_panel.dart';
import 'package:pulse/presentation/health/widgets/live_rows.dart';
import 'package:pulse/presentation/health/widgets/process_inventory/process_detail_panel.dart';
import 'package:pulse/presentation/health/widgets/process_inventory/process_window_classifier.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshots/sample_data.dart';
import 'support/history_providers.dart';
import 'support/recorded_day.dart';

/// Sends invented samples instead of those of PulseService.
class _FakeIpc extends RecordedIpc {
  final _health = StreamController<HealthUpdate>.broadcast(sync: true);
  final _start = DateTime(2026, 5, 4, 9);
  int _second = 0;

  @override
  Stream<HealthUpdate> get healthUpdates => _health.stream;

  /// Instead of the invented load.
  double? gpuPercent;

  void emit() {
    final sample = sampleHealthSample(_start, _second);
    if (gpuPercent case final percent?) sample.gpuPercent = percent;
    _health.add(
      HealthUpdate(
        sample: sample,
        processInventory: sampleProcesses(sample, _second),
      ),
    );
    _second++;
  }

  @override
  Future<HealthSnapshot> getHealthSnapshot() async => HealthSnapshot(
        info: sampleHealthInfo(),
        sample: sampleHealthSample(_start, 0),
      );

  @override
  Future<void> startHealthMonitoring() async {}

  @override
  Future<void> stopHealthMonitoring() async {}

  @override
  Future<ProcessDetails> getProcessDetails(int pid) async =>
      throw StateError('no details in this test');
}

void main() {
  late _FakeIpc ipc;
  late HealthNavigation navigation;
  late ValueNotifier<bool> onScreen;

  setUpAll(() async {
    await (FontLoader('Geist')
          ..addFont(rootBundle.load('assets/fonts/Geist-Medium.ttf')))
        .load();
  });

  setUp(() {
    ProcessWindowClassifier.debugApplicationPids = sampleWindowPids();
    ipc = _FakeIpc();
    navigation = HealthNavigation();
    onScreen = ValueNotifier(true);
  });

  tearDown(() => ProcessWindowClassifier.debugApplicationPids = null);

  Future<void> open(WidgetTester tester, {double width = 1440}) async {
    // What the top row and the time bar leave of a window 900 high.
    tester.view.physicalSize = Size(width, 750);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final logger = AppLogger();
    final settings = SettingsController(logger: logger);
    await settings.load();
    final library = TimelineLibraryController(logger: logger);
    await library.load();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PulseIpcClient>.value(value: ipc),
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: navigation),
          liveHealthProvider(ipc),
          ChangeNotifierProvider(
            create: (_) => ServiceLifecycleController(logger: logger),
          ),
          Provider(create: (_) => ProcessDetailsLoader(ipc: ipc)),
          ...historyProviders(
            ipc: ipc,
            session: TimelineSessionController(
              ipc: ipc,
              settings: settings,
              logger: logger,
            ),
            library: library,
            clock: () => kRecordedNow,
          ),
        ],
        child: MaterialApp(
          theme: PulseTheme.dark(),
          home: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: onScreen,
              builder: (context, visible, child) =>
                  TickerMode(enabled: visible, child: child!),
              child: const SystemHealthPage(title: 'System Health'),
            ),
          ),
        ),
      ),
    );
    ipc.debugSetStatusForTest(
      const IpcStatus(state: IpcConnectionState.connected),
    );
    // The page loads after the frame that saw the connection.
    await tester.pump();
    await tester.pump();
    await tester.pump();
    ipc.emit();
    await tester.pump();
  }

  HealthPanelKind liveRow(WidgetTester tester) =>
      tester.widget<LiveRows>(find.byType(LiveRows)).open;

  /// Ends the page, and with it its timer.
  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox.shrink());

  testWidgets('starts with a sentence and the apps behind each resource',
      (tester) async {
    await open(tester);
    expect(find.text('Your PC is quiet.'), findsOneWidget);
    expect(find.text('Google Chrome'), findsWidgets);
    expect(liveRow(tester), HealthPanelKind.cpu);
    await close(tester);
  });

  testWidgets('the busiest resource is open and stays while you read',
      (tester) async {
    ipc.gpuPercent = 90;
    await open(tester);
    expect(liveRow(tester), HealthPanelKind.gpu);
    ipc.gpuPercent = 0;
    for (var i = 0; i < 15; i++) {
      ipc.emit();
    }
    await tester.pump();
    expect(find.text('Your PC is quiet.'), findsOneWidget);
    expect(liveRow(tester), HealthPanelKind.gpu);

    // Coming back is a new look, until the user has chosen a row.
    onScreen.value = false;
    await tester.pump();
    onScreen.value = true;
    await tester.pump();
    expect(liveRow(tester), HealthPanelKind.cpu);
    await tester.tap(find.text('Disk'));
    await tester.pump();
    onScreen.value = false;
    await tester.pump();
    onScreen.value = true;
    await tester.pump();
    expect(liveRow(tester), HealthPanelKind.disk);
    await close(tester);
  });

  /// The page with a recorded day, and the moment the time bar shares with it.
  Future<MomentController> openRecorded(
    WidgetTester tester, {
    double width = 1440,
  }) async {
    await open(tester, width: width);
    final moment = Provider.of<MomentController>(
      tester.element(find.byType(SystemHealthPage)),
      listen: false,
    )..setPageVisible(true);
    addTearDown(() => moment.setPageVisible(false));
    await tester.pump(const Duration(seconds: 1));
    return moment;
  }

  HealthPanelKind openRow(WidgetTester tester) =>
      tester.widget<MomentRows>(find.byType(MomentRows)).open;

  testWidgets('a picked moment shows its recorded minute', (tester) async {
    ipc
      ..apps = [MinuteAppUsage(executable: 'blender.exe', cpu: 400)]
      ..events = [recordedEvent(at(20, 55), 'Discord crashed')]
      ..isMissing = (unixMs) => unixMs >= at(12, 0) && unixMs < at(13, 0);
    final moment = await openRecorded(tester);

    moment.goToPreviousProblem();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Discord crashed at 20:55.'), findsOneWidget);
    // Half an hour before and after it, with the minute in the middle.
    for (final time in ['20:25', '20:55', '21:25']) {
      expect(find.text(time), findsOneWidget);
    }
    expect(find.byType(HistoryChart), findsNWidgets(5));
    expect(find.text('blender'), findsOneWidget);
    expect(find.text('40.0%'), findsOneWidget);
    // Nothing that is only known about now.
    expect(find.text('All apps and services'), findsNothing);
    expect(find.text('All details'), findsNothing);

    moment.pick(at(12, 30));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Nothing was recorded at 12:30.'), findsOneWidget);
    expect(find.text('Nothing was recorded at this moment.'), findsOneWidget);

    // Asking for details of now leads back to it.
    navigation.openPanel(HealthPanelKind.cpu);
    await tester.pump(const Duration(seconds: 1));
    expect(moment.isNow, isTrue);
    expect(find.byType(HealthDetailsPanel), findsOneWidget);
    expect(liveRow(tester), HealthPanelKind.cpu);
    moment.setPageVisible(false);
    await close(tester);
  });

  testWidgets('the busiest resource is open until another is chosen',
      (tester) async {
    ipc
      ..pointAt = ((unixMs) => MetricPoint(
            startUnixMs: unixMs,
            cpu: 100,
            memory: 4096,
            disk: 1000,
            network: 1000,
            gpu: unixMs >= at(21, 0) && unixMs != at(21, 31) ? 900 : 0,
          ))
      ..apps = [
        for (final (i, name) in ['blender', 'chrome', 'dwm', 'obs'].indexed)
          MinuteAppUsage(executable: '$name.exe', cpu: 20 - i, gpu: 200 - i),
      ];
    final moment = await openRecorded(tester);
    moment.pick(at(21, 30));
    await tester.pump(const Duration(seconds: 1));
    expect(openRow(tester), HealthPanelKind.gpu);
    // As many apps as fit, and the rest on request.
    expect(find.text('obs'), findsOneWidget);
    await tester.tap(find.text('Show 1 more'));
    await tester.pump();
    expect(find.text('Show fewer'), findsOneWidget);

    // The minute of a crash says little about what kept the PC busy.
    moment.pick(at(21, 31));
    await tester.pump(const Duration(seconds: 1));
    expect(openRow(tester), HealthPanelKind.gpu);
    expect(find.text('Show fewer'), findsNothing);

    // A quiet minute has no busiest resource worth moving to.
    moment.pick(at(20, 0));
    await tester.pump(const Duration(seconds: 1));
    expect(openRow(tester), HealthPanelKind.gpu);

    await tester.tap(find.text('Memory'));
    await tester.pump();
    expect(openRow(tester), HealthPanelKind.memory);
    expect(moment.resource, HealthPanelKind.memory);
    moment.pick(at(21, 40));
    await tester.pump(const Duration(seconds: 1));
    expect(openRow(tester), HealthPanelKind.memory);

    // The next look at the past starts anew.
    moment.backToNow();
    await tester.pump(const Duration(seconds: 1));
    moment.pick(at(21, 30));
    await tester.pump(const Duration(seconds: 1));
    expect(openRow(tester), HealthPanelKind.gpu);
    moment.setPageVisible(false);
    await close(tester);
  });

  testWidgets('a row leads to its details, which follow the open row',
      (tester) async {
    HealthPanelKind details() =>
        tester.widget<HealthDetailsPanel>(find.byType(HealthDetailsPanel)).kind;
    for (final width in [1440.0, 1200.0]) {
      await open(tester, width: width);
      await tester.tap(find.text('Memory'));
      await tester.pump();
      expect(find.byType(HealthDetailsPanel), findsNothing);
      await tester.tap(find.text('All details'));
      await tester.pumpAndSettle();
      expect(details(), HealthPanelKind.memory);
      if (width > 1200) {
        await tester.tap(find.text('Disk').first);
        await tester.pumpAndSettle();
        expect(details(), HealthPanelKind.disk);
      }
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(HealthDetailsPanel), findsNothing);
      expect(tester.takeException(), isNull);
      await close(tester);
      ipc = _FakeIpc();
    }
  });

  testWidgets('an app of the open row leads to its process', (tester) async {
    await open(tester);
    await tester.tap(find.text('Visual Studio Code'));
    await tester.pumpAndSettle();
    expect(find.byType(LiveRows), findsNothing);
    expect(
      tester.widget<ProcessDetailPanel>(find.byType(ProcessDetailPanel)).entry
          .pid,
      samplePid('Code.exe'),
    );
    await close(tester);
  });

  testWidgets('a command opens details, Hardware too', (tester) async {
    await open(tester);
    navigation.openPanel(HealthPanelKind.gpu);
    await tester.pumpAndSettle();
    expect(find.byType(HealthDetailsPanel), findsOneWidget);
    await tester.tap(find.text('Hardware'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<HealthDetailsPanel>(find.byType(HealthDetailsPanel)).kind,
      HealthPanelKind.hardware,
    );
    await close(tester);
  });

  testWidgets('an app of the full list shows its process', (tester) async {
    await open(tester);
    await tester.tap(find.text('All apps and services'));
    await tester.pumpAndSettle();
    expect(find.byType(ProcessDetailPanel), findsNothing);
    await tester.tap(find.text('Spotify'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ProcessDetailPanel>(find.byType(ProcessDetailPanel)).entry
          .pid,
      samplePid('Spotify.exe'),
    );
    expect(find.text('Details unavailable'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(ProcessDetailPanel), findsNothing);
    await close(tester);
  });

  testWidgets('a page off screen records but does not draw', (tester) async {
    await open(tester);
    await tester.tap(find.text('Disk'));
    await tester.pump();
    onScreen.value = false;
    await tester.pump();
    final before = tester.widget<Text>(find.textContaining('Read ')).data;
    for (var i = 0; i < 5; i++) {
      ipc.emit();
    }
    await tester.pump();
    expect(tester.widget<Text>(find.textContaining('Read ')).data, before);

    onScreen.value = true;
    await tester.pump();
    expect(
      tester.widget<Text>(find.textContaining('Read ')).data,
      isNot(before),
    );
    await close(tester);
  });

  testWidgets('losing the service leaves no old values behind', (tester) async {
    await open(tester);
    ipc.debugSetStatusForTest(
      const IpcStatus(state: IpcConnectionState.disconnected),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Google Chrome'), findsNothing);
    expect(find.text('Your PC is quiet.'), findsNothing);
    await close(tester);
  });
}
