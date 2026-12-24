import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/presentation/components/pulse_top_bar.dart';
import 'package:pulse_protocol/pulse_constants.dart';

const _pages = [
  PulseNavItem(label: 'Timeline', pageIndex: 0, shortcut: 'Ctrl+1'),
  PulseNavItem(label: 'Crashes', pageIndex: 7, shortcut: 'Ctrl+2'),
  PulseNavItem(label: 'System Health', pageIndex: 1, shortcut: 'Ctrl+3'),
  PulseNavItem(label: 'Inventory', pageIndex: 2, shortcut: 'Ctrl+4'),
  PulseNavItem(label: 'Reports', pageIndex: 3, shortcut: 'Ctrl+5'),
  PulseNavItem(label: 'Diagnostics', pageIndex: 4, shortcut: 'Ctrl+6'),
  PulseNavItem(label: 'Assistant', pageIndex: 6),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Real letters: the test font is far wider, and what fits is the question.
  setUpAll(() async {
    final geist = FontLoader('Geist')
      ..addFont(rootBundle.load('assets/fonts/Geist-Medium.ttf'));
    await geist.load();
  });

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('window_manager'),
      (call) async => call.method == 'isFocused',
    );
  });

  Future<List<int>> pumpBar(
    WidgetTester tester, {
    double width = 1440,
    int selected = 0,
    double textScale = 1,
    Color? accent,
  }) async {
    final opened = <int>[];
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: PulseTheme.dark(accent: accent),
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: PulseTopBar(
              selectedIndex: selected,
              onSelected: opened.add,
              pages: _pages,
              settingsPage: const PulseNavItem(label: 'Settings', pageIndex: 5),
              status: const Text('Watching'),
              onOpenSearch: () {},
              onCycleTheme: () {},
              themeLabel: 'Dark',
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return opened;
  }

  testWidgets('every page is named in the smallest window', (tester) async {
    final opened = await pumpBar(tester, width: PulseTokens.windowMinWidth);
    for (final page in _pages) {
      expect(find.text(page.label), findsOneWidget);
    }
    expect(find.text('More'), findsNothing);
    await tester.tap(find.text('System Health'));
    // No wait: a page opens on the first click, not after a double-click
    // could no longer follow.
    expect(opened, [1]);
  });

  testWidgets('names that do not fit open from More', (tester) async {
    final opened = await pumpBar(tester, width: 1200, textScale: 1.6);
    expect(tester.takeException(), isNull);
    expect(find.text('Timeline'), findsOneWidget);
    expect(find.text('Assistant'), findsNothing);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Assistant'));
    await tester.pumpAndSettle();
    expect(opened, [6]);
  });

  testWidgets('screen readers get one button per page', (tester) async {
    final semantics = tester.ensureSemantics();
    final opened = await pumpBar(tester, selected: 7);
    for (final (label, selected) in [('Timeline', false), ('Crashes', true)]) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(label)),
        isSemantics(
          label: label,
          isButton: true,
          isSelected: selected,
          hasTapAction: true,
        ),
      );
    }
    tester.semantics.tap(find.semantics.byLabel('Settings'));
    expect(opened, [5]);
    semantics.dispose();
  });

  testWidgets('the logo keeps its own colors with every accent', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpBar(tester, accent: PulseThemeData.accentBlue);
    final logo = tester.widget<SvgPicture>(
      find.descendant(
        of: find.byType(PulseTopBar),
        matching: find.byType(SvgPicture),
      ),
    );
    expect(logo.colorFilter, isNull);
    expect(
      tester.getSemantics(find.bySemanticsLabel(kProductName)),
      isSemantics(label: kProductName, isImage: true),
    );
    semantics.dispose();
  });
}
