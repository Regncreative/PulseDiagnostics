// Checks the texts of Setup (tools/installer/Pulse.iss, ADR-017). The Inno
// Setup compiler accepts a text that one language lacks; people who install
// Pulse in that language would then get an error instead of it.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _folder = '../../tools/installer';

/// The language Setup falls back to. Its pictures have no language in the name.
const _fallback = 'english';

/// Every DPI scale the pictures of Setup are made for (make_wizard_images.py).
const _scales = [100, 125, 150, 175, 200, 250];

void main() {
  final lines = File('$_folder/Pulse.iss').readAsLinesSync();

  List<String> section(String name) => lines
      .skipWhile((line) => line != '[$name]')
      .skip(1)
      .takeWhile((line) => !RegExp(r'^\[\w+\]$').hasMatch(line))
      .where((line) => line.isNotEmpty && !line.startsWith(';'))
      .toList();

  final languages = [
    for (final line in section('Languages'))
      RegExp(r'^Name: "(\w+)"').firstMatch(line)!.group(1)!,
  ];

  test('English comes first, because Setup falls back to the first one', () {
    expect(languages.first, _fallback);
    expect(languages, containsAll(['turkish', 'french']));
  });

  test('every text of Setup exists in every language', () {
    final texts = <String, Map<String, String>>{};
    for (final line in section('CustomMessages')) {
      final match = RegExp(r'^(\w+)\.(\w+)=(.+)$').firstMatch(line);
      expect(match, isNotNull, reason: 'Without a language or empty: $line');
      final [language, name, text] = match!.groups([1, 2, 3]).cast<String>();
      expect(languages, contains(language), reason: line);
      texts.putIfAbsent(name, () => {})[language] = text;
    }
    final values = RegExp('%[1-9]');
    for (final MapEntry(key: name, value: translations) in texts.entries) {
      expect(translations.keys, unorderedEquals(languages), reason: name);
      for (final MapEntry(key: language, value: text) in translations.entries) {
        expect(
          values.allMatches(text).map((match) => match.group(0)).toSet(),
          values
              .allMatches(translations[_fallback]!)
              .map((match) => match.group(0))
              .toSet(),
          reason: '$language.$name',
        );
      }
    }

    final script = section('Code').join('\n');
    final used = {
      for (final match in RegExp(r"CustomMessage\('(\w+)'\)").allMatches(script))
        match.group(1)!,
    };
    expect(used, texts.keys.toSet(), reason: 'Used and existing texts differ');
  });

  test('no text is written into the script itself', () {
    final written = [
      for (final name in ['Tasks', 'Run', 'Icons'])
        for (final line in section(name))
          if (RegExp(r'Description: "(?!\{cm:)').hasMatch(line)) line,
      for (final line in section('Code'))
        if (RegExp(r"(MsgBox\(|Caption := )'").hasMatch(line)) line,
    ];
    expect(written, isEmpty);
  });

  test('every language has the side panel with its slogan', () {
    for (final language in languages) {
      final name = language == _fallback ? '' : '$language-';
      for (final scale in _scales) {
        final file = File('$_folder/branding/wizard-image-$name$scale.png');
        expect(file.existsSync(), isTrue, reason: file.path);
      }
    }
  });
}
