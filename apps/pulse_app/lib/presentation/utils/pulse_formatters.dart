/// Runtime formatting preferences synced from [SettingsController].
///
/// Set from [PulseApp]'s builder so health/diagnostics formatters stay
/// consistent without threading settings through every call site.
abstract final class PulseFormatters {
  /// When true, byte sizes use binary units (KiB/MiB, base 1024).
  /// When false, decimal units (KB/MB, base 1000).
  static bool binaryUnits = true;

  /// When true, temperatures display in Celsius; otherwise Fahrenheit.
  static bool temperatureCelsius = true;

  /// When true, clocks use 24-hour format.
  static bool clock24h = true;

  /// Hours and minutes in local time, honoring [clock24h] (`19:32` / `7:32 PM`).
  static String clockTime(DateTime local) {
    String two(int n) => n.toString().padLeft(2, '0');
    if (clock24h) return '${two(local.hour)}:${two(local.minute)}';
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final period = local.hour < 12 ? 'AM' : 'PM';
    return '$hour12:${two(local.minute)} $period';
  }

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
    'September', 'October', 'November', 'December',
  ];

  /// `18 Oct 2026`, in local time.
  static String dayMonthYear(DateTime local) =>
      '${local.day} ${_months[local.month - 1].substring(0, 3)} '
      '${local.year}';

  /// `18 October`, in local time.
  static String dayAndFullMonth(DateTime local) =>
      '${local.day} ${_months[local.month - 1]}';

  /// `18 October 2026`, in local time.
  static String fullDate(DateTime local) =>
      '${dayAndFullMonth(local)} ${local.year}';

  /// A count with a comma between thousands, such as `10,000`.
  static String grouped(int count) => '$count'.replaceAllMapped(
        RegExp(r'(?<=\d)(?=(\d{3})+$)'),
        (_) => ',',
      );

  /// `10 h 27 min`, `27 min` or `10 h`.
  static String hoursAndMinutes(int minutes) {
    const minutesPerHour = 60;
    final hours = minutes ~/ minutesPerHour;
    final rest = minutes % minutesPerHour;
    return [
      if (hours > 0) '$hours h',
      if (rest > 0 || hours == 0) '$rest min',
    ].join(' ');
  }
}
