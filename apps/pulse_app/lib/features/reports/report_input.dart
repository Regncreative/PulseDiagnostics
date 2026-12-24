import 'package:pulse_protocol/pulse_wire.dart';

import '../diagnostics/pulse_measurements.dart';
import 'report_models.dart';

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
    this.pulse,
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

  /// What Pulse knows about itself.
  final PulseMeasurements? pulse;
}
