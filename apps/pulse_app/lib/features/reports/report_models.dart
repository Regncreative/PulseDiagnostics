import 'package:pulse_protocol/pulse_wire.dart' show InventoryDomainId;

import '../inventory/inventory_summary.dart';

/// The reports of the Reports page. Their names are part of the JSON files.
enum ReportTemplate {
  crashHistory,
  timeline,
  healthSnapshot,
  diagnostics,
  systemInventory,
  hardwareInventory,
  softwareInventory,
  serviceInventory,
  driverInventory,
}

/// What a report can be saved as.
enum ReportFormat { pdf, html, csv, json }

/// How the Reports page groups the reports.
enum ReportGroup {
  past('What happened', [ReportTemplate.crashHistory, ReportTemplate.timeline]),
  now('Right now', [ReportTemplate.healthSnapshot, ReportTemplate.diagnostics]),
  pc('This PC', [
    ReportTemplate.systemInventory,
    ReportTemplate.hardwareInventory,
    ReportTemplate.softwareInventory,
    ReportTemplate.serviceInventory,
    ReportTemplate.driverInventory,
  ]);

  const ReportGroup(this.label, this.templates);

  final String label;
  final List<ReportTemplate> templates;
}

extension ReportTemplateX on ReportTemplate {
  /// The title of the report and its name in the list.
  String get title => switch (this) {
        ReportTemplate.crashHistory => 'Crash history',
        ReportTemplate.timeline => 'Timeline events',
        ReportTemplate.healthSnapshot => 'System Health',
        ReportTemplate.diagnostics => 'Pulse itself',
        ReportTemplate.systemInventory => 'Built-in hardware',
        ReportTemplate.hardwareInventory => 'Connected devices',
        ReportTemplate.softwareInventory => 'Apps',
        ReportTemplate.serviceInventory => 'Services',
        ReportTemplate.driverInventory => 'Drivers',
      };

  /// What gets saved, inside a sentence: `Save your crash history as a PDF.`
  String get object => switch (this) {
        ReportTemplate.crashHistory => 'your crash history',
        ReportTemplate.timeline => 'the timeline events',
        ReportTemplate.healthSnapshot => 'how this PC is doing',
        ReportTemplate.diagnostics => 'how Pulse is working',
        ReportTemplate.systemInventory => 'your built-in hardware',
        ReportTemplate.hardwareInventory => 'your connected devices',
        ReportTemplate.softwareInventory => 'the list of apps',
        ReportTemplate.serviceInventory => 'the list of services',
        ReportTemplate.driverInventory => 'the list of drivers',
      };

  String get fileStem => switch (this) {
        ReportTemplate.crashHistory => 'pulse-crashes',
        ReportTemplate.timeline => 'pulse-timeline',
        ReportTemplate.healthSnapshot => 'pulse-health',
        ReportTemplate.diagnostics => 'pulse-diagnostics',
        ReportTemplate.systemInventory => 'pulse-system-inventory',
        ReportTemplate.hardwareInventory => 'pulse-hardware',
        ReportTemplate.softwareInventory => 'pulse-software',
        ReportTemplate.serviceInventory => 'pulse-services',
        ReportTemplate.driverInventory => 'pulse-drivers',
      };

  /// Pulse's own state is not a table.
  bool get supportsCsv => this != ReportTemplate.diagnostics;

  /// The parts of the inventory it holds, in the order of the Inventory page.
  /// Empty for the reports that do not come from there.
  List<InventoryDomainId> get domains => switch (this) {
        ReportTemplate.systemInventory => InventorySummary.builtIn,
        ReportTemplate.hardwareInventory => InventorySummary.connected,
        ReportTemplate.softwareInventory => const [InventoryDomainId.software],
        ReportTemplate.serviceInventory => const [InventoryDomainId.services],
        ReportTemplate.driverInventory => const [InventoryDomainId.drivers],
        _ => const [],
      };

  /// The report that holds [domain]; without one that of the hardware.
  static ReportTemplate forDomain(InventoryDomainId? domain) =>
      ReportTemplate.values.firstWhere(
        (template) => template.domains.contains(domain),
        orElse: () => ReportTemplate.systemInventory,
      );
}

extension ReportFormatX on ReportFormat {
  String get label => name.toUpperCase();

  String get fileExtension => name;

  /// With its article, inside a sentence: `Save … as a PDF.`
  String get object => switch (this) {
        ReportFormat.pdf => 'a PDF',
        ReportFormat.html => 'a web page',
        ReportFormat.csv => 'a CSV table',
        ReportFormat.json => 'a JSON file',
      };
}
