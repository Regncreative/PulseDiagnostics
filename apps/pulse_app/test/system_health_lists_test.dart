import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse/presentation/health/resource_usage.dart';
import 'package:pulse/presentation/health/widgets/all_apps_table.dart';
import 'package:pulse/presentation/health/widgets/process_inventory/app_group_engine.dart';
import 'package:pulse/presentation/health/widgets/process_inventory/process_inventory_store.dart';
import 'package:pulse/presentation/health/widgets/resource_chart.dart';
import 'package:pulse/presentation/health/widgets/resource_columns.dart';

import 'screenshots/sample_data.dart';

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
    readings = ResourceReading.all(view);
    apps = usage.usageOf(AppGroupEngine.build(store), store.entry);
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

  Widget columns({
    List<RunningApp>? of,
    bool waiting = false,
    HealthPanelKind? open,
    String? marked,
    void Function(HealthPanelKind)? onOpen,
    void Function(String)? onMark,
  }) =>
      ResourceColumns(
        readings: readings,
        apps: waiting ? null : of ?? apps,
        waitingNote: 'Waiting for the list of apps…',
        openDetails: open,
        markedApp: marked,
        onOpenDetails: onOpen ?? (_) {},
        onMarkApp: onMark ?? (_) {},
      );

  testWidgets('every column names its resource, scale and heaviest app',
      (tester) async {
    await pump(tester, columns());
    for (final reading in readings) {
      expect(find.text(reading.kind.title), findsOneWidget);
      expect(find.text(reading.maximum.label), findsWidgets);
    }
    expect(find.text('60 seconds ago'), findsNWidgets(5));
    // Chrome uses all five resources, so it is listed in each column.
    expect(find.text('Google Chrome'), findsNWidgets(5));
    final leader = AppUsage.ranked(apps, HealthPanelKind.gpu).first;
    expect(leader.name, 'Desktop Window Manager');
  });

  testWidgets('columns keep their width in a small window and large text',
      (tester) async {
    for (final (size, scale) in [
      (const Size(700, 600), 1.0),
      (const Size(1200, 800), 1.6),
    ]) {
      await pump(tester, columns(), size: size, textScale: scale);
      expect(tester.takeException(), isNull, reason: '$size × $scale');
    }
  });

  testWidgets('screen readers open details and mark an app', (tester) async {
    final semantics = tester.ensureSemantics();
    final done = <Object>[];
    await pump(
      tester,
      columns(
        open: HealthPanelKind.memory,
        marked: 'chrome.exe',
        onOpen: done.add,
        onMark: done.add,
      ),
    );
    final cpu = find.bySemanticsLabel(RegExp('^CPU: .*Open details'));
    final memory = find.bySemanticsLabel(RegExp('^Memory: .*Close details'));
    final chrome = find.bySemanticsLabel(RegExp(r'^Google Chrome, .* GB$'));
    expect(
      tester.getSemantics(cpu),
      isSemantics(isButton: true, isSelected: false, hasTapAction: true),
    );
    expect(
      tester.getSemantics(memory),
      isSemantics(isButton: true, isSelected: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(chrome),
      isSemantics(isButton: true, isSelected: true, hasTapAction: true),
    );
    await tester.tap(cpu);
    await tester.tap(chrome);
    expect(done, [HealthPanelKind.cpu, 'chrome.exe']);
    semantics.dispose();
  });

  testWidgets('columns say what is missing', (tester) async {
    await pump(tester, columns(waiting: true));
    expect(find.text('Waiting for the list of apps…'), findsNWidgets(5));
    await pump(tester, columns(of: const []));
    expect(find.text('No app is using it right now.'), findsNWidgets(5));
    readings = ResourceReading.all(HealthViewState());
    await pump(tester, columns(of: const []));
    expect(find.text('Windows reports no values for this.'), findsNWidgets(5));
  });

  testWidgets('pointing at a chart reads out a second', (tester) async {
    await pump(tester, columns());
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
      await tester.tap(find.byTooltip('Show its processes').first);
      await tester.pump();
      final process = 'Discord.exe (PID ${samplePid('Discord.exe') + 4})';
      expect(find.text(process), findsOneWidget);
      await tester.tap(find.text(process));
      await tester.tap(find.text('Google Chrome'));
      expect(selected, [
        samplePid('Discord.exe') + 4,
        samplePid('chrome.exe'),
      ]);
      await tester.tap(find.byTooltip('Hide its processes'));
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
