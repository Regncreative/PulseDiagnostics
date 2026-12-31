import 'package:intl/intl.dart';

import '../presentation/utils/pulse_formatters.dart';
import 'l10n.dart';

/// Dates in the app's language, all in local time.
extension PulseDates on PulseLocalizations {
  /// The name intl has for this language. It knows en_US without loading
  /// anything.
  String get dateLocale =>
      localeName == 'en' ? 'en_US' : localeName; // Not translated: an ID

  /// `18 Oct`
  String dayAndMonth(DateTime local) =>
      _format('d MMM', local); // Not translated: the order fits both

  /// `18 Oct 2026`
  String dayMonthYear(DateTime local) =>
      _format('d MMM y', local); // Not translated: the order fits both

  /// `18 October`
  String dayAndFullMonth(DateTime local) =>
      _format('d MMMM', local); // Not translated: the order fits both

  /// `18 October 2026`
  String fullDate(DateTime local) =>
      _format('d MMMM y', local); // Not translated: the order fits both

  /// `18 Oct 14:00`
  String dateAndTime(DateTime local) =>
      '${dayAndMonth(local)} ${PulseFormatters.clockTime(local)}';

  /// `Wed 16 Dec`
  String shortDate(DateTime local) => _format(dateShort, local);

  /// `Wednesday 16 December`
  String longDate(DateTime local) => _format(dateLong, local);

  /// `Today 14:00`, or [dateAndTime] of another day.
  String todayOrDate(DateTime local) {
    final now = DateTime.now();
    final isToday = local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
    return isToday
        ? todayAt(PulseFormatters.clockTime(local))
        : dateAndTime(local);
  }

  /// `10 h 27 min`, `27 min` or `10 h`.
  String hoursAndMinutes(int minutes) {
    final hours = minutes ~/ Duration.minutesPerHour;
    final rest = minutes % Duration.minutesPerHour;
    return [
      if (hours > 0) durationHours(hours),
      if (rest > 0 || hours == 0) durationMinutes(rest),
    ].join(' ');
  }

  String _format(String pattern, DateTime local) {
    final date = DateFormat(pattern, dateLocale).format(local);
    // The day is the first number of every pattern.
    return local.day == 1 ? date.replaceFirst('1', firstOfMonth) : date;
  }
}
