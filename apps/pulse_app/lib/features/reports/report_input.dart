import 'package:pulse_protocol/pulse_wire.dart';

import '../diagnostics/pulse_measurements.dart';
import 'report_language.dart';
import 'report_models.dart';

/// Everything one report is made of: plain data, so that it can be handed to
/// another isolate.
class ReportInput {
  ReportInput({
    required this.template,
    required this.format,
    ReportLanguage? language,
    this.windowsVersion = '',
    this.health,
    this.inventory = const {},
    this.events = const [],
    this.crashHistory,
    this.pulse,
    this.lastLiveEvent,
  }) : language = language ?? ReportLanguage.english;

  final ReportTemplate template;
  final ReportFormat format;

  /// Of a report for people.
  final ReportLanguage language;

  /// `"Windows 11 Pro" 10.0 (Build 26100)`; empty when unknown.
  final String windowsVersion;
  final HealthSnapshot? health;

  /// The parts named by [ReportTemplateX.domains]; missing when unreadable.
  final Map<InventoryDomainId, InventoryDomainSnapshot> inventory;
  final List<TimelineEvent> events;
  final CrashHistory? crashHistory;

  /// What Pulse knows about itself.
  final PulseMeasurements? pulse;

  /// The newest event Windows sent while Pulse was open, which [pulse] knows
  /// only by its English title.
  final TimelineEvent? lastLiveEvent;

  ReportInput inLanguage(ReportLanguage language) => ReportInput(
        template: template,
        format: format,
        language: language,
        windowsVersion: windowsVersion,
        health: health,
        inventory: inventory,
        events: events,
        crashHistory: crashHistory,
        pulse: pulse,
        lastLiveEvent: lastLiveEvent,
      );
}
