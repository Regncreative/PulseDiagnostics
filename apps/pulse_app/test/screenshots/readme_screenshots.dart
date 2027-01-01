// Renders the README and website screenshots from the real Pulse UI with the
// sample data in sample_data.dart, so no real PC data ever appears in them.
//
// Run from apps/pulse_app:
//   flutter test test/screenshots/readme_screenshots.dart
//
// Writes docs/readme/<name>.png and the same in Turkish, for README.tr.md and
// the Turkish Store page, as docs/readme/tr/<name>.png. When the website
// checkout sits next to this repository (../pulse-web), the English ones also
// go to public/screens/<name>.png; set
// PULSE_WEB_SCREENS to that folder when the repository is reached through
// another path (for example a subst drive). Set PULSE_STORE_SCREENS to a folder
// to also get every page in twice the size for the Microsoft Store, as
// <language>/<number>-<name>.png, in French too. Not part of the regular test run:
// `flutter test` only picks up files ending in _test.dart.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/application/assistant_controller.dart';
import 'package:pulse/application/moment_controller.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/presentation/components/pulse_top_bar.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse/presentation/health/widgets/process_inventory/process_window_classifier.dart';
import 'package:pulse_protocol/pulse_constants.dart';

import '../support/app_fonts.dart';
import 'sample_app.dart';
import 'sample_data.dart';

/// Window size of the screenshots (logical pixels) and output scales. The Store
/// takes pictures of up to 3840 x 2160 pixels.
const _windowSize = Size(1440, 900);
const _pixelRatio = 1.0;
const _storePixelRatio = 2.0;

/// The Timeline shows this problem, counted back from now.
const _problemsBack = 2;

/// Output file per screen: README name, website name (null = not used).
const _outputs = <String, (String?, String?)>{
  'timeline': ('timeline', 'timeline'),
  'crashes': ('crashes', 'crashes'),
  'health': ('system-health', 'health'),
  'history': ('history', 'history'),
  'inventory': ('inventory', 'inventory'),
  'reports': ('reports', 'reports'),
  'diagnostics': ('diagnostics', null),
  'assistant': ('assistant', 'assistant'),
  'settings': ('settings', null),
};

/// Languages of the Store page. Those without a README get no README pictures.
const _languages = ['en', 'tr', 'fr'];

/// Folder of the pictures in each language of the README.
const _readmeDirs = {'en': '../../docs/readme', 'tr': '../../docs/readme/tr'};
final _websiteDir = Platform.environment['PULSE_WEB_SCREENS'] ??
    '../../../pulse-web/public/screens';

final _storeDir = Platform.environment['PULSE_STORE_SCREENS'];

final _shotKey = GlobalKey();

Future<void> _capture(
  WidgetTester tester,
  String screen,
  String language,
) async {
  final (readmeName, websiteName) = _outputs[screen]!;
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_shotKey));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: _pixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final bytes = data!.buffer.asUint8List();
    final readmeDir = _readmeDirs[language];
    if (readmeName != null && readmeDir != null) {
      File('$readmeDir/$readmeName.png').writeAsBytesSync(bytes);
    }
    if (language == 'en' &&
        websiteName != null &&
        Directory(_websiteDir).existsSync()) {
      File('$_websiteDir/$websiteName.png').writeAsBytesSync(bytes);
    }
    if (_storeDir != null) {
      final large = await boundary.toImage(pixelRatio: _storePixelRatio);
      final png = await large.toByteData(format: ui.ImageByteFormat.png);
      final number = _outputs.keys.toList().indexOf(screen) + 1;
      File('$_storeDir/$language/$number-$screen.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    }
  });
}

void main() {
  for (final language in _languages) {
    // Without a folder for the Store there is nothing to draw for it.
    if (!_readmeDirs.containsKey(language) && _storeDir == null) continue;
    testWidgets('README, website and Store screenshots ($language)', (tester) async {
      await _renderScreens(tester, language);
    });
  }
}

Future<void> _renderScreens(WidgetTester tester, String language) async {
  final texts = lookupPulseLocalizations(Locale(language));
  // A debug-only Material check (ListTile ink inside a coloured box) is
  // not an error in the screenshots; anything else still fails the run.
  final reportError = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('ListTile background color')) return;
    reportError?.call(details);
  };
  addTearDown(() => FlutterError.onError = reportError);
  tester.view.physicalSize = _windowSize;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(loadAppFonts);
  mockPlatformChannels();
  ProcessWindowClassifier.debugApplicationPids = sampleWindowPids();
  addTearDown(() => ProcessWindowClassifier.debugApplicationPids = null);

  final now = DateTime.now();
  final ipc = SampleIpc(now)
    ..debugSetStatusForTest(const IpcStatus(state: IpcConnectionState.connecting));
  await tester.pumpWidget(await tester.runAsync(() => sampleApp(ipc, key: _shotKey, language: language)) as Widget);
  await tester.pump();
  // The connecting → connected edge loads every page, as in the app.
  ipc.debugSetStatusForTest(
    const IpcStatus(state: IpcConnectionState.connected, serviceVersion: kAppVersion),
  );
  await settle(tester, seconds: 3);
  // A picked moment shows what the Timeline is for: an event, and what was
  // using the PC then.
  final moment = Provider.of<MomentController>(
    tester.element(find.byType(PulseTopBar)),
    listen: false,
  )..selectResource(HealthPanelKind.gpu);
  for (var i = 0; i < _problemsBack; i++) {
    moment.goToPreviousProblem();
    await settle(tester);
  }
  await _capture(tester, 'timeline', language);
  moment.backToNow();

  await openPage(tester, texts.pageCrashes);
  await _capture(tester, 'crashes', language);

  await openPage(tester, texts.pageHealth);
  for (var i = 0; i < sampleHealthSeconds; i++) {
    ipc.emitHealth(i);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await settle(tester);
  await _capture(tester, 'health', language);

  await openPage(tester, texts.pageHistory);
  await _capture(tester, 'history', language);

  await openPage(tester, texts.pageInventory);
  await _capture(tester, 'inventory', language);

  await openPage(tester, texts.pageReports);
  await _capture(tester, 'reports', language);

  await openPage(tester, texts.pageDiagnostics);
  await _capture(tester, 'diagnostics', language);

  await openPage(tester, texts.pageAssistant);
  final assistant = Provider.of<AssistantController>(
    tester.element(find.byType(PulseTopBar)),
    listen: false,
  );
  await settle(tester);
  await tester.runAsync(assistant.refreshConnection);
  await settle(tester);
  assistant.ask(sampleAssistantQuestions[language]!);
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await settle(tester, seconds: 3);
  await _capture(tester, 'assistant', language);

  await tester.tap(
    find.byWidgetPredicate(
      (widget) =>
          widget is Tooltip &&
          (widget.message ?? '').startsWith(texts.pageSettings),
    ),
  );
  await settle(tester);
  await _capture(tester, 'settings', language);

  // Tear the app down so its timers stop before the test ends.
  await tester.pumpWidget(const SizedBox.shrink());
  await settle(tester, seconds: 1);
  await tester.runAsync(ipc.close);
}
