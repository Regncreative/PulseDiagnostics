// Checks the app texts in lib/l10n (ADR-017). `flutter gen-l10n` silently
// shows English for a text a translation lacks and does not notice texts that
// nobody uses any more, so both are checked here.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/presentation/shell/command_palette.dart';

const _folder = 'lib/l10n';
const _template = 'en';

/// Languages that must be complete. Another language may lag behind: its
/// missing texts are printed and shown in English.
const _completeLanguages = {'tr', 'fr'};

Map<String, dynamic> _arb(String language) =>
    jsonDecode(File('$_folder/pulse_$language.arb').readAsStringSync())
        as Map<String, dynamic>;

Map<String, String> _texts(Map<String, dynamic> arb) => {
  for (final entry in arb.entries)
    if (!entry.key.startsWith('@')) entry.key: entry.value as String,
};

/// Names in braces, such as `{count}` and `{count, plural, …}`.
Set<String> _placeholders(String text) => {
  for (final match in RegExp(r'(?<!\w)\{(\w+)\s*[,}]').allMatches(text))
    match.group(1)!,
};

void main() {
  final arbTemplate = _arb(_template);
  final english = _texts(arbTemplate);
  final translations = {
    for (final locale in PulseLocalizations.supportedLocales)
      if (locale.languageCode != _template)
        locale.languageCode: _texts(_arb(locale.languageCode)),
  };

  test('every ARB file is a language of the app', () {
    final files = Directory(_folder)
        .listSync()
        .map((file) => file.uri.pathSegments.last)
        .where((name) => name.endsWith('.arb'))
        .toSet();
    expect(files, {
      for (final locale in PulseLocalizations.supportedLocales)
        'pulse_${locale.languageCode}.arb',
    });
    expect(PulseLocalizations.supportedLocales.first, const Locale(_template));
  });

  test('no text is missing in a complete language', () {
    for (final MapEntry(key: language, value: texts) in translations.entries) {
      final missing = english.keys.where((key) => !texts.containsKey(key));
      if (_completeLanguages.contains(language)) {
        expect(missing, isEmpty, reason: 'missing in pulse_$language.arb');
      } else if (missing.isNotEmpty) {
        // ignore: avoid_print
        print('$language: ${missing.length} texts not translated yet');
      }
    }
  });

  test('translations have no leftover or empty texts', () {
    for (final MapEntry(key: language, value: texts) in translations.entries) {
      expect(
        texts.keys.where((key) => !english.containsKey(key)),
        isEmpty,
        reason: 'pulse_$language.arb has texts English no longer has',
      );
    }
    for (final texts in [english, ...translations.values]) {
      expect(
        texts.entries.where((e) => e.value.trim().isEmpty).map((e) => e.key),
        isEmpty,
      );
    }
  });

  test('translations use the placeholders of the English text', () {
    for (final MapEntry(key: language, value: texts) in translations.entries) {
      for (final MapEntry(:key, value: text) in texts.entries) {
        final declared =
            (arbTemplate['@$key'] as Map<String, dynamic>?)?['placeholders']
                as Map<String, dynamic>? ??
            const {};
        expect(
          _placeholders(text),
          declared.keys.toSet(),
          reason: '$key in pulse_$language.arb',
        );
      }
    }
  });

  test('every text is used by the app', () {
    final generated = RegExp(r'pulse_localizations\w*\.dart$');
    final code = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart') && !generated.hasMatch(f.path))
        .map((f) => f.readAsStringSync())
        .join('\n');
    final used = {
      for (final match in RegExp(r'\.\s*(\w+)').allMatches(code))
        match.group(1)!,
      // Extensions on the texts, which use them without a dot.
      for (final extension in [
        'dates.dart',
        'hardware_words.dart',
        'numbers.dart',
      ])
        for (final match in RegExp(r'\w+').allMatches(
          File('$_folder/$extension').readAsStringSync(),
        ))
          match.group(0)!,
    };
    expect(english.keys.where((key) => !used.contains(key)), isEmpty);
  });

  test('each language is listed under its own name', () {
    final names = [
      for (final locale in PulseLocalizations.supportedLocales)
        lookupPulseLocalizations(locale).languageName,
    ];
    expect(names.toSet(), hasLength(names.length));
    expect(names, containsAll(['English', 'Türkçe', 'Français']));
  });

  test('numbers follow the language', () {
    final turkish = lookupPulseLocalizations(const Locale('tr'));
    expect(englishTexts.eventCount(10000), '10,000');
    expect(turkish.eventCount(10000), '10.000');
    expect(englishTexts.percent(125), '125%');
    expect(turkish.percent(125), '%125');
    expect(englishTexts.keptFiles(0), 'None yet');
    expect(englishTexts.keptFiles(1), '1 file');
    expect(englishTexts.keptFiles(1200), '1,200 files');
    expect(turkish.keptFiles(1200), '1.200 dosya');
  });

  test('small and capital letters follow the language', () {
    final turkish = lookupPulseLocalizations(const Locale('tr'));
    expect(turkish.lowerCase('BİLDİRİMLER, IŞIK'), 'bildirimler, ışık');
    expect(englishTexts.lowerCase('NOTIFICATIONS'), 'notifications');
    expect(turkish.upperCase('Teknik bilgi, ısı'), 'TEKNİK BİLGİ, ISI');
    expect(englishTexts.upperCase('Technical'), 'TECHNICAL');
  });

  test('command search ignores the four kinds of i and letter case', () {
    PulseCommand command(String title) => PulseCommand(
      id: 'test',
      title: title,
      icon: const IconData(0),
      keywords: const ['Inventory'],
      onInvoke: () {},
    );
    for (final query in ['bildirim', 'BİLDİRİM', 'BILDIRIM', 'bıldırım']) {
      expect(command('Bildirim alanı').matches(query), isTrue, reason: query);
    }
    expect(command('Envanter').matches('INVENTORY'), isTrue);
    expect(command('Envanter').matches('ınventory'), isTrue);
    expect(command('Envanter').matches('disk'), isFalse);
  });
}
