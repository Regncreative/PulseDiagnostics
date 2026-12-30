// Opened dump files take the place of the Crashes page until they are closed.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/application/crash_dump_controller.dart';
import 'package:pulse/features/crashes/widgets/crash_dump_view.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/presentation/components/pulse_top_bar.dart';
import 'package:pulse_protocol/pulse_constants.dart';

import 'screenshots/sample_app.dart';
import 'screenshots/sample_dumps.dart';
import 'support/app_fonts.dart';

void main() {
  testWidgets('dump files open, unfold and close', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(loadAppFonts);
    mockPlatformChannels();
    final ipc = SampleIpc(DateTime.now())
      ..debugSetStatusForTest(
        const IpcStatus(state: IpcConnectionState.connecting),
      );
    await tester.pumpWidget(
      await tester.runAsync(() => sampleApp(ipc, key: GlobalKey())) as Widget,
    );
    await tester.pump();
    ipc.debugSetStatusForTest(
      const IpcStatus(
        state: IpcConnectionState.connected,
        serviceVersion: kAppVersion,
      ),
    );
    await settle(tester);
    final texts = englishTexts;
    await openPage(tester, texts.pageCrashes);
    expect(find.text(texts.dumpOpen), findsOneWidget);
    expect(find.text(texts.crashLegend), findsOneWidget);

    final dumps = Provider.of<CrashDumpController>(
      tester.element(find.byType(PulseTopBar)),
      listen: false,
    );
    Future<void> tap(String text) async {
      await tester.tap(find.text(text));
      await settle(tester, seconds: 1);
    }

    // One file: explained at once.
    await dumps.open(['suspect.dmp']);
    await settle(tester, seconds: 1);
    expect(find.text(texts.crashLegend), findsNothing);
    expect(find.text(texts.dumpSuspectNote), findsOneWidget);
    expect(find.text(texts.dumpDriversAtWork), findsOneWidget);
    expect(find.text('sampleaudio.sys'), findsNothing);
    await tap(texts.dumpShowDrivers);
    expect(find.text('sampleaudio.sys'), findsOneWidget);

    // Several: the newest is open, another one opens in its place.
    await dumps.open(sampleDumpFiles.keys.toList());
    await settle(tester, seconds: 1);
    expect(find.text(texts.dumpManyTitle(5)), findsOneWidget);
    expect(find.text(texts.dumpSuspectRepeated(2, 5)), findsOneWidget);
    expect(find.text('sampleaudio.sys'), findsNothing);
    expect(find.text('suspect.dmp'), findsOneWidget);
    await tap('MEMORY_MANAGEMENT (0x0000001A)');
    expect(find.text('suspect.dmp'), findsNothing);
    expect(find.text('memory.dmp'), findsOneWidget);
    expect(find.text(texts.dumpMemoryTitle), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(CrashDumpView),
        matching: find.text(texts.dumpBack),
      ),
    );
    await settle(tester, seconds: 1);
    expect(find.byType(CrashDumpView), findsNothing);
    expect(find.text(texts.crashLegend), findsOneWidget);
  });
}
