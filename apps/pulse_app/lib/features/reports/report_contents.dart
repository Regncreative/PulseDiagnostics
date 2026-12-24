import 'package:pulse_protocol/pulse_constants.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/dates.dart';
import '../../l10n/l10n.dart';
import '../../presentation/health/health_view_models.dart';
import '../../presentation/utils/pulse_formatters.dart';
import '../crashes/crash_display.dart';
import '../crashes/crash_history_summary.dart';
import '../diagnostics/pulse_condition.dart';
import '../explanations/explanation_translations.dart';
import '../inventory/inventory_items.dart';
import '../inventory/inventory_summary.dart';
import '../timeline/timeline_display.dart';
import 'report_document.dart';
import 'report_input.dart';
import 'report_models.dart';

/// Writes the report of [input] for people (AGENTS.md: human language first).
/// Everything Pulse knows is in the CSV and JSON files instead.
ReportDocument reportDocument(ReportInput input, {DateTime? now}) {
  final time = now ?? DateTime.now();
  final (period, statement, blocks) = switch (input.template) {
    ReportTemplate.crashHistory => _crashes(input.crashHistory, time),
    ReportTemplate.timeline => _timeline(input.events, time),
    ReportTemplate.healthSnapshot => _health(input.health, time),
    ReportTemplate.diagnostics => _diagnostics(input, time),
    ReportTemplate.systemInventory => _builtIn(input, time),
    ReportTemplate.hardwareInventory => _connected(input, time),
    ReportTemplate.softwareInventory ||
    ReportTemplate.serviceInventory ||
    ReportTemplate.driverInventory =>
      _installed(input, time),
  };
  final windows = input.windowsName.isEmpty ? 'this PC' : input.windowsName;
  return ReportDocument(
    title: input.template.title,
    about: '$period. Made by Pulse $kAppVersion on $windows.',
    statement: statement,
    blocks: blocks,
  );
}

typedef _Contents = (String period, String statement, List<ReportBlock> blocks);

/// Longer texts are cut: a row of a table has to fit on a page.
const int _longestDetail = 500;
const int _longestCell = 200;

String _oneParagraph(String text, [int longest = _longestDetail]) {
  final words = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return words.length <= longest
      ? words
      : '${words.substring(0, longest).trimRight()}…';
}

/// A row of a table with [name], what is known about it, and the other
/// [cells].
ReportRow _row(String name, String detail, List<String> cells) => ReportRow(
      _oneParagraph(name, _longestCell),
      _oneParagraph(detail),
      [for (final cell in cells) _oneParagraph(cell, _longestCell)],
    );

String _moment(DateTime time) =>
    '${PulseFormatters.fullDate(time)}, ${PulseFormatters.clockTime(time)}';

String _shortMoment(int unixMs) => englishTexts.dateAndTime(
      DateTime.fromMillisecondsSinceEpoch(unixMs),
    );

List<(String, String)> _known(List<(String, String)> facts) => [
      for (final (name, value) in facts)
        if (value.trim().isNotEmpty && value != kUnavailableDash) (name, value),
    ];

// ─── What happened ──────────────────────────────────────────────────────────

_Contents _crashes(CrashHistory? history, DateTime now) {
  if (history == null) {
    return (_moment(now), 'The crash history could not be read.', const []);
  }
  final days = history.days > 0 ? history.days : CrashHistorySummary.fallbackDays;
  final end = history.collectedUnixMs > 0
      ? DateTime.fromMillisecondsSinceEpoch(history.collectedUnixMs)
      : now;
  final start = DateTime(end.year, end.month, end.day - days);
  final summary = CrashHistorySummary.from(
    englishTexts,
    ExplanationTranslations.english,
    history,
  );
  final incomplete = [
    if (history.truncated)
      'Windows has more events than Pulse reads at once, so older crashes can '
          'be missing.',
    if (history.unreadableChannels.isNotEmpty)
      'Pulse could not read these logs: '
          '${history.unreadableChannels.join(', ')}.',
    if (history.groups.any((group) => group.count > group.recent.length))
      'Of the crashes that happened most often, only the newest are marked '
          'above.',
  ];
  return (
    '${PulseFormatters.dayAndFullMonth(start)} to '
        '${PulseFormatters.fullDate(end)}',
    '${summary.headline} ${summary.detail}',
    [
      if (history.groups.isNotEmpty) _crashDays(history, start, days),
      if (incomplete.isNotEmpty) ReportParagraph(incomplete.join(' ')),
      if (history.groups.isNotEmpty) ...[
        ReportTable(
          columns: const [
            ReportColumn('What'),
            ReportColumn('Times', 54),
            ReportColumn('First', 92),
            ReportColumn('Last', 92),
          ],
          rows: [
            for (final group in history.groups)
              _row(
                _words(group).sentence,
                _crashDetail(group),
                [
                  '${group.count}',
                  _shortMoment(group.firstUnixMs),
                  _shortMoment(group.lastUnixMs),
                ],
              ),
          ],
        ),
        const ReportHeading('What is known about them'),
        for (final group in history.groups) ...[
          ReportHeading(_words(group).sentence, small: true),
          if (group.summary.isNotEmpty)
            ReportParagraph(_oneParagraph(group.summary)),
          if (group.recommendation.isNotEmpty)
            ReportParagraph(
              'What you can do: ${_oneParagraph(group.recommendation)}',
            ),
          ReportFacts(_known(crashFacts(englishTexts, group, complete: true))),
        ],
      ],
    ],
  );
}

CrashWords _words(CrashGroup group) =>
    CrashWords.of(englishTexts, ExplanationTranslations.english, group);

String _crashDetail(CrashGroup group) {
  final file = group.moduleName;
  return [
    _words(group).what,
    if (file.isNotEmpty && file.toLowerCase() != 'unknown')
      group.moduleCompany.isEmpty
          ? 'in $file'
          : 'in $file of ${group.moduleCompany}',
  ].join(', ');
}

ReportDays _crashDays(CrashHistory history, DateTime start, int days) {
  final crashed = {
    for (final group in history.groups)
      for (final unixMs in [
        group.firstUnixMs,
        group.lastUnixMs,
        for (final crash in group.recent) crash.timestampUnixMs,
      ])
        _day(DateTime.fromMillisecondsSinceEpoch(unixMs)),
  };
  // The first day only counts from the hour the period starts.
  final dates = [
    for (var i = 0; i <= days; i++)
      DateTime(start.year, start.month, start.day + i),
  ];
  return ReportDays(
    marked: [for (final date in dates) crashed.contains(date)],
    first: englishTexts.dayAndMonth(dates.first),
    last: englishTexts.dayAndMonth(dates.last),
  );
}

DateTime _day(DateTime time) => DateTime(time.year, time.month, time.day);

_Contents _timeline(List<TimelineEvent> events, DateTime now) {
  final times = [
    for (final event in events)
      if (event.timestampUnixMs > 0) event.timestampUnixMs,
  ]..sort();
  int count(bool Function(int severity) test) =>
      events.where((event) => test(event.severity)).length;
  final errors =
      count((s) => s == Severity.error || s == Severity.critical);
  final warnings = count((s) => s == Severity.warning);
  return (
    times.isEmpty
        ? _moment(now)
        : '${_shortMoment(times.first)} to ${_shortMoment(times.last)}',
    events.isEmpty
        ? 'The timeline has no events.'
        : '${_counted(events.length, 'event')}, '
            '${_counted(errors, 'error')} and '
            '${_counted(warnings, 'warning')} among them.',
    [
      if (events.isNotEmpty)
        ReportTable(
          columns: const [
            ReportColumn('What happened'),
            ReportColumn('Recorded by', 128),
            ReportColumn('Kind', 72),
            ReportColumn('When', 92),
          ],
          rows: [
            for (final event in events)
              _row(
                event.displayTitle,
                event.displaySummary,
                [
                  event.providerName.replaceFirst('Microsoft-Windows-', ''),
                  severityName(englishTexts, event.severity),
                  event.timestampUnixMs > 0
                      ? _shortMoment(event.timestampUnixMs)
                      : event.absoluteTime(englishTexts),
                ],
              ),
          ],
        ),
    ],
  );
}

String _counted(int count, String what) => switch (count) {
      0 => 'no ${what}s',
      1 => '1 $what',
      _ => '$count ${what}s',
    };

// ─── Right now ──────────────────────────────────────────────────────────────

_Contents _health(HealthSnapshot? health, DateTime now) {
  if (health == null) {
    return (_moment(now), 'The state of this PC could not be read.', const []);
  }
  final sample = health.sample;
  final info = health.info;
  final time = sample.unixMs > 0
      ? DateTime.fromMillisecondsSinceEpoch(sample.unixMs)
      : now;
  final memoryPercent = sample.memoryTotalBytes <= 0
      ? null
      : (100 * sample.memoryUsedBytes / sample.memoryTotalBytes).round();
  final drives = localStorageTotals(sample);
  String rate(bool known, double bytesPerSecond) =>
      known ? formatTransferRate(englishTexts, bytesPerSecond) : '';
  return (
    _moment(time),
    [
      if (sample.hasCpuPercent)
        'The processor is at ${sample.cpuPercent.round()}%.',
      if (memoryPercent != null) '$memoryPercent% of the memory is in use.',
    ].join(' '),
    [
      const ReportHeading('Usage'),
      ReportFacts(
        _known([
          (
            'Processor',
            sample.hasCpuPercent ? '${sample.cpuPercent.round()}%' : '',
          ),
          (
            'Memory',
            memoryPercent == null
                ? ''
                : '${formatMemorySize(englishTexts, sample.memoryUsedBytes)} of '
                    '${formatMemorySize(englishTexts, sample.memoryTotalBytes)}, '
                    '$memoryPercent%',
          ),
          for (final gpu in gpuAdapterSummaries(englishTexts, sample))
            (
              'Graphics',
              [
                gpu.name,
                if (gpu.usage != kUnavailableDash) gpu.usage,
                if (gpu.memory.isNotEmpty) gpu.memory,
              ].join('\n'),
            ),
          ('Drives read', rate(sample.hasDiskReadBps, sample.diskReadBps)),
          ('Drives write', rate(sample.hasDiskWriteBps, sample.diskWriteBps)),
          (
            'Drives hold',
            drives == null
                ? ''
                : '${formatBytesBinary(englishTexts, drives.usedBytes)} of '
                    '${formatBytesBinary(englishTexts, drives.totalBytes)}',
          ),
          ('Download', rate(sample.hasNetDownloadBps, sample.netDownloadBps)),
          ('Upload', rate(sample.hasNetUploadBps, sample.netUploadBps)),
          ('Running for', formatUptime(englishTexts, sample.uptimeMs)),
        ]),
      ),
      const ReportHeading('This PC'),
      ReportFacts(
        _known([
          ('Windows', '${info.windowsEdition} ${info.windowsVersion}'.trim()),
          ('Processor', info.cpuModel),
          ('Graphics', info.gpuModel),
          (
            'Memory',
            info.installedRamBytes > 0
                ? formatMemorySize(englishTexts, info.installedRamBytes)
                : '',
          ),
          ('Network adapter', info.activeNetworkAdapter),
          ('Network address', sample.ipv4),
          ('Router', sample.gateway),
        ]),
      ),
    ],
  );
}

_Contents _diagnostics(ReportInput input, DateTime now) {
  final pulse = input.pulse;
  if (pulse == null) {
    return (_moment(now), 'Pulse could not be asked how it is doing.', []);
  }
  final condition = PulseCondition(englishTexts, pulse, now: now);
  return (
    _moment(now),
    '${condition.summary.title} ${condition.summary.detail}',
    [
      ReportHeading(condition.limitsSentence),
      ReportFacts([
        for (final limit in condition.limits)
          (limit.name, '${limit.value} (${_lowerFirst(limit.limit)})'),
      ]),
      for (final step in condition.steps) ...[
        ReportHeading(step.name),
        ReportFacts(_known([
          (
            _upperFirst(step.caption),
            step.number == kUnavailableDash
                ? ''
                : '${step.number} ${step.unit}'.trim(),
          ),
          ...step.facts,
          ...step.details,
        ])),
      ],
    ],
  );
}

String _lowerFirst(String text) => text[0].toLowerCase() + text.substring(1);

String _upperFirst(String text) => text[0].toUpperCase() + text.substring(1);

// ─── This PC ────────────────────────────────────────────────────────────────

_Contents _builtIn(ReportInput input, DateTime now) {
  final summary = InventorySummary(englishTexts, input.inventory);
  final main = [
    for (final domain in const [
      InventoryDomainId.cpu,
      InventoryDomainId.memoryModules,
      InventoryDomainId.storage,
    ])
      if (summary.itemsOf(domain).isNotEmpty) summary.line(domain)!.value,
  ];
  return (
    _moment(now),
    main.isEmpty
        ? 'The hardware of this PC could not be read.'
        : '${main.join(', ')}.',
    [
      for (final domain in input.template.domains)
        if (summary.line(domain) case final line?) ...[
          ReportHeading(domain.labelIn(englishTexts)),
          ReportParagraph(
            [line.value, line.detail]
                .where((part) => part.isNotEmpty)
                .join('. '),
          ),
          for (final item in summary.itemsOf(domain)) ...[
            if (summary.itemsOf(domain).length > 1)
              ReportHeading(item.name, small: true),
            if (item.problem.isNotEmpty) ReportParagraph(item.problem),
            ReportFacts(_known(item.facts)),
          ],
        ],
    ],
  );
}

_Contents _connected(ReportInput input, DateTime now) {
  final summary = InventorySummary(englishTexts, input.inventory);
  final counts = [
    for (final domain in input.template.domains)
      if (summary.itemsOf(domain).isNotEmpty) summary.countOf(domain),
  ];
  return (
    _moment(now),
    counts.isEmpty
        ? 'No connected devices could be read.'
        : '${counts.join(', ')}.',
    [
      for (final domain in input.template.domains)
        if (summary.line(domain) case final line?) ...[
          ReportHeading(domain.labelIn(englishTexts)),
          if (summary.itemsOf(domain).isEmpty)
            ReportParagraph('${line.value}. ${line.detail}')
          else
            _inventoryTable(domain, summary),
          if (input.inventory[domain]!.truncated)
            const ReportParagraph(_listIsCut),
        ],
    ],
  );
}

_Contents _installed(ReportInput input, DateTime now) {
  final summary = InventorySummary(englishTexts, input.inventory);
  final domain = input.template.domains.single;
  if (summary.itemsOf(domain).isEmpty) {
    return (_moment(now), 'This list could not be read.', const []);
  }
  final (headline, detail) = summary.listHeadline(domain);
  return (
    _moment(now),
    '$headline $detail'.trim(),
    [
      _inventoryTable(domain, summary),
      if (input.inventory[domain]!.truncated) const ReportParagraph(_listIsCut),
    ],
  );
}

const String _listIsCut = 'This list is not complete, Windows has more.';

/// The list of the Inventory page, its first column below the name.
ReportTable _inventoryTable(InventoryDomainId domain, InventorySummary summary) {
  // The state is a word after the name on the page, but a column on paper.
  final hasState = domain == InventoryDomainId.services ||
      domain == InventoryDomainId.drivers;
  final isDevice = domain.columnsIn(englishTexts).last == 'State';
  return ReportTable(
    columns: [
      const ReportColumn('Name'),
      if (hasState) const ReportColumn('State', 74),
      for (final name in domain.columnsIn(englishTexts).skip(1))
        ReportColumn(name, 108),
    ],
    rows: [
      for (final item in summary.itemsOf(domain))
        _row(
          hasState || isDevice || item.tag.isEmpty
              ? item.name
              : '${item.name}, ${item.tag.toLowerCase()}',
          item.problem.isEmpty ? item.cells.first.text : item.problem,
          [
            if (hasState)
              item.tag.isEmpty ? 'Running' : item.tag,
            for (final cell in item.cells.skip(1)) cell.text,
          ],
        ),
    ],
  );
}
