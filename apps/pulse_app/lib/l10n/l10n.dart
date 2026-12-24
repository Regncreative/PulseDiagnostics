import 'package:flutter/widgets.dart';

import 'pulse_localizations.dart';
import 'pulse_localizations_en.dart';

export 'pulse_localizations.dart';

/// The texts Pulse falls back to where no language was set up.
final PulseLocalizations englishTexts = PulseLocalizationsEn();

extension PulseLocalizationsContext on BuildContext {
  /// The app's texts in the language on screen. A widget that reads them
  /// rebuilds when the language changes.
  PulseLocalizations get l10n =>
      Localizations.of<PulseLocalizations>(this, PulseLocalizations) ??
      englishTexts;
}

/// Letter case by the rules of a language. Dart's own functions know only the
/// general rules, which turn the Turkish "I" into "i" instead of "ı". Only
/// for texts people read: identifiers such as paths and process names keep
/// Dart's functions.
extension PulseLetterCase on PulseLocalizations {
  bool get _dotlessSmallI => localeName.split('_').first == 'tr';

  String lowerCase(String text) => _dotlessSmallI
      ? text.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase()
      : text.toLowerCase();

  String upperCase(String text) => _dotlessSmallI
      ? text.replaceAll('i', 'İ').toUpperCase()
      : text.toUpperCase();
}

/// Folds [text] for a search that ignores letter case. The four letters I, İ,
/// ı and i count as one, so a search works on a Turkish keyboard as well as on
/// an English one, whatever the language of the text.
String foldForSearch(String text) => text
    .replaceAll('İ', 'i')
    .replaceAll('I', 'i')
    .replaceAll('ı', 'i')
    .toLowerCase();
