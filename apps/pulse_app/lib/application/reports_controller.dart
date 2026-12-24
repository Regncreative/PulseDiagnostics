import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../features/diagnostics/pulse_measurements.dart';
import '../features/explanations/explanation_translations.dart';
import '../features/reports/report_exporter.dart';
import '../features/reports/report_input.dart';
import '../features/reports/report_language.dart';
import '../features/reports/report_models.dart';
import '../features/reports/report_pdf.dart';
import '../ipc/pulse_ipc_client.dart';
import '../l10n/l10n.dart';
import '../logging/app_logger.dart';
import '../platform/export_writer.dart';
import '../platform/saved_files.dart';
import '../presentation/utils/pulse_formatters.dart';
import '../presentation/utils/pulse_user_errors.dart';
import 'crash_history_controller.dart';
import 'diagnostics_controller.dart';
import 'inventory_controller.dart';
import 'settings_controller.dart';
import 'timeline_session_controller.dart';

/// Runs work away from the thread that draws the window.
typedef ReportRunner = Future<ReportDraft> Function(
  Future<ReportDraft> Function() work,
);

/// Reads what the chosen report needs, makes it, and saves exactly what the
/// Reports page shows.
class ReportsController extends ChangeNotifier {
  ReportsController({
    required this.ipc,
    required this.settings,
    required this.timeline,
    required this.crashes,
    required this.inventory,
    required this.diagnostics,
    required this.logger,
    ExportWriter? writer,
    ReportRunner? runner,
  })  : _writer = writer ?? ExportWriter(),
        _runner = runner ?? Isolate.run {
    for (final source in _listenedTo) {
      source.addListener(_onSourceChanged);
    }
  }

  static const String _scope = 'Reports'; // Not translated: for the log

  final PulseIpcClient ipc;
  final SettingsController settings;
  final TimelineSessionController timeline;
  final CrashHistoryController crashes;
  final InventoryController inventory;
  final DiagnosticsController diagnostics;
  final AppLogger logger;
  final ExportWriter _writer;
  final ReportRunner _runner;

  List<Listenable> get _listenedTo => [ipc, settings, crashes, inventory];

  ReportTemplate _template = ReportTemplate.crashHistory;
  ReportFormat _format = ReportFormat.pdf;
  bool _visible = false;
  bool _saving = false;
  bool _reading = false;
  bool _disposed = false;
  LocalText? _readError;
  LocalText? _makeError;
  ExportResult? _saved;
  IpcConnectionState _lastState = IpcConnectionState.disconnected;

  // What only the reports read, as it was when they were read.
  List<TimelineEvent>? _events;
  HealthSnapshot? _health;
  PulseMeasurements? _pulse;
  TimelineEvent? _lastLiveEvent;

  ReportDraft? _draft;

  bool? _isMasked;

  /// What [_draft] was made of; the same again needs no new one.
  List<Object?>? _madeFrom;
  int _makeSerial = 0;
  Future<ReportFonts>? _fonts;

  ReportTemplate get template => _template;
  ReportFormat get format => _format;
  bool get saving => _saving;

  /// The finished report; null while it is read and made, or when it cannot
  /// be made.
  ReportDraft? get draft => _draft;

  /// The file of the report that is shown, once it was saved.
  ExportResult? get saved => _saved;

  /// What Pulse has saved in the export folder so far, or null when Windows
  /// does not say where Downloads is.
  Future<SavedFiles?> findSaved() async {
    final chosen = settings.exportDirectory.trim();
    if (chosen.isNotEmpty) {
      return findSavedFiles(Directory(chosen), withSubfolders: false);
    }
    try {
      final downloads = await _writer.defaultRoot();
      if (downloads == null) return null;
      final folder =
          [downloads.path, pulseSubfolder].join(Platform.pathSeparator);
      return await findSavedFiles(Directory(folder), withSubfolders: true);
    } catch (e) {
      logger.warn(_scope, 'Downloads folder not available: $e');
      return null;
    }
  }

  bool get _connected => ipc.status.state == IpcConnectionState.connected;

  /// The timeline is already in the window; the rest comes from the service.
  bool get _needsService => _template != ReportTemplate.timeline;

  /// Why there is no report to show; null while it is still coming.
  LocalText? get problem {
    if (_draft != null) return null;
    if (_needsService && !_connected) {
      return (texts) => texts.reportsNoService;
    }
    if (_makeError != null) return _makeError;
    return switch (_template) {
      ReportTemplate.crashHistory => crashes.error,
      ReportTemplate.timeline => null,
      ReportTemplate.healthSnapshot ||
      ReportTemplate.diagnostics =>
        _readError,
      _ => inventory.error,
    };
  }

  /// Called by the shell when the Reports page shows or hides.
  void setPageVisible(bool visible) {
    if (visible == _visible) return;
    _visible = visible;
    if (visible) unawaited(_read());
  }

  void choose(ReportTemplate template) {
    if (template == _template) return;
    _template = template;
    if (_format == ReportFormat.csv && !template.supportsCsv) {
      _format = ReportFormat.pdf;
    }
    _forgetDraft();
    unawaited(_read());
  }

  void chooseFormat(ReportFormat format) {
    if (format == _format) return;
    _format = format;
    _forgetDraft();
    _makeWhenReady();
  }

  /// Reads everything the report needs again.
  Future<void> refresh() => _read(again: true);

  void _forgetDraft() {
    _draft = null;
    _madeFrom = null;
    _makeError = null;
    _saved = null;
    notifyListeners();
  }

  Future<void> _read({bool again = false}) async {
    if (!_visible) return;
    final template = _template;
    _readError = null;
    _events = List.of(timeline.events);
    if (_connected) {
      // The list also says how much is in the reports that are not chosen.
      unawaited(again ? crashes.load() : crashes.refreshIfStale());
      unawaited(
        again && template.domains.isNotEmpty
            ? inventory.refresh()
            : inventory.load(),
      );
      if (template == ReportTemplate.healthSnapshot ||
          template == ReportTemplate.diagnostics) {
        await _readNow(template);
      }
    }
    if (!_disposed) _makeWhenReady();
  }

  Future<void> _readNow(ReportTemplate template) async {
    if (_reading) return;
    _reading = true;
    try {
      if (template == ReportTemplate.healthSnapshot) {
        _health = await ipc.getHealthSnapshot();
      } else {
        await diagnostics.refresh();
        _pulse = diagnostics.measure();
        _lastLiveEvent = diagnostics.lastLiveEvent;
      }
    } catch (e) {
      _readError = PulseUserErrors.fromObject(e);
      logger.warn(_scope, 'Reading ${template.name} failed: $e');
    } finally {
      _reading = false;
    }
    // Another one was chosen in the meantime.
    if (!_disposed && _template != template) await _read();
  }

  void _onSourceChanged() {
    final state = ipc.status.state;
    final connectedNow = state != _lastState && _connected;
    _lastState = state;
    if (!_visible) return;
    if (connectedNow) {
      unawaited(_read());
    } else {
      _makeWhenReady();
    }
  }

  /// What the chosen report is made of; null while a part is missing.
  ReportInput? get _input {
    final windowsVersion = inventory.windowsVersion;
    ReportInput input({
      List<TimelineEvent> events = const [],
      CrashHistory? crashHistory,
      HealthSnapshot? health,
      Map<InventoryDomainId, InventoryDomainSnapshot> parts = const {},
      PulseMeasurements? pulse,
      TimelineEvent? lastLiveEvent,
    }) =>
        ReportInput(
          template: _template,
          format: _format,
          windowsVersion: windowsVersion,
          events: events,
          crashHistory: crashHistory,
          health: health,
          inventory: parts,
          pulse: pulse,
          lastLiveEvent: lastLiveEvent,
        );
    switch (_template) {
      case ReportTemplate.crashHistory:
        final history = crashes.history;
        return history == null || history.days != crashes.days
            ? null
            : input(crashHistory: history);
      case ReportTemplate.timeline:
        final events = _events;
        return events == null ? null : input(events: events);
      case ReportTemplate.healthSnapshot:
        final health = _health;
        return health == null ? null : input(health: health);
      case ReportTemplate.diagnostics:
        final pulse = _pulse;
        return pulse == null
            ? null
            : input(pulse: pulse, lastLiveEvent: _lastLiveEvent);
      case ReportTemplate.systemInventory ||
            ReportTemplate.hardwareInventory ||
            ReportTemplate.softwareInventory ||
            ReportTemplate.serviceInventory ||
            ReportTemplate.driverInventory:
        final parts = {
          for (final domain in _template.domains)
            domain: ?inventory.snapshot(domain),
        };
        // Without the parts that cannot be read, but not while they come.
        final isComplete = parts.length == _template.domains.length;
        return isComplete || (parts.isNotEmpty && !inventory.loading)
            ? input(parts: parts)
            : null;
    }
  }

  void _makeWhenReady() {
    if (!_visible) return;
    final input = _input;
    if (input == null) {
      notifyListeners();
      return;
    }
    final mask = settings.maskPersonalDataInExports;
    final texts = textsFor(settings.locale);
    final madeFrom = [
      texts.localeName,
      input.template,
      input.format,
      mask,
      input.events,
      input.crashHistory,
      input.health,
      input.pulse,
      ...input.inventory.values,
    ];
    if (listEquals(madeFrom, _madeFrom)) {
      // Also tells the page about the counts of the other reports.
      notifyListeners();
      return;
    }
    _madeFrom = madeFrom;
    if (mask != _isMasked) {
      // Nobody may save the file with names after asking to hide them.
      _draft = null;
      _isMasked = mask;
      notifyListeners();
    }
    unawaited(_make(input, texts, mask: mask));
  }

  Future<void> _make(
    ReportInput input,
    PulseLocalizations texts, {
    required bool mask,
  }) async {
    final serial = ++_makeSerial;
    _makeError = null;
    _saved = null;
    final watch = Stopwatch()..start();
    try {
      final fonts = await (_fonts ??= ReportFonts.load(rootBundle));
      final language = ReportLanguage(
        texts,
        await ExplanationTranslationsDelegate(
          onError: (message) => logger.warn(_scope, message),
        ).load(Locale(texts.localeName)),
      );
      final draft = await _runner(
        _work(input.inLanguage(language), mask: mask, fonts: fonts),
      );
      if (_disposed || serial != _makeSerial) return;
      _draft = draft;
      logger.info(
        _scope,
        'Made template=${input.template.name} format=${input.format.name} '
            'pages=${draft.pageCount} bytes=${draft.bytes.length} '
            'ms=${watch.elapsedMilliseconds}',
      );
    } catch (e) {
      if (_disposed || serial != _makeSerial) return;
      _draft = null;
      final reason = PulseUserErrors.fromObject(e);
      _makeError = (texts) => texts.reportsFailed(reason(texts));
      logger.warn(_scope, 'Making ${input.template.name} failed: $e');
    }
    notifyListeners();
  }

  /// Static, so that the work carries nothing but its own values into the
  /// other isolate. The settings of [PulseFormatters] are not shared with it.
  static Future<ReportDraft> Function() _work(
    ReportInput input, {
    required bool mask,
    required ReportFonts fonts,
  }) {
    final binaryUnits = PulseFormatters.binaryUnits;
    final temperatureCelsius = PulseFormatters.temperatureCelsius;
    final clock24h = PulseFormatters.clock24h;
    return () {
      PulseFormatters.binaryUnits = binaryUnits;
      PulseFormatters.temperatureCelsius = temperatureCelsius;
      PulseFormatters.clock24h = clock24h;
      input.language.useInThisIsolate();
      return makeReport(input, mask: mask, fonts: fonts);
    };
  }

  /// Writes the report that is shown. Throws when Windows refuses it.
  Future<ExportResult?> save() async {
    final draft = _draft;
    if (draft == null || _saving) return null;
    final template = _template;
    _saving = true;
    notifyListeners();
    try {
      final saved = await saveReport(
        draft,
        template: template,
        exportDirectory: settings.exportDirectory,
        writer: _writer,
      );
      if (identical(draft, _draft)) _saved = saved;
      logger.info(
        _scope,
        'Saved template=${template.name} format=${draft.format.name}',
      );
      return saved;
    } catch (e) {
      logger.warn(_scope, 'Saving ${template.name} failed: $e');
      rethrow;
    } finally {
      _saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final source in _listenedTo) {
      source.removeListener(_onSourceChanged);
    }
    super.dispose();
  }
}
