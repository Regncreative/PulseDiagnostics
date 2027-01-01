// The Language setting in the real app: it applies at once, can follow
// Windows, and every translated text fits in the smallest window.

import 'dart:convert';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/pulse_app.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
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
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/platform/pulse_service_scm.dart';
import 'package:pulse/presentation/components/pulse_dot_chips.dart';
import 'package:pulse/presentation/components/pulse_top_bar.dart';
import 'package:pulse/presentation/settings/settings_category.dart';
import 'package:pulse/presentation/settings/settings_page.dart';
import 'package:pulse/presentation/shell/shell_page_stack.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/history_providers.dart';
import 'support/report_providers.dart';
import 'support/tooltip_finder.dart';

const _minimumWindow = Size(
  PulseTokens.windowMinWidth,
  PulseTokens.windowMinHeight,
);

final _turkish = lookupPulseLocalizations(const Locale('tr'));

class _StoppedScm implements PulseServiceScm {
  @override
  PulseServiceScmSnapshot query() =>
      const PulseServiceScmSnapshot(state: PulseServiceScmState.stopped);
}

/// Never connects, so no page waits for data.
class _OfflineIpc extends PulseIpcClient {
  @override
  Future<void> start() async {}
}

/// The fonts of the app, so that widths are the real ones.
Future<void> _loadFonts() async {
  final manifest =
      jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(entry['family'] as String);
    for (final font in (entry['fonts'] as List).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

Future<SettingsController> _pumpApp(
  WidgetTester tester, {
  required String language,
}) async {
  final messenger = tester.binding.defaultBinaryMessenger;
  for (final channel in const ['window_manager', 'flutter_acrylic']) {
    messenger.setMockMethodCallHandler(
      MethodChannel(channel),
      (call) async => call.method.startsWith('is') ? false : null,
    );
  }
  tester.view.physicalSize = _minimumWindow;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(_loadFonts);

  SharedPreferences.setMockInitialValues({'interface.language': language});
  final logger = AppLogger();
  final ipc = _OfflineIpc();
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
              ServiceLifecycleController(logger: logger, scm: _StoppedScm())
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
          create: (_) => InventoryController(
            ipc: ipc,
            logger: logger,
            windowsVersion: '"Windows 11 Pro" 10.0 (Build 26100)',
          ),
        ),
        reportsProvider(ipc: ipc, logger: logger),
        ...historyProviders(ipc: ipc, session: timeline, library: library),
      ],
      child: const PulseApp(),
    ),
  );
  await _settle(tester);
  return settings;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Removes the app so that its timers stop before the test ends.
Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

Finder _inTopBar(String label) => find.descendant(
  of: find.byType(PulseTopBar),
  matching: find.text(label),
);

Finder _inSettings(String text) => find.descendant(
  of: find.byType(SettingsPage),
  matching: find.text(text),
);

/// Settings has an icon, so its name is only in the tooltip.
Future<void> _openSettings(
  WidgetTester tester,
  PulseLocalizations texts,
) async {
  await tester.tap(findTooltip('${texts.pageSettings} (Ctrl+7)'));
  await _settle(tester);
}

void _expectNothingCutOff(Finder where, String reason) {
  final paragraphs = find.descendant(
    of: where,
    matching: find.byType(RichText),
  );
  for (final element in paragraphs.evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    final text = '$reason: ${paragraph.text.toPlainText()}';
    expect(paragraph.didExceedMaxLines, isFalse, reason: text);
    if (paragraph.softWrap) continue;
    expect(
      paragraph.getMaxIntrinsicWidth(double.infinity),
      lessThanOrEqualTo(paragraph.size.width + 0.5),
      reason: text,
    );
  }
}

void main() {
  testWidgets('choosing a language applies at once and keeps the page', (
    tester,
  ) async {
    final settings = await _pumpApp(tester, language: 'en');
    await _openSettings(tester, englishTexts);
    expect(_inSettings('App language'), findsOneWidget);
    final page = tester.state<State>(find.byType(SettingsPage));

    expect(_inSettings('Same as Windows'), findsWidgets);
    await tester.tap(_inSettings('Türkçe'));
    await _settle(tester);

    expect(settings.language, 'tr');
    expect(_inSettings('Uygulama dili'), findsOneWidget);
    expect(_inSettings('App language'), findsNothing);
    for (final label in [
      _turkish.pageTimeline,
      _turkish.pageCrashes,
      _turkish.pageHealth,
      _turkish.pageHistory,
    ]) {
      expect(_inTopBar(label), findsOneWidget);
    }
    expect(
      tester.widget<ShellPageStack>(find.byType(ShellPageStack)).index,
      isNot(0),
      reason: 'still on Settings',
    );
    expect(
      tester.state<State>(find.byType(SettingsPage)),
      same(page),
      reason: 'the page keeps its state',
    );
    await _close(tester);
  });

  testWidgets('Same as Windows follows the display language', (tester) async {
    tester.platformDispatcher.localesTestValue = const [
      Locale('tr', 'TR'),
      Locale('en', 'US'),
    ];
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await _pumpApp(tester, language: 'system');
    expect(_inTopBar(_turkish.pageTimeline), findsOneWidget);

    // A language Pulse does not have falls back to English.
    tester.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
    await _settle(tester);
    expect(_inTopBar('Timeline'), findsOneWidget);
    await _close(tester);
  });

  for (final locale in PulseLocalizations.supportedLocales) {
    testWidgets('$locale: nothing is cut off in the smallest window', (
      tester,
    ) async {
      final texts = lookupPulseLocalizations(locale);
      final settings = await _pumpApp(tester, language: locale.languageCode);
      await settings.setSystemNotifications(true);
      await settings.setNotificationsPaused(true);
      await settings.setAccentPreset('custom');
      await _settle(tester);
      _expectNothingCutOff(find.byType(PulseTopBar), 'top row');

      await _openSettings(tester, texts);
      for (final category in SettingsCategoryId.values) {
        await tester.tap(
          find.widgetWithText(PulseDotChip, category.label(texts)),
        );
        await _settle(tester);
        expect(tester.takeException(), isNull, reason: category.name);
        // Everything is built, also what has to be scrolled to.
        _expectNothingCutOff(find.byType(SettingsPage), category.name);
        if (category == SettingsCategoryId.privacy) {
          expect(
            tester.getRect(_inSettings(texts.keptLater)).left,
            greaterThan(tester.getRect(_inSettings(texts.keptNow)).right),
            reason: 'the word after now is not below its mark',
          );
        }
      }
      await _close(tester);
    });
  }
}
