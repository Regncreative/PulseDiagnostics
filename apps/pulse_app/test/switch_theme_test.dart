import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('SwitchTheme keeps thumb visible on hover', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          colorScheme: const ColorScheme.dark(primary: Color(0xFF4C8DFF)),
          switchTheme: SwitchThemeData(
            thumbColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return Colors.white;
              }
              return const Color(0xFFE8ECF0);
            }),
            trackColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return const Color(0xFF4C8DFF);
              }
              return const Color(0xFF3A4250);
            }),
          ),
        ),
        home: Scaffold(
          body: Switch(value: false, onChanged: (_) {}),
        ),
      ),
    );

    final theme = Theme.of(tester.element(find.byType(Switch)));
    final thumb = theme.switchTheme.thumbColor!;
    expect(
      thumb.resolve({WidgetState.hovered}),
      const Color(0xFFE8ECF0),
    );
    expect(
      thumb.resolve({WidgetState.selected, WidgetState.hovered}),
      Colors.white,
    );
  });
}
