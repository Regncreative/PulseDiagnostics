import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/application/metric_recording_controller.dart';
import 'package:pulse/application/moment_controller.dart';
import 'package:pulse/application/timeline_library_controller.dart';
import 'package:pulse/features/explanations/explanation_translations.dart';
import 'package:pulse/features/history/moment_sentence.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/recorded_day.dart';

MomentSentence? _sentence(MomentController moment) =>
    moment.sentence(englishTexts, ExplanationTranslations.english);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late RecordedIpc ipc;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ipc = RecordedIpc()
      ..apps = [MinuteAppUsage(executable: 'blender.exe', gpu: 870)]
      ..events = [
        recordedEvent(at(21, 47), 'Discord closed'),
        recordedEvent(at(21, 46), 'Driver restarted',
            severity: Severity.warning),
        recordedEvent(at(9, 0), 'Windows started', severity: Severity.info),
        recordedEvent(at(18, 0, day: 14), 'Printer stopped'),
      ];
  });

  /// Runs [body] with a controller of a visible page at [kRecordedNow].
  void momentTest(
    String description,
    Future<void> Function(WidgetTester tester, MomentController moment) body,
  ) {
    testWidgets(description, (tester) async {
      final logger = AppLogger();
      final started = tester.binding.clock.now();
      final recording = MetricRecordingController(ipc: ipc, logger: logger);
      final moment = MomentController(
        ipc: ipc,
        recording: recording,
        library: TimelineLibraryController(logger: logger),
        logger: logger,
        clock: () => kRecordedNow
            .add(tester.binding.clock.now().difference(started)),
      );
      ipc.connect();
      moment.setPageVisible(true);
      await tester.pump(const Duration(seconds: 1));
      await body(tester, moment);
      moment.dispose();
      recording.dispose();
    });
  }

  momentTest('loads the last 24 hours, their problems and the latest apps', (tester, moment) async {
    expect(moment.isNow, isTrue);
    // With the hour before, for the charts of the first moments.
    expect(moment.history!.points, hasLength(25 * 60));
    expect(moment.problems.map((e) => e.title), [
      'Discord closed', 'Driver restarted', //
    ]);
    expect(ipc.appRequests, [at(22, 13)]);
    expect(moment.apps!.first.id, 'blender.exe');
    expect(_sentence(moment), isNull);
  });

  momentTest('follows the clock, and asks for power periods only after a gap', (tester, moment) async {
    ipc.historyRequests.clear();
    await tester.pump(const Duration(minutes: 2, seconds: 15));
    expect(moment.toUnixMs, at(22, 16));
    expect(ipc.historyRequests.map((r) => r.power), everyElement(isFalse));

    // The page was hidden for ten minutes.
    moment.setPageVisible(false);
    ipc.historyRequests.clear();
    await tester.pump(const Duration(minutes: 10));
    expect(ipc.historyRequests, isEmpty);
    moment.setPageVisible(true);
    await tester.pump(const Duration(seconds: 1));
    expect(ipc.historyRequests.single.power, isTrue);
  });

  momentTest('a picked minute stays while time goes on', (tester, moment) async {
    ipc.appRequests.clear();
    moment
      ..pick(at(21, 40) + 30000)
      ..pick(at(21, 47) + 1000);
    await tester.pump(const Duration(seconds: 1));
    expect(moment.pickedUnixMs, at(21, 47));
    expect(ipc.appRequests, [at(21, 47)], reason: 'only where it stopped');
    expect(_sentence(moment)!.title, 'Discord closed at 21:47.');

    await tester.pump(const Duration(minutes: 3, seconds: 15));
    expect(moment.pickedUnixMs, at(21, 47));
    expect(moment.toUnixMs, at(22, 17));

    moment.backToNow();
    await tester.pump(const Duration(seconds: 1));
    expect(moment.isNow, isTrue);
    expect(moment.apps, isNotNull);
  });

  momentTest('steps through minutes and problems, and past the last one to now', (tester, moment) async {
    expect(moment.problemAfter(), isNull);
    moment.goToPreviousProblem();
    expect(moment.pickedUnixMs, at(21, 47));
    moment.goToPreviousProblem();
    expect(moment.pickedUnixMs, at(21, 46));
    expect(moment.problemBefore(), isNull);
    moment.goToNextProblem();
    expect(moment.pickedUnixMs, at(21, 47));
    moment.goToNextProblem();
    expect(moment.isNow, isTrue);

    moment.step(-1);
    expect(moment.pickedUnixMs, at(22, 13));
    moment.step(-1);
    expect(moment.pickedUnixMs, at(22, 12));
    moment.step(2);
    expect(moment.isNow, isTrue);
  });

  momentTest('an older moment moves the 24 hours there and back', (tester, moment) async {
    moment.pick(at(18, 0, day: 14));
    expect(moment.history, isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(moment.toUnixMs, at(6, 0, day: 15));
    // With the hour after, for the charts of the last moments.
    expect(moment.history!.toUnixMs, at(7, 0, day: 15));
    expect(_sentence(moment)!.title, 'Printer stopped at 18:00 on Mon 14 Dec.');
    await tester.pump(const Duration(minutes: 5));
    expect(moment.toUnixMs, at(6, 0, day: 15));

    moment.backToNow();
    await tester.pump(const Duration(seconds: 1));
    expect(moment.toUnixMs, at(22, 19));
  });

  momentTest('deleting the history empties the charts', (tester, moment) async {
    await moment.recording.change(enabled: false, deleteHistory: true);
    await tester.pump(const Duration(seconds: 1));
    expect(moment.history!.points, isEmpty);
    expect(moment.apps, isNull);
    expect(moment.point, isNull);
  });

  momentTest('the resource is shared', (tester, moment) async {
    var told = 0;
    moment
      ..addListener(() => told++)
      ..selectResource(HealthPanelKind.gpu)
      ..selectResource(HealthPanelKind.gpu);
    expect(told, 1);
  });
}
