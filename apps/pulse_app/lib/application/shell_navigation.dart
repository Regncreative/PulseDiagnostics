import 'package:flutter/foundation.dart';

import '../features/reports/report_models.dart';
import '../presentation/health/health_view_models.dart';
import '../presentation/settings/settings_category.dart';
import '../presentation/shell/app_shell.dart';
import 'alert_state_engine.dart';

/// Cross-cutting shell navigation used by tray menu and notification clicks.
class ShellNavigation extends ChangeNotifier {
  int? _pendingShellPage;
  HealthPanelKind? _pendingHealthPanel;
  bool _clearHealthPanel = false;
  SettingsCategoryId? _pendingSettingsCategory;
  ReportTemplate? _pendingReport;

  int? get pendingShellPage => _pendingShellPage;
  HealthPanelKind? get pendingHealthPanel => _pendingHealthPanel;
  bool get clearHealthPanel => _clearHealthPanel;
  SettingsCategoryId? get pendingSettingsCategory => _pendingSettingsCategory;
  ReportTemplate? get pendingReport => _pendingReport;

  void open(PulseNavTarget target) {
    const health = PulseShellPages.health;
    final (page, panel) = switch (target) {
      PulseNavTarget.open ||
      PulseNavTarget.dashboard ||
      PulseNavTarget.systemHealth =>
        (health, null),
      PulseNavTarget.processes => (health, HealthPanelKind.cpu),
      PulseNavTarget.hardware => (health, HealthPanelKind.hardware),
      PulseNavTarget.storage => (health, HealthPanelKind.disk),
      PulseNavTarget.network => (health, HealthPanelKind.network),
      PulseNavTarget.eventLogs => (PulseShellPages.timeline, null),
      PulseNavTarget.crashes => (PulseShellPages.crashes, null),
      PulseNavTarget.inventory => (PulseShellPages.inventory, null),
      PulseNavTarget.diagnostics => (PulseShellPages.diagnostics, null),
      PulseNavTarget.settings => (PulseShellPages.settings, null),
    };
    _pendingShellPage = page;
    _pendingHealthPanel = panel;
    _clearHealthPanel = page == health && panel == null;
    _pendingSettingsCategory = null;
    notifyListeners();
  }

  /// Opens one category of the Settings page.
  void openSettings(SettingsCategoryId category) {
    open(PulseNavTarget.settings);
    _pendingSettingsCategory = category;
    notifyListeners();
  }

  /// Opens the Reports page with [report] chosen.
  void openReport(ReportTemplate report) {
    _pendingShellPage = PulseShellPages.reports;
    _pendingHealthPanel = null;
    _clearHealthPanel = false;
    _pendingReport = report;
    notifyListeners();
  }

  void openForAlert(AlertKind kind) {
    switch (kind) {
      case AlertKind.cpu:
        open(PulseNavTarget.processes);
      case AlertKind.memory:
        _pendingShellPage = PulseShellPages.health;
        _pendingHealthPanel = HealthPanelKind.memory;
        _clearHealthPanel = false;
        _pendingSettingsCategory = null;
        notifyListeners();
      case AlertKind.systemHealth:
        open(PulseNavTarget.dashboard);
      case AlertKind.eventLog:
        open(PulseNavTarget.eventLogs);
    }
  }

  void consume() {
    _pendingShellPage = null;
    _pendingHealthPanel = null;
    _clearHealthPanel = false;
  }

  /// Clears the chosen report after the Reports page applies it.
  void consumeReport() => _pendingReport = null;

  /// Clears settings deep-link after [SettingsPage] applies it.
  void consumeSettingsCategory() {
    _pendingSettingsCategory = null;
  }
}

/// Target page (and optional Health panel) for tray / notification deep links.
enum PulseNavTarget {
  open,
  dashboard,
  systemHealth,
  processes,
  hardware,
  storage,
  network,
  eventLogs,
  crashes,
  inventory,
  diagnostics,
  settings,
}
