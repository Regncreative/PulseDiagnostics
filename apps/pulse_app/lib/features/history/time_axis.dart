import '../../l10n/dates.dart';
import '../../l10n/l10n.dart';
import '../../presentation/utils/pulse_formatters.dart';

/// One label below a chart.
typedef TimeTick = ({int unixMs, String label});

const List<int> _tickMinutes = [
  1, 2, 5, 10, 15, 20, 30, 60, 120, 180, 240, 360, 720, //
  1440, 2880, 10080, 20160, 40320,
];
const int _msPerMinute = 60 * 1000;
const int _minutesPerDay = 24 * 60;

/// Round local times between [fromUnixMs] and [toUnixMs] that are at least
/// [minSpacing] logical pixels apart on a chart of [width]. With [wholeDays]
/// only midnights, for a caller that names days.
List<TimeTick> timeTicks(
  PulseLocalizations texts, {
  required int fromUnixMs,
  required int toUnixMs,
  required double width,
  required double minSpacing,
  bool wholeDays = false,
}) {
  final span = toUnixMs - fromUnixMs;
  if (span <= 0 || width <= 0) return const [];
  final step = _tickMinutes.firstWhere(
    (minutes) =>
        minutes * _msPerMinute * width / span >= minSpacing &&
        (!wholeDays || minutes >= _minutesPerDay),
    orElse: () => _tickMinutes.last,
  );
  final start = DateTime.fromMillisecondsSinceEpoch(fromUnixMs);
  final severalDays = span > _minutesPerDay * _msPerMinute;
  final ticks = <TimeTick>[];
  // From local midnight and through the calendar, so the labels stay round
  // when the clocks change.
  for (var minutes = 0;; minutes += step) {
    final time = DateTime(start.year, start.month, start.day, 0, minutes);
    final unixMs = time.millisecondsSinceEpoch;
    if (unixMs > toUnixMs) return ticks;
    if (unixMs < fromUnixMs) continue;
    // The hour that repeats in autumn would be listed twice.
    if (ticks.isNotEmpty && unixMs <= ticks.last.unixMs) continue;
    final midnight = time.hour == 0 && time.minute == 0;
    ticks.add((
      unixMs: unixMs,
      label: severalDays && midnight
          ? texts.shortDate(time)
          : PulseFormatters.clockTime(time),
    ));
  }
}
