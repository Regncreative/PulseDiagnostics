import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/client_frame_metrics.dart';
import 'package:pulse/application/crash_history_controller.dart';
import 'package:pulse/application/diagnostics_controller.dart';
import 'package:pulse/application/inventory_controller.dart';
import 'package:pulse/application/reports_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/shell_navigation.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/features/reports/report_models.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/platform/export_writer.dart';
import 'package:pulse/presentation/components/pulse_switch.dart';
import 'package:pulse/presentation/reports/reports_page.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshots/sample_data.dart';
import 'support/app_fonts.dart';
import 'support/recorded_day.dart';

final _now = DateTime(2026, 12, 23, 21, 54);

class _ReportsIpc extends RecordedIpc {
  bool healthFails = false;

  @override
  Future<CrashHistory> getCrashHistory({int days = 30}) async {
    final history = sampleCrashHistory(_now, days);
    history.groups.first.modulePath = r'C:\Users\alice\tool.dll';
    return history;
  }

  @override
  Future<HealthSnapshot> getHealthSnapshot({int historySeconds = 60}) async {
    if (healthFails) throw StateError('no answer');
    return HealthSnapshot(
      info: sampleHealthInfo(),
      sample: sampleHealthSample(_now, 59),
    );
  }

  @override
  Future<DiagnosticsSnapshot> getDiagnosticsSnapshot() async =>
      sampleDiagnostics(_now, '1.7.0');

  @override
  Future<InventoryDomainSnapshot> getInventoryDomain({
    required InventoryDomainId domain,
    bool forceRefresh = false,
    int sinceGeneration = 0,
    int limit = 0,
  }) async =>
      sampleInventory(_now, domain);
}

/// Keeps what would be written.
class _MemoryWriter extends ExportWriter {
  final List<({String name, String text, String folder})> files = [];
  String? refuses;

  @override
  Future<ExportResult> write({
    required String fileName,
    required List<int> bytes,
    required List<String> defaultSubfolder,
    required String customDirectory,
  }) async {
    if (refuses case final reason?) {
      throw ExportWriteException((_) => reason);
    }
    files.add((
      name: fileName,
      text: utf8.decode(bytes, allowMalformed: true),
      folder: customDirectory,
    ));
    return ExportResult(path: 'C:\\Exports\\$fileName');
  }
}

void main() {
  setUpAll(loadAppFonts);

  late _ReportsIpc ipc;
  late _MemoryWriter writer;
  late SettingsController settings;
  late ShellNavigation navigation;

  Future<ReportsController> open(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
    double textScale = 1,
    bool connected = true,
    void Function(_ReportsIpc ipc)? prepare,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final logger = AppLogger();
    ipc = _ReportsIpc();
    prepare?.call(ipc);
    writer = _MemoryWriter();
    navigation = ShellNavigation();
    settings = SettingsController(logger: logger);
    await settings.load();
    final timeline = TimelineSessionController(
      ipc: ipc,
      settings: settings,
      logger: logger,
    );
    final crashes = CrashHistoryController(ipc: ipc, logger: logger);
    final inventory = InventoryController(
      ipc: ipc,
      logger: logger,
      windowsVersion: '"Windows 11 Pro" 10.0 (Build 26100)',
    );
    final diagnostics = DiagnosticsController(
      ipc: ipc,
      timeline: timeline,
      settings: settings,
      logger: logger,
      frameMetrics: ClientFrameMetrics(),
    );
    addTearDown(diagnostics.dispose);
    addTearDown(timeline.dispose);
    final reports = ReportsController(
      ipc: ipc,
      settings: settings,
      timeline: timeline,
      crashes: crashes,
      inventory: inventory,
      diagnostics: diagnostics,
      logger: logger,
      writer: writer,
      runner: (work) => work(),
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PulseIpcClient>.value(value: ipc),
          ChangeNotifierProvider.value(value: navigation),
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: timeline),
          ChangeNotifierProvider.value(value: crashes),
          ChangeNotifierProvider.value(value: inventory),
          ChangeNotifierProvider.value(value: reports),
        ],
        child: Consumer<SettingsController>(
          builder: (context, settings, child) => MaterialApp(
          locale: settings.locale,
          localizationsDelegates: PulseLocalizations.localizationsDelegates,
          supportedLocales: PulseLocalizations.supportedLocales,
          theme: PulseTheme.dark(),
          builder: (context, child) => MediaQuery.withClampedTextScaling(
            minScaleFactor: textScale,
            maxScaleFactor: textScale,
            child: child!,
          ),
          home: const Scaffold(body: ReportsPage(title: 'Reports')),
          ),
        ),
      ),
    );
    if (connected) ipc.connect();
    reports.setPageVisible(true);
    await tester.pumpAndSettle();
    return reports;
  }

  testWidgets('shows the file before it is saved', (tester) async {
    await open(tester);
    expect(find.text('Save your crash history as a PDF.'), findsOneWidget);
    expect(find.text('30 days, 12 crashes'), findsOneWidget);
    expect(find.text('Page 1 of 3'), findsOneWidget);
    expect(find.text('17'), findsOneWidget, reason: 'services in the list');

    await tester.tap(find.text('Services'));
    await tester.pumpAndSettle();
    expect(find.text('Save the list of services as a PDF.'), findsOneWidget);
    expect(find.text('Sends and receives faxes.'), findsOneWidget);

    await tester.tap(find.text('CSV'));
    await tester.pumpAndSettle();
    expect(find.textContaining('id,display_name'), findsOneWidget);
    expect(find.text('pulse-services.csv'), findsOneWidget);
  });

  testWidgets('the file follows the language of the app', (tester) async {
    final reports = await open(tester);
    expect(reports.draft!.document!.title, 'Crash history');
    await settings.setLanguage('tr');
    await tester.pumpAndSettle();
    expect(find.text('Çökme geçmişinizi PDF olarak kaydedin.'), findsOneWidget);
    expect(find.text('30 gün, 12 çökme'), findsOneWidget);
    expect(find.text('Sayfa 1 / 3'), findsOneWidget);
    expect(reports.draft!.document!.title, 'Çökme geçmişi');

    ipc.healthFails = true;
    await tester.tap(find.text('Sistem sağlığı'));
    await tester.pumpAndSettle();
    expect(find.text('Rapor yok'), findsOneWidget);
  });

  testWidgets('every report can be shown in every format', (tester) async {
    final reports = await open(tester);
    for (final template in ReportTemplate.values) {
      for (final format in ReportFormat.values) {
        reports
          ..choose(template)
          ..chooseFormat(format);
        if (format == ReportFormat.csv && !template.supportsCsv) continue;
        await tester.pumpAndSettle();
        expect(
          reports.draft?.format,
          format,
          reason: '${template.name} ${reports.problem}',
        );
        expect(tester.takeException(), isNull, reason: template.name);
      }
    }
  });

  testWidgets('a report without a table leaves CSV', (tester) async {
    final reports = await open(tester);
    await tester.tap(find.text('CSV'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pulse itself'));
    await tester.pumpAndSettle();
    expect(reports.format, ReportFormat.pdf);
    await tester.tap(find.text('CSV'));
    await tester.pumpAndSettle();
    expect(reports.format, ReportFormat.pdf);
  });

  testWidgets('saves exactly what is shown and offers its folder',
      (tester) async {
    final reports = await open(tester);
    await tester.tap(find.text('JSON'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save report'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final file = writer.files.single;
    expect(file.name, startsWith('pulse-crashes-'));
    expect(file.name, endsWith('.json'));
    expect(file.text, reports.draft!.lines.join('\n'));
    expect(file.folder, isEmpty);
    expect(find.text(file.name), findsOneWidget);
    expect(find.text('Open folder'), findsOneWidget);

    // Another report is not saved yet.
    await tester.tap(find.text('Drivers'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Open folder'), findsNothing);
    expect(find.text('Change'), findsOneWidget);
  });

  testWidgets('names the folder of the settings', (tester) async {
    await open(tester);
    expect(find.text('Goes to Downloads, Pulse, Reports.'), findsOneWidget);
    await settings.setExportDirectory(r'D:\Reports');
    await tester.pumpAndSettle();
    expect(find.text(r'Goes to D:\Reports.'), findsOneWidget);
    await tester.tap(find.text('Save report'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(writer.files.single.folder, r'D:\Reports');
  });

  testWidgets('personal details are hidden before anything can be saved',
      (tester) async {
    await open(tester);
    await settings.setMaskPersonalDataInExports(false);
    await tester.tap(find.text('JSON'));
    await tester.pumpAndSettle();
    expect(find.textContaining('alice'), findsWidgets);
    expect(find.text('The file names people and this PC'), findsOneWidget);

    await tester.tap(find.byType(PulseSwitch));
    // Right away, while the file without the names is still being made.
    await tester.tap(find.text('Save report'), warnIfMissed: false);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.textContaining('alice'), findsNothing);
    await tester.tap(find.text('Save report'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(writer.files, isNotEmpty);
    for (final file in writer.files) {
      expect(file.text, isNot(contains('alice')));
    }
  });

  testWidgets('says why Windows refused the file', (tester) async {
    await open(tester);
    writer.refuses = 'Windows did not let Pulse write to D:.';
    await tester.tap(find.text('Save report'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Windows did not let Pulse write to D:.'), findsOneWidget);
    expect(find.text('Open folder'), findsNothing);
  });

  testWidgets('without the service only the timeline can be saved',
      (tester) async {
    final reports = await open(tester, connected: false);
    expect(find.textContaining('does not answer'), findsOneWidget);
    await tester.tap(find.text('Timeline events'));
    await tester.pumpAndSettle();
    expect(reports.draft, isNotNull);

    await tester.tap(find.text('Crash history'));
    await tester.pumpAndSettle();
    expect(reports.draft, isNull);
    ipc.connect();
    await tester.pumpAndSettle();
    expect(reports.draft, isNotNull, reason: 'comes back by itself');
  });

  testWidgets('a part that cannot be read is said, and read again',
      (tester) async {
    final reports = await open(tester, prepare: (ipc) => ipc.healthFails = true);
    await tester.tap(find.text('System Health'));
    await tester.pumpAndSettle();
    expect(reports.draft, isNull);
    expect(find.text('No report'), findsOneWidget);
    ipc.healthFails = false;
    await tester.tap(find.byTooltip('Read it again'));
    await tester.pumpAndSettle();
    expect(reports.draft, isNotNull);
  });

  testWidgets('another page can ask for a report', (tester) async {
    final reports = await open(tester);
    navigation.openReport(ReportTemplate.driverInventory);
    await tester.pumpAndSettle();
    expect(reports.template, ReportTemplate.driverInventory);
    expect(navigation.pendingReport, isNull);
  });

  testWidgets('fits the smallest window and large text', (tester) async {
    for (final (size, scale) in [
      (const Size(1200, 800), 1.0),
      (const Size(1200, 800), 1.3),
    ]) {
      await open(tester, size: size, textScale: scale);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('HTML'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
