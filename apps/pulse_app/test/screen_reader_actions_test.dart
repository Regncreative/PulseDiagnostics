import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/features/crashes/widgets/crash_lanes.dart';
import 'package:pulse/features/inventory/inventory_items.dart';
import 'package:pulse/features/inventory/widgets/inventory_table.dart';
import 'package:pulse/features/timeline/timeline_incident_engine.dart';
import 'package:pulse/features/timeline/widgets/timeline_event_row.dart';
import 'package:pulse/features/timeline/widgets/timeline_missed_range_row.dart';
import 'package:pulse/presentation/components/pulse_button.dart';
import 'package:pulse/presentation/components/pulse_focus.dart';
import 'package:pulse/presentation/components/pulse_segmented_control.dart';
import 'package:pulse/presentation/design_system/pulse_section.dart';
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
          TimelineEventRow(
            event: TimelineEvent(
              eventId: 'e1',
              timestampUnixMs: 1000,
              title: 'Windows restarted Explorer',
            ),
            onPressed: () => done.add('event'),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(buttons(tester), hasLength(5));
    press(tester, find.text('Export'));
    press(tester, find.text('Cancel'));
    press(tester, find.text('Favorites'));
    press(
      tester,
      find.bySemanticsLabel(RegExp('Windows restarted Explorer')),
    );
    expect(done, ['button', 'secondary', 'segment 1', 'event']);
    expect(
      tester.getSemantics(find.text('All')),
      isSemantics(isButton: true, isSelected: true),
    );
    semantics.dispose();
  });

  testWidgets('a crash lane is one button, and a slider while open',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final day = const Duration(days: 1).inMilliseconds;
    final group = CrashGroup(
      kind: CrashKind.appCrash,
      subject: 'Tool.exe',
      count: 2,
      firstUnixMs: 2 * day,
      lastUnixMs: 5 * day,
      occurrenceUnixMs: [5 * day, 2 * day],
    );
    final picked = <int>[];
    var toggles = 0;
    Widget lane({required bool isOpen}) => SizedBox(
          width: 1200,
          child: CrashLane(
            group: group,
            period: (fromUnixMs: 0, toUnixMs: 7 * day),
            isOpen: isOpen,
            pickedUnixMs: 5 * day,
            onToggle: () => toggles++,
            onPick: picked.add,
          ),
        );

    await pump(tester, lane(isOpen: false));
    expect(buttons(tester), hasLength(1));
    final label = find.bySemanticsLabel(
      RegExp(r'^Tool\. Closed by itself\. 2 times'),
    );
    press(tester, label);
    expect(toggles, 1);

    await pump(tester, lane(isOpen: true));
    tester.semantics.performAction(
      find.semantics.byLabel(RegExp('^Tool')),
      SemanticsAction.decrease,
    );
    expect(picked, [2 * day]);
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

  testWidgets('a button does not take over the texts beside it',
      (tester) async {
    final semantics = tester.ensureSemantics();
    for (final variant in PulseButtonVariant.values) {
      for (final onPressed in [() {}, null]) {
        await pump(
          tester,
          Semantics(
            container: true,
            child: Column(
              children: [
                const Text('Save the log to a file'),
                PulseButton(
                  label: 'Save',
                  tooltip: 'Choose a folder',
                  variant: variant,
                  onPressed: onPressed,
                ),
              ],
            ),
          ),
        );
        final reason = '$variant, enabled: ${onPressed != null}';
        final button = tester.getSemantics(find.text('Save'));
        expect(
          button,
          isSemantics(
            label: 'Save',
            tooltip: 'Choose a folder',
            isButton: true,
            hasTapAction: onPressed != null,
          ),
          reason: reason,
        );
        expect(
          button.rect.size,
          tester.getSize(find.byType(PulseButton)),
          reason: reason,
        );
        expect(
          tester.getSemantics(find.text('Save the log to a file')),
          isSemantics(
            label: 'Save the log to a file',
            tooltip: '',
            isButton: false,
          ),
          reason: reason,
        );
      }
    }
    semantics.dispose();
  });

  testWidgets('an opened part of the Inventory and its Copy are two buttons',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final done = <String>[];
    await pump(
      tester,
      InventoryTable(
        columns: const ['Maker', 'Version', 'Kind'],
        items: [
          InventoryItem(
            domain: InventoryDomainId.motherboard,
            id: 'board',
            name: 'B650M GAMING X AX',
            cells: const [
              InventoryCell('Gigabyte'),
              InventoryCell('x.x'),
              InventoryCell('Motherboard'),
            ],
            facts: const [('Serial number', 'Not set')],
          ),
        ],
        openId: 'board',
        onOpen: (item) => done.add('open ${item.id}'),
        onCopy: (item) => done.add('copy ${item.id}'),
      ),
    );

    expect(
      buttons(tester),
      containsAllInOrder([startsWith('B650M GAMING X AX'), 'Copy']),
    );
    expect(
      tester.getSemantics(find.text('Copy')).rect.size,
      tester.getSize(find.byType(PulseButton)),
    );
    press(tester, find.text('B650M GAMING X AX'));
    press(tester, find.text('Copy'));
    expect(done, ['open board', 'copy board']);
    semantics.dispose();
  });

  testWidgets('the heading of a section is not a button around its content',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final done = <String>[];
    await pump(
      tester,
      ListView(
        children: [
          PulseSection(
            title: 'Processes',
            expanded: true,
            onExpandedChanged: (expanded) => done.add('expanded: $expanded'),
            builder: (context) => Column(
              children: [
                const Text('Name'),
                SizedBox(
                  height: 100,
                  child: ListView(
                    children: [
                      PulseButton(label: 'chrome.exe', onPressed: () {}),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    expect(buttons(tester), [startsWith('Processes'), 'chrome.exe']);
    press(tester, find.text('Processes'));
    expect(done, ['expanded: false']);
    expect(
      tester.getSemantics(find.text('Name')),
      isSemantics(label: 'Name', isButton: false),
    );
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
