import 'package:intl/number_symbols.dart';
import 'package:intl/number_symbols_data.dart';

import 'l10n.dart';

/// Numbers and units in the app's language: `82.5%` and `50 MB/s` in English,
/// `%82,5` and `50 MB/sn` in Turkish. The page of System Health writes
/// hundreds of them every second, so this does without a [NumberFormat].
extension PulseNumbers on PulseLocalizations {
  /// [value] with exactly [digits] decimals.
  String decimal(num value, [int digits = 0]) =>
      value.toStringAsFixed(digits).replaceFirst('.', _symbols.DECIMAL_SEP);

  /// A count with its thousands apart: `12,345`.
  String grouped(int value) => value.toString().replaceAllMapped(
        _thousands,
        (_) => _symbols.GROUP_SEP,
      );

  String asPercent(num value, [int digits = 0]) =>
      percentValue(decimal(value, digits));

  /// Whether the sign stands before the number.
  bool get startsWithPercentSign => !percentValue('0').startsWith('0');

  /// [unit] of an amount of data, such as `MB`, which is `Mo` in French.
  String dataUnit(String unit) =>
      '${unit.substring(0, unit.length - 1)}$byteSymbol';

  NumberSymbols get _symbols =>
      (numberFormatSymbols[localeName.split('_').first] ??
          numberFormatSymbols['en']) as NumberSymbols;

  static final _thousands = RegExp(r'(?<=\d)(?=(\d{3})+$)');
}
