import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/dates.dart';
import '../../l10n/l10n.dart';
import '../../presentation/health/health_view_models.dart';
import '../../presentation/utils/pulse_formatters.dart';
import '../explanations/explanation_translations.dart';
import '../inventory/inventory_words.dart';
import 'crash_display.dart';
import 'crash_dump_files.dart';

/// What dump files point to, in words: the first thing the page shows.
class DumpSuspicionWords {
  const DumpSuspicionWords({
    required this.label,
    required this.title,
    this.maker = '',
    required this.notes,
    this.advice = '',
  });

  factory DumpSuspicionWords.of(
    PulseLocalizations texts,
    CrashDumpFindings findings,
  ) {
    final total = findings.files.length;
    final memory = findings.fastMemory;
    final memoryNote = memory == null
        ? ''
        : texts.dumpMemoryNote(
            megatransfers(memory.memorySpeedMts),
            megatransfers(memory.memoryRatedSpeedMts),
          );
    return switch (findings.suspicion) {
      DumpSuspicion.driver => DumpSuspicionWords(
          label: total == 1
              ? texts.dumpFirstSuspect
              : texts.dumpStrongestSuspicion,
          title: findings.driver,
          maker: findings.driverCompany.isEmpty
              ? texts.dumpMakerUnknown
              : findings.driverCompany,
          notes: [
            total == 1
                ? texts.dumpSuspectNote
                : texts.dumpSuspectRepeated(findings.driverCount, total),
            if (memoryNote.isNotEmpty) memoryNote,
          ],
          advice: texts.dumpSuspectAdvice,
        ),
      DumpSuspicion.memorySpeed => DumpSuspicionWords(
          label: texts.dumpStrongestSuspicion,
          title: texts.dumpMemoryTitle,
          notes: [memoryNote],
          advice: texts.dumpMemoryAdvice,
        ),
      DumpSuspicion.differentErrors => DumpSuspicionWords(
          label: texts.dumpNoClearSuspect,
          title: texts.dumpDifferentTitle,
          notes: [texts.dumpDifferentNote(findings.errorCount, total)],
          advice: texts.dumpDifferentAdvice,
        ),
      DumpSuspicion.none => DumpSuspicionWords(
          label: '',
          title: texts.dumpNoSuspectTitle(total),
          notes: [
            total > 1
                ? texts.dumpNoCommonSuspectNote
                : findings.files.single.dump.hasStack
                    ? texts.dumpNoSuspectNote
                    : texts.dumpNoStackNote,
          ],
        ),
    };
  }

  /// Above [title]; can be empty.
  final String label;
  final String title;

  /// Who made the driver in [title]; empty for anything else.
  final String maker;
  final List<String> notes;

  /// What to try first; empty when nothing stands out.
  final String advice;
}

/// `21 December 2026 14:32`; empty when the file does not say.
String dumpTime(PulseLocalizations texts, CrashDump dump) {
  if (dump.crashUnixMs <= 0) return '';
  final time = DateTime.fromMillisecondsSinceEpoch(dump.crashUnixMs);
  return '${texts.fullDate(time)} ${PulseFormatters.clockTime(time)}';
}

/// The line below the title: when it was and how long Windows had been on, or
/// the days several blue screens lie between.
String dumpPeriod(PulseLocalizations texts, CrashDumpFindings findings) {
  final newest = dumpTime(texts, findings.files.first.dump);
  if (findings.files.length > 1) {
    final oldest = dumpTime(texts, findings.files.last.dump);
    return oldest.isEmpty ? newest : texts.dumpPeriod(oldest, newest);
  }
  final uptime = findings.files.single.dump.uptimeSeconds;
  return newest.isEmpty || uptime <= 0
      ? newest
      : texts.dumpWhen(
          newest,
          formatUptime(texts, uptime * Duration.millisecondsPerSecond),
        );
}

/// `DRIVER_POWER_STATE_FAILURE (0x0000009F)`, or the code alone.
String dumpStopCode(CrashDump dump) {
  final code = formatCrashCode(dump.stopCode);
  return dump.stopCodeName.isEmpty ? code : '${dump.stopCodeName} ($code)';
}

/// The date firmware writes as month/day/year, in the app's language. Kept as
/// it is when it looks different.
String biosDate(PulseLocalizations texts, String firmwareDate) {
  final parts = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(firmwareDate);
  if (parts == null) return firmwareDate;
  final month = int.parse(parts[1]!);
  final day = int.parse(parts[2]!);
  final date = DateTime(int.parse(parts[3]!), month, day);
  // DateTime turns day 42 into a day of the next month.
  return date.month == month && date.day == day
      ? texts.dayMonthYear(date)
      : firmwareDate;
}

/// What the file says about the PC and the crash.
List<(String name, String value)> dumpFacts(
  PulseLocalizations texts,
  CrashDumpFile file,
) {
  final dump = file.dump;
  final speed = megatransfers(dump.memorySpeedMts);
  return [
    (texts.factStopCode, dumpStopCode(dump)),
    (
      'Windows',
      dump.windowsBuild == 0 ? '' : texts.dumpBuild('${dump.windowsBuild}'),
    ),
    (
      texts.partMemory,
      dump.memorySpeedMts == 0
          ? ''
          : [
              dump.memoryType,
              dump.memoryRatedSpeedMts == 0 ||
                      dump.memoryRatedSpeedMts == dump.memorySpeedMts
                  ? speed
                  : texts.dumpMemoryFact(
                      speed,
                      megatransfers(dump.memoryRatedSpeedMts),
                    ),
            ].where((part) => part.isNotEmpty).join(' '),
    ),
    (
      texts.partBios,
      [
        dump.biosVersion,
        biosDate(texts, dump.biosDate),
      ].where((part) => part.isNotEmpty).join(', '),
    ),
    (
      texts.dumpDriversFact,
      dump.drivers.isEmpty ? '' : texts.dumpDriversLoaded(dump.drivers.length),
    ),
    (texts.factFile, file.fileName),
  ];
}

/// Everything about one blue screen as text, for the clipboard.
String dumpAsText(
  PulseLocalizations texts,
  ExplanationTranslations explanations,
  CrashDumpFile file,
) {
  final dump = file.dump;
  final words = DumpSuspicionWords.of(texts, CrashDumpFindings.of([file]));
  final recommendation = explanations.dumpRecommendation(dump);
  String driver(CrashDumpDriver d) =>
      d.company.isEmpty ? d.name : '${d.name} (${d.company})';
  return [
    explanations.dumpTitle(dump),
    dumpPeriod(texts, CrashDumpFindings.of([file])),
    explanations.dumpSummary(dump),
    '',
    [
      if (words.label.isNotEmpty) '${words.label}: ',
      words.title,
      if (words.maker.isNotEmpty) ' (${words.maker})',
    ].join(),
    ...words.notes,
    if (words.advice.isNotEmpty) words.advice,
    if (recommendation.isNotEmpty) '${texts.adviceTitle}: $recommendation',
    '',
    for (final (name, value) in dumpFacts(texts, file))
      if (value.isNotEmpty) '$name: $value',
    '${texts.dumpParameters}: ${dump.parameters.join(', ')}',
    if (dump.driversAtWork.isNotEmpty)
      '${texts.dumpDriversAtWork}: ${dump.driversAtWork.map(driver).join(', ')}',
    '${texts.dumpAllDrivers}: ${dump.drivers.map(driver).join(', ')}',
    if (dump.unloadedDrivers.isNotEmpty)
      '${texts.dumpUnloadedDrivers}: ${dump.unloadedDrivers.join(', ')}',
  ].join('\n');
}
