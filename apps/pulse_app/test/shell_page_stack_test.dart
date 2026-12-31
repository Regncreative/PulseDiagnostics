import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse/presentation/shell/shell_page_stack.dart';

/// Counts how often its state is made.
class _Page extends StatefulWidget {
  const _Page(this.name, this.built);

  final String name;
  final List<String> built;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  @override
  void initState() {
    super.initState();
    widget.built.add(widget.name);
  }

  @override
  Widget build(BuildContext context) => Text(widget.name);
}

void main() {
  const spinner = Center(child: CircularProgressIndicator());

  testWidgets('a spinner on a hidden page draws no frames', (tester) async {
    final pages = <Widget>[
      const Scaffold(body: TextField()),
      const Scaffold(body: spinner),
    ];
    Future<void> show(int index) => tester.pumpWidget(
          MaterialApp(home: ShellPageStack(index: index, pages: pages)),
        );

    await show(0);
    await tester.enterText(find.byType(TextField), 'explorer');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await show(1);
    await tester.pump();
    expect(tester.hasRunningAnimations, isTrue);

    // The page left behind is kept, not rebuilt from scratch.
    await show(0);
    await tester.pumpAndSettle(); // times out while anything still animates
    expect(find.text('explorer'), findsOneWidget);
    expect(
      find.byType(CircularProgressIndicator, skipOffstage: false),
      findsOneWidget,
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a page is built when it is opened, and only once',
      (tester) async {
    final built = <String>[];
    final pages = [
      for (final name in ['Timeline', 'Health', 'Inventory'])
        _Page(name, built),
    ];
    Future<void> show(int index) => tester.pumpWidget(
          MaterialApp(home: ShellPageStack(index: index, pages: pages)),
        );

    await show(0);
    expect(built, ['Timeline']);
    await show(2);
    expect(built, ['Timeline', 'Inventory']);
    expect(find.text('Inventory'), findsOneWidget);
    await show(0);
    await show(2);
    expect(built, ['Timeline', 'Inventory']);
  });
}
