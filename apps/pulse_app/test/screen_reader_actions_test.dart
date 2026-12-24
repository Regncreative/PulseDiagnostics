import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart' show kDoubleTapMinTime;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse/features/crashes/widgets/crash_lanes.dart';
import 'package:pulse/features/inventory/inventory_items.dart';
import 'package:pulse/features/inventory/widgets/inventory_table.dart';
import 'package:pulse/features/timeline/timeline_incident_engine.dart';
import 'package:pulse/features/timeline/widgets/timeline_event_row.dart';
import 'package:pulse/features/timeline/widgets/timeline_missed_range_row.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/presentation/components/pulse_button.dart';
import 'package:pulse/presentation/components/pulse_focus.dart';
import 'package:pulse/presentation/components/pulse_segmented_control.dart';
import 'package:pulse/presentation/design_system/pulse_section.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse/presentation/health/resource_usage.dart';
import 'package:pulse/presentation/health/widgets/all_apps_table.dart';
import 'package:pulse/presentation/health/widgets/process_inventory/app_group_engine.dart';
import 'package:pulse/presentation/health/widgets/process_inventory/process_inventory_list.dart';
import 'package:pulse/presentation/health/widgets/process_inventory/process_inventory_store.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import 'screenshots/sample_data.dart';
import 'support/tooltip_finder.dart';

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

    expect(buttons(tester), ['Processes', 'chrome.exe']);
    press(tester, find.text('Processes'));
    expect(done, ['expanded: false']);
    expect(
      tester.getSemantics(find.text('Name')),
      isSemantics(label: 'Name', isButton: false),
    );
    semantics.dispose();
  });

  group('in the lists of apps', () {
    late ProcessInventoryStore store;
    late List<ResourceReading> readings;
    late List<RunningApp> apps;

    setUp(() {
      final view = HealthViewState()
        ..applySample(sampleHealthSample(DateTime(2026, 5, 4, 9), 0));
      store = ProcessInventoryStore()
        ..applyUpdate(sampleProcesses(view.sample!, 0))
        ..debugSetApplicationPids(sampleWindowPids());
      readings = ResourceReading.all(englishTexts, view);
      apps = (AppUsageAverager()..add(store.allEntries())).usageOf(
        AppGroupEngine.build(englishTexts, store),
        store.entry,
      );
    });

    /// The columns need the width of a real window.
    Future<void> pumpWide(WidgetTester tester, Widget child) {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      return pump(tester, child);
    }

    Widget table(ValueChanged<int> onSelect) => AllAppsTable(
          readings: readings,
          apps: apps,
          selectedPid: null,
          onSelect: onSelect,
        );

    /// Windows reads out the label and then the tooltip.
    String nameOf(SemanticsNode node) {
      final data = node.getSemanticsData();
      return '${data.label}\n${data.tooltip}'.trim();
    }

    /// The row with the text [app] and its arrow are two buttons side by side.
    void expectRowAndArrow(
      WidgetTester tester, {
      required String app,
      required String rowName,
      required String arrowName,
    }) {
      expect(buttons(tester), containsAll([startsWith(rowName), arrowName]));
      final row = tester.getSemantics(find.text(app));
      final arrow = tester.getSemantics(find.bySemanticsLabel(arrowName));
      expect(nameOf(row), startsWith(rowName));
      expect(app.allMatches(nameOf(row)), hasLength(1));
      expect(nameOf(arrow), arrowName);
      // Windows takes the first control under the pointer, and the row is also
      // under the arrow.
      expect(
        row.parent!.debugListChildrenInOrder(
          DebugSemanticsDumpOrder.traversalOrder,
        ),
        [arrow, row],
      );
    }

    testWidgets('an app and its arrow are two named buttons', (tester) async {
      final semantics = tester.ensureSemantics();
      final selected = <int>[];
      await pumpWide(tester, table(selected.add));

      expectRowAndArrow(
        tester,
        app: 'Google Chrome',
        rowName: 'Google Chrome\n14 processes\n',
        arrowName: 'Show processes of Google Chrome',
      );
      press(tester, find.bySemanticsLabel('Show processes of Google Chrome'));
      await tester.pump();
      expect(selected, isEmpty);
      expectRowAndArrow(
        tester,
        app: 'Google Chrome',
        rowName: 'Google Chrome\n14 processes\n',
        arrowName: 'Hide processes of Google Chrome',
      );
      press(tester, find.text('Google Chrome'));
      press(tester, find.text('chrome.exe (PID ${samplePid('chrome.exe')})'));
      expect(selected, List.filled(2, samplePid('chrome.exe')));
      semantics.dispose();
    });

    testWidgets('a group and its arrow are two buttons named once',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpWide(tester, ProcessInventoryList(store: store));

      expectRowAndArrow(
        tester,
        app: 'Google Chrome (14)',
        rowName: 'Google Chrome (14)\n',
        arrowName: 'Show processes of Google Chrome',
      );
      press(tester, find.bySemanticsLabel('Show processes of Google Chrome'));
      await tester.pump();
      expect(store.selectedPid, isNull);
      expectRowAndArrow(
        tester,
        app: 'Google Chrome (14)',
        rowName: 'Google Chrome (14)\n',
        arrowName: 'Hide processes of Google Chrome',
      );
      final process = 'chrome.exe (PID ${samplePid('chrome.exe')})';
      expect(
        process.allMatches(nameOf(tester.getSemantics(find.text(process)))),
        hasLength(1),
      );
      press(tester, find.text('Google Chrome (14)'));
      expect(store.selectedPid, samplePid('chrome.exe'));
      semantics.dispose();
    });

    testWidgets('Tab goes from the row to its arrow', (tester) async {
      final selected = <int>[];
      await pumpWide(tester, table(selected.add));
      Future<void> pressKey(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }

      // The buttons of the header come first.
      for (var i = 0; i <= readings.length; i++) {
        await pressKey(LogicalKeyboardKey.tab);
      }
      await pressKey(LogicalKeyboardKey.tab);
      await pressKey(LogicalKeyboardKey.enter);
      expect(selected, [samplePid('Discord.exe')]);
      expect(findTooltip('Hide its processes'), findsNothing);
      await pressKey(LogicalKeyboardKey.tab);
      await pressKey(LogicalKeyboardKey.space);
      expect(selected, hasLength(1));
      expect(findTooltip('Hide its processes'), findsOneWidget);
    });

    testWidgets('a double click opens a group once, also on its arrow',
        (tester) async {
      for (final target in [
        find.text('Google Chrome (14)'),
        findTooltip('Expand').at(1),
      ]) {
        await pumpWide(
          tester,
          ProcessInventoryList(key: UniqueKey(), store: store),
        );
        await tester.tap(target);
        await tester.pump(kDoubleTapMinTime);
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(
          find.text('chrome.exe (PID ${samplePid('chrome.exe')})'),
          findsOneWidget,
        );
      }
    });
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
