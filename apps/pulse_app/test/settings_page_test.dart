import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/assistant_controller.dart';
import 'package:pulse/application/client_frame_metrics.dart';
import 'package:pulse/application/crash_dump_controller.dart';
import 'package:pulse/application/crash_history_controller.dart';
import 'package:pulse/application/diagnostics_controller.dart';
import 'package:pulse/application/inventory_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/shell_navigation.dart';
import 'package:pulse/application/timeline_library_controller.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/application/update_check_controller.dart';
import 'package:pulse/assistant/local_ai_provider.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/l10n/dates.dart';
import 'package:pulse/logging/app_log_file.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/platform/export_writer.dart';
import 'package:pulse/platform/github_release_client.dart';
import 'package:pulse/platform/local_ai_token_store.dart';
import 'package:pulse/platform/pulse_deployment.dart';
import 'package:pulse/platform/saved_files.dart';
import 'package:pulse/presentation/components/pulse_button.dart';
import 'package:pulse/presentation/components/pulse_dot_chips.dart';
import 'package:pulse/presentation/components/pulse_switch.dart';
import 'package:pulse/presentation/settings/settings_category.dart';
import 'package:pulse/presentation/settings/settings_page.dart';
import 'package:pulse/presentation/settings/widgets/settings_frame.dart';
import 'package:pulse/presentation/utils/pulse_formatters.dart';
import 'package:pulse_protocol/pulse_constants.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/app_fonts.dart';
import 'support/history_providers.dart';
import 'support/recorded_day.dart';
import 'support/report_providers.dart';

const _minWindow = Size(PulseTokens.windowMinWidth, PulseTokens.windowMinHeight);

class _SettingsIpc extends RecordedIpc {
  @override
  Future<DiagnosticsSnapshot> getDiagnosticsSnapshot() async =>
      DiagnosticsSnapshot(
        windowsEdition: 'Windows 11 Pro',
        windowsVersion: '10.0.26100',
      );
}

class _FakeReleases implements LatestReleaseSource {
  int asked = 0;

  @override
  Future<ReleaseInfo> latest() async {
    asked++;
    return ReleaseInfo(
      version: '99.0.0',
      pageUrl: Uri.parse(
        'https://github.com/Regncreative/PulseDiagnostics/releases/tag/v99.0.0',
      ),
    );
  }
}

class _Page {
  _Page(this.settings, this.ipc, this.keys, this.releases, this.library);

  final SettingsController settings;
  final _SettingsIpc ipc;
  final MemoryLocalAiTokenStore keys;
  final _FakeReleases releases;
  final TimelineLibraryController library;
}

Future<_Page> _open(
  WidgetTester tester, {
  Size window = _minWindow,
  double textScale = 1,
  bool connected = true,
  MetricRecording? recording,
  Directory? downloads,
  ValueNotifier<bool>? isOnScreen,
  SettingsCategoryId? category,
}) async {
  await tester.binding.setSurfaceSize(window);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues({});
  final logger = AppLogger();
  final ipc = _SettingsIpc();
  if (recording != null) ipc.recording = recording;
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
  final frames = ClientFrameMetrics();
  final keys = MemoryLocalAiTokenStore('a key');
  final releases = _FakeReleases();
  final navigation = ShellNavigation();
  if (category != null) navigation.openSettings(category);
  if (connected) ipc.connect();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<PulseIpcClient>.value(value: ipc),
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: library),
        ChangeNotifierProvider.value(value: timeline),
        ChangeNotifierProvider.value(value: navigation),
        ChangeNotifierProvider(
          create: (_) => DiagnosticsController(
            ipc: ipc,
            timeline: timeline,
            settings: settings,
            logger: logger,
            frameMetrics: frames,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => UpdateCheckController(
            settings: settings,
            logger: logger,
            source: releases,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => AssistantController(
            settings: settings,
            tokenStore: keys,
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
          create: (_) => InventoryController(
            ipc: ipc,
            logger: logger,
            windowsVersion: '"Windows 11 Pro" 10.0 (Build 26100)',
          ),
        ),
        ...historyProviders(ipc: ipc, session: timeline, library: library),
        reportsProvider(
          ipc: ipc,
          logger: logger,
          writer: ExportWriter(downloadsDirectory: () async => downloads),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: PulseLocalizations.localizationsDelegates,
        supportedLocales: PulseLocalizations.supportedLocales,
        theme: PulseTheme.dark(),
        builder: (context, child) {
          PulseThemeScope.current = context.pulseTheme;
          return MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          );
        },
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: isOnScreen ?? ValueNotifier(true),
            builder: (context, enabled, child) =>
                TickerMode(enabled: enabled, child: child!),
            child: const SettingsPage(title: 'Settings'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return _Page(settings, ipc, keys, releases, library);
}

Future<void> _choose(WidgetTester tester, SettingsCategoryId category) async {
  final chip = find.widgetWithText(
    PulseDotChip,
    category.label(englishTexts),
  );
  await tester.ensureVisible(chip);
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

Finder _switch(String label) =>
    find.byWidgetPredicate((w) => w is PulseSwitch && w.label == label);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// A button in the row of the setting or of the kept data [name].
Finder _button(String name, String label) => find.descendant(
      of: find
          .ancestor(of: find.text(name), matching: find.byType(Row))
          .first,
      matching: find.widgetWithText(PulseButton, label),
    );

/// Ends with an empty window, which stops the timers of the page.
void _testPage(String name, Future<void> Function(WidgetTester tester) body) =>
    testWidgets(name, (tester) async {
      await body(tester);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });

void main() {
  setUpAll(loadAppFonts);
  tearDown(() {
    PulseThemeScope.closeRows = false;
    WindowsPulseDeployment.debugResetCacheForTest();
  });

  for (final (window, scale) in [
    (_minWindow, 1.0),
    (_minWindow, 1.3),
    (const Size(1440, 900), 1.0),
  ]) {
    _testPage('every part fits $window with text at $scale', (tester) async {
      final page = await _open(tester, window: window, textScale: scale);
      await page.settings.setSystemNotifications(true);
      await page.settings.setNotificationsPaused(true);
      await page.settings.setAccentPreset('custom');
      await page.settings.setExportDirectory(
        r'C:\Users\Sample\Documents\A folder with a long name\Pulse reports',
      );
      for (final category in SettingsCategoryId.values) {
        await _choose(tester, category);
        expect(tester.takeException(), isNull, reason: category.name);
      }
    });
  }

  _testPage('the look is one sentence and can be put back', (tester) async {
    final page = await _open(tester);
    expect(find.text('Dark, lime, normal text.'), findsOneWidget);

    await _tap(tester, find.text('Light'));
    await _tap(tester, find.text('Purple'));
    await _tap(tester, _switch('Closer rows'));
    expect(find.text('Light, purple, normal text.'), findsOneWidget);
    expect(page.settings.themeMode, 'light');
    expect(page.settings.compactMode, isTrue);

    await _tap(tester, find.text('Reset the look'));
    expect(find.text('Dark, lime, normal text.'), findsOneWidget);
    expect(page.settings.compactMode, isFalse);
  });

  _testPage('an own color is used once it has six digits', (tester) async {
    final page = await _open(tester);
    await _tap(tester, find.text('Your own'));
    final before = page.settings.customAccentArgb;

    await tester.enterText(find.byType(TextField), '12AB');
    await tester.pumpAndSettle();
    expect(page.settings.customAccentArgb, before);

    await tester.enterText(find.byType(TextField), '12AB34');
    await tester.pumpAndSettle();
    expect(page.settings.customAccentArgb, 0xFF12AB34);
    expect(find.text('Dark, your own color, normal text.'), findsOneWidget);
  });

  _testPage('without movement there is no speed of it', (tester) async {
    await _open(tester);
    expect(find.text('Speed of movement'), findsOneWidget);
    await _tap(tester, _switch('Movement'));
    expect(find.text('Speed of movement'), findsNothing);
  });

  _testPage('says whether Pulse stays and which alerts come',
      (tester) async {
    final page = await _open(tester, category: SettingsCategoryId.start);
    expect(find.text('Pulse ends when you close its window.'), findsOneWidget);
    expect(find.text('Wait before telling the same again'), findsNothing);

    await _tap(tester, _switch('Stay when the window is closed'));
    await _tap(tester, _switch('Tell me when something is wrong'));
    expect(find.text('Pulse stays when you close its window.'), findsOneWidget);
    await _tap(tester, find.text('15'));
    expect(page.settings.notificationCooldownMinutes, 15);

    await page.settings.setNotificationsPaused(true);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Go on'));
    expect(page.settings.notificationsPaused, isFalse);
    expect(find.text('Alerts are paused'), findsNothing);
  });

  _testPage('says that no events come in, so no alert either',
      (tester) async {
    final page = await _open(tester, category: SettingsCategoryId.timeline);
    await _tap(tester, _switch('Show new events as they happen'));
    expect(page.settings.liveMonitoringEnabled, isFalse);
    expect(
      find.text('New events do not come in by themselves.'),
      findsOneWidget,
    );
    await _choose(tester, SettingsCategoryId.start);
    expect(
      find.textContaining('You turned that off for the Timeline.'),
      findsOneWidget,
    );
  });

  _testPage('hidden events can be shown again', (tester) async {
    final page = await _open(tester, category: SettingsCategoryId.timeline);
    expect(
      find.text('The Timeline holds the newest 500 events.'),
      findsOneWidget,
    );
    await page.library.hideEventType(
      TimelineEvent(providerName: 'Sample-Provider', winEventId: 42),
      title: 'A sample event',
    );
    await tester.pumpAndSettle();
    expect(find.text('Sample-Provider, event 42'), findsOneWidget);

    await _tap(tester, find.text('Show again'));
    expect(page.library.hiddenEventTypes, isEmpty);
    expect(find.text('A sample event'), findsNothing);

    await _tap(tester, find.text('10,000'));
    expect(page.settings.maxStoredEvents, 10000);
  });

  group('Privacy and history', () {
    _testPage('lists everything Pulse keeps', (tester) async {
      await _open(tester, category: SettingsCategoryId.privacy);
      for (final name in [
        'Recorded history',
        'Timeline',
        'Reports you saved',
        'The log of Pulse',
        'Settings',
      ]) {
        expect(find.text(name), findsWidgets, reason: name);
      }
      expect(
        find.textContaining('Deleted after $kAppLogRetentionDays days'),
        findsOneWidget,
      );
      expect(find.text('4.0 KiB'), findsOneWidget);
      expect(find.text('None yet'), findsOneWidget);
      expect(
        find.textContaining('look through a file before you share it'),
        findsOneWidget,
      );
    });

    _testPage('names every day once, however wide the window is',
        (tester) async {
      await _open(
        tester,
        category: SettingsCategoryId.privacy,
        window: const Size(3440, 1400),
      );
      final yesterday = englishTexts.dayAndMonth(
        DateTime.now().subtract(const Duration(days: 1)),
      );
      expect(find.text(yesterday), findsOneWidget);
    });

    _testPage('counts saved reports again when the page is back',
        (tester) async {
      final downloads =
          Directory.systemTemp.createTempSync('pulse_downloads');
      addTearDown(() => downloads.deleteSync(recursive: true));
      void save(String name) => File('${downloads.path}/Pulse/Reports/$name')
          .createSync(recursive: true);
      // Reads the disk, which the clock of the test does not wait for.
      Future<void> settle() async {
        for (var i = 0; i < 20; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
          await tester.pumpAndSettle();
        }
      }

      save('pulse-crashes.pdf');
      final isOnScreen = ValueNotifier(true);
      await _open(
        tester,
        category: SettingsCategoryId.privacy,
        downloads: downloads,
        isOnScreen: isOnScreen,
      );
      await settle();
      expect(find.text('1 file'), findsNWidgets(2)); // and the settings

      isOnScreen.value = false;
      await tester.pumpAndSettle();
      save('pulse-timeline.csv');
      isOnScreen.value = true;
      await settle();
      expect(find.text('2 files'), findsOneWidget);
    });

    _testPage('the history can be turned off and kept', (tester) async {
      final page = await _open(tester, category: SettingsCategoryId.privacy);
      await _tap(tester, _switch('Record how busy this PC is'));
      await _tap(tester, find.text('Turn off, keep it for now'));
      expect(page.ipc.recording.enabled, isFalse);
      expect(page.ipc.recording.oldestUnixMs, isNot(0));
      expect(find.text('Off for everyone who uses this PC.'), findsOneWidget);
    });

    _testPage('the history is deleted only after asking', (tester) async {
      final page = await _open(tester, category: SettingsCategoryId.privacy);
      final delete = _button('Recorded history', 'Delete');

      await _tap(tester, delete);
      await _tap(tester, find.text('Cancel'));
      expect(page.ipc.recording.oldestUnixMs, isNot(0));

      await _tap(tester, delete);
      await _tap(tester, find.widgetWithText(TextButton, 'Delete'));
      expect(page.ipc.recording.oldestUnixMs, 0);
      expect(page.ipc.recording.enabled, isTrue);
      expect(find.text('Nothing yet'), findsOneWidget);
      expect(tester.widget<PulseButton>(delete).onPressed, isNull);
    });

    _testPage('says why nothing is recorded', (tester) async {
      await _open(
        tester,
        category: SettingsCategoryId.privacy,
        recording: MetricRecording(
          enabled: true,
          retentionDays: 7,
          problem: RecordingProblem.cannotWrite,
        ),
      );
      expect(
        find.textContaining('The history cannot be written right now'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    _testPage('without the service nothing can be changed', (tester) async {
      await _open(
        tester,
        category: SettingsCategoryId.privacy,
        connected: false,
      );
      expect(find.text('PulseService is not connected.'), findsOneWidget);
      final toggle =
          tester.widget<PulseSwitch>(_switch('Record how busy this PC is'));
      expect(toggle.onChanged, isNull);
    });

    _testPage('looking for updates starts with the switch', (tester) async {
      final page = await _open(tester, category: SettingsCategoryId.privacy);
      expect(page.releases.asked, 0);
      await _tap(tester, _switch('Look for updates'));
      expect(page.settings.checkUpdatesAutomatically, isTrue);
      expect(page.releases.asked, 1);
    });

    _testPage('the Store edition never asks for updates', (tester) async {
      WindowsPulseDeployment.debugSetPackagedForTest(true);
      await _open(tester, category: SettingsCategoryId.privacy);
      expect(find.text('Look for updates'), findsNothing);
      await _choose(tester, SettingsCategoryId.updates);
      expect(
        find.text('The Microsoft Store keeps it up to date.'),
        findsOneWidget,
      );
      expect(find.text('Look now'), findsNothing);
    });

    _testPage('reset forgets choices, hidden events and the key',
        (tester) async {
      final page = await _open(tester, category: SettingsCategoryId.privacy);
      await page.settings.setTextScale(1.2);
      await page.library.hideEventType(
        TimelineEvent(providerName: 'Sample-Provider', winEventId: 42),
        title: 'A sample event',
      );
      await tester.pumpAndSettle();
      final reset = _button('Settings', 'Reset');

      await _tap(tester, reset);
      await _tap(tester, find.text('Cancel'));
      expect(page.settings.textScale, 1.2);
      expect(page.keys.read(), 'a key');

      await _tap(tester, reset);
      await _tap(tester, find.widgetWithText(TextButton, 'Reset'));
      expect(page.settings.textScale, 1);
      expect(page.library.hiddenEventTypes, isEmpty);
      expect(page.keys.read(), isNull);
      expect(page.ipc.recording.oldestUnixMs, isNot(0));
    });
  });

  _testPage('the Assistant has ports but no address', (tester) async {
    final page = await _open(tester, category: SettingsCategoryId.assistant);
    expect(find.text('127.0.0.1 : '), findsNWidgets(2));
    expect(find.text('1234'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '70000');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter a port from'), findsOneWidget);
    expect(page.settings.assistantOllamaPort, 11434);

    await tester.enterText(find.byType(TextField).first, '12000');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(page.settings.assistantOllamaPort, 12000);

    await _tap(tester, find.text('Remove'));
    expect(page.keys.read(), isNull);
    expect(find.text('Add key'), findsOneWidget);
  });

  _testPage('a newer Pulse becomes the headline', (tester) async {
    await _open(tester, category: SettingsCategoryId.updates);
    expect(find.text('You have Pulse $kAppVersion.'), findsOneWidget);
    expect(find.text('Windows 11 Pro 10.0.26100'), findsOneWidget);
    await _tap(tester, find.text('Look now'));
    expect(find.text('Pulse 99.0.0 is out.'), findsOneWidget);
    expect(find.text('Open its page'), findsOneWidget);
  });

  _testPage('files go back to Downloads', (tester) async {
    final page = await _open(tester, category: SettingsCategoryId.advanced);
    expect(find.text('Files you save go to Downloads.'), findsOneWidget);
    await page.settings.setExportDirectory(r'D:\Reports');
    await tester.pumpAndSettle();
    expect(find.text('Files you save go to your own folder.'), findsOneWidget);
    await _tap(tester, find.text('Use Downloads'));
    expect(page.settings.exportDirectory, isEmpty);
  });

  test('counts only the files of Pulse', () async {
    final folder = await Directory.systemTemp.createTemp('pulse_saved');
    addTearDown(() => folder.delete(recursive: true));
    File add(String name) => File('${folder.path}/$name')
      ..createSync(recursive: true)
      ..writeAsStringSync('x');
    add('pulse-crashes.pdf').setLastModifiedSync(DateTime(2026, 12, 2));
    add('Reports/pulse-timeline.csv')
        .setLastModifiedSync(DateTime(2026, 12, 1));
    add('letter.docx').setLastModifiedSync(DateTime(2020));

    final own = await findSavedFiles(folder, withSubfolders: true);
    expect(own.count, 2);
    expect(own.oldest, DateTime(2026, 12, 1));
    final chosen = await findSavedFiles(folder, withSubfolders: false);
    expect(chosen.count, 1);
    final missing = await findSavedFiles(
      Directory('${folder.path}/missing'),
      withSubfolders: true,
    );
    expect(missing.count, 0);
    expect(missing.oldest, isNull);
  });

  test('odd values fall on the closest choice', () {
    expect(nearestChoice(333, const [500, 2000]), 500);
    expect(nearestChoice(40, const [5, 15, 30, 60]), 30);
    expect(PulseFormatters.grouped(999), '999');
    expect(PulseFormatters.grouped(1234567), '1,234,567');
  });
}
