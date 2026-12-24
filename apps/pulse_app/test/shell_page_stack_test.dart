import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse/presentation/shell/shell_page_stack.dart';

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
    await tester.pumpAndSettle(); // times out while anything still animates
    expect(
      find.byType(CircularProgressIndicator, skipOffstage: false),
      findsOneWidget,
    );
    expect(tester.hasRunningAnimations, isFalse);

    await show(1);
    await tester.pump();
    expect(tester.hasRunningAnimations, isTrue);

    // The page left behind is kept, not rebuilt from scratch.
    await show(0);
    await tester.pumpAndSettle();
    expect(find.text('explorer'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
