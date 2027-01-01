// Checks what is translated outside the app (ADR-017): the README, the Store
// page and the languages the Store package declares.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/l10n/l10n.dart';

const _root = '../..';

/// Limits of Partner Center. Only the first 270 characters of the short
/// description show everywhere.
const _shortDescriptionLimit = 270;
const _descriptionLimit = 10000;
const _featureLimit = 20;
const _featureLengthLimit = 200;

String _read(String path) =>
    File('$_root/$path').readAsStringSync().replaceAll('\r\n', '\n');

/// The text without code blocks, where `#` is no heading.
String _withoutCode(String text) =>
    text.replaceAll(RegExp(r'^```.*?^```', multiLine: true, dotAll: true), '');

/// The anchor GitHub gives a heading.
String _anchor(String heading) => heading
    .toLowerCase()
    .replaceAll(RegExp(r"[^\p{L}\p{N}\s-]", unicode: true), '')
    .replaceAll(' ', '-');

void main() {
  group('README', () {
    final english = _withoutCode(_read('README.md'));
    final turkish = _withoutCode(_read('README.tr.md'));
    final heading = RegExp(r'^(#+) (.+)$', multiLine: true);

    test('has the same sections in Turkish', () {
      List<String> levels(String text) => [
        for (final match in heading.allMatches(text)) match.group(1)!,
      ];
      expect(
        levels(turkish),
        levels(english),
        reason: 'A section of README.md is missing in README.tr.md, or the '
            'other way round.',
      );
    });

    test('names the same versions in both languages', () {
      Set<String> versions(String text) => {
        for (final match in RegExp(r'\d+\.\d+\.\d+').allMatches(text))
          match.group(0)!,
      };
      expect(versions(turkish), versions(english));
    });

    for (final (name, text) in [
      ('README.md', english),
      ('README.tr.md', turkish),
    ]) {
      test('$name leads to files and sections that exist', () {
        final anchors = {
          for (final match in heading.allMatches(text))
            _anchor(match.group(2)!),
        };
        final targets = [
          for (final match in RegExp(
            r'\]\(([^)\s]+)\)|(?:src|href)="([^"]+)"',
          ).allMatches(text))
            match.group(1) ?? match.group(2)!,
        ].where((target) => !target.startsWith('http'));
        expect(targets, isNotEmpty);
        for (final target in targets) {
          if (target.startsWith('#')) {
            expect(anchors, contains(target.substring(1)));
          } else {
            expect(File('$_root/$target').existsSync(), isTrue, reason: target);
          }
        }
      });
    }
  });

  for (final (language, file) in [
    ('Turkish', 'listing.tr.md'),
    ('French', 'listing.fr.md'),
  ]) {
    test('the $language Store page fits into Partner Center', () {
      final page = _read('docs/store/$file');
      final short = RegExp(r'^> (.+)$', multiLine: true).firstMatch(page)!;
      expect(short.group(1)!.length, lessThanOrEqualTo(_shortDescriptionLimit));
      final description = RegExp(r'```text\n(.*?)```', dotAll: true);
      expect(
        description.firstMatch(page)!.group(1)!.length,
        lessThanOrEqualTo(_descriptionLimit),
      );
      final features = RegExp(r'^- (.+)$', multiLine: true)
          .allMatches(page.split('## Product features').last)
          .map((match) => match.group(1)!)
          .toList();
      expect(features, isNotEmpty);
      expect(features.length, lessThanOrEqualTo(_featureLimit));
      for (final feature in features) {
        expect(feature.length, lessThanOrEqualTo(_featureLengthLimit));
      }
    });
  }

  test('the Store package declares every language of the app', () {
    final declared = RegExp(r'^  languages: (.+)$', multiLine: true)
        .firstMatch(_read('apps/pulse_app/pubspec.yaml'))!
        .group(1)!
        .split(',')
        .map((language) => language.trim().split('-').first)
        .toList();
    expect(declared.first, 'en', reason: 'The first one is the default');
    expect(declared.toSet(), {
      for (final locale in PulseLocalizations.supportedLocales)
        locale.languageCode,
    });
  });
}
