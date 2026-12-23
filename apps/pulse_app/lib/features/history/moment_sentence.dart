import 'package:pulse_protocol/pulse_wire.dart';

import '../../presentation/health/health_sentence.dart';
import '../../presentation/health/health_view_models.dart';
import '../../presentation/health/resource_usage.dart';
import '../../presentation/utils/pulse_formatters.dart';
import '../timeline/timeline_display.dart';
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
  factory MomentSentence.of({
    required int unixMs,
    required DateTime now,
    required MetricHistory history,
    required List<TimelineEvent> events,
    required List<AppUsage> apps,
  }) {
    final at = 'at ${_moment(unixMs, now)}';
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
          off ? 'Your PC was off $at.' : 'Your PC was asleep or off $at.',
          _duration(gap, history, now),
        );
      }
    }

    final event = _nearest(events, unixMs);
    final load = _busiest(point, history);
    if (event != null) {
      return MomentSentence(
        '${_withoutPeriod(event.displayTitle)} at '
        '${_moment(event.timestampUnixMs, now)}.',
        load != null && load.$2 >= HealthSentence.busyPercent
            ? 'Meanwhile: ${_topUser(load, apps)}'
            : event.displaySummary,
        severity: event.severity,
      );
    }
    if (point == null) {
      return MomentSentence(
        'Nothing was recorded $at.',
        history.oldestUnixMs == 0 || unixMs < history.oldestUnixMs
            ? 'The history starts later. Events are here as far back as '
                'Windows keeps them.'
            : 'PulseService was not running, or this PC lost power.',
      );
    }
    if (load != null && load.$2 >= HealthSentence.busyPercent) {
      return MomentSentence('Your PC was busy $at.', _topUser(load, apps));
    }
    if (load != null && load.$2 >= HealthSentence.workingPercent) {
      return MomentSentence('Your PC was working $at.', _topUser(load, apps));
    }
    return MomentSentence(
      'All was quiet $at.',
      'Nothing was using much of your PC, and Windows reported no problem.',
    );
  }

  /// `21:47`, or `21:47 on Wed 16 Dec` when that was not today.
  static String _moment(int unixMs, DateTime now) {
    final time = DateTime.fromMillisecondsSinceEpoch(unixMs);
    final clock = PulseFormatters.clockTime(time);
    final today = time.year == now.year &&
        time.month == now.month &&
        time.day == now.day;
    return today ? clock : '$clock on ${PulseFormatters.shortDate(time)}';
  }

  static String _duration(HistoryGap gap, MetricHistory history, DateTime now) {
    // A period can begin before what is loaded.
    final period = history.powerPeriods
        .where((p) => p.startUnixMs < gap.toUnixMs && p.endUnixMs > gap.fromUnixMs)
        .first;
    return 'From ${_moment(period.startUnixMs, now)} '
        'to ${_moment(period.endUnixMs, now)}.';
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

  /// The fullest of processor, graphics card and memory in percent. Disk and
  /// network have no maximum to compare with.
  static (HealthPanelKind, double)? _busiest(
    MetricPoint? point,
    MetricHistory history,
  ) {
    if (point == null) return null;
    final memory = point.average(HealthPanelKind.memory);
    final candidates = [
      if (point.average(HealthPanelKind.gpu) case final v?)
        (HealthPanelKind.gpu, v),
      if (point.average(HealthPanelKind.cpu) case final v?)
        (HealthPanelKind.cpu, v),
      // Half-full memory is normal, not work.
      if (memory != null && history.installedMemory > 0)
        if (memory * 100 / history.installedMemory case final v
            when v >= HealthSentence.busyPercent)
          (HealthPanelKind.memory, v),
    ];
    if (candidates.isEmpty) return null;
    return candidates.reduce((a, b) => b.$2 > a.$2 ? b : a);
  }

  static String _topUser(
    (HealthPanelKind, double) load,
    List<AppUsage> apps,
  ) =>
      HealthSentence.topUser(load.$1, load.$2, apps, past: true);

  static String _withoutPeriod(String title) => title.trim().endsWith('.')
      ? title.trim().substring(0, title.trim().length - 1)
      : title.trim();
}
