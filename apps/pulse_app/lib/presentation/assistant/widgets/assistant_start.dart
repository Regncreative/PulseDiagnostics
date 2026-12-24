import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/assistant_controller.dart';
import '../../../features/assistant/follow_up_questions.dart';
import '../../../l10n/l10n.dart';
import '../../components/pulse_two_columns.dart';
import 'assistant_question_row.dart';

/// Before the first question: what could be asked, and what can be read for it.
class AssistantStart extends StatelessWidget {
  const AssistantStart({super.key});

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final assistant = context.watch<AssistantController>();
    return PulseTwoColumns(
      main: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PulseHeading(texts.assistantStartWith),
          const SizedBox(height: 14),
          for (final question in suggestedQuestions(texts))
            AssistantQuestionRow(
              question: question,
              onPressed:
                  assistant.canAsk ? () => assistant.ask(question) : null,
            ),
          Divider(height: 1, color: PulseTokens.stroke),
        ],
      ),
      side: assistantReach(context),
    );
  }
}

/// What the Assistant can and cannot do, in its side column.
List<Widget> assistantReach(BuildContext context) {
  final texts = context.l10n;
  final textTheme = Theme.of(context).textTheme;
  return [
    PulseHeading(texts.assistantCanRead),
    const SizedBox(height: 14),
    for (final (name, detail) in [
      (texts.pageHealth, texts.assistantReadHealthNote),
      (texts.assistantReadApps, texts.assistantReadAppsNote),
      (texts.pageTimeline, texts.assistantReadTimelineNote),
      (texts.pageCrashes, texts.assistantReadCrashesNote),
      (texts.assistantReadServices, texts.assistantReadServicesNote),
      (texts.reportPulse, texts.assistantReadPulseNote),
    ])
      MergeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: PulseTokens.stroke)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: PulseTokens.textPrimary,
                  letterSpacing: 0,
                ),
              ),
              Text(
                detail,
                style: textTheme.bodySmall?.copyWith(
                  color: PulseTokens.textTertiary,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ),
    Divider(height: 1, color: PulseTokens.stroke),
    const SizedBox(height: 16),
    Text(
      texts.assistantOnlyReads,
      style: textTheme.bodySmall?.copyWith(
        color: PulseTokens.textTertiary,
        height: 1.5,
        letterSpacing: 0,
      ),
    ),
  ];
}
