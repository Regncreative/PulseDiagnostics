import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/moment_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/service_lifecycle_controller.dart';
import 'package:pulse/application/shell_navigation.dart';
import 'package:pulse/application/timeline_library_controller.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/application/timeline_window_controller.dart';
import 'package:pulse/application/week_history_controller.dart';
import 'package:pulse/features/explanations/explanation_translations.dart';
import 'package:pulse/features/history/history_week.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/presentation/history/history_page.dart';
import 'package:pulse/presentation/shell/app_shell.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/history_providers.dart';
import 'support/recorded_day.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  HistoryDay day({
    List<TimelineEvent> events = const [],
    bool Function(int unixMs)? recordedAt,
    double cpu = 5,
    int? oldestUnixMs,
    List<PowerPeriod> power = const [],
  }) {
    final from = at(0, 0);
    return HistoryDay(
      date: DateTime(2026, 12, 16),
      events: events,
      history: MetricHistory(
        fromUnixMs: from,
        toUnixMs: at(24, 0),
        minutesPerPoint: 1,
        oldestUnixMs: oldestUnixMs ?? at(0, 0, day: 10),
        powerPeriods: power,
        points: [
          for (var t = from; t < at(24, 0); t += kMinuteMs)
            if (recordedAt?.call(t) ?? true)
              MetricPoint(startUnixMs: t, cpu: (cpu * 10).round()),
        ],
      ),
    );
  }

  group('a day in a sentence', () {
    test('names the worst event and counts the other problems', () {
      final d = day(
        events: [
          recordedEvent(at(22, 0), 'DNS timed out', severity: Severity.warning),
          recordedEvent(at(21, 47), 'Discord crashed'),
          recordedEvent(at(15, 31), 'A service stopped'),
        ],
      );
      expect(d.sentenceIn(englishTexts, ExplanationTranslations.english), 'Discord crashed at 21:47, and 1 more problem.');
      expect(d.countIn(englishTexts), '2 problems');
      expect([for (final g in d.groups) g.latest.title], [
        'Discord crashed',
        'A service stopped',
        'DNS timed out',
      ]);
    });

    test('counts events with the same title as one', () {
      final d = day(
        events: [
          for (final hour in [20, 18, 9])
            recordedEvent(
              at(hour, 0),
              'DNS timed out',
              severity: Severity.warning,
            ),
        ],
      );
      expect(d.sentenceIn(englishTexts, ExplanationTranslations.english), 'DNS timed out, 3 times.');
      expect(d.countIn(englishTexts), '3 warnings');
      expect(d.groups.single.count, 3);
      expect(d.groups.single.latest.timestampUnixMs, at(20, 0));
    });

    test('without events it says how busy the PC was', () {
      expect(day().sentenceIn(englishTexts, ExplanationTranslations.english), 'A quiet day.');
      expect(day().recordedIn(englishTexts), '24 h recorded');
      final busy = day(cpu: 95, recordedAt: (t) => t < at(2, 10));
      expect(busy.sentenceIn(englishTexts, ExplanationTranslations.english), 'Your PC was busy for 2 h 10 min.');
      expect(busy.countIn(englishTexts), 'No problems');
    });

    test('an empty day says why', () {
      bool never(int _) => false;
      expect(
        day(recordedAt: never, oldestUnixMs: 0).sentenceIn(englishTexts, ExplanationTranslations.english),
        'Pulse was not recording yet.',
      );
      expect(day(recordedAt: never).sentenceIn(englishTexts, ExplanationTranslations.english), 'Nothing was recorded.');
      expect(
        day(
          recordedAt: never,
          power: [
            PowerPeriod(
              startUnixMs: at(0, 0, day: 15),
              endUnixMs: at(0, 0, day: 17),
              state: PowerState.off,
            ),
          ],
        ).sentenceIn(englishTexts, ExplanationTranslations.english),
        'Your PC was asleep or off.',
      );
      expect(day(recordedAt: never).recordedIn(englishTexts), 'Nothing recorded');
    });
  });

  group('a week in a sentence', () {
    test('names what happened most', () {
      final week = HistoryWeek([
        day(events: [recordedEvent(at(21, 47), 'Discord crashed')]),
        day(
          events: [
            recordedEvent(at(9, 0), 'Discord crashed'),
            recordedEvent(at(8, 0), 'A service stopped'),
          ],
        ),
      ]);
      expect(week.titleIn(englishTexts), 'Windows reported 3 problems in the last 2 days.');
      expect(week.detailIn(englishTexts, ExplanationTranslations.english), 'Most often: Discord crashed, 2 times.');
    });

    test('is quiet without problems', () {
      expect(HistoryWeek([day()]).titleIn(englishTexts), 'All was quiet in the last day.');
      final warned = HistoryWeek([
        day(
          events: [
            recordedEvent(at(9, 0), 'DNS timed out',
                severity: Severity.warning),
          ],
        ),
        day(),
      ]);
      expect(warned.titleIn(englishTexts), 'No problems in the last 2 days.');
      expect(warned.detailIn(englishTexts, ExplanationTranslations.english), '1 warning, no errors.');
    });
  });

  group('the page', () {
    late RecordedIpc ipc;
    late ShellNavigation navigation;

    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<BuildContext> open(
      WidgetTester tester, {
      void Function(RecordedIpc ipc)? prepare,
    }) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final logger = AppLogger();
      ipc = RecordedIpc();
      prepare?.call(ipc);
      ipc.connect();
      navigation = ShellNavigation();
      final library = TimelineLibraryController(logger: logger);
      await library.load();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PulseIpcClient>.value(value: ipc),
            ChangeNotifierProvider.value(value: navigation),
            ChangeNotifierProvider(
              create: (_) => ServiceLifecycleController(logger: logger),
            ),
            ...historyProviders(
              ipc: ipc,
              session: TimelineSessionController(
                ipc: ipc,
                settings: SettingsController(logger: logger),
                logger: logger,
              ),
              library: library,
              clock: () => kRecordedNow,
            ),
          ],
          child: MaterialApp(
            theme: PulseTheme.dark(),
            home: const Scaffold(body: HistoryPage(title: 'History')),
          ),
        ),
      );
      final context = tester.element(find.byType(HistoryPage));
      Provider.of<WeekHistoryController>(context, listen: false)
          .setPageVisible(true);
      await tester.pumpAndSettle();
      return context;
    }

    Future<void> close(WidgetTester tester) =>
        tester.pumpWidget(const SizedBox.shrink());

    testWidgets('has a row for each of seven days, today opened',
        (tester) async {
      await open(
        tester,
        prepare: (ipc) => ipc.events = [
          recordedEvent(at(21, 47), 'Discord crashed'),
          recordedEvent(at(9, 0, day: 14), 'A service stopped'),
          recordedEvent(at(9, 0, day: 9), 'Too long ago'),
        ],
      );
      expect(
        find.text('Windows reported 2 problems in the last 7 days.'),
        findsOneWidget,
      );
      for (final date in ['Wednesday 16 December', 'Thursday 10 December']) {
        expect(find.text(date), findsOneWidget);
      }
      expect(find.text('Wednesday 9 December'), findsNothing);
      // The sentence of the day and the button for its event.
      expect(find.textContaining('Discord crashed'), findsNWidgets(2));
      expect(find.text('Show this day on the Timeline'), findsOneWidget);
      await close(tester);
    });

    testWidgets('an event opens on the Timeline', (tester) async {
      final context = await open(
        tester,
        prepare: (ipc) =>
            ipc.events = [recordedEvent(at(9, 0, day: 14), 'A service stopped')],
      );
      final moment = Provider.of<MomentController>(context, listen: false);
      await tester.tap(find.text('Monday 14 December'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('A service stopped'));
      await tester.pumpAndSettle();
      expect(moment.pickedUnixMs, at(9, 0, day: 14));
      expect(moment.openEvent?.title, 'A service stopped');
      expect(navigation.pendingShellPage, PulseShellPages.timeline);
      await close(tester);
    });

    testWidgets('a whole day opens on the Timeline', (tester) async {
      final context = await open(tester);
      await tester.tap(find.text('Tuesday 15 December'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show this day on the Timeline'));
      await tester.pumpAndSettle();
      final window =
          Provider.of<TimelineWindowController>(context, listen: false);
      expect(window.fromUnixMs, at(0, 0, day: 15));
      expect(window.toUnixMs, at(0, 0, day: 16));
      expect(navigation.pendingShellPage, PulseShellPages.timeline);
      await close(tester);
    });

    testWidgets('says that recording has just started', (tester) async {
      await open(
        tester,
        prepare: (ipc) => ipc
          ..isMissing = ((unixMs) => unixMs < at(14, 5))
          ..recording =
              MetricRecording(enabled: true, oldestUnixMs: at(14, 5)),
      );
      expect(
        find.textContaining('Pulse started recording at 14:05.'),
        findsOneWidget,
      );
      expect(find.text('Pulse was not recording yet.'), findsNWidgets(6));
      await close(tester);
    });

    testWidgets('leads to Settings while recording is off', (tester) async {
      await open(
        tester,
        prepare: (ipc) => ipc
          ..isMissing = ((_) => true)
          ..recording = MetricRecording(enabled: false),
      );
      expect(find.textContaining('Recording is off'), findsOneWidget);
      await tester.tap(find.text('Open Settings'));
      expect(navigation.pendingShellPage, PulseShellPages.settings);
      await close(tester);
    });
  });
}
