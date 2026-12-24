// Renders moving pictures of the real Pulse UI with the sample data, frame by
// frame, for the promo video. No real PC data ever appears in them.
//
// Run from apps/pulse_app with PULSE_VIDEO_FRAMES set to a folder:
//   flutter test test/screenshots/video_frames.dart
//
// Writes, for every language:
//   <language>/moment/<number>.png   the Timeline going back to a crash
//   <language>/health/<number>.png   System Health, one frame per second
//   <language>/<page>.png            Crashes, History and the Assistant's answer
//   <language>/moments.json          the time shown in each Timeline frame
// Not part of the regular test run.

import 'dart:convert';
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

const _windowSize = Size(1440, 900);
const _pixelRatio = 2.0;

/// For the page the video shows from closest up.
const _closeUpPixelRatio = 4.0;

/// The video goes back to this problem, counted from now.
const _problemsBack = 2;

/// Where the way back to the problem starts, in minutes after it, and how many
/// minutes one frame moves.
const _startsAfterMinutes = 36;
const _minutesPerFrame = 1;

/// Longer than the pause after which the page asks for the apps of a minute.
const _framePause = Duration(milliseconds: 160);

final _framesDir = Platform.environment['PULSE_VIDEO_FRAMES'];
final _shotKey = GlobalKey();

void main() {
  for (final language in const ['en', 'tr']) {
    testWidgets('frames for the promo video ($language)', (tester) async {
      await _renderFrames(tester, '${_framesDir!}/$language', language);
    }, skip: _framesDir == null);
  }
}

Future<void> _capture(
  WidgetTester tester,
  String path, {
  double pixelRatio = _pixelRatio,
}) async {
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_shotKey));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

/// Lets the answers of the sample service arrive and be drawn.
Future<void> _step(WidgetTester tester) async {
  await tester.pump(_framePause);
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pump();
}

String _number(int index) => index.toString().padLeft(3, '0');

Future<void> _renderFrames(
  WidgetTester tester,
  String folder,
  String language,
) async {
  final reportError = FlutterError.onError;
  FlutterError.onError = (details) {
    // A debug-only Material check, not an error in the pictures.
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

  final ipc = SampleIpc(DateTime.now())
    ..debugSetStatusForTest(const IpcStatus(state: IpcConnectionState.connecting));
  await tester.pumpWidget(await tester.runAsync(() => sampleApp(ipc, key: _shotKey, language: language)) as Widget);
  await tester.pump();
  ipc.debugSetStatusForTest(
    const IpcStatus(state: IpcConnectionState.connected, serviceVersion: kAppVersion),
  );
  await settle(tester, seconds: 3);

  final moment = Provider.of<MomentController>(
    tester.element(find.byType(PulseTopBar)),
    listen: false,
  )..selectResource(HealthPanelKind.gpu);
  final problem = moment.problems[_problemsBack - 1];
  final times = <String>[];
  Future<void> frame(int unixMs) async {
    await _capture(tester, '$folder/moment/${_number(times.length)}.png');
    final time = DateTime.fromMillisecondsSinceEpoch(unixMs);
    times.add('${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}');
  }

  for (var minutes = _startsAfterMinutes; minutes > 0; minutes -= _minutesPerFrame) {
    final time = problem.timestampUnixMs + minutes * Duration.millisecondsPerMinute;
    moment.pick(time);
    await _step(tester);
    await frame(time);
  }
  moment.openEventAt(problem);
  await settle(tester);
  await frame(problem.timestampUnixMs);
  File('$folder/moments.json').writeAsStringSync(jsonEncode({'times': times}));

  moment.backToNow();
  final texts = lookupPulseLocalizations(Locale(language));
  await openPage(tester, texts.pageHealth);
  for (var second = 0; second < sampleHealthSeconds; second++) {
    ipc.emitHealth(second);
    await _step(tester);
    await _capture(tester, '$folder/health/${_number(second)}.png');
  }

  await openPage(tester, texts.pageCrashes);
  await _capture(tester, '$folder/crashes.png');
  await openPage(tester, texts.pageHistory);
  await _capture(tester, '$folder/history.png');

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
  await _capture(
    tester,
    '$folder/assistant.png',
    pixelRatio: _closeUpPixelRatio,
  );

  await tester.pumpWidget(const SizedBox.shrink());
  await settle(tester, seconds: 1);
  await tester.runAsync(ipc.close);
}
