import 'dart:convert';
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
import 'package:pulse/features/timeline/evtx_import.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/platform/evtx_file_reader.dart';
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

/// Two events of an .evtx file from another PC.
class _FileWithTwoEvents implements EvtxFileReader {
  @override
  Future<EvtxImport> read(String path) async => EvtxImport(
        filePath: path,
        events: [
          TimelineEvent(
            eventId: 'evtx:disk-7',
            timestampUnixMs: DateTime.now().millisecondsSinceEpoch,
            severity: Severity.error,
            channel: 'System',
            providerName: 'disk',
            winEventId: 7,
            title: 'A disk has a bad block',
          ),
          TimelineEvent(
            eventId: 'evtx:dns-1014',
            timestampUnixMs: DateTime.now().millisecondsSinceEpoch,
            severity: Severity.warning,
            channel: 'System',
            providerName: 'Microsoft-Windows-DNS-Client',
            winEventId: 1014,
            title: 'A name lookup timed out',
          ),
        ],
        eventLimit: 0,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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
    late EvtxImportController imports;
    late String? copied;

    setUp(() {
      imports = EvtxImportController(
        logger: logger,
        reader: _FileWithTwoEvents(),
      );
      copied = null;
    });

    Future<void> openTimeline(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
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
            ChangeNotifierProvider.value(value: imports),
          ],
          child: MaterialApp(
            theme: PulseTheme.dark(),
            home: const Scaffold(body: TimelinePage(title: 'Timeline')),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> export(WidgetTester tester, String menuItem) async {
      await tester.tap(find.byTooltip('Export timeline'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(menuItem));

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
        await openTimeline(tester);
        await export(tester, 'Export visible as $format');
        expectOnlyExportIn(
          chosen.path,
          extension: '.${format.toLowerCase()}',
        );
      });
    }

    testWidgets('goes to Downloads when no folder is chosen', (tester) async {
      await openTimeline(tester);
      await export(tester, 'Export visible as CSV');
      expectOnlyExportIn(defaultFolder(), extension: '.csv');
    });

    /// Ids of the events in the only exported file, which was copied too.
    List<String> exportedEventIds() {
      final text = exportedFiles().single.readAsStringSync();
      expect(copied, text);
      if (text.startsWith('{')) {
        final events = (jsonDecode(text) as Map)['events'] as List;
        return [for (final event in events) (event as Map)['event_id'] as String];
      }
      return const LineSplitter()
          .convert(text)
          .where((line) => !line.startsWith('#'))
          .skip(1) // Column names.
          .map((line) => line.split(',').first)
          .toList();
    }

    group('with an event log file open', () {
      setUp(() => imports.open(r'C:\logs\other-pc.evtx'));

      for (final format in ['CSV', 'JSON']) {
        testWidgets('$format holds the events of the file', (tester) async {
          await openTimeline(tester);
          await export(tester, 'Export visible as $format');
          expect(exportedEventIds(), ['evtx:disk-7', 'evtx:dns-1014']);
        });

        testWidgets('$format holds only the selected event', (tester) async {
          await openTimeline(tester);
          await tester.tap(find.text('A name lookup timed out'));
          await tester.pumpAndSettle();
          await export(tester, 'Export selected as $format');
          expect(exportedEventIds(), ['evtx:dns-1014']);
        });
      }

      testWidgets('a filter keeps the selected event while it matches',
          (tester) async {
        await openTimeline(tester);
        await tester.tap(find.text('A name lookup timed out'));
        await tester.pumpAndSettle();
        final search = find.byType(TextField).first;

        await tester.enterText(search, 'DNS-Client');
        await tester.pumpAndSettle(const Duration(seconds: 1));
        expect(find.text('A disk has a bad block'), findsNothing);
        await export(tester, 'Export selected as CSV');
        expect(exportedEventIds(), ['evtx:dns-1014']);

        await tester.enterText(search, 'disk');
        await tester.pumpAndSettle(const Duration(seconds: 1));
        expect(find.text('A name lookup timed out'), findsNothing);
        await tester.tap(find.byTooltip('Export timeline'));
        await tester.pumpAndSettle();
        expect(find.text('Export visible as CSV'), findsOneWidget);
      });

      testWidgets('closing the file exports the events of this PC again',
          (tester) async {
        await openTimeline(tester);
        imports.close();
        await tester.pumpAndSettle();
        await export(tester, 'Export visible as CSV');
        expect(exportedEventIds(), ['scm-7031']);
      });
    });
  });
}
