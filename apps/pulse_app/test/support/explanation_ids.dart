import 'dart:convert';
import 'dart:io';

import 'package:pulse_protocol/pulse_wire.dart';

/// The IDs and values PulseService would send with [text], found by comparing
/// it with every English explanation. Throws for a text the service does not
/// have, because it could never be translated.
List<ExplanationText> explanationIdsOf(String text) =>
    _idsOf(text) ?? (throw StateError('No explanation text ID for: $text'));

List<ExplanationText>? _idsOf(String text) {
  if (text.isEmpty) return const [];
  for (final (:id, :names, :pattern) in _explanations) {
    final match = pattern.firstMatch(text);
    if (match == null) continue;
    final rest = _idsOf(text.substring(match.end));
    if (rest == null) continue;
    return [
      ExplanationText(
        id: id,
        values: {for (final (i, name) in names.indexed) name: match[i + 1]!},
      ),
      ...rest,
    ];
  }
  return null;
}

final _explanations = _read();

List<({String id, List<String> names, RegExp pattern})> _read() {
  final file = File('../../shared/explanation_texts/en.json');
  final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return [
    for (final MapEntry(:key, :value) in json.entries)
      // It is only what Windows wrote, so it would match every text.
      if (key != 'wake.timer.reason')
        _explanation(key, (value as Map<String, dynamic>)['text'] as String),
  ];
}

({String id, List<String> names, RegExp pattern}) _explanation(
  String id,
  String text,
) {
  final names = <String>[];
  final pattern = text.splitMapJoin(
    RegExp(r'\{(\w+)\}'),
    onMatch: (match) {
      names.add(match[1]!);
      return '(.+?)';
    },
    onNonMatch: RegExp.escape,
  );
  return (id: id, names: names, pattern: RegExp('^$pattern(?: |\$)'));
}
