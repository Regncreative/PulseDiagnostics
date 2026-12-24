import 'package:material_ui/material_ui.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../app/theme/pulse_theme.dart';
import '../../l10n/l10n.dart';
import '../../presentation/components/pulse_badge.dart';
import '../../presentation/utils/pulse_formatters.dart';

/// Display helpers for IPC [TimelineEvent] — no duplicated event model.
///
/// Title and summary are the English ones, for exports and the search. Pages
/// show them in the app's language with `context.explanations`.
extension TimelineEventDisplay on TimelineEvent {
  String get displayTitle => titleIn(englishTexts);

  /// [texts] are for an event that has neither a title nor a provider.
  String titleIn(PulseLocalizations texts) {
    if (title.isNotEmpty) return title;
    if (providerName.isNotEmpty) return providerName;
    return texts.eventNoTitle;
  }

  String get displaySummary => summaryIn(englishTexts);

  String summaryIn(PulseLocalizations texts) {
    if (summary.isNotEmpty) return summary;
    if (message.isNotEmpty) return message;
    return texts.eventNoSummary;
  }

  String get displayChannel =>
      channel.isNotEmpty ? channel : 'System'; // Not translated: a log

  String absoluteTime(PulseLocalizations texts) {
    if (timestampUnixMs > 0) {
      final dt =
          DateTime.fromMillisecondsSinceEpoch(timestampUnixMs, isUtc: true)
              .toLocal();
      return _formatLocalDateTime(dt);
    }
    if (timestampIso.isNotEmpty) return timestampIso;
    return texts.unknown;
  }

  /// Local wall-clock time for the story feed's time column (`19:32`).
  String get clockLabel {
    if (timestampUnixMs <= 0) return '—';
    final local =
        DateTime.fromMillisecondsSinceEpoch(timestampUnixMs, isUtc: true)
            .toLocal();
    return PulseFormatters.clockTime(local);
  }

  TimelineSeverityVisual get severityVisual =>
      TimelineSeverityVisual.fromWire(severity);

  bool get showRecommendationSection =>
      actionRequired && recommendation.trim().isNotEmpty;
}

/// Event id of the most recent event in [events], whatever its list position
/// (pinned events are listed first), or null when none has an id.
String? latestEventIdOf(Iterable<TimelineEvent> events) {
  TimelineEvent? latest;
  for (final e in events) {
    if (e.eventId.isEmpty) continue;
    if (latest == null || e.timestampUnixMs > latest.timestampUnixMs) {
      latest = e;
    }
  }
  return latest?.eventId;
}

/// Pinned events first, everything else after, each group in its original
/// (newest-first) order. List.sort is not stable, so a comparator that only
/// ranks pinned vs not shuffled the rest once the list passed 32 events.
List<TimelineEvent> pinnedFirst(
  Iterable<TimelineEvent> events,
  bool Function(TimelineEvent event) isPinned,
) {
  final pinned = <TimelineEvent>[];
  final rest = <TimelineEvent>[];
  for (final e in events) {
    (isPinned(e) ? pinned : rest).add(e);
  }
  return pinned..addAll(rest);
}

String _formatLocalDateTime(DateTime dt) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${dt.year}-${two(dt.month)}-${two(dt.day)} '
      '${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}';
}

/// Orders severities so verbose/unknown never outrank real levels.
int severityRank(int severity) => switch (severity) {
      Severity.critical => 4,
      Severity.error => 3,
      Severity.warning => 2,
      Severity.info => 1,
      _ => 0,
    };

/// Error or critical: something did not work.
bool isProblem(TimelineEvent event) =>
    event.severity == Severity.error || event.severity == Severity.critical;

/// What Windows calls a level of severity.
String severityName(PulseLocalizations texts, int severity) =>
    switch (severity) {
      Severity.critical => texts.levelCritical,
      Severity.error => texts.levelError,
      Severity.warning => texts.levelWarning,
      Severity.info => texts.levelInfo,
      Severity.verbose => texts.levelVerbose,
      _ => texts.unknown,
    };

String importanceName(PulseLocalizations texts, int importance) =>
    switch (importance) {
      Importance.critical => texts.levelCritical,
      Importance.high => texts.importanceHigh,
      Importance.medium => texts.importanceMedium,
      _ => texts.importanceLow,
    };

/// Source, log and category in one line. PulseService sends the same in English
/// as the technical summary, which exports use.
String technicalSummaryIn(PulseLocalizations texts, TimelineEvent event) => [
      event.providerName.isEmpty
          ? texts.chipEventId('${event.winEventId}')
          : texts.hiddenSource(event.providerName, event.winEventId),
      event.displayChannel,
      if (event.category.isNotEmpty) categoryName(texts, event.category),
    ].join(' · ');

/// The name of a category PulseService puts events in. One this version does
/// not know keeps its English name.
String categoryName(PulseLocalizations texts, String category) =>
    switch (category) {
      'Crash' => texts.categoryCrash,
      'Service' => texts.categoryService,
      'Power' => texts.categoryPower,
      'Update' => texts.categoryUpdate,
      'Device' => texts.categoryDevice,
      'Boot' => texts.categoryBoot,
      'Security' => texts.categorySecurity,
      'Storage' => texts.categoryStorage,
      _ => category,
    };

class TimelineSeverityVisual {
  const TimelineSeverityVisual({
    required this.color,
    required this.soft,
    required this.tone,
  });

  final Color color;
  final Color soft;
  final PulseBadgeTone tone;

  static TimelineSeverityVisual fromWire(int severity) {
    return switch (severity) {
      Severity.warning => TimelineSeverityVisual(
          color: PulseTokens.severityWarning,
          soft: PulseTokens.warningSoft,
          tone: PulseBadgeTone.warning,
        ),
      Severity.error => TimelineSeverityVisual(
          color: PulseTokens.severityError,
          soft: PulseTokens.errorSoft,
          tone: PulseBadgeTone.error,
        ),
      Severity.critical => TimelineSeverityVisual(
          color: PulseTokens.severityCritical,
          soft: PulseTokens.errorSoft,
          tone: PulseBadgeTone.error,
        ),
      Severity.verbose => TimelineSeverityVisual(
          color: PulseTokens.textTertiary,
          soft: PulseTokens.surface,
          tone: PulseBadgeTone.neutral,
        ),
      Severity.info => TimelineSeverityVisual(
          color: PulseTokens.severityInfo,
          soft: PulseTokens.infoSoft,
          tone: PulseBadgeTone.info,
        ),
      _ => TimelineSeverityVisual(
          color: PulseTokens.textSecondary,
          soft: PulseTokens.surface,
          tone: PulseBadgeTone.neutral,
        ),
    };
  }
}
