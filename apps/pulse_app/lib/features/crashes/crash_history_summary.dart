import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/l10n.dart';
import '../explanations/explanation_translations.dart';
import 'crash_display.dart';

/// The two sentences the Crashes page starts with.
class CrashHistorySummary {
  const CrashHistorySummary._(this.headline, this.detail);

  factory CrashHistorySummary.from(
    PulseLocalizations texts,
    ExplanationTranslations explanations,
    CrashHistory history,
  ) {
    final days = history.days > 0 ? history.days : fallbackDays;
    var total = 0;
    var blueScreens = 0;
    for (final group in history.groups) {
      total += group.count;
      if (group.kind == CrashKind.blueScreen) blueScreens += group.count;
    }
    final mostFrequent = mostFrequentCrash(history.groups);
    if (mostFrequent == null) {
      return CrashHistorySummary._(
        texts.crashNone(days),
        texts.crashNoneNote,
      );
    }

    final top = CrashWords.of(texts, explanations, mostFrequent).sentence;
    if (total == 1) {
      return CrashHistorySummary._(
        texts.crashOnce(top, days),
        texts.crashNothingElse,
      );
    }
    if (mostFrequent.count == 1) {
      return CrashHistorySummary._(
        texts.crashMany(total, days),
        texts.crashEachOnce(blueScreens),
      );
    }
    // The headline already is about them.
    final namesThem = mostFrequent.kind == CrashKind.blueScreen;
    return CrashHistorySummary._(
      texts.crashRepeated(top, mostFrequent.count, days),
      total == mostFrequent.count
          ? texts.crashNothingElse
          : texts.crashAltogether(namesThem ? 0 : blueScreens, total),
    );
  }

  /// Used when the reply does not say its period (older services).
  static const int fallbackDays = 30;

  final String headline;
  final String detail;
}

/// The group that happened most often; of equal ones the more recent.
CrashGroup? mostFrequentCrash(List<CrashGroup> groups) {
  CrashGroup? most;
  // They arrive newest first.
  for (final group in groups) {
    if (most == null || group.count > most.count) most = group;
  }
  return most;
}
