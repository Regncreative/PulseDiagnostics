import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/features/timeline/widgets/timeline_event_tile.dart';
import 'package:pulse/presentation/components/pulse_button.dart';
import 'package:pulse/presentation/components/pulse_focus.dart';
import 'package:pulse/presentation/components/pulse_nav_rail.dart';
import 'package:pulse/presentation/components/pulse_segmented_control.dart';
import 'package:pulse/presentation/health/health_cards.dart';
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
