import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse/presentation/health/resource_usage.dart';
import 'package:pulse/presentation/health/widgets/all_apps_table.dart';
import 'package:pulse/presentation/health/widgets/live_rows.dart';
import 'package:pulse/presentation/health/widgets/process_inventory/app_group_engine.dart';
import 'package:pulse/presentation/health/widgets/process_inventory/process_inventory_store.dart';
import 'package:pulse/presentation/health/widgets/resource_chart.dart';

import 'screenshots/sample_data.dart';
import 'support/tooltip_finder.dart';

/// The two lists of System Health with the invented apps of the screenshots.
void main() {
  late List<ResourceReading> readings;
  late List<RunningApp> apps;

  // Real letters: the test font is far wider, and what fits is the question.
  setUpAll(() async {
    await (FontLoader('Geist')
          ..addFont(rootBundle.load('assets/fonts/Geist-Medium.ttf')))
        .load();
  });

  setUp(() {
    final now = DateTime(2026, 5, 4, 9);
    final view = HealthViewState();
    for (var i = 0; i < 60; i++) {
      view.applySample(sampleHealthSample(now, i));
    }
    final sample = view.sample!;
    final store = ProcessInventoryStore()
      ..applyUpdate(sampleProcesses(sample, 0))
      ..debugSetApplicationPids(sampleWindowPids());
    final usage = AppUsageAverager()..add(store.allEntries());
    readings = ResourceReading.all(englishTexts, view);
    apps = usage.usageOf(
      AppGroupEngine.build(englishTexts, store),
      store.entry,
    );
  });

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(1200, 800),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: PulseTheme.dark(),
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: child!,
        ),
        home: Scaffold(body: child),
      ),
    );
    await tester.pump();
  }

  Widget rows({
    List<RunningApp>? of,
    bool waiting = false,
    HealthPanelKind open = HealthPanelKind.cpu,
    void Function(Object)? onDone,
  }) =>
      LiveRows(
        readings: readings,
        apps: waiting ? null : of ?? apps,
        open: open,
        onOpen: onDone ?? (_) {},
        onOpenDetails: (kind) => onDone?.call('details of ${kind.title}'),
        onOpenApp: (app) => onDone?.call(app.id),
      );

  testWidgets('every row names its resource, scale and heaviest app',
      (tester) async {
    await pump(tester, rows());
    for (final reading in readings) {
      expect(find.text(reading.kind.title), findsOneWidget);
    }
    expect(find.text('GB of 32'), findsOneWidget);
    for (final time in ['60 seconds ago', '30 seconds ago', 'Now']) {
      expect(find.text(time), findsOneWidget);
    }
    expect(find.byType(ResourceChart), findsNWidgets(5));
    // Only the open row lists more than the heaviest app.
    expect(find.text('Desktop Window Manager'), findsWidgets);
    expect(find.text('Visual Studio Code'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^Show \d+ more$')), findsOneWidget);
  });

  testWidgets('a higher window lists more apps', (tester) async {
    int hidden() => int.parse(
          RegExp(r'\d+').firstMatch(
            tester
                .widget<Text>(find.textContaining(RegExp(r'^Show \d+ more$')))
                .data!,
          )![0]!,
        );
    await pump(tester, rows());
    final inLowWindow = hidden();
    await pump(tester, rows(), size: const Size(1920, 1000));
    expect(hidden(), lessThan(inLowWindow));
  });

  testWidgets('rows fit in a small window and with large text',
      (tester) async {
    for (final (size, scale) in [
      (const Size(950, 560), 1.0),
      (const Size(1200, 650), 1.6),
    ]) {
      await pump(tester, rows(), size: size, textScale: scale);
      expect(tester.takeException(), isNull, reason: '$size × $scale');
    }
  });

  testWidgets('screen readers open a row, its details and an app',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final done = <Object>[];
    await pump(tester, rows(open: HealthPanelKind.memory, onDone: done.add));
    final cpu = find.bySemanticsLabel(RegExp('^CPU: .*Most used by '));
    final chrome = find.bySemanticsLabel(
      RegExp(r'^Google Chrome\n.* GB$'),
    );
    expect(
      tester.getSemantics(cpu),
      isSemantics(isButton: true, isExpanded: false, hasTapAction: true),
    );
    expect(
      tester.getSemantics(chrome),
      isSemantics(isButton: true, hasTapAction: true),
    );
    await tester.tap(cpu);
    await tester.tap(chrome);
    await tester.tap(find.text('All details'));
    expect(done, [HealthPanelKind.cpu, 'chrome.exe', 'details of Memory']);
    semantics.dispose();
  });

  testWidgets('the open row says what is missing', (tester) async {
    await pump(tester, rows(waiting: true));
    expect(find.text('Waiting for the list of apps…'), findsOneWidget);
    await pump(tester, rows(of: const []));
    expect(find.text('No app is using it right now.'), findsOneWidget);
    readings = ResourceReading.all(englishTexts, HealthViewState());
    await pump(tester, rows(of: const []));
    expect(find.text('Windows reports no values for this.'), findsOneWidget);
  });

  testWidgets('pointing at a chart reads out a second', (tester) async {
    await pump(tester, rows());
    final chart = find.byType(ResourceChart).first;
    final drawing = find.descendant(
      of: chart,
      matching: find.byType(CustomPaint),
    );
    expect(drawing, isNot(paints..circle()));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(chart));
    await tester.pump();
    expect(drawing, paints..circle()..circle());
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(drawing, isNot(paints..circle()));
    expect(tester.takeException(), isNull);
  });

  group('all apps', () {
    Widget table({int? selected, ValueChanged<int>? onSelect}) => AllAppsTable(
          readings: readings,
          apps: apps,
          selectedPid: selected,
          onSelect: onSelect ?? (_) {},
        );

    double top(WidgetTester tester, String text) =>
        tester.getTopLeft(find.text(text)).dy;

    testWidgets('by name in sections, by use as one list', (tester) async {
      await pump(tester, table());
      expect(find.text('Apps (6)'), findsOneWidget);
      expect(top(tester, 'Discord'), lessThan(top(tester, 'Google Chrome')));

      await tester.tap(find.text('Memory'));
      await tester.pump();
      expect(find.text('Apps (6)'), findsNothing);
      expect(
        top(tester, 'Google Chrome'),
        lessThan(top(tester, 'Visual Studio Code')),
      );
      expect(top(tester, 'Service Host'), lessThan(top(tester, 'Discord')));

      await tester.tap(find.text('Name'));
      await tester.pump();
      expect(find.text('Apps (6)'), findsOneWidget);
    });

    testWidgets('an app opens to its processes', (tester) async {
      final selected = <int>[];
      await pump(tester, table(onSelect: selected.add));
      await tester.tap(findTooltip('Show its processes').first);
      await tester.pump();
      final process = 'Discord.exe (PID ${samplePid('Discord.exe') + 4})';
      expect(find.text(process), findsOneWidget);
      await tester.tap(find.text(process));
      await tester.tap(find.text('Google Chrome'));
      expect(selected, [
        samplePid('Discord.exe') + 4,
        samplePid('chrome.exe'),
      ]);
      await tester.tap(findTooltip('Hide its processes'));
      await tester.pump();
      expect(find.text(process), findsNothing);
    });

    testWidgets('fits beside the details and with large text', (tester) async {
      for (final (size, scale) in [
        (const Size(950, 700), 1.0),
        (const Size(1200, 800), 1.6),
      ]) {
        await pump(tester, table(), size: size, textScale: scale);
        expect(tester.takeException(), isNull, reason: '$size × $scale');
      }
    });
  });
}
