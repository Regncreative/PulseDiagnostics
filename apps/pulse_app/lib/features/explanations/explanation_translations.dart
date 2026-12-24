import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../timeline/timeline_display.dart';

/// The explanations of events and crashes in the app's language (ADR-017).
///
/// PulseService writes them in English and sends which texts they were made
/// from. A field is translated as a whole or stays English: never when a part
/// has no translation or lacks a value, and never when Windows wrote it.
///
/// Only for what people read on screen. Exports, logs and the Assistant's
/// tools use the English texts of the event itself.
class ExplanationTranslations {
  const ExplanationTranslations(this._texts);

  /// [source] is a file of `assets/explanation_texts`: text by ID.
  factory ExplanationTranslations.fromJson(String source) =>
      ExplanationTranslations(
        (jsonDecode(source) as Map<String, dynamic>).cast<String, String>(),
      );

  /// Shows the service's own texts.
  static const english = ExplanationTranslations({});

  /// Languages with a file in `assets/explanation_texts`.
  static const languages = {'tr'};

  static String assetOf(String language) =>
      'assets/explanation_texts/$language.json';

  static final _placeholder = RegExp(r'\{(\w+)\}');

  final Map<String, String> _texts;

  /// [original] in this language, made from [parts].
  String translate(String original, List<ExplanationText> parts) {
    if (_texts.isEmpty || parts.isEmpty) return original;
    final translated = <String>[];
    for (final part in parts) {
      final text = _texts[part.id];
      if (text == null) return original;
      final names = _placeholder.allMatches(text).map((m) => m.group(1));
      if (!names.every(part.values.containsKey)) return original;
      // One pass, because a value can contain braces itself.
      translated.add(
        text.replaceAllMapped(_placeholder, (m) => part.values[m.group(1)]!),
      );
    }
    return translated.join(' ');
  }

  String eventTitle(TimelineEvent event) =>
      translate(event.displayTitle, event.titleTexts);

  String eventSummary(TimelineEvent event) =>
      translate(event.displaySummary, event.summaryTexts);

  String eventRecommendation(TimelineEvent event) =>
      translate(event.recommendation.trim(), event.recommendationTexts);

  String crashTitle(CrashGroup group) =>
      translate(group.title, group.titleTexts);

  String crashSummary(CrashGroup group) =>
      translate(group.summary, group.summaryTexts);

  String crashRecommendation(CrashGroup group) =>
      translate(group.recommendation.trim(), group.recommendationTexts);
}

extension ExplanationTranslationsContext on BuildContext {
  /// The explanations in the language on screen; English where no language was
  /// set up.
  ExplanationTranslations get explanations =>
      Localizations.of<ExplanationTranslations>(
        this,
        ExplanationTranslations,
      ) ??
      ExplanationTranslations.english;
}

/// Reads the explanations of a language from the app's own files.
class ExplanationTranslationsDelegate
    extends LocalizationsDelegate<ExplanationTranslations> {
  const ExplanationTranslationsDelegate({this.onError, this.bundle});

  /// Told why a file could not be read. Explanations then stay English.
  final void Function(String message)? onError;

  /// Where the files are; the app's own by default.
  final AssetBundle? bundle;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<ExplanationTranslations> load(Locale locale) {
    final language = locale.languageCode;
    if (!ExplanationTranslations.languages.contains(language)) {
      return SynchronousFuture(ExplanationTranslations.english);
    }
    return _read(language);
  }

  Future<ExplanationTranslations> _read(String language) async {
    final asset = ExplanationTranslations.assetOf(language);
    try {
      final bytes = await (bundle ?? rootBundle).load(asset);
      return ExplanationTranslations.fromJson(
        utf8.decode(Uint8List.sublistView(bytes)),
      );
    } catch (error) {
      // The window stays empty until every text is loaded, so a damaged file
      // must not end in an error here.
      // Not translated: for the log
      onError?.call('could not read $asset: $error');
      return ExplanationTranslations.english;
    }
  }

  @override
  bool shouldReload(ExplanationTranslationsDelegate old) => false;
}
