import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/features/crashes/crash_history_summary.dart';
import 'package:pulse/features/crashes/widgets/crash_overview_header.dart';
import 'package:pulse/features/timeline/timeline_incident_engine.dart';
import 'package:pulse/features/timeline/widgets/timeline_event_tile.dart';
import 'package:pulse/features/timeline/widgets/timeline_missed_range_row.dart';
import 'package:pulse/presentation/components/pulse_button.dart';
import 'package:pulse/presentation/components/pulse_focus.dart';
import 'package:pulse/presentation/components/pulse_nav_rail.dart';
import 'package:pulse/presentation/components/pulse_segmented_control.dart';
import 'package:pulse/presentation/health/health_cards.dart';
import 'package:pulse/presentation/health/health_overview_bento.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse_protocol/pulse_wire.dart';

/// Narrator and other assistive tools press a control through Windows UI
/// Automation. Flutter on Windows offers that only for a semantics node that
/// is marked as a button and keeps its tap action: without the first Windows
/// sees plain text, without the second the press does nothing.
void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Center(child: child)),
        ),
      );

  /// Presses the button [finder] belongs to the way assistive tools do.
  void press(WidgetTester tester, Finder finder) {
    final node = tester.getSemantics(finder);
    expect(node, isSemantics(isButton: true, hasTapAction: true));
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        type: SemanticsAction.tap,
        viewId: tester.view.viewId,
        nodeId: node.id,
      ),
    );
  }

  /// Labels of all buttons on screen. Fails if an enabled one does nothing, or
  /// if one sits inside another: Windows then lists the same control twice.
  List<String> buttons(WidgetTester tester) {
    final labels = <String>[];
    void visit(SemanticsNode node, {required bool insideButton}) {
      final data = node.getSemanticsData();
      final isButton = data.flagsCollection.isButton;
      if (isButton) {
        expect(insideButton, isFalse, reason: 'nested button: ${data.label}');
        if (data.flagsCollection.isEnabled != Tristate.isFalse) {
          expect(
            data.hasAction(SemanticsAction.tap),
            isTrue,
            reason: 'button without action: ${data.label}',
          );
        }
        labels.add(data.label);
      }
      node.visitChildren((child) {
        visit(child, insideButton: insideButton || isButton);
        return true;
      });
    }

    visit(
      tester.getSemantics(find.byType(Scaffold)),
      insideButton: false,
    );
    return labels;
  }

  testWidgets('navigation rail items open their page', (tester) async {
    final semantics = tester.ensureSemantics();
    final opened = <int>[];
    await pump(
      tester,
      SizedBox(
        height: 600,
        child: PulseNavRail(
          selectedIndex: 0,
          onSelected: opened.add,
          primaryItems: const [
            PulseNavItem(label: 'Timeline', icon: Icons.list, pageIndex: 0),
            PulseNavItem(label: 'Health', icon: Icons.favorite, pageIndex: 2),
          ],
          secondaryItems: const [
            PulseNavItem(label: 'Settings', icon: Icons.tune, pageIndex: 6),
          ],
        ),
      ),
    );

    press(tester, find.bySemanticsLabel(RegExp('Health')));
    press(tester, find.bySemanticsLabel(RegExp('Settings')));
    expect(opened, [2, 6]);
    semantics.dispose();
  });

  testWidgets('health cards open their details', (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await pump(
      tester,
      HealthHeroCard(
        metric: const HealthMetric(
          id: 'cpu',
          title: 'CPU',
          value: '12',
          unit: '%',
          description: '',
          status: HealthStatus.good,
          icon: Icons.memory,
        ),
        onTap: () => taps++,
      ),
    );

    press(tester, find.bySemanticsLabel('CPU: 12 %'));
    expect(taps, 1);
    semantics.dispose();
  });

  testWidgets('shared controls are buttons', (tester) async {
    final semantics = tester.ensureSemantics();
    final done = <String>[];
    await pump(
      tester,
      Column(
        children: [
          PulseButton(label: 'Export', onPressed: () => done.add('button')),
          PulseButton(
            label: 'Cancel',
            variant: PulseButtonVariant.secondary,
            onPressed: () => done.add('secondary'),
          ),
          PulseSegmentedControl<int>(
            segments: const [
              PulseSegment(value: 0, label: 'All'),
              PulseSegment(value: 1, label: 'Favorites'),
            ],
            selected: 0,
            onChanged: (v) => done.add('segment $v'),
          ),
          TimelineEventTile(
            event: TimelineEvent(
              eventId: 'e1',
              timestampUnixMs: 1000,
              title: 'Windows restarted Explorer',
            ),
            isFirst: true,
            isLast: true,
            onTap: () => done.add('event'),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(buttons(tester), hasLength(5));
    press(tester, find.text('Export'));
    press(tester, find.text('Cancel'));
    press(tester, find.text('Favorites'));
    press(tester, find.text('Windows restarted Explorer'));
    expect(done, ['button', 'secondary', 'segment 1', 'event']);
    expect(
      tester.getSemantics(find.text('All')),
      isSemantics(isButton: true, isSelected: true),
    );
    semantics.dispose();
  });

  testWidgets('each System Health tile is one button', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    final opened = <HealthPanelKind>[];
    final view = HealthViewState()
      ..applySample(
        HealthSample(
          cpuPercent: 12,
          uptimeMs: 3600000,
          gpuPercent: 3,
          gpuTempC: 34,
          hasGpuTempC: true,
        ),
      );
    await pump(
      tester,
      HealthOverviewBento(
        view: view,
        selectedPanel: null,
        onSelect: opened.add,
        gap: 12,
      ),
    );

    final labels = buttons(tester);
    expect(labels, hasLength(5));
    // What the tile shows besides its value is still read.
    expect(labels, contains(allOf(startsWith('System pulse: '), contains('Up for'))));
    expect(labels, contains(allOf(startsWith('GPU: '), contains('34'))));
    press(tester, find.bySemanticsLabel(RegExp('^GPU: ')));
    expect(opened, [HealthPanelKind.gpu]);
    semantics.dispose();
  });

  testWidgets('each crash category is one button', (tester) async {
    final semantics = tester.ensureSemantics();
    CrashCategory? picked;
    await pump(
      tester,
      SizedBox(
        width: 780,
        child: CrashOverviewHeader(
          summary: CrashHistorySummary.from(
            CrashHistory(days: 30),
            now: DateTime(2026, 12, 20),
          ),
          selectedDays: 30,
          selectedCategory: null,
          onCategory: (category) => picked = category,
          onDays: (_) {},
        ),
      ),
    );

    expect(
      buttons(tester).where((label) => label.contains('show only these')),
      hasLength(CrashCategory.values.length),
    );
    press(tester, find.bySemanticsLabel(RegExp('^Blue screens: ')));
    expect(picked, CrashCategory.blueScreens);
    semantics.dispose();
  });

  testWidgets('the row for missing events is one labelled button',
      (tester) async {
    final semantics = tester.ensureSemantics();
    var refreshes = 0;
    await pump(
      tester,
      TimelineMissedRangeRow(
        gap: TimelineMissedRangeItem(
          fromUnixMs: DateTime(2026, 12, 20, 14, 2).millisecondsSinceEpoch,
          toUnixMs: DateTime(2026, 12, 20, 14, 19).millisecondsSinceEpoch,
          logs: const {'Application'},
        ),
        loading: false,
        onRefresh: () => refreshes++,
      ),
    );

    // The visible Refresh button is not a second control.
    expect(buttons(tester), [
      'Events between 20 Dec 14:02 and 20 Dec 14:19 may be missing. '
          'Live monitoring was off, and Windows wrote more to the Application '
          'log than Pulse loaded. Refresh',
    ]);
    press(tester, find.bySemanticsLabel(RegExp('may be missing')));
    expect(refreshes, 1);
    await tester.tap(find.text('Refresh'));
    expect(refreshes, 2);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(refreshes, 3);
    // Nothing else to stop at: Tab comes back to the row.
    final focused = FocusManager.instance.primaryFocus;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, same(focused));
    semantics.dispose();
  });

  testWidgets('a focus ring and its tap area are one control', (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await pump(
      tester,
      Semantics(
        selected: true,
        label: 'CPU details',
        child: PulseFocus(
          onPressed: () => taps++,
          child: Material(
            child: InkWell(
              canRequestFocus: false,
              excludeFromSemantics: true,
              onTap: () => taps++,
              child: const Text('CPU'),
            ),
          ),
        ),
      ),
    );

    expect(
      tester.getSemantics(find.text('CPU')),
      isSemantics(
        label: 'CPU details\nCPU',
        isButton: true,
        isSelected: true,
        isFocusable: true,
        hasTapAction: true,
      ),
    );
    press(tester, find.text('CPU'));
    expect(taps, 1);
    await tester.tap(find.text('CPU'));
    expect(taps, 2);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(taps, 3);
    semantics.dispose();
  });

  testWidgets('a disabled button says so and has no action', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, const PulseButton(label: 'Export', onPressed: null));
    expect(
      tester.getSemantics(find.text('Export')),
      isSemantics(
        isButton: true,
        hasEnabledState: true,
        isEnabled: false,
        hasTapAction: false,
      ),
    );
    semantics.dispose();
  });
}
