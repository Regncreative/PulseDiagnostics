import 'package:provider/provider.dart';
import 'package:pulse/application/crash_history_controller.dart';
import 'package:pulse/application/diagnostics_controller.dart';
import 'package:pulse/application/inventory_controller.dart';
import 'package:pulse/application/reports_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/platform/export_writer.dart';

/// Provides [ReportsController] from the providers above it. It makes the
/// reports in the isolate of the test, which other isolates would outlive.
ChangeNotifierProvider<ReportsController> reportsProvider({
  required PulseIpcClient ipc,
  required AppLogger logger,
  ExportWriter? writer,
}) =>
    ChangeNotifierProvider(
      create: (context) => ReportsController(
        ipc: ipc,
        settings: context.read<SettingsController>(),
        timeline: context.read<TimelineSessionController>(),
        crashes: context.read<CrashHistoryController>(),
        inventory: context.read<InventoryController>(),
        diagnostics: context.read<DiagnosticsController>(),
        logger: logger,
        writer: writer,
        runner: (work) => work(),
      ),
    );
