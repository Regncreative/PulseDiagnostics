import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/assistant_controller.dart';
import '../../../assistant/assistant_models.dart';
import '../../components/pulse_two_columns.dart';
import 'assistant_question_row.dart';

/// Before the first question: what could be asked, and what can be read for it.
class AssistantStart extends StatelessWidget {
  const AssistantStart({super.key});

  @override
  Widget build(BuildContext context) {
    final assistant = context.watch<AssistantController>();
    return PulseTwoColumns(
      main: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PulseHeading('Start with one of these'),
          const SizedBox(height: 14),
          for (final question in AssistantSuggestedPrompts.values)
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
  final textTheme = Theme.of(context).textTheme;
  return [
    const PulseHeading('What it can read'),
    const SizedBox(height: 14),
    for (final (name, detail) in const [
      ('System Health', 'How busy the parts of this PC are right now'),
      ('Running apps', 'What they use, who made them, what started them'),
      ('Timeline', 'The newest events of Windows'),
      ('Crashes', 'What crashed in up to 90 days, and why'),
      ('Windows services', 'Which of them are running'),
      ('Pulse itself', 'Whether its service works'),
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
      'It can only read. It cannot end apps, start programs or change settings.',
      style: textTheme.bodySmall?.copyWith(
        color: PulseTokens.textTertiary,
        height: 1.5,
        letterSpacing: 0,
      ),
    ),
  ];
}
