import 'package:pulse_protocol/pulse_wire.dart' show InventoryDomainId;

import '../../l10n/l10n.dart';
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
  past([ReportTemplate.crashHistory, ReportTemplate.timeline]),
  now([ReportTemplate.healthSnapshot, ReportTemplate.diagnostics]),
  pc([
    ReportTemplate.systemInventory,
    ReportTemplate.hardwareInventory,
    ReportTemplate.softwareInventory,
    ReportTemplate.serviceInventory,
    ReportTemplate.driverInventory,
  ]);

  const ReportGroup(this.templates);

  final List<ReportTemplate> templates;

  String labelIn(PulseLocalizations texts) => switch (this) {
        ReportGroup.past => texts.reportsPast,
        ReportGroup.now => texts.reportsNow,
        ReportGroup.pc => texts.reportsPc,
      };
}

extension ReportTemplateX on ReportTemplate {
  /// The title of the report and its name in the list.
  String titleIn(PulseLocalizations texts) => switch (this) {
        ReportTemplate.crashHistory => texts.reportCrashes,
        ReportTemplate.timeline => texts.reportTimeline,
        ReportTemplate.healthSnapshot => texts.pageHealth,
        ReportTemplate.diagnostics => texts.reportPulse,
        ReportTemplate.systemInventory => texts.reportBuiltIn,
        ReportTemplate.hardwareInventory => texts.reportConnected,
        ReportTemplate.softwareInventory => texts.partApps,
        ReportTemplate.serviceInventory => texts.partServices,
        ReportTemplate.driverInventory => texts.partDrivers,
      };

  /// What gets saved, inside a sentence: `Save your crash history as a PDF.`
  String objectIn(PulseLocalizations texts) => switch (this) {
        ReportTemplate.crashHistory => texts.reportObjectCrashes,
        ReportTemplate.timeline => texts.reportObjectTimeline,
        ReportTemplate.healthSnapshot => texts.reportObjectHealth,
        ReportTemplate.diagnostics => texts.reportObjectPulse,
        ReportTemplate.systemInventory => texts.reportObjectBuiltIn,
        ReportTemplate.hardwareInventory => texts.reportObjectConnected,
        ReportTemplate.softwareInventory => texts.reportObjectApps,
        ReportTemplate.serviceInventory => texts.reportObjectServices,
        ReportTemplate.driverInventory => texts.reportObjectDrivers,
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
  String objectIn(PulseLocalizations texts) => switch (this) {
        ReportFormat.pdf => texts.reportFormatPdf,
        ReportFormat.html => texts.reportFormatHtml,
        ReportFormat.csv => texts.reportFormatCsv,
        ReportFormat.json => texts.reportFormatJson,
      };
}
