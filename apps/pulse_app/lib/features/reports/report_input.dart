import 'package:pulse_protocol/pulse_wire.dart';

import '../../ipc/pulse_ipc_client.dart';
import 'report_models.dart';

/// How the window of Pulse draws, as measured when the report was made.
class ReportWindowMetrics {
  const ReportWindowMetrics({this.fps, this.frameMs, this.rssBytes});

  final double? fps;
  final double? frameMs;
  final int? rssBytes;
}

/// Everything one report is made of: plain data, so that it can be handed to
/// another isolate.
class ReportInput {
  const ReportInput({
    required this.template,
    required this.format,
    this.windowsName = '',
    this.health,
    this.inventory = const {},
    this.events = const [],
    this.crashHistory,
    this.diagnostics,
    this.ipcStatus,
    this.window,
    this.snapshotError,
  });

  final ReportTemplate template;
  final ReportFormat format;

  /// `Windows 11 Pro, build 26100`; empty when unknown.
  final String windowsName;
  final HealthSnapshot? health;

  /// The parts named by [ReportTemplateX.domains]; missing when unreadable.
  final Map<InventoryDomainId, InventoryDomainSnapshot> inventory;
  final List<TimelineEvent> events;
  final CrashHistory? crashHistory;
  final DiagnosticsSnapshot? diagnostics;
  final IpcStatus? ipcStatus;
  final ReportWindowMetrics? window;

  /// Why [diagnostics] is missing.
  final String? snapshotError;

  ReportInput withFormat(ReportFormat format) => ReportInput(
        template: template,
        format: format,
        windowsName: windowsName,
        health: health,
        inventory: inventory,
        events: events,
        crashHistory: crashHistory,
        diagnostics: diagnostics,
        ipcStatus: ipcStatus,
        window: window,
        snapshotError: snapshotError,
      );
}
