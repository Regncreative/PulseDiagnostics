import 'package:pulse_protocol/pulse_wire.dart';

import '../../application/shell_navigation.dart';
import '../../assistant/assistant_evidence.dart';
import '../../l10n/dates.dart';
import '../../l10n/hardware_words.dart';
import '../../l10n/l10n.dart';
import '../../presentation/health/health_view_models.dart';
import '../../presentation/health/widgets/process_inventory/app_group_engine.dart';
import '../../presentation/utils/pulse_formatters.dart';
import '../explanations/explanation_translations.dart';
import '../inventory/inventory_words.dart';

typedef _Json = Map<String, Object?>;

/// What Pulse read for an answer, in words for the person who asked.
///
/// A local model can misread its data, so the page shows the same facts beside
/// the answer. Nothing here is written by the model.
class EvidenceFacts {
  const EvidenceFacts._(
    this.sentence, {
    this.rows = const [],
    this.more,
    this.problem,
    this.page,
    this.crashes,
  });

  factory EvidenceFacts.of(
    PulseLocalizations texts,
    ExplanationTranslations explanations,
    AssistantEvidence evidence,
  ) =>
      _EvidenceReader(texts, explanations, evidence).read();

  /// Rows beyond these are only counted.
  static const int maxRows = 8;

  /// What was read, when, and how much of it.
  final String sentence;
  final List<(String name, String value)> rows;

  /// What the model was also given.
  final String? more;

  /// Why it could not be read.
  final String? problem;

  /// The page with the same facts, and what the button to it says.
  final (String open, PulseNavTarget target)? page;

  /// Shown as lanes instead of [rows].
  final CrashHistory? crashes;
}

/// The part of the PC the tool [toolName] reads, as the texts select it.
String _partOf(String toolName) => switch (toolName) {
      'system_health' => 'health',
      'system_cpu' => 'processor',
      'system_memory' => 'memory',
      'system_gpu' => 'graphics',
      'system_storage' => 'drives',
      'system_network' => 'network',
      'process_list' || 'process_search' => 'apps',
      'process_details' => 'app',
      'timeline_list' || 'timeline_search' => 'timeline',
      'crash_history' => 'crashes',
      'windows_services' => 'services',
      _ => 'other',
    };

/// What is said while the tool [toolName] reads.
String readingWords(PulseLocalizations texts, String toolName) =>
    texts.assistantReading(_partOf(toolName));

/// The time alone for today, otherwise with its date.
String momentWords(PulseLocalizations texts, DateTime time) {
  final now = DateTime.now();
  final isToday =
      time.year == now.year && time.month == now.month && time.day == now.day;
  return isToday ? PulseFormatters.clockTime(time) : texts.dateAndTime(time);
}

class _EvidenceReader {
  const _EvidenceReader(this.texts, this.explanations, this.evidence);

  final PulseLocalizations texts;
  final ExplanationTranslations explanations;
  final AssistantEvidence evidence;

  String get _time => PulseFormatters.clockTime(evidence.readAt);

  EvidenceFacts read() {
    final AssistantEvidence(:toolName, :result) = evidence;
    if (!result.ok) {
      return EvidenceFacts._(
        texts.assistantReadFailed(_partOf(toolName)),
        problem: switch (result.errorCode) {
          'PULSE_SERVICE_UNAVAILABLE' => texts.assistantServiceSilent,
          'TIMEOUT' => texts.assistantTooSlow,
          'INVALID_ARGUMENTS' => texts.assistantNoArguments,
          _ => texts.assistantNoAnswer,
        },
      );
    }
    final data = result.data ?? const {};
    final crashes = result.crashHistory;
    if (crashes != null) return _crashes(crashes);
    return switch (toolName) {
      'system_health' => _health(data),
      'system_cpu' => _section('cpu', data),
      'system_memory' => _section('memory', data),
      'system_gpu' => _section('gpu', data),
      'system_storage' => _section('storage', data),
      'system_network' => _section('network', data),
      'process_list' => _processes(
          data,
          texts.assistantAppsAt(_time, _text(data['sortBy'])),
        ),
      'process_search' => _processes(
          data,
          texts.assistantAppsFound(_text(data['query']), _count(data)),
        ),
      'process_details' => _process(data),
      'timeline_list' =>
        _events(texts.assistantNewestEvents(_count(data))),
      'timeline_search' => _events(
          texts.assistantEventsFound(_text(data['query']), _count(data)),
        ),
      'windows_services' => _services(data),
      _ => _pulse(data),
    };
  }

  String _openIn(String page) => texts.assistantOpenIn(page);

  (String, PulseNavTarget) get _healthPage =>
      (_openIn(texts.pageHealth), PulseNavTarget.systemHealth);

  EvidenceFacts _limited(
    String sentence,
    List<(String, String)> rows,
    (String, PulseNavTarget) page,
  ) =>
      EvidenceFacts._(
        sentence,
        rows: rows.take(EvidenceFacts.maxRows).toList(),
        more: rows.length > EvidenceFacts.maxRows
            ? texts.andMore(rows.length - EvidenceFacts.maxRows)
            : null,
        page: page,
      );

  EvidenceFacts _crashes(CrashHistory history) => EvidenceFacts._(
        texts.assistantCrashHistory(
          history.days,
          history.groups.fold<int>(0, (sum, group) => sum + group.count),
        ),
        crashes: history,
        page: (_openIn(texts.pageCrashes), PulseNavTarget.crashes),
      );

  String get _partAt =>
      texts.assistantPartAt(_partOf(evidence.toolName), _time);

  EvidenceFacts _health(_Json data) => EvidenceFacts._(
        _partAt,
        rows: [
          for (final MapEntry(key: section, :value) in data.entries)
            if (value is _Json) ..._sectionRows(section, value),
        ],
        more: data.values.any((value) => value is _Json && _tops(value) != null)
            ? texts.assistantBusiestApps
            : null,
        page: _healthPage,
      );

  EvidenceFacts _section(String section, _Json data) {
    final values = data[section];
    if (values is! _Json) return EvidenceFacts._(_partAt);
    return _limited(
      _partAt,
      [
        ..._sectionRows(section, values),
        for (final process in _list(_tops(values)))
          (
            _appName(process),
            switch (section) {
              'memory' => _memoryOf(process),
              'network' => '',
              _ => _percent(process['cpuPercent']),
            },
          ),
      ].where((row) => row.$2.isNotEmpty).toList(),
      switch (section) {
        'storage' => (_healthPage.$1, PulseNavTarget.storage),
        'network' => (_healthPage.$1, PulseNavTarget.network),
        _ => _healthPage,
      },
    );
  }

  static Object? _tops(_Json section) => section['topCpu'] ??
      section['topMemory'] ??
      section['topGpu'] ??
      section['topNetwork'];

  List<(String, String)> _sectionRows(String section, _Json data) => [
        ...switch (section) {
          'cpu' => [
              (texts.partProcessor, _percent(data['cpuPercent'])),
              (
                texts.assistantProcessorTemperature,
                _temperature(data['cpuTempC']),
              ),
              if (data['cpuCurrentMhz'] case final num mhz)
                (texts.assistantProcessorSpeed, formatMhz(texts, mhz)),
            ],
          'memory' => [
              (
                texts.assistantMemoryInUse,
                _share(data['memoryUsedBytes'], data['memoryTotalBytes']),
              ),
            ],
          'gpu' => [
              (texts.factGraphicsCard, _percent(data['gpuPercent'])),
              (
                texts.assistantGraphicsTemperature,
                _temperature(data['gpuTempC']),
              ),
            ],
          'storage' => [
              for (final volume in _list(data['volumes']))
                (
                  [volume['mountPoint'], volume['label']]
                      .where((part) => '${part ?? ''}'.isNotEmpty)
                      .join(' '),
                  _share(volume['usedBytes'], volume['totalBytes']),
                ),
              (texts.reportDrivesRead, _rate(data['diskReadBps'])),
              (texts.reportDrivesWrite, _rate(data['diskWriteBps'])),
            ],
          'network' => [
              (texts.detailsDownload, _rate(data['downloadBps'])),
              (texts.detailsUpload, _rate(data['uploadBps'])),
              (texts.assistantAddress, _text(data['ipv4'])),
            ],
          'static' => [
              (
                'Windows',
                [
                  _text(data['windowsEdition']),
                  texts.windowsVersion(_text(data['windowsVersion'])),
                ].where((part) => part.isNotEmpty).join(' '),
              ),
              (texts.assistantProcessorModel, _text(data['cpuModel'])),
              (texts.assistantGraphicsModel, _text(data['gpuModel'])),
            ],
          _ => const <(String, String)>[],
        }
            .where((row) => row.$2.isNotEmpty),
      ];

  EvidenceFacts _processes(_Json data, String sentence) {
    final byProcessor = data['sortBy'] == 'cpu';
    return _limited(
      sentence,
      [
        for (final process in _list(data['processes']))
          (
            _appName(process),
            byProcessor ? _percent(process['cpuPercent']) : _memoryOf(process),
          ),
      ],
      (_healthPage.$1, PulseNavTarget.processes),
    );
  }

  EvidenceFacts _process(_Json data) => EvidenceFacts._(
        texts.assistantAppAt(_appName(data), _time),
        rows: [
          for (final (name, value) in [
            (texts.factFile, data['path'] ?? data['name']),
            (texts.factMadeBy, data['company']),
            (texts.assistantProduct, data['productName']),
            (texts.assistantStarted, _when(data['startedAt'])),
            (texts.assistantStartedBy, data['parentName']),
            (texts.factRunsAs, data['user']),
            (
              texts.assistantAdminRights,
              switch (data['elevated']) {
                true => texts.valueYes,
                false => texts.valueNo,
                _ => null,
              },
            ),
            (texts.columnProcess, data['pid']),
            (texts.processCommandLine, data['commandLine']),
          ])
            if (_text(value).isNotEmpty) (name, _text(value)),
        ],
        page: (_healthPage.$1, PulseNavTarget.processes),
      );

  EvidenceFacts _events(String sentence) => _limited(
        sentence,
        [
          for (final event in evidence.result.events)
            (explanations.eventTitle(event), _when(event.timestampIso)),
        ],
        (texts.assistantOpenInTimeline, PulseNavTarget.eventLogs),
      );

  EvidenceFacts _services(_Json data) {
    final query = _text(data['query']);
    final state = _text(data['state']);
    final count = _count(data);
    return _limited(
      query.isEmpty
          ? texts.assistantServices(count, state)
          : texts.assistantServicesFound(query, count, state),
      [
        for (final service in _list(data['services']))
          (
            _text(service['displayName']).isEmpty
                ? _text(service['name'])
                : _text(service['displayName']),
            serviceState(texts, _text(service['state'])),
          ),
      ],
      (_openIn(texts.pageInventory), PulseNavTarget.inventory),
    );
  }

  EvidenceFacts _pulse(_Json data) => EvidenceFacts._(
        _partAt,
        rows: [
          for (final (name, value) in [
            (
              texts.chainService,
              switch (data['pulseServiceConnected']) {
                true => texts.assistantServiceAnswers,
                false => texts.assistantServiceDoesNot,
                _ => switch (_text(data['scmState'])) {
                    '' => '',
                    final state => serviceStateOfWindows(texts, state),
                  },
              },
            ),
            (texts.factVersion, _text(data['serviceVersion'])),
            (
              texts.reportRunningFor,
              switch (data['serviceUptimeMs']) {
                final num ms => formatUptime(texts, ms.toInt()),
                _ => '',
              },
            ),
            (texts.partProcessor, _percent(data['serviceCpuPercent'])),
            (
              texts.partMemory,
              switch (data['workingSetBytes']) {
                final num bytes => formatMemorySize(texts, bytes.toInt()),
                _ => '',
              },
            ),
          ])
            if (value.isNotEmpty) (name, value),
        ],
        page: (_openIn(texts.pageDiagnostics), PulseNavTarget.diagnostics),
      );

  static List<_Json> _list(Object? value) =>
      value is List ? value.whereType<_Json>().toList() : const [];

  static String _text(Object? value) => value == null ? '' : '$value'.trim();

  static int _count(_Json data) =>
      switch (data['count']) { final int count => count, _ => 0 };

  String _appName(_Json process) =>
      AppGroupEngine.displayNameOf(texts, _text(process['name']));

  String _memoryOf(_Json process) =>
      switch (process['workingSetBytes'] ?? process['memoryBytes']) {
        final num bytes => formatMemorySize(texts, bytes.toInt()),
        _ => '',
      };

  String _percent(Object? value) =>
      value is num ? formatCpuPercent(texts, value.toDouble()) : '';

  String _temperature(Object? value) =>
      value is num ? formatTempC(texts, true, value.toDouble()) : '';

  String _rate(Object? value) =>
      value is num ? formatTransferRate(texts, value.toDouble()) : '';

  String _share(Object? used, Object? total) =>
      used is num && total is num && total > 0
          ? texts.reportUsedOf(
              formatMemorySize(texts, used.toInt()),
              formatMemorySize(texts, total.toInt()),
            )
          : '';

  String _when(Object? iso) {
    final time = DateTime.tryParse(_text(iso))?.toLocal();
    return time == null ? '' : momentWords(texts, time);
  }
}
