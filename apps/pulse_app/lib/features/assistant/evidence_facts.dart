import 'package:pulse_protocol/pulse_wire.dart';

import '../../application/shell_navigation.dart';
import '../../assistant/assistant_evidence.dart';
import '../../l10n/dates.dart';
import '../../l10n/l10n.dart';
import '../../presentation/health/health_view_models.dart';
import '../../presentation/health/widgets/process_inventory/app_group_engine.dart';
import '../../presentation/utils/pulse_formatters.dart';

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

  factory EvidenceFacts.of(AssistantEvidence evidence) {
    final AssistantEvidence(:toolName, :result, :arguments) = evidence;
    if (!result.ok) {
      return EvidenceFacts._(
        '${evidenceName(toolName)} could not be read',
        problem: switch (result.errorCode) {
          'PULSE_SERVICE_UNAVAILABLE' => 'The Pulse service did not answer.',
          'TIMEOUT' => 'It took too long.',
          'INVALID_ARGUMENTS' => 'The AI did not say what to look for.',
          _ => 'Pulse got no usable answer from Windows.',
        },
      );
    }
    final data = result.data ?? const {};
    final at = 'at ${PulseFormatters.clockTime(evidence.readAt)}';
    final crashes = result.crashHistory;
    if (crashes != null) return _crashes(crashes);
    return switch (toolName) {
      'system_health' => _health(data, at),
      'system_cpu' => _section('cpu', 'Processor $at', data),
      'system_memory' => _section('memory', 'Memory $at', data),
      'system_gpu' => _section('gpu', 'Graphics card $at', data),
      'system_storage' => _section('storage', 'Drives $at', data),
      'system_network' => _section('network', 'Network $at', data),
      'process_list' => _processes(
          data,
          'Running apps $at, ${switch (data['sortBy']) {
            'cpu' => 'the busiest first',
            'name' => 'by name',
            _ => 'most memory first',
          }}',
        ),
      'process_search' => _processes(
          data,
          'Running apps with “${data['query']}” in their name, '
          '${data['count']} found',
        ),
      'process_details' => _process(data, at),
      'timeline_list' =>
        _events(data, 'Timeline, the newest ${data['count']} events'),
      'timeline_search' => _events(
          data,
          'Timeline events with “${data['query']}”, ${data['count']} found',
        ),
      'windows_services' => _services(data),
      'pulse_status' ||
      'service_status' ||
      'diagnostics_snapshot' =>
        _pulse(data, at),
      _ => EvidenceFacts._(evidenceName(toolName)),
    };
  }

  /// Rows beyond these are only counted.
  static const int maxRows = 8;

  /// What was read, when, and how much of it.
  final String sentence;
  final List<(String name, String value)> rows;

  /// What the model was also given.
  final String? more;

  /// Why it could not be read.
  final String? problem;

  /// The page with the same facts, and its name.
  final (String name, PulseNavTarget target)? page;

  /// Shown as lanes instead of [rows].
  final CrashHistory? crashes;

  static const _healthPage = ('System Health', PulseNavTarget.systemHealth);

  static EvidenceFacts _limited(
    String sentence,
    List<(String, String)> rows,
    (String, PulseNavTarget) page,
  ) =>
      EvidenceFacts._(
        sentence,
        rows: rows.take(maxRows).toList(),
        more: rows.length > maxRows
            ? 'and ${rows.length - maxRows} more'
            : null,
        page: page,
      );

  static EvidenceFacts _crashes(CrashHistory history) {
    final count =
        history.groups.fold<int>(0, (sum, group) => sum + group.count);
    return EvidenceFacts._(
      'Crash history, ${_count(history.days, 'day')}, '
      '${count == 0 ? 'no crashes' : _count(count, 'crash', 'crashes')}',
      crashes: history,
      page: ('Crashes', PulseNavTarget.crashes),
    );
  }

  static EvidenceFacts _health(_Json data, String at) => EvidenceFacts._(
        'How busy this PC was $at',
        rows: [
          for (final MapEntry(key: section, :value) in data.entries)
            if (value is _Json) ..._sectionRows(section, value),
        ],
        more: data.values.any((value) => value is _Json && _tops(value) != null)
            ? 'and the busiest apps'
            : null,
        page: _healthPage,
      );

  static EvidenceFacts _section(String section, String sentence, _Json data) {
    final values = data[section];
    if (values is! _Json) return EvidenceFacts._(sentence);
    return _limited(
      sentence,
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
        'storage' => ('System Health', PulseNavTarget.storage),
        'network' => ('System Health', PulseNavTarget.network),
        _ => _healthPage,
      },
    );
  }

  static Object? _tops(_Json section) => section['topCpu'] ??
      section['topMemory'] ??
      section['topGpu'] ??
      section['topNetwork'];

  static List<(String, String)> _sectionRows(String section, _Json data) => [
        ...switch (section) {
          'cpu' => [
              ('Processor', _percent(data['cpuPercent'])),
              ('Processor temperature', _temperature(data['cpuTempC'])),
              if (data['cpuCurrentMhz'] case final num mhz)
                ('Processor speed', formatMhz(englishTexts, mhz)),
            ],
          'memory' => [
              (
                'Memory in use',
                _share(data['memoryUsedBytes'], data['memoryTotalBytes']),
              ),
            ],
          'gpu' => [
              ('Graphics card', _percent(data['gpuPercent'])),
              ('Graphics card temperature', _temperature(data['gpuTempC'])),
            ],
          'storage' => [
              for (final volume in _list(data['volumes']))
                (
                  [volume['mountPoint'], volume['label']]
                      .where((part) => '${part ?? ''}'.isNotEmpty)
                      .join(' '),
                  _share(volume['usedBytes'], volume['totalBytes']),
                ),
              ('Drives read', _rate(data['diskReadBps'])),
              ('Drives write', _rate(data['diskWriteBps'])),
            ],
          'network' => [
              ('Download', _rate(data['downloadBps'])),
              ('Upload', _rate(data['uploadBps'])),
              ('Address in your network', _text(data['ipv4'])),
            ],
          'static' => [
              (
                'Windows',
                [data['windowsEdition'], data['windowsVersion']]
                    .where((part) => '${part ?? ''}'.isNotEmpty)
                    .join(' '),
              ),
              ('Processor model', _text(data['cpuModel'])),
              ('Graphics card model', _text(data['gpuModel'])),
            ],
          _ => const <(String, String)>[],
        }
            .where((row) => row.$2.isNotEmpty),
      ];

  static EvidenceFacts _processes(_Json data, String sentence) {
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
      ('System Health', PulseNavTarget.processes),
    );
  }

  static EvidenceFacts _process(_Json data, String at) => EvidenceFacts._(
        '${_appName(data)} $at',
        rows: [
          for (final (name, value) in [
            ('File', data['path'] ?? data['name']),
            ('Made by', data['company']),
            ('Product', data['productName']),
            ('Started', _when(data['startedAt'])),
            ('Started by', data['parentName']),
            ('Runs as', data['user']),
            (
              'Administrator rights',
              switch (data['elevated']) {
                true => 'Yes',
                false => 'No',
                _ => null,
              },
            ),
            ('Process', data['pid']),
            ('Command line', data['commandLine']),
          ])
            if (_text(value).isNotEmpty) (name, _text(value)),
        ],
        page: ('System Health', PulseNavTarget.processes),
      );

  static EvidenceFacts _events(_Json data, String sentence) => _limited(
        sentence,
        [
          for (final event in _list(data['events']))
            (_text(event['title']), _when(event['timestampIso'])),
        ],
        ('the Timeline', PulseNavTarget.eventLogs),
      );

  static EvidenceFacts _services(_Json data) {
    final query = _text(data['query']);
    final state = _text(data['state']);
    return _limited(
      [
        query.isEmpty ? 'Windows services' : 'Windows services with “$query”',
        '${data['count']} ${state.isEmpty ? 'found' : state}',
      ].join(', '),
      [
        for (final service in _list(data['services']))
          (
            _text(service['displayName']).isEmpty
                ? _text(service['name'])
                : _text(service['displayName']),
            _text(service['state']),
          ),
      ],
      ('Inventory', PulseNavTarget.inventory),
    );
  }

  static EvidenceFacts _pulse(_Json data, String at) => EvidenceFacts._(
        'How Pulse itself was doing $at',
        rows: [
          for (final (name, value) in [
            (
              'Pulse service',
              switch (data['pulseServiceConnected']) {
                true => 'Answers',
                false => 'Does not answer',
                _ => _text(data['scmState']),
              },
            ),
            ('Version', _text(data['serviceVersion'])),
            (
              'Running for',
              switch (data['serviceUptimeMs']) {
                final num ms => formatUptime(englishTexts, ms.toInt()),
                _ => '',
              },
            ),
            ('Processor', _percent(data['serviceCpuPercent'])),
            (
              'Memory',
              switch (data['workingSetBytes']) {
                final num bytes => formatMemorySize(
                  englishTexts,
                  bytes.toInt(),
                ),
                _ => '',
              },
            ),
          ])
            if (value.isNotEmpty) (name, value),
        ],
        page: ('Diagnostics', PulseNavTarget.diagnostics),
      );

  static List<_Json> _list(Object? value) =>
      value is List ? value.whereType<_Json>().toList() : const [];

  static String _text(Object? value) => value == null ? '' : '$value'.trim();

  static String _appName(_Json process) =>
      AppGroupEngine.displayNameOf(englishTexts, _text(process['name']));

  static String _memoryOf(_Json process) =>
      switch (process['workingSetBytes'] ?? process['memoryBytes']) {
        final num bytes => formatMemorySize(englishTexts, bytes.toInt()),
        _ => '',
      };

  static String _percent(Object? value) =>
      value is num ? formatCpuPercent(englishTexts, value.toDouble()) : '';

  static String _temperature(Object? value) =>
      value is num ? formatTempC(englishTexts, true, value.toDouble()) : '';

  static String _rate(Object? value) =>
      value is num ? formatTransferRate(englishTexts, value.toDouble()) : '';

  static String _share(Object? used, Object? total) =>
      used is num && total is num && total > 0
          ? '${formatMemorySize(englishTexts, used.toInt())} of '
              '${formatMemorySize(englishTexts, total.toInt())}'
          : '';

  static String _when(Object? iso) {
    final time = DateTime.tryParse(_text(iso))?.toLocal();
    return time == null ? '' : momentWords(time);
  }

  static String _count(int count, String one, [String? many]) =>
      count == 1 ? '1 $one' : '$count ${many ?? '${one}s'}';
}

/// The time alone for today, otherwise with its date.
String momentWords(DateTime time) {
  final now = DateTime.now();
  final isToday =
      time.year == now.year && time.month == now.month && time.day == now.day;
  return isToday
      ? PulseFormatters.clockTime(time)
      : englishTexts.dateAndTime(time);
}

/// What the tool [toolName] reads.
String evidenceName(String toolName) => switch (toolName) {
      'system_health' => 'System Health',
      'system_cpu' => 'The processor',
      'system_memory' => 'The memory',
      'system_gpu' => 'The graphics card',
      'system_storage' => 'The drives',
      'system_network' => 'The network',
      'process_list' || 'process_search' => 'The running apps',
      'process_details' => 'The app',
      'timeline_list' || 'timeline_search' => 'The Timeline',
      'crash_history' => 'The crash history',
      'windows_services' => 'The Windows services',
      _ => 'The state of Pulse',
    };
