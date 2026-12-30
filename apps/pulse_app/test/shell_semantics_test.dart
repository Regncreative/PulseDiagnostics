// What a screen reader is told about the window as a whole: the top bar and the
// page below it are separate things, whatever page is open.

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/pulse_app.dart';
import 'package:pulse/application/assistant_controller.dart';
import 'package:pulse/application/client_frame_metrics.dart';
import 'package:pulse/application/connection_controller.dart';
import 'package:pulse/application/crash_dump_controller.dart';
import 'package:pulse/application/crash_history_controller.dart';
import 'package:pulse/application/diagnostics_controller.dart';
import 'package:pulse/application/evtx_import_controller.dart';
import 'package:pulse/application/health_navigation.dart';
import 'package:pulse/application/inventory_controller.dart';
import 'package:pulse/application/service_lifecycle_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/shell_navigation.dart';
import 'package:pulse/application/timeline_library_controller.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/application/update_check_controller.dart';
import 'package:pulse/assistant/local_ai_provider.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/platform/pulse_service_scm.dart';
import 'package:pulse/presentation/components/pulse_page_headline.dart';
import 'package:pulse/presentation/components/pulse_top_bar.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshots/sample_data.dart';
import 'support/history_providers.dart';
import 'support/recorded_day.dart';
import 'support/report_providers.dart';

class _RunningScm implements PulseServiceScm {
  @override
  PulseServiceScmSnapshot query() =>
      const PulseServiceScmSnapshot(state: PulseServiceScmState.running);
}

class _InventoryIpc extends RecordedIpc {
  @override
  Future<void> start() async {}

  @override
  Future<InventoryDomainSnapshot> getInventoryDomain({
    required InventoryDomainId domain,
    bool forceRefresh = false,
    int sinceGeneration = 0,
    int limit = 0,
  }) async =>
      sampleInventory(kRecordedNow, domain);

  @override
  Future<HealthSnapshot> getHealthSnapshot() async => HealthSnapshot(
        info: sampleHealthInfo(),
        sample: sampleHealthSample(kRecordedNow, 0, total: 1),
      );

  @override
  Future<void> startHealthMonitoring() async {}

  @override
  Future<void> stopHealthMonitoring() async {}
}

Future<void> _settle(WidgetTester tester) async {
  // Not pumpAndSettle: some widgets animate forever.
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull, reason: 'frame $i');
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder.first);
  await _settle(tester);
}

/// The whole app with its Inventory page open.
Future<void> _openInventory(WidgetTester tester) async {
  for (final channel in const ['window_manager', 'flutter_acrylic']) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      MethodChannel(channel),
      (call) async => call.method.startsWith('is') ? false : null,
    );
  }
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({});
  final logger = AppLogger();
  final ipc = _InventoryIpc();
  final settings = SettingsController(logger: logger);
  await settings.load();
  await settings.completeWelcome();
  final library = TimelineLibraryController(logger: logger);
  await library.load();
  final timeline = TimelineSessionController(
    ipc: ipc,
    settings: settings,
    logger: logger,
  );
  final frameMetrics = ClientFrameMetrics();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<PulseIpcClient>.value(value: ipc),
        Provider.value(value: logger),
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: library),
        ChangeNotifierProvider.value(value: timeline),
        ChangeNotifierProvider.value(value: frameMetrics),
        ChangeNotifierProvider(
          create: (_) => ConnectionController(ipc: ipc, logger: logger),
        ),
        ChangeNotifierProvider(
          create: (_) => EvtxImportController(logger: logger),
        ),
        ChangeNotifierProvider(
          create: (_) =>
              UpdateCheckController(settings: settings, logger: logger),
        ),
        ChangeNotifierProvider(
          create: (_) => DiagnosticsController(
            ipc: ipc,
            timeline: timeline,
            settings: settings,
            logger: logger,
            frameMetrics: frameMetrics,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) =>
              ServiceLifecycleController(logger: logger, scm: _RunningScm())
                ..refresh(),
        ),
        ChangeNotifierProvider(create: (_) => HealthNavigation()),
        ChangeNotifierProvider(create: (_) => ShellNavigation()),
        ChangeNotifierProvider(
          create: (_) => AssistantController(
            settings: settings,
            ipc: ipc,
            registry: LocalAiProviderRegistry(providers: const []),
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => CrashHistoryController(ipc: ipc, logger: logger),
        ),
        ChangeNotifierProvider(
          create: (_) => CrashDumpController(logger: logger),
        ),
        ChangeNotifierProvider(
          create: (_) => InventoryController(ipc: ipc, logger: logger),
        ),
        reportsProvider(ipc: ipc, logger: logger),
        ...historyProviders(ipc: ipc, session: timeline, library: library),
      ],
      child: const PulseApp(),
    ),
  );
  ipc.connect();
  await _settle(tester);
  await _tap(
    tester,
    find.descendant(
      of: find.byType(PulseTopBar),
      matching: find.text('Inventory'),
    ),
  );
}

/// Removes the app so that its timers stop before the test ends.
Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('the headline of a page is a heading of its own', (tester) async {
    final semantics = tester.ensureSemantics();
    await _openInventory(tester);

    void expectOwnHeading() {
      final headline = tester.widget<PulsePageHeadline>(
        find.byType(PulsePageHeadline),
      );
      expect(
        tester.getSemantics(find.text(headline.title)),
        isSemantics(label: headline.title, isHeader: true, isImage: false),
      );
    }

    expectOwnHeading();
    await _tap(tester, find.text('Motherboard'));
    expectOwnHeading();

    await _close(tester);
    semantics.dispose();
  });

  // The overview has a search field, a part with one entry has none. A search
  // field and the logo cannot share a node, so the logo changed its place in
  // the tree with every step between them.
  testWidgets('parts with one entry open again and again', (tester) async {
    final semantics = tester.ensureSemantics();
    await _openInventory(tester);
    for (final part in ['Motherboard', 'Motherboard', 'BIOS', 'Processor']) {
      await _tap(tester, find.text(part));
      expect(find.text('This PC'), findsOneWidget, reason: '$part is open');
      await _tap(tester, find.text('This PC'));
    }
    await _close(tester);
    semantics.dispose();
  });
}
