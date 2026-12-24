import 'package:pulse_protocol/pulse_wire.dart';

import '../../assistant/assistant_models.dart';
import '../../l10n/l10n.dart';
import '../../presentation/health/widgets/process_inventory/app_group_engine.dart';
import '../crashes/crash_display.dart';
import '../crashes/crash_history_summary.dart';
import '../explanations/explanation_translations.dart';

/// Questions to offer below the answer of [turn]: first what its own evidence
/// suggests, then the general ones that were not asked yet.
///
/// Only questions Pulse has a tool for, so that none ends in "I cannot know".
List<String> followUpQuestions(
  AssistantTurn turn, {
  required Iterable<String> asked,
}) {
  final known = {for (final question in asked) question.trim().toLowerCase()};
  return {
    for (final evidence in turn.answer.evidence.reversed)
      if (evidence.result.ok) ...[
        if (evidence.result.crashHistory case final history?)
          ?_aboutCrash(history),
        ?_aboutApp(evidence.result.data),
      ],
    ...AssistantSuggestedPrompts.values,
  }
      .where((question) => !known.contains(question.toLowerCase()))
      .take(maxFollowUpQuestions)
      .toList();
}

const int maxFollowUpQuestions = 3;

String? _aboutCrash(CrashHistory history) {
  final group = mostFrequentCrash(history.groups);
  if (group == null) return null;
  return switch (group.kind) {
    CrashKind.blueScreen => 'What can I do about the blue screens?',
    CrashKind.unexpectedRestart => 'Why does my PC stop by itself?',
    CrashKind.gpuReset => 'What can I do about the graphics driver?',
    _ => 'What can I do about the crashes of ${_name(group)}?',
  };
}

String _name(CrashGroup group) =>
    CrashWords.of(englishTexts, ExplanationTranslations.english, group).name;

/// The first app of a list, which is the one that uses the most.
String? _aboutApp(Map<String, Object?>? data) {
  if (data == null) return null;
  final lists = [
    data['processes'],
    for (final section in data.values)
      if (section is Map<String, Object?>) ...[
        section['topCpu'],
        section['topMemory'],
        section['topGpu'],
      ],
  ];
  for (final list in lists) {
    if (list is List && list.isNotEmpty) {
      if (list.first case {'name': final String name}) {
        return 'What is ${AppGroupEngine.displayNameOf(englishTexts, name)} doing?';
      }
    }
  }
  return null;
}
