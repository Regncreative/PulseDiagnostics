import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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

import 'support/history_providers.dart';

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

/// A logon and a restart from another PC. Field names and message layout are
/// those of Windows (Security 4624 and System 1074).
class _FileWithAccountNames implements EvtxFileReader {
  @override
  Future<EvtxImport> read(String path) async => EvtxImport(
        filePath: path,
        events: [
          TimelineEvent(
            eventId: 'evtx:logon-4624',
            timestampUnixMs: DateTime.now().millisecondsSinceEpoch,
            severity: Severity.info,
            channel: 'Security',
            providerName: 'Microsoft-Windows-Security-Auditing',
            winEventId: 4624,
            computerName: 'OTHERPC',
            title: 'An account logged on',
            message: 'An account was successfully logged on.\r\n\r\n'
                'Subject:\r\n\tAccount Name:\t\tSYSTEM\r\n\r\n'
                'New Logon:\r\n\tAccount Name:\t\talice\r\n'
                '\tAccount Domain:\t\tOTHERPC\r\n',
            rawXml: "<Event><EventData>"
                "<Data Name='SubjectUserSid'>S-1-5-18</Data>"
                "<Data Name='SubjectUserName'>SYSTEM</Data>"
                "<Data Name='SubjectDomainName'>NT AUTHORITY</Data>"
                "<Data Name='TargetUserSid'>S-1-5-21-1-2-3-1001</Data>"
                "<Data Name='TargetUserName'>alice</Data>"
                "<Data Name='TargetDomainName'>OTHERPC</Data>"
                "</EventData></Event>",
          ),
          TimelineEvent(
            eventId: 'evtx:restart-1074',
            timestampUnixMs: DateTime.now().millisecondsSinceEpoch,
            severity: Severity.info,
            channel: 'System',
            providerName: 'User32',
            winEventId: 1074,
            computerName: 'OTHERPC',
            title: 'A restart was requested',
            summary: r'Explorer.exe started a restart for OTHERPC\bob.',
            message: 'The process Explorer.exe has initiated the restart of '
                'computer OTHERPC on behalf of user OTHERPC\\bob for the '
                'following reason: Other (Unplanned)',
            rawXml: "<Event><EventData>"
                "<Data Name='param2'>OTHERPC</Data>"
                r"<Data Name='param7'>OTHERPC\bob</Data>"
                "</EventData></Event>",
          ),
        ],
        eventLimit: 0,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// An event of this PC about another account of it.
class _SessionWithAccountName extends TimelineSessionController {
  _SessionWithAccountName({
    required super.ipc,
    required super.settings,
    required super.logger,
  });

  @override
  final List<TimelineEvent> events = [
    TimelineEvent(
      eventId: 'user32-1074',
      computerName: 'SHOP-PC',
      channel: 'System',
      providerName: 'User32',
      winEventId: 1074,
      summary: r'Explorer.exe started a restart for SHOP-PC\alice.',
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
    ipc = NoHistoryIpc();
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

    for (final masked in [true, false]) {
      test('report ${masked ? 'hides' : 'keeps'} account names when masking '
          'is ${masked ? 'on' : 'off'}', () async {
        await settings.setMaskPersonalDataInExports(masked);
        final controller = DiagnosticsController(
          ipc: ipc,
          timeline: _SessionWithAccountName(
            ipc: ipc,
            settings: settings,
            logger: logger,
          ),
          settings: settings,
          logger: logger,
          frameMetrics: ClientFrameMetrics(),
        );
        final report = await controller.exportReport();
        final zip = ZipDecoder().decodeBytes(File(report.path).readAsBytesSync());
        final text = utf8.decode(zip.files.single.content as List<int>);
        expect(text.contains('alice'), !masked);
        expect(text.contains('SHOP-PC'), !masked);
      });
    }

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
      final session = _SessionWithOneEvent(
        ipc: ipc,
        settings: settings,
        logger: logger,
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: ipc),
            ChangeNotifierProvider.value(
              value: ConnectionController(ipc: ipc, logger: logger),
            ),
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider<TimelineSessionController>.value(
              value: session,
            ),
            ChangeNotifierProvider.value(value: library),
            ChangeNotifierProvider.value(value: imports),
            ...historyProviders(
              ipc: ipc,
              session: session,
              library: library,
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

    Future<void> export(WidgetTester tester, String menuItem) async {
      await tester.tap(find.byTooltip('More about these events'));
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
        await export(tester, 'Export listed events as $format');
        expectOnlyExportIn(
          chosen.path,
          extension: '.${format.toLowerCase()}',
        );
      });
    }

    testWidgets('goes to Downloads when no folder is chosen', (tester) async {
      await openTimeline(tester);
      await export(tester, 'Export listed events as CSV');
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
          await export(tester, 'Export listed events as $format');
          expect(exportedEventIds(), ['evtx:disk-7', 'evtx:dns-1014']);
        });

        testWidgets('$format holds only the selected event', (tester) async {
          await openTimeline(tester);
          await tester.tap(find.text('A name lookup timed out'));
          await tester.pumpAndSettle();
          await export(tester, 'Export open event as $format');
          expect(exportedEventIds(), ['evtx:dns-1014']);
        });
      }

      testWidgets('a filter keeps the selected event while it matches',
          (tester) async {
        await openTimeline(tester);
        await tester.tap(find.text('A name lookup timed out'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Search events'));
        await tester.pumpAndSettle();
        final search = find.byType(TextField).first;

        await tester.enterText(search, 'DNS-Client');
        await tester.pumpAndSettle(const Duration(seconds: 1));
        expect(find.text('A disk has a bad block'), findsNothing);
        await export(tester, 'Export open event as CSV');
        expect(exportedEventIds(), ['evtx:dns-1014']);

        await tester.enterText(search, 'disk');
        await tester.pumpAndSettle(const Duration(seconds: 1));
        expect(find.text('A name lookup timed out'), findsNothing);
        await tester.tap(find.byTooltip('More about these events'));
        await tester.pumpAndSettle();
        expect(find.text('Export listed events as CSV'), findsOneWidget);
      });

      testWidgets('closing the file exports the events of this PC again',
          (tester) async {
        await openTimeline(tester);
        imports.close();
        await tester.pumpAndSettle();
        await export(tester, 'Export listed events as CSV');
        expect(exportedEventIds(), ['scm-7031']);
      });
    });

    group('with account names of another PC', () {
      setUp(() async {
        imports = EvtxImportController(
          logger: logger,
          reader: _FileWithAccountNames(),
        );
        await imports.open(r'C:\logs\other-pc.evtx');
      });

      for (final format in ['CSV', 'JSON']) {
        testWidgets('$format hides them in the file and the copy',
            (tester) async {
          await openTimeline(tester);
          await export(tester, 'Export listed events as $format');
          final text = exportedFiles().single.readAsStringSync();
          expect(copied, text);
          for (final name in ['alice', 'bob', 'OTHERPC']) {
            expect(text, isNot(contains(name)));
          }
          expect(text, contains('[user]'));
          expect(text, contains('SYSTEM'));
          expect(text, contains('on behalf of user'));
        });

        testWidgets('$format keeps them when masking is off', (tester) async {
          await settings.setMaskPersonalDataInExports(false);
          await openTimeline(tester);
          await export(tester, 'Export listed events as $format');
          final text = exportedFiles().single.readAsStringSync();
          expect(copied, text);
          for (final name in ['alice', 'bob', 'OTHERPC']) {
            expect(text, contains(name));
          }
          expect(text, isNot(contains('[user]')));
        });
      }
    });
  });
}
