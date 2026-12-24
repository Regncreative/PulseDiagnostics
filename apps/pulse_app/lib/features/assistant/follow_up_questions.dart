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
  PulseLocalizations texts,
  ExplanationTranslations explanations,
  AssistantTurn turn, {
  required Iterable<String> asked,
}) {
  final known = {for (final question in asked) foldForSearch(question.trim())};
  return {
    for (final evidence in turn.answer.evidence.reversed)
      if (evidence.result.ok) ...[
        if (evidence.result.crashHistory case final history?)
          ?_aboutCrash(texts, explanations, history),
        ?_aboutApp(texts, evidence.result.data),
      ],
    ...suggestedQuestions(texts),
  }
      .where((question) => !known.contains(foldForSearch(question)))
      .take(maxFollowUpQuestions)
      .toList();
}

const int maxFollowUpQuestions = 3;

/// What could be asked first.
List<String> suggestedQuestions(PulseLocalizations texts) => [
      texts.assistantAskSlow,
      texts.assistantAskMemory,
      texts.assistantAskCrashes,
      texts.assistantAskAnything,
      texts.assistantAskDrives,
    ];

String? _aboutCrash(
  PulseLocalizations texts,
  ExplanationTranslations explanations,
  CrashHistory history,
) {
  final group = mostFrequentCrash(history.groups);
  if (group == null) return null;
  return switch (group.kind) {
    CrashKind.blueScreen => texts.assistantAskBlueScreens,
    CrashKind.unexpectedRestart => texts.assistantAskRestarts,
    CrashKind.gpuReset => texts.assistantAskGraphics,
    _ => texts.assistantAskAppCrashes(
        CrashWords.of(texts, explanations, group).name,
      ),
  };
}

/// The first app of a list, which is the one that uses the most.
String? _aboutApp(PulseLocalizations texts, Map<String, Object?>? data) {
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
        return texts.assistantAskApp(AppGroupEngine.displayNameOf(texts, name));
      }
    }
  }
  return null;
}
