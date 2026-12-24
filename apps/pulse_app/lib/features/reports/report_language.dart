import 'package:intl/date_symbol_data_custom.dart';
import 'package:intl/date_symbols.dart';
import 'package:intl/intl.dart';

import '../../l10n/dates.dart';
import '../../l10n/l10n.dart';
import '../explanations/explanation_translations.dart';

/// The language of a report for people. CSV and JSON files are for programs
/// and always English.
class ReportLanguage {
  ReportLanguage(this.texts, this.explanations)
      : _dates = DateFormat('d', texts.dateLocale).dateSymbols;

  static final ReportLanguage english =
      ReportLanguage(englishTexts, ExplanationTranslations.english);

  final PulseLocalizations texts;
  final ExplanationTranslations explanations;

  /// Names of days and months.
  final DateSymbols _dates;

  /// Flutter tells intl the names of days and months, but only for the isolate
  /// of the window. Another one needs them before it writes a date.
  void useInThisIsolate() {
    if (_hasDates) return;
    for (final symbols in {en_USSymbols, _dates}) {
      initializeDateFormattingCustom(
        locale: symbols.NAME,
        symbols: symbols,
        patterns: const {},
      );
    }
  }

  bool get _hasDates {
    try {
      return DateFormat.localeExists(texts.dateLocale);
    } on Exception {
      // What intl does before it knows any language but English.
      return false;
    }
  }
}
