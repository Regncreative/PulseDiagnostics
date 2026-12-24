// Checks what is translated outside the app (ADR-017).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _root = '../..';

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
}
