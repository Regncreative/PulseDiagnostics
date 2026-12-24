import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/dates.dart';
import '../../l10n/l10n.dart';
import '../../presentation/health/health_sentence.dart';
import '../../presentation/health/health_view_models.dart';
import '../../presentation/health/resource_usage.dart';
import '../../presentation/utils/pulse_formatters.dart';
import '../explanations/explanation_translations.dart';
import '../timeline/timeline_display.dart';
import 'busiest_resource.dart';
import 'metric_history_view.dart';

/// What was going on at a picked moment (ADR-018 B4). Fixed rules, the first
/// match wins. A load beside an event is a coincidence until an event proves
/// more, so the text never says *because*.
class MomentSentence {
  const MomentSentence(this.title, this.detail, {this.severity});

  final String title;
  final String detail;

  /// [Severity] of the event the sentence is about.
  final int? severity;

  /// How far an event may be from the picked minute.
  static const int nearbyMs = 2 * kMsPerMinute;

  /// [events] are the problems and warnings around [unixMs]; [history] covers
  /// it. [apps] are those of that minute, empty while they load.
  factory MomentSentence.of(
    PulseLocalizations texts,
    ExplanationTranslations explanations, {
    required int unixMs,
    required DateTime now,
    required MetricHistory history,
    required List<TimelineEvent> events,
    required List<AppUsage> apps,
  }) {
    final moment = _moment(texts, unixMs, now);
    final point = recordedPointAt(history, unixMs);
    if (point == null) {
      final gap = historyGaps(
        history,
        fromUnixMs: history.fromUnixMs,
        toUnixMs: history.toUnixMs,
      ).where((gap) => gap.contains(unixMs)).firstOrNull;
      if (gap?.reason == HistoryGapReason.off ||
          gap?.reason == HistoryGapReason.asleep) {
        final off = gap!.reason == HistoryGapReason.off;
        return MomentSentence(
          off ? texts.momentOff(moment) : texts.momentAsleepOrOff(moment),
          _duration(texts, gap, history, now),
        );
      }
    }

    final event = _nearest(events, unixMs);
    final load = busiestResource(point, history);
    if (event != null) {
      return MomentSentence(
        texts.momentEvent(
          _withoutPeriod(explanations.eventTitle(event)),
          _moment(texts, event.timestampUnixMs, now),
        ),
        load != null && load.$2 >= HealthSentence.busyPercent
            ? texts.momentMeanwhile(_topUser(texts, load, apps))
            : explanations.eventSummary(event),
        severity: event.severity,
      );
    }
    if (point == null) {
      return MomentSentence(
        texts.momentNoRecord(moment),
        history.oldestUnixMs == 0 || unixMs < history.oldestUnixMs
            ? texts.momentBeforeHistory
            : texts.momentServiceStopped,
      );
    }
    if (load != null && load.$2 >= HealthSentence.busyPercent) {
      return MomentSentence(
        texts.momentBusy(moment),
        _topUser(texts, load, apps),
      );
    }
    if (load != null && load.$2 >= HealthSentence.workingPercent) {
      return MomentSentence(
        texts.momentWorking(moment),
        _topUser(texts, load, apps),
      );
    }
    return MomentSentence(
      texts.momentQuiet(moment),
      texts.momentQuietNote,
    );
  }

  /// `21:47`, or `21:47 on Wed 16 Dec` when that was not today.
  static String _moment(PulseLocalizations texts, int unixMs, DateTime now) {
    final time = DateTime.fromMillisecondsSinceEpoch(unixMs);
    final clock = PulseFormatters.clockTime(time);
    final today = time.year == now.year &&
        time.month == now.month &&
        time.day == now.day;
    return today ? clock : texts.momentOnDate(clock, texts.shortDate(time));
  }

  static String _duration(
    PulseLocalizations texts,
    HistoryGap gap,
    MetricHistory history,
    DateTime now,
  ) {
    // A period can begin before what is loaded.
    final period = history.powerPeriods
        .where((p) => p.startUnixMs < gap.toUnixMs && p.endUnixMs > gap.fromUnixMs)
        .first;
    return texts.momentFromTo(
      _moment(texts, period.startUnixMs, now),
      _moment(texts, period.endUnixMs, now),
    );
  }

  /// The worst event near [unixMs]; the nearest of equally bad ones.
  static TimelineEvent? _nearest(List<TimelineEvent> events, int unixMs) {
    int distance(TimelineEvent e) {
      if (e.timestampUnixMs < unixMs) return unixMs - e.timestampUnixMs;
      // The picked minute lasts a minute.
      final after = e.timestampUnixMs - (unixMs + kMsPerMinute);
      return after < 0 ? 0 : after;
    }

    TimelineEvent? best;
    for (final event in events) {
      if (distance(event) > nearbyMs) continue;
      if (best == null ||
          severityRank(event.severity) > severityRank(best.severity) ||
          (event.severity == best.severity &&
              distance(event) < distance(best))) {
        best = event;
      }
    }
    return best;
  }

  static String _topUser(
    PulseLocalizations texts,
    (HealthPanelKind, double) load,
    List<AppUsage> apps,
  ) {
    final (kind, value) = load;
    final percent = value.round();
    return switch (AppUsage.topUserOf(apps, kind)) {
      null => texts.momentUsageAt(kind.name, percent),
      (:final app, isMost: true) =>
        texts.momentUsageMost(app.nameIn(texts), kind.name, percent),
      (:final app, isMost: false) =>
        texts.momentUsageMore(app.nameIn(texts), kind.name, percent),
    };
  }

  static String _withoutPeriod(String title) => title.trim().endsWith('.')
      ? title.trim().substring(0, title.trim().length - 1)
      : title.trim();
}
