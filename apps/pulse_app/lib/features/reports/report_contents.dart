import 'package:pulse_protocol/pulse_constants.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/dates.dart';
import '../../l10n/hardware_words.dart';
import '../../l10n/l10n.dart';
import '../../l10n/numbers.dart';
import '../../presentation/health/health_view_models.dart';
import '../../presentation/utils/pulse_formatters.dart';
import '../crashes/crash_display.dart';
import '../crashes/crash_history_summary.dart';
import '../diagnostics/pulse_condition.dart';
import '../inventory/inventory_items.dart';
import '../inventory/inventory_summary.dart';
import '../timeline/timeline_display.dart';
import 'report_document.dart';
import 'report_input.dart';
import 'report_language.dart';
import 'report_models.dart';

/// Writes the report of [input] for people (AGENTS.md: human language first).
/// Everything Pulse knows is in the CSV and JSON files instead.
ReportDocument reportDocument(ReportInput input, {DateTime? now}) {
  final time = now ?? DateTime.now();
  final language = input.language;
  final texts = language.texts;
  final (period, statement, blocks) = switch (input.template) {
    ReportTemplate.crashHistory =>
      _crashes(language, input.crashHistory, time),
    ReportTemplate.timeline => _timeline(language, input.events, time),
    ReportTemplate.healthSnapshot => _health(texts, input.health, time),
    ReportTemplate.diagnostics => _diagnostics(input, time),
    ReportTemplate.systemInventory => _builtIn(input, time),
    ReportTemplate.hardwareInventory => _connected(input, time),
    ReportTemplate.softwareInventory ||
    ReportTemplate.serviceInventory ||
    ReportTemplate.driverInventory =>
      _installed(input, time),
  };
  final windows = texts.windowsName(input.windowsVersion);
  return ReportDocument(
    title: input.template.titleIn(texts),
    about: windows.isEmpty
        ? texts.reportAboutThisPc(period, kAppVersion)
        : texts.reportAbout(period, kAppVersion, windows),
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

String _moment(PulseLocalizations texts, DateTime time) =>
    '${texts.fullDate(time)}, ${PulseFormatters.clockTime(time)}';

String _shortMoment(PulseLocalizations texts, int unixMs) =>
    texts.dateAndTime(DateTime.fromMillisecondsSinceEpoch(unixMs));

List<(String, String)> _known(List<(String, String)> facts) => [
      for (final (name, value) in facts)
        if (value.trim().isNotEmpty && value != kUnavailableDash) (name, value),
    ];

// ─── What happened ──────────────────────────────────────────────────────────

_Contents _crashes(
  ReportLanguage language,
  CrashHistory? history,
  DateTime now,
) {
  final ReportLanguage(:texts, :explanations) = language;
  if (history == null) {
    return (_moment(texts, now), texts.reportCrashesFailed, const []);
  }
  final days =
      history.days > 0 ? history.days : CrashHistorySummary.fallbackDays;
  final end = history.collectedUnixMs > 0
      ? DateTime.fromMillisecondsSinceEpoch(history.collectedUnixMs)
      : now;
  final start = DateTime(end.year, end.month, end.day - days);
  final summary = CrashHistorySummary.from(texts, explanations, history);
  final incomplete = [
    if (history.truncated) texts.crashTooMany,
    if (history.unreadableChannels.isNotEmpty)
      texts.reportLogsUnreadable(history.unreadableChannels.join(', ')),
    if (history.groups.any((group) => group.count > group.recent.length))
      texts.reportNewestMarked,
  ];
  return (
    texts.reportPeriod(texts.dayAndFullMonth(start), texts.fullDate(end)),
    '${summary.headline} ${summary.detail}',
    [
      if (history.groups.isNotEmpty) _crashDays(texts, history, start, days),
      if (incomplete.isNotEmpty) ReportParagraph(incomplete.join(' ')),
      if (history.groups.isNotEmpty) ...[
        ReportTable(
          columns: [
            ReportColumn(texts.reportWhat),
            ReportColumn(texts.reportTimes, 54),
            ReportColumn(texts.reportFirst, 92),
            ReportColumn(texts.reportLast, 92),
          ],
          rows: [
            for (final group in history.groups)
              _row(
                CrashWords.of(texts, explanations, group).sentence,
                _crashDetail(language, group),
                [
                  '${group.count}',
                  _shortMoment(texts, group.firstUnixMs),
                  _shortMoment(texts, group.lastUnixMs),
                ],
              ),
          ],
        ),
        ReportHeading(texts.reportKnown),
        for (final group in history.groups) ...[
          ReportHeading(
            CrashWords.of(texts, explanations, group).sentence,
            small: true,
          ),
          if (group.summary.isNotEmpty)
            ReportParagraph(_oneParagraph(explanations.crashSummary(group))),
          if (group.recommendation.isNotEmpty)
            ReportParagraph(
              texts.reportAdvice(
                _oneParagraph(explanations.crashRecommendation(group)),
              ),
            ),
          ReportFacts(_known(crashFacts(texts, group, complete: true))),
        ],
      ],
    ],
  );
}

String _crashDetail(ReportLanguage language, CrashGroup group) {
  final ReportLanguage(:texts, :explanations) = language;
  final file = group.moduleName;
  return [
    CrashWords.of(texts, explanations, group).what,
    if (file.isNotEmpty && file.toLowerCase() != 'unknown')
      group.moduleCompany.isEmpty
          ? texts.reportInFile(file)
          : texts.reportInFileOf(file, group.moduleCompany),
  ].join(', ');
}

ReportDays _crashDays(
  PulseLocalizations texts,
  CrashHistory history,
  DateTime start,
  int days,
) {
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
    first: texts.dayAndMonth(dates.first),
    last: texts.dayAndMonth(dates.last),
  );
}

DateTime _day(DateTime time) => DateTime(time.year, time.month, time.day);

_Contents _timeline(
  ReportLanguage language,
  List<TimelineEvent> events,
  DateTime now,
) {
  final ReportLanguage(:texts, :explanations) = language;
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
        ? _moment(texts, now)
        : texts.reportPeriod(
            _shortMoment(texts, times.first),
            _shortMoment(texts, times.last),
          ),
    events.isEmpty
        ? texts.reportNoEvents
        : texts.reportEvents(events.length, errors, warnings),
    [
      if (events.isNotEmpty)
        ReportTable(
          columns: [
            ReportColumn(texts.reportHappened),
            ReportColumn(texts.reportRecordedBy, 128),
            ReportColumn(texts.reportKind, 72),
            ReportColumn(texts.reportWhen, 92),
          ],
          rows: [
            for (final event in events)
              _row(
                explanations.eventTitle(event),
                explanations.eventSummary(event),
                [
                  // Not translated: the start of a name
                  event.providerName.replaceFirst('Microsoft-Windows-', ''),
                  severityName(texts, event.severity),
                  event.timestampUnixMs > 0
                      ? _shortMoment(texts, event.timestampUnixMs)
                      : event.absoluteTime(texts),
                ],
              ),
          ],
        ),
    ],
  );
}

// ─── Right now ──────────────────────────────────────────────────────────────

_Contents _health(
  PulseLocalizations texts,
  HealthSnapshot? health,
  DateTime now,
) {
  if (health == null) {
    return (_moment(texts, now), texts.reportHealthFailed, const []);
  }
  final sample = health.sample;
  final info = health.info;
  final time = sample.unixMs > 0
      ? DateTime.fromMillisecondsSinceEpoch(sample.unixMs)
      : now;
  final memoryPercent = sample.memoryTotalBytes <= 0
      ? null
      : texts.asPercent(
          100 * sample.memoryUsedBytes / sample.memoryTotalBytes,
        );
  final processorPercent =
      sample.hasCpuPercent ? texts.asPercent(sample.cpuPercent) : null;
  final drives = localStorageTotals(sample);
  String rate(bool known, double bytesPerSecond) =>
      known ? formatTransferRate(texts, bytesPerSecond) : '';
  return (
    _moment(texts, time),
    [
      if (processorPercent != null) texts.reportProcessorAt(processorPercent),
      if (memoryPercent != null) texts.reportMemoryAt(memoryPercent),
    ].join(' '),
    [
      ReportHeading(texts.detailsUsage),
      ReportFacts(
        _known([
          (texts.partProcessor, processorPercent ?? ''),
          (
            texts.partMemory,
            memoryPercent == null
                ? ''
                : texts.reportMemoryValue(
                    formatMemorySize(texts, sample.memoryUsedBytes),
                    formatMemorySize(texts, sample.memoryTotalBytes),
                    memoryPercent,
                  ),
          ),
          for (final gpu in gpuAdapterSummaries(texts, sample))
            (
              texts.deviceGraphics,
              [
                gpu.name,
                if (gpu.usage != kUnavailableDash) gpu.usage,
                if (gpu.memory.isNotEmpty) gpu.memory,
              ].join('\n'),
            ),
          (
            texts.reportDrivesRead,
            rate(sample.hasDiskReadBps, sample.diskReadBps),
          ),
          (
            texts.reportDrivesWrite,
            rate(sample.hasDiskWriteBps, sample.diskWriteBps),
          ),
          (
            texts.reportDrivesHold,
            drives == null
                ? ''
                : texts.reportUsedOf(
                    formatBytesBinary(texts, drives.usedBytes),
                    formatBytesBinary(texts, drives.totalBytes),
                  ),
          ),
          (
            texts.detailsDownload,
            rate(sample.hasNetDownloadBps, sample.netDownloadBps),
          ),
          (
            texts.detailsUpload,
            rate(sample.hasNetUploadBps, sample.netUploadBps),
          ),
          (texts.reportRunningFor, formatUptime(texts, sample.uptimeMs)),
        ]),
      ),
      ReportHeading(texts.reportsPc),
      ReportFacts(
        _known([
          (
            'Windows',
            [info.windowsEdition, texts.windowsVersion(info.windowsVersion)]
                .join(' ')
                .trim(),
          ),
          (texts.partProcessor, info.cpuModel),
          (texts.deviceGraphics, info.gpuModel),
          (
            texts.partMemory,
            info.installedRamBytes > 0
                ? formatMemorySize(texts, info.installedRamBytes)
                : '',
          ),
          (texts.reportAdapter, info.activeNetworkAdapter),
          (texts.reportAddress, sample.ipv4),
          (texts.factRouter, sample.gateway),
        ]),
      ),
    ],
  );
}

_Contents _diagnostics(ReportInput input, DateTime now) {
  final texts = input.language.texts;
  final pulse = input.pulse;
  if (pulse == null) return (_moment(texts, now), texts.reportPulseFailed, []);
  final event = input.lastLiveEvent;
  final condition = PulseCondition(
    texts,
    pulse,
    now: now,
    lastEventTitle:
        event == null ? null : input.language.explanations.eventTitle(event),
  );
  return (
    _moment(texts, now),
    '${condition.summary.title} ${condition.summary.detail}',
    [
      ReportHeading(condition.limitsSentence),
      ReportFacts([
        for (final limit in condition.limits)
          (limit.name, '${limit.value} (${_lowerFirst(texts, limit.limit)})'),
      ]),
      for (final step in condition.steps) ...[
        ReportHeading(step.name),
        ReportFacts(_known([
          (
            _upperFirst(texts, step.caption),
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

String _lowerFirst(PulseLocalizations texts, String text) =>
    texts.lowerCase(text[0]) + text.substring(1);

String _upperFirst(PulseLocalizations texts, String text) =>
    texts.upperCase(text[0]) + text.substring(1);

// ─── This PC ────────────────────────────────────────────────────────────────

_Contents _builtIn(ReportInput input, DateTime now) {
  final texts = input.language.texts;
  final summary = InventorySummary(texts, input.inventory);
  final main = [
    for (final domain in const [
      InventoryDomainId.cpu,
      InventoryDomainId.memoryModules,
      InventoryDomainId.storage,
    ])
      if (summary.itemsOf(domain).isNotEmpty) summary.line(domain)!.value,
  ];
  return (
    _moment(texts, now),
    main.isEmpty
        ? texts.reportHardwareFailed
        : '${main.join(', ')}.',
    [
      for (final domain in input.template.domains)
        if (summary.line(domain) case final line?) ...[
          ReportHeading(domain.labelIn(texts)),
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
  final texts = input.language.texts;
  final summary = InventorySummary(texts, input.inventory);
  final counts = [
    for (final domain in input.template.domains)
      if (summary.itemsOf(domain).isNotEmpty) summary.countOf(domain),
  ];
  return (
    _moment(texts, now),
    counts.isEmpty
        ? texts.reportDevicesFailed
        : '${counts.join(', ')}.',
    [
      for (final domain in input.template.domains)
        if (summary.line(domain) case final line?) ...[
          ReportHeading(domain.labelIn(texts)),
          if (summary.itemsOf(domain).isEmpty)
            ReportParagraph('${line.value}. ${line.detail}')
          else
            _inventoryTable(texts, domain, summary),
          if (input.inventory[domain]!.truncated)
            ReportParagraph(texts.inventoryTruncated),
        ],
    ],
  );
}

_Contents _installed(ReportInput input, DateTime now) {
  final texts = input.language.texts;
  final summary = InventorySummary(texts, input.inventory);
  final domain = input.template.domains.single;
  if (summary.itemsOf(domain).isEmpty) {
    return (_moment(texts, now), texts.reportListFailed, const []);
  }
  final (headline, detail) = summary.listHeadline(domain);
  return (
    _moment(texts, now),
    '$headline $detail'.trim(),
    [
      _inventoryTable(texts, domain, summary),
      if (input.inventory[domain]!.truncated)
        ReportParagraph(texts.inventoryTruncated),
    ],
  );
}

/// The list of the Inventory page, its first column below the name.
ReportTable _inventoryTable(
  PulseLocalizations texts,
  InventoryDomainId domain,
  InventorySummary summary,
) {
  // The state is a word after the name on the page, but a column on paper.
  final hasState = domain == InventoryDomainId.services ||
      domain == InventoryDomainId.drivers;
  final isDevice = domain.columnsIn(texts).last == texts.factState;
  return ReportTable(
    columns: [
      ReportColumn(texts.columnName),
      if (hasState) ReportColumn(texts.factState, 74),
      for (final name in domain.columnsIn(texts).skip(1))
        ReportColumn(name, 108),
    ],
    rows: [
      for (final item in summary.itemsOf(domain))
        _row(
          hasState || isDevice || item.tag.isEmpty
              ? item.name
              : '${item.name}, ${texts.lowerCase(item.tag)}',
          item.problem.isEmpty ? item.cells.first.text : item.problem,
          [
            if (hasState)
              item.tag.isEmpty ? texts.stateRunning : item.tag,
            for (final cell in item.cells.skip(1)) cell.text,
          ],
        ),
    ],
  );
}
