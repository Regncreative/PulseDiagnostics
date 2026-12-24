import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/features/history/widgets/history_chart.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import 'support/recorded_day.dart';

void main() {
  late RecordedIpc ipc;
  late List<int> picked;
  late List<String> opened;
  const width = 720.0;

  setUp(() {
    picked = [];
    opened = [];
    ipc = RecordedIpc()
      ..powerPeriods = [
        PowerPeriod(
          startUnixMs: at(20, 14),
          endUnixMs: at(20, 25),
          state: PowerState.asleep,
        ),
      ]
      ..events = [
        recordedEvent(at(21, 46), 'Driver restarted',
            severity: Severity.warning),
        recordedEvent(at(21, 47), 'Discord closed'),
      ];
  });

  Future<void> pump(
    WidgetTester tester, {
    HistoryChartStyle style = HistoryChartStyle.big,
    MetricHistory? history,
    int? pickedUnixMs,
  }) =>
      tester.pumpWidget(
        MaterialApp(
          theme: PulseTheme.dark(),
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              height: 200,
              child: HistoryChart(
                history: history,
                fromUnixMs: at(20, 14),
                toUnixMs: at(22, 14),
                resource: HealthPanelKind.gpu,
                events: ipc.events,
                style: style,
                pickedUnixMs: pickedUnixMs,
                window: (fromUnixMs: at(21, 0), toUnixMs: at(22, 0)),
                onPick: picked.add,
                onOpenEvent: (event) => opened.add(event.title),
                semanticLabel: 'Graphics card',
              ),
            ),
          ),
        ),
      );

  double xOf(int hour, int minute) =>
      (at(hour, minute) - at(20, 14)) / (120 * kMinuteMs) * width;

  testWidgets('draws in every style, with and without recorded values',
      (tester) async {
    final history = await ipc.getMetricHistory(
      from: DateTime(2026, 12, 16, 20, 14),
      to: kRecordedNow,
      maxPoints: 120,
      includePowerPeriods: true,
    );
    for (final style in [
      HistoryChartStyle.big,
      HistoryChartStyle.strip,
      HistoryChartStyle.day,
      HistoryChartStyle.openDay,
    ]) {
      await pump(tester, style: style);
      await pump(
        tester,
        style: style,
        history: history,
        pickedUnixMs: at(21, 47),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('an event at the start does not cover the name of the resource',
      (tester) async {
    ipc.events = [recordedEvent(at(20, 21), 'Service failed')];
    for (final style in [HistoryChartStyle.big, HistoryChartStyle.openDay]) {
      await pump(tester, style: style);
      final chart = find.descendant(
        of: find.byType(HistoryChart),
        matching: find.byType(CustomPaint),
      );
      final canvas = _TextBoundsCanvas();
      tester.widget<CustomPaint>(chart).painter!.paint(
            canvas,
            tester.getSize(chart),
          );
      // The icon, the name of the resource and at least one time.
      expect(canvas.texts.length, greaterThan(2));
      for (final (index, text) in canvas.texts.indexed) {
        for (final other in canvas.texts.skip(index + 1)) {
          expect(text.overlaps(other), isFalse, reason: '$text and $other');
        }
      }
    }
  });

  testWidgets('a click opens the event under it or picks the minute',
      (tester) async {
    await pump(tester);
    // Two events a minute apart: the error is marked, not the warning.
    await tester.tapAt(Offset(xOf(21, 46) - 2, 10));
    await tester.tapAt(Offset(xOf(21, 0), 100));
    expect(opened, ['Discord closed']);
    expect(picked, [at(21, 0)]);
  });

  testWidgets('dragging follows the pointer and stays on the chart',
      (tester) async {
    await pump(tester);
    final drag = await tester.startGesture(Offset(xOf(21, 0), 100));
    await drag.moveTo(Offset(xOf(21, 10), 100));
    await drag.moveTo(Offset(xOf(21, 20), 100));
    await drag.moveTo(const Offset(-50, 100));
    await drag.up();
    expect(picked, contains(at(21, 20)));
    expect(picked.last, at(20, 14));
  });

  testWidgets('pointing reads out without moving the picked minute',
      (tester) async {
    final history = await ipc.getMetricHistory(
      from: DateTime(2026, 12, 16, 20, 14),
      to: kRecordedNow,
      maxPoints: 120,
      includePowerPeriods: true,
    );
    await pump(tester, history: history);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset(xOf(20, 16), 100));
    await mouse.moveTo(Offset(xOf(21, 30), 100));
    await tester.pump();
    await mouse.moveTo(const Offset(900, 500));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(picked, isEmpty);
    expect(find.bySemanticsLabel('Graphics card'), findsOneWidget);
  });
}

/// Where a painter writes. Measured at once: it disposes its texts.
class _TextBoundsCanvas extends TestRecordingCanvas {
  final List<Rect> texts = [];

  @override
  void drawParagraph(ui.Paragraph paragraph, Offset offset) =>
      texts.add(offset & Size(paragraph.longestLine, paragraph.height));
}
