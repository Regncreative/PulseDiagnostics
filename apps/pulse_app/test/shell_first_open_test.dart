// Pages are built when they are opened for the first time. What leads to a
// page must work then as well, although the page could not listen before.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/application/live_health_recorder.dart';
import 'package:pulse/application/moment_controller.dart';
import 'package:pulse/application/reports_controller.dart';
import 'package:pulse/application/shell_navigation.dart';
import 'package:pulse/features/reports/report_models.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/presentation/assistant/assistant_page.dart';
import 'package:pulse/presentation/components/pulse_dot_chips.dart';
import 'package:pulse/presentation/components/pulse_top_bar.dart';
import 'package:pulse/presentation/crashes/crashes_page.dart';
import 'package:pulse/presentation/diagnostics/diagnostics_page.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse/presentation/health/system_health_page.dart';
import 'package:pulse/presentation/health/widgets/health_details_panel.dart';
import 'package:pulse/presentation/history/history_page.dart';
import 'package:pulse/presentation/inventory/inventory_page.dart';
import 'package:pulse/presentation/reports/reports_page.dart';
import 'package:pulse/presentation/settings/settings_category.dart';
import 'package:pulse/presentation/settings/settings_page.dart';
import 'package:pulse/presentation/timeline/timeline_page.dart';
import 'package:pulse_protocol/pulse_constants.dart';

import 'screenshots/sample_app.dart';
import 'support/app_fonts.dart';

late SampleIpc _ipc;

Future<void> _start(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(loadAppFonts);
  mockPlatformChannels();
  _ipc = SampleIpc(DateTime.now())
    ..debugSetStatusForTest(
      const IpcStatus(state: IpcConnectionState.connecting),
    );
  await tester.pumpWidget(
    await tester.runAsync(() => sampleApp(_ipc, key: GlobalKey())) as Widget,
  );
  await tester.pump();
  _ipc.debugSetStatusForTest(
    const IpcStatus(
      state: IpcConnectionState.connected,
      serviceVersion: kAppVersion,
    ),
  );
  await settle(tester);
}

T _read<T>(WidgetTester tester) =>
    Provider.of<T>(tester.element(find.byType(PulseTopBar)), listen: false);

void main() {
  testWidgets('only the Timeline is built at the start', (tester) async {
    await _start(tester);
    expect(find.byType(TimelinePage), findsOneWidget);
    for (final page in [
      SystemHealthPage,
      InventoryPage,
      ReportsPage,
      DiagnosticsPage,
      SettingsPage,
      AssistantPage,
      CrashesPage,
      HistoryPage,
    ]) {
      expect(find.byType(page, skipOffstage: false), findsNothing);
    }
  });

  testWidgets('System Health opens on a panel with filled charts',
      (tester) async {
    await _start(tester);
    for (var second = 0; second < 30; second++) {
      _ipc.emitHealth(second);
    }
    await settle(tester, seconds: 1);
    final moment = _read<MomentController>(tester);
    moment.pick(
      DateTime.now()
          .subtract(const Duration(hours: 2))
          .millisecondsSinceEpoch,
    );
    await settle(tester, seconds: 1);
    expect(moment.isNow, isFalse);

    // As the notification of a busy processor does.
    _read<ShellNavigation>(tester).open(PulseNavTarget.processes);
    await tester.pump();
    expect(tester.takeException(), isNull);
    _ipc.emitHealth(30);
    await settle(tester, seconds: 1);
    expect(tester.takeException(), isNull);
    expect(moment.isNow, isTrue);
    final panel =
        tester.widget<HealthDetailsPanel>(find.byType(HealthDetailsPanel));
    expect(panel.kind, HealthPanelKind.cpu);
    final live = _read<LiveHealthRecorder>(tester).view;
    expect(live.cpuHistory, hasLength(31));
    expect(live.info, isNotNull);
  });

  testWidgets('Settings opens on the category that was asked for',
      (tester) async {
    await _start(tester);
    _read<ShellNavigation>(tester).openSettings(SettingsCategoryId.privacy);
    await settle(tester, seconds: 1);
    final chosen = tester
        .widgetList<PulseDotChip>(
          find.descendant(
            of: find.byType(SettingsPage),
            matching: find.byType(PulseDotChip),
          ),
        )
        .where((chip) => chip.selected);
    expect(chosen.first.label, 'Privacy and history');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reports opens on the report that was asked for',
      (tester) async {
    await _start(tester);
    _read<ShellNavigation>(tester).openReport(ReportTemplate.driverInventory);
    await settle(tester, seconds: 1);
    expect(
      _read<ReportsController>(tester).template,
      ReportTemplate.driverInventory,
    );
    expect(find.byType(ReportsPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
