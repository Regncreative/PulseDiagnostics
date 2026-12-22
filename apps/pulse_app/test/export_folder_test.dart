import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/client_frame_metrics.dart';
import 'package:pulse/application/connection_controller.dart';
import 'package:pulse/application/diagnostics_controller.dart';
import 'package:pulse/application/evtx_import_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/timeline_library_controller.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/presentation/timeline/timeline_page.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Reports a temporary folder as Downloads, so no test writes to the real one.
class _TemporaryDownloads extends PathProviderPlatform {
  _TemporaryDownloads(this.path);

  final String path;

  @override
  Future<String?> getDownloadsPath() async => path;
}

class _SessionWithOneEvent extends TimelineSessionController {
  _SessionWithOneEvent({
    required super.ipc,
    required super.settings,
    required super.logger,
  });

  @override
  final List<TimelineEvent> events = [
    TimelineEvent(
      eventId: 'scm-7031',
      timestampUnixMs: DateTime.now().millisecondsSinceEpoch,
      severity: Severity.error,
      channel: 'System',
      providerName: 'Service Control Manager',
      winEventId: 7031,
      title: 'A service stopped unexpectedly',
    ),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late Directory downloads;
  late Directory chosen;
  late PathProviderPlatform realPathProvider;
  late AppLogger logger;
  late SettingsController settings;
  late PulseIpcClient ipc;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('pulse-export-folder-test-');
    downloads = Directory('${root.path}${Platform.pathSeparator}Downloads')
      ..createSync();
    chosen = Directory('${root.path}${Platform.pathSeparator}chosen');
    realPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TemporaryDownloads(downloads.path);

    SharedPreferences.setMockInitialValues({});
    logger = AppLogger();
    settings = SettingsController(logger: logger);
    await settings.load();
    ipc = PulseIpcClient();
  });

  tearDown(() {
    PathProviderPlatform.instance = realPathProvider;
    root.deleteSync(recursive: true);
  });

  List<File> exportedFiles() =>
      root.listSync(recursive: true).whereType<File>().toList();

  /// The only exported file is directly in [folder].
  void expectOnlyExportIn(String folder, {required String extension}) {
    final file = exportedFiles().single;
    expect(file.parent.path, folder);
    expect(file.path, endsWith(extension));
  }

  String defaultFolder() =>
      [downloads.path, 'Pulse', 'exports'].join(Platform.pathSeparator);

  group('diagnostics', () {
    late DiagnosticsController diagnostics;

    setUp(() {
      diagnostics = DiagnosticsController(
        ipc: ipc,
        timeline: TimelineSessionController(
          ipc: ipc,
          settings: settings,
          logger: logger,
        ),
        settings: settings,
        logger: logger,
        frameMetrics: ClientFrameMetrics(),
      );
    });

    test('report goes to the folder chosen in Settings', () async {
      await settings.setExportDirectory(chosen.path);
      await diagnostics.exportReport();
      expectOnlyExportIn(chosen.path, extension: '.zip');
    });

    test('logs go to the folder chosen in Settings', () async {
      await settings.setExportDirectory(chosen.path);
      await diagnostics.exportLogsOnly();
      expectOnlyExportIn(chosen.path, extension: '.txt');
    });

    test('report and logs go to Downloads when no folder is chosen', () async {
      final report = await diagnostics.exportReport();
      final logs = await diagnostics.exportLogsOnly();
      expect(File(report.path).parent.path, defaultFolder());
      expect(File(logs.path).parent.path, defaultFolder());
    });
  });

  group('Timeline', () {
    Future<void> exportVisible(WidgetTester tester, String format) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (_) async => null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      ipc.debugSetStatusForTest(
        const IpcStatus(state: IpcConnectionState.connected, message: 'test'),
      );
      await settings.completeWelcome();
      final library = TimelineLibraryController(logger: logger);
      await library.load();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: ipc),
            ChangeNotifierProvider.value(
              value: ConnectionController(ipc: ipc, logger: logger),
            ),
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider<TimelineSessionController>.value(
              value: _SessionWithOneEvent(
                ipc: ipc,
                settings: settings,
                logger: logger,
              ),
            ),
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

      await tester.tap(find.byTooltip('Export timeline'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export visible as $format'));

      // The file is written with real I/O, which only runs in runAsync.
      final done = find.textContaining('Saved to');
      for (var i = 0; i < 200 && done.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(done, findsOneWidget);
      // Let the message time out, so no timer outlives the test.
      await tester.pumpAndSettle(const Duration(seconds: 10));
    }

    for (final format in ['CSV', 'JSON']) {
      testWidgets('$format goes to the folder chosen in Settings',
          (tester) async {
        await settings.setExportDirectory(chosen.path);
        await exportVisible(tester, format);
        expectOnlyExportIn(
          chosen.path,
          extension: '.${format.toLowerCase()}',
        );
      });
    }

    testWidgets('goes to Downloads when no folder is chosen', (tester) async {
      await exportVisible(tester, 'CSV');
      expectOnlyExportIn(defaultFolder(), extension: '.csv');
    });
  });
}
