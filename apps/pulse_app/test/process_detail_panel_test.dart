import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse/application/process_details_loader.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/presentation/health/widgets/process_inventory/process_detail_panel.dart';
import 'package:pulse_protocol/pulse_wire.dart';

Widget _panel(ProcessDetailsAccess access) => MaterialApp(
      home: Scaffold(
        body: ProcessDetailPanel(
          entry: HealthProcessEntry(pid: 4321, name: 'tool.exe'),
          details: ProcessDetails(pid: 4321),
          access: access,
          loading: false,
          error: null,
          onClose: () {},
        ),
      ),
    );

void main() {
  testWidgets('says why details of a process are empty', (tester) async {
    await tester.pumpWidget(_panel(ProcessDetailsAccess.protected));
    expect(find.text(englishTexts.processProtected), findsOneWidget);

    // A failed read is not blamed on Windows.
    await tester.pumpWidget(_panel(ProcessDetailsAccess.failed));
    expect(find.text(englishTexts.processProtected), findsNothing);
    expect(find.text(englishTexts.processReadFailed), findsOneWidget);
  });

  testWidgets('says nothing when the process could be read', (tester) async {
    await tester.pumpWidget(_panel(ProcessDetailsAccess.open));
    expect(find.text(englishTexts.processProtected), findsNothing);
    expect(find.text(englishTexts.processReadFailed), findsNothing);
  });
}
