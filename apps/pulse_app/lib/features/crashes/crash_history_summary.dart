import 'package:pulse_protocol/pulse_wire.dart';

import 'crash_display.dart';

/// The two sentences the Crashes page starts with.
class CrashHistorySummary {
  const CrashHistorySummary._(this.headline, this.detail);

  factory CrashHistorySummary.from(CrashHistory history) {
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
        'No crashes in the last $days days.',
        'Windows recorded no blue screens, app crashes or unexpected '
            'restarts.',
      );
    }

    final top = CrashWords.of(mostFrequent).sentence;
    if (total == 1) {
      return CrashHistorySummary._(
        '$top once in $days days.',
        'Nothing else crashed.',
      );
    }
    final repeats = mostFrequent.count > 1;
    final ofThem = switch (blueScreens) {
      _ when repeats && mostFrequent.kind == CrashKind.blueScreen => '',
      0 => '',
      1 => 'one of them a blue screen',
      _ => '$blueScreens of them blue screens',
    };
    if (!repeats) {
      return CrashHistorySummary._(
        '$total crashes in $days days.',
        ofThem.isEmpty
            ? 'Each of them happened once.'
            : 'Each of them happened once, $ofThem.',
      );
    }
    return CrashHistorySummary._(
      '$top ${mostFrequent.count} times in $days days.',
      total == mostFrequent.count
          ? 'Nothing else crashed.'
          : ofThem.isEmpty
              ? '$total crashes altogether.'
              : '$total crashes altogether, $ofThem.',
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
