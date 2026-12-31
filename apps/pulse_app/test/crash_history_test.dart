import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/crash_dump_controller.dart';
import 'package:pulse/application/crash_history_controller.dart';
import 'package:pulse/application/moment_controller.dart';
import 'package:pulse/application/service_lifecycle_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/shell_navigation.dart';
import 'package:pulse/application/timeline_library_controller.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/features/crashes/crash_display.dart';
import 'package:pulse/features/crashes/crash_history_summary.dart';
import 'package:pulse/features/crashes/widgets/crash_lanes.dart';
import 'package:pulse/features/explanations/explanation_translations.dart';
import 'package:pulse/features/timeline/hidden_event_types.dart';
import 'package:pulse/features/timeline/widgets/event_side_panel.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/presentation/crashes/crashes_page.dart';
import 'package:pulse/presentation/shell/app_shell.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshots/sample_dumps.dart';
import 'support/history_providers.dart';
import 'support/recorded_day.dart';

class _CrashIpc extends RecordedIpc {
  _CrashIpc(this.groups);

  final List<CrashGroup> groups;
  final List<int> openedRecords = [];

  @override
  Future<CrashHistory> getCrashHistory({int days = 30}) async => CrashHistory(
        days: days,
        collectedUnixMs: DateTime.now().millisecondsSinceEpoch,
        groups: groups,
      );

  @override
  Future<TimelineEventDetail> getTimelineEventDetail({
    required String channel,
    required int recordId,
  }) async {
    openedRecords.add(recordId);
    return TimelineEventDetail(
      found: true,
      event: recordedEvent(at(20, 0), 'Game crashed, from the log'),
    );
  }
}

int _daysAgo(DateTime now, int days, {int hour = 12}) =>
    DateTime(now.year, now.month, now.day - days, hour).millisecondsSinceEpoch;

CrashGroup _appCrash(DateTime now) => CrashGroup(
      kind: CrashKind.appCrash,
      key: 'app|game.exe|nvwgf2umx.dll|0xC0000005',
      subject: 'Game.exe',
      moduleName: 'nvwgf2umx.dll',
      modulePath:
          r'C:\Windows\System32\DriverStore\FileRepository\nv.inf\nvwgf2umx.dll',
      moduleCompany: 'NVIDIA Corporation',
      moduleOrigin: FaultingModuleOrigin.driver,
      code: 0xC0000005,
      hasCode: true,
      title: 'Game Crashed',
      summary: 'Game closed unexpectedly after a memory access error. The '
          'error happened in nvwgf2umx.dll, part of a device driver from '
          'NVIDIA Corporation.',
      recommendation: "Update or reinstall the driver from the device maker's "
          'website.',
      count: 5,
      firstUnixMs: _daysAgo(now, 20),
      lastUnixMs: _daysAgo(now, 1),
      occurrenceUnixMs: [
        _daysAgo(now, 1),
        _daysAgo(now, 1, hour: 9),
        _daysAgo(now, 2),
        _daysAgo(now, 10),
        _daysAgo(now, 20),
      ],
      versions: [
        CrashVersion(version: '2.1', count: 4, lastUnixMs: _daysAgo(now, 1)),
        CrashVersion(version: '2.0', count: 1, lastUnixMs: _daysAgo(now, 20)),
      ],
      recent: [
        CrashOccurrence(
          timestampUnixMs: _daysAgo(now, 1),
          channel: 'Application',
          recordId: 42,
          version: '2.1',
        ),
      ],
    );

CrashGroup _blueScreen(DateTime now) => CrashGroup(
      kind: CrashKind.blueScreen,
      key: 'bsod|0x00000133',
      subject: 'DPC_WATCHDOG_VIOLATION',
      code: 0x133,
      hasCode: true,
      title: 'Windows Crashed With a Blue Screen',
      summary: 'Stop code: DPC_WATCHDOG_VIOLATION (0x00000133).',
      count: 2,
      firstUnixMs: _daysAgo(now, 3),
      lastUnixMs: _daysAgo(now, 0, hour: 1),
      // The second one is older than the period and must not be drawn.
      occurrenceUnixMs: [_daysAgo(now, 0, hour: 1), _daysAgo(now, 40)],
    );

CrashGroup _hang(DateTime now) => CrashGroup(
      kind: CrashKind.appHang,
      key: 'hang|tool.exe',
      subject: 'Tool.exe',
      title: 'Tool Stopped Responding',
      summary: 'Tool stopped responding and was closed.',
      count: 1,
      firstUnixMs: _daysAgo(now, 1),
      lastUnixMs: _daysAgo(now, 1),
      occurrenceUnixMs: [_daysAgo(now, 1)],
    );

void main() {
  final now = DateTime.now();

  group('CrashHistorySummary', () {
    CrashHistorySummary of(List<CrashGroup> groups, {int days = 30}) =>
        CrashHistorySummary.from(
          englishTexts,
          ExplanationTranslations.english,
          CrashHistory(days: days, groups: groups),
        );

    test('names what crashed most often and counts the rest', () {
      final summary = of([_blueScreen(now), _appCrash(now), _hang(now)]);
      expect(summary.headline, 'Game crashed 5 times in 30 days.');
      expect(
        summary.detail,
        '8 crashes altogether, 2 of them blue screens.',
      );
      expect(of([_appCrash(now)]).detail, 'Nothing else crashed.');
      expect(
        of([_blueScreen(now), _hang(now)]).detail,
        '3 crashes altogether.',
        reason: 'the headline is about the blue screens',
      );
    });

    test('has words for one, several different and no crashes', () {
      expect(
        of([_hang(now)], days: 7).headline,
        'Tool stopped responding once in 7 days.',
      );
      final once = of([_hang(now), _hang(now)]);
      expect(once.headline, '2 crashes in 30 days.');
      expect(once.detail, 'Each of them happened once.');
      expect(of([]).headline, 'No crashes in the last 30 days.');
      expect(of([], days: 0).headline, 'No crashes in the last 30 days.');
    });
  });

  test('every kind of crash has plain words', () {
    CrashWords words(CrashKind kind, {String subject = '', String key = ''}) =>
        CrashWords.of(
          englishTexts,
          ExplanationTranslations.english,
          CrashGroup(kind: kind, subject: subject, key: key),
        );
    expect(words(CrashKind.appCrash, subject: 'explorer.exe').what,
        'Closed by itself');
    expect(
      words(CrashKind.blueScreen, subject: 'DPC_WATCHDOG_VIOLATION').what,
      'Blue screen, dpc watchdog violation',
    );
    expect(words(CrashKind.blueScreen).what, 'Blue screen');
    expect(
      words(CrashKind.unexpectedRestart, key: 'restart|power_button').what,
      'Forced off with the power button',
    );
    expect(
      words(CrashKind.unexpectedRestart, key: 'restart|unknown').what,
      'Restarted unexpectedly',
    );
    for (final kind in CrashKind.values) {
      final CrashWords(:name, :what, :sentence) = words(kind);
      for (final text in [name, what, sentence]) {
        expect(text, isNotEmpty, reason: kind.name);
      }
    }
  });

  test('details leave the long parts to the clipboard', () {
    final group = _appCrash(now);
    final facts = {
      for (final (name, value) in crashFacts(englishTexts, group)) name: value,
    };
    expect(facts['App'], 'Game.exe');
    expect(facts['File'], 'nvwgf2umx.dll');
    expect(facts['Belongs to'], 'Part of a device driver, NVIDIA Corporation');
    expect(facts['Error code'], '0xC0000005');
    expect(facts['Versions'], '2.1, 4 times\n2.0, 1 time');
    expect(facts, isNot(contains('Path')));

    final text = crashAsText(
      englishTexts,
      ExplanationTranslations.english,
      group,
    );
    expect(text, startsWith('Game Crashed\nGame closed unexpectedly'));
    expect(text, contains('What you can do: Update or reinstall the driver'));
    expect(text, contains(r'Path: C:\Windows\System32\DriverStore'));
    expect(text, contains('Versions: 2.1, 4 times; 2.0, 1 time'));
  });

  test('display helpers', () {
    expect(formatCrashCode(0xC0000005), '0xC0000005');
    expect(formatCrashCode(0x9F), '0x0000009F');
    expect(
      faultingModuleOriginLabel(englishTexts, FaultingModuleOrigin.driver),
      'Part of a device driver',
    );
    expect(
      faultingModuleOriginLabel(englishTexts, FaultingModuleOrigin.unknown),
      isEmpty,
    );
  });

  test('hidden app crashes are named for the whole type', () {
    final crash = TimelineEvent(
      providerName: 'Application Error',
      winEventId: 1000,
      title: 'Discord Crashed',
    );
    expect(hiddenEventTypeTitleOf(crash, crash.title), 'App crashes');
    final other = TimelineEvent(providerName: 'TPM-WMI', winEventId: 1801);
    expect(hiddenEventTypeTitleOf(other, 'Secure Boot'), 'Secure Boot');
  });

  group('page', () {
    late _CrashIpc ipc;
    late ShellNavigation navigation;
    late CrashDumpController dumps;

    Future<void> open(
      WidgetTester tester, {
      required List<CrashGroup> groups,
      Size size = const Size(1440, 900),
      double textScale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final logger = AppLogger();
      ipc = _CrashIpc(groups)
        ..recording = MetricRecording(
          enabled: true,
          oldestUnixMs: _daysAgo(now, 7),
          retentionDays: 7,
        );
      navigation = ShellNavigation();
      final settings = SettingsController(logger: logger);
      final library = TimelineLibraryController(logger: logger);
      final crashes = CrashHistoryController(ipc: ipc, logger: logger);
      dumps = CrashDumpController(logger: logger, reader: SampleDumpReader());
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PulseIpcClient>.value(value: ipc),
            ChangeNotifierProvider.value(value: navigation),
            ChangeNotifierProvider.value(value: crashes),
            ChangeNotifierProvider.value(value: dumps),
            ChangeNotifierProvider.value(value: library),
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider(
              create: (_) => ServiceLifecycleController(logger: logger),
            ),
            ...historyProviders(
              ipc: ipc,
              session: TimelineSessionController(
                ipc: ipc,
                settings: settings,
                logger: logger,
              ),
              library: library,
            ),
          ],
          child: MaterialApp(
            theme: PulseTheme.dark(),
            builder: (context, child) => MediaQuery.withClampedTextScaling(
              minScaleFactor: textScale,
              maxScaleFactor: textScale,
              child: child!,
            ),
            home: const Scaffold(body: CrashesPage(title: 'Crashes')),
          ),
        ),
      );
      ipc.connect();
      crashes.setPageVisible(true);
      await tester.pumpAndSettle();
    }

    final groups = [_blueScreen(now), _appCrash(now), _hang(now)];

    testWidgets('opens the most frequent crash and explains it',
        (tester) async {
      await open(tester, groups: groups);
      expect(find.text('Game crashed 5 times in 30 days.'), findsOneWidget);
      expect(find.byType(CrashLane), findsNWidgets(3));
      expect(find.text(_appCrash(now).summary), findsOneWidget);
      expect(find.text('What you can do'), findsOneWidget);

      // Another lane takes its place; a second click closes that.
      await tester.tap(find.text('Tool'));
      await tester.pumpAndSettle();
      expect(find.text(_appCrash(now).summary), findsNothing);
      expect(find.text(_hang(now).summary), findsOneWidget);
      await tester.tap(find.text('Tool'));
      await tester.pumpAndSettle();
      expect(find.text('What happened'), findsNothing);
    });

    testWidgets('a mark is a crash to go to', (tester) async {
      await open(tester, groups: groups);
      // Yesterday was recorded.
      await tester.tap(find.textContaining('Go to '));
      expect(navigation.pendingShellPage, PulseShellPages.health);
      final moment = Provider.of<MomentController>(
        tester.element(find.byType(CrashesPage)),
        listen: false,
      );
      expect(moment.pickedUnixMs, _daysAgo(now, 1));

      // The lane shows 30 days between the name and the count; the oldest
      // crash is 20 days back and older than the recording.
      final lane = tester.getRect(find.byType(CrashLane).at(1));
      final (left, right) = (372.0, 118.0);
      final width = lane.width - left - right;
      final ago = DateTime.now().millisecondsSinceEpoch - _daysAgo(now, 20);
      final share = 1 - ago / const Duration(days: 30).inMilliseconds;
      await tester.tapAt(
        Offset(lane.left + left + width * share, lane.center.dy),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('See what else Windows reported then.'),
        findsOneWidget,
      );
      await tester.tap(find.textContaining('Go to '));
      expect(navigation.pendingShellPage, PulseShellPages.timeline);
      expect(moment.pickedUnixMs, _daysAgo(now, 20));
      // Let the picked moment finish loading.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('copies the details and opens the Windows event',
        (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await open(tester, groups: groups);
      await tester.tap(find.text('Copy all details'));
      await tester.pump();
      expect(copied, contains('nvwgf2umx.dll'));

      await tester.tap(find.text('Show the Windows event'));
      await tester.pumpAndSettle();
      expect(ipc.openedRecords, [42]);
      expect(find.byType(EventSidePanel), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(EventSidePanel), findsNothing);
    });

    testWidgets('fits the smallest window and large text', (tester) async {
      for (final scale in [1.0, 1.5]) {
        await open(
          tester,
          groups: groups,
          size: const Size(1200, 742),
          textScale: scale,
        );
        expect(tester.takeException(), isNull, reason: 'text $scale');

        await dumps.open(sampleDumpFiles.keys.toList());
        await tester.pumpAndSettle();
        final showDrivers = find.text('Show all drivers');
        await tester.ensureVisible(showDrivers);
        await tester.pumpAndSettle();
        await tester.tap(showDrivers);
        await tester.pumpAndSettle();
        expect(find.text('Hide the drivers'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'dumps, text $scale');
      }
    });

    testWidgets('says so when nothing crashed', (tester) async {
      await open(tester, groups: []);
      expect(find.text('No crashes in the last 30 days.'), findsOneWidget);
      expect(find.byType(CrashDateAxis), findsNothing);
    });
  });
}
