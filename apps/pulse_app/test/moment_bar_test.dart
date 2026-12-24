import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/moment_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/timeline_library_controller.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/features/history/widgets/history_chart.dart';
import 'package:pulse/features/history/widgets/moment_bar.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/history_providers.dart';
import 'support/recorded_day.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<MomentController> pumpBar(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final logger = AppLogger();
    final ipc = RecordedIpc()
      ..events = [recordedEvent(at(20, 55), 'Discord crashed')]
      ..connect();
    final library = TimelineLibraryController(logger: logger);
    await library.load();
    await tester.pumpWidget(
      MultiProvider(
        providers: historyProviders(
          ipc: ipc,
          session: TimelineSessionController(
            ipc: ipc,
            settings: SettingsController(logger: logger),
            logger: logger,
          ),
          library: library,
          clock: () => kRecordedNow,
        ),
        child: MaterialApp(
          theme: PulseTheme.dark(),
          home: const Scaffold(body: MomentBar(showsWindow: true)),
        ),
      ),
    );
    final moment = Provider.of<MomentController>(
      tester.element(find.byType(MomentBar)),
      listen: false,
    )..setPageVisible(true);
    await tester.pumpAndSettle();
    return moment;
  }

  testWidgets('shows the time now, and goes to the last problem and back',
      (tester) async {
    final moment = await pumpBar(tester);
    expect(find.text('22:14'), findsOneWidget);
    expect(find.text('This is now'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous problem'));
    await tester.pumpAndSettle();
    expect(find.text('20:55'), findsWidgets);
    expect(moment.openEvent?.title, 'Discord crashed');

    await tester.tap(find.text('Back to now'));
    await tester.pumpAndSettle();
    expect(moment.isNow, isTrue);
    expect(find.text('22:14'), findsOneWidget);
    moment.setPageVisible(false);
  });

  testWidgets('a click on the strip picks that time', (tester) async {
    final moment = await pumpBar(tester);
    final strip = tester.getRect(find.byType(HistoryChart));
    await tester.tapAt(strip.center);
    await tester.pumpAndSettle();
    expect(moment.pickedUnixMs, isNotNull);
    expect(moment.pickedUnixMs, closeTo(at(10, 14), 20 * kMinuteMs));
    moment.setPageVisible(false);
  });
}
