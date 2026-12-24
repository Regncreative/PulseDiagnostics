import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/assistant_controller.dart';
import '../../../application/shell_navigation.dart';
import '../../../assistant/assistant_evidence.dart';
import '../../../assistant/assistant_models.dart';
import '../../../features/assistant/evidence_facts.dart';
import '../../../features/assistant/follow_up_questions.dart';
import '../../../features/crashes/widgets/crash_overview.dart';
import '../../../features/explanations/explanation_translations.dart';
import '../../../l10n/l10n.dart';
import '../../components/pulse_button.dart';
import '../../components/pulse_facts.dart';
import '../../components/pulse_two_columns.dart';
import '../assistant_markdown.dart';
import 'assistant_question_row.dart';

/// One question with its answer, and beside it what Pulse read for it.
class AssistantConversation extends StatelessWidget {
  const AssistantConversation({
    super.key,
    required this.turn,
    required this.onShow,
  });

  static const double _answerSize = 19;

  final AssistantTurn turn;

  /// Shows another question of the conversation.
  final ValueChanged<AssistantTurn> onShow;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final assistant = context.watch<AssistantController>();
    final turns = assistant.turns;
    final others = [
      for (final other in turns.reversed)
        if (other.question.id != turn.question.id) other,
    ];
    final next = followUpQuestions(
      texts,
      context.explanations,
      turn,
      asked: [for (final asked in turns) asked.question.text],
    );
    return PulseTwoColumns(
      key: ValueKey(turn.question.id),
      main: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Answer(answer: turn.answer),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (others.isNotEmpty) ...[
                const SizedBox(height: 36),
                PulseHeading(texts.assistantAlsoAsked, isQuiet: true),
                const SizedBox(height: 9),
                for (final other in others)
                  AssistantQuestionRow(
                    question: other.question.text,
                    note: momentWords(texts, other.question.createdAt),
                    onPressed: () => onShow(other),
                  ),
              ],
              if (!turn.answer.isStreaming && next.isNotEmpty) ...[
                const SizedBox(height: 36),
                PulseHeading(texts.assistantAskNext, isQuiet: true),
                const SizedBox(height: 9),
                for (final question in next)
                  AssistantQuestionRow(
                    question: question,
                    onPressed: assistant.canAsk
                        ? () => assistant.ask(question)
                        : null,
                  ),
              ],
            ],
          ),
        ],
      ),
      side: _evidence(context),
    );
  }

  List<Widget> _evidence(BuildContext context) {
    final texts = context.l10n;
    final explanations = context.explanations;
    final answer = turn.answer;
    final note = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: PulseTokens.textTertiary,
          height: 1.5,
          letterSpacing: 0,
        );
    final seen = <String>{};
    final read = [
      for (final evidence in answer.evidence)
        // The model may ask for the same thing twice.
        if (EvidenceFacts.of(texts, explanations, evidence) case final facts
            when seen.add(facts.sentence))
          (evidence, facts),
    ];
    return [
      PulseHeading(texts.assistantReadFor),
      const SizedBox(height: 3),
      if (read.isEmpty)
        Text(
          answer.isStreaming
              ? texts.assistantReadNothingYet
              : texts.assistantReadNothing,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: PulseTokens.textSecondary,
                height: 1.45,
                letterSpacing: 0,
              ),
        ),
      for (final (index, (evidence, facts)) in read.indexed) ...[
        if (index > 0) const SizedBox(height: 26),
        _Evidence(evidence: evidence, facts: facts),
      ],
      if (read.isNotEmpty) ...[
        const SizedBox(height: 26),
        Divider(height: 1, color: PulseTokens.stroke),
        const SizedBox(height: 16),
        Text(
          texts.assistantCanBeWrong,
          style: note,
        ),
      ],
    ];
  }
}

class _Answer extends StatelessWidget {
  const _Answer({required this.answer});

  final AssistantMessage answer;

  @override
  Widget build(BuildContext context) {
    final style = (Theme.of(context).textTheme.bodyLarge ?? const TextStyle())
        .copyWith(
      fontSize: AssistantConversation._answerSize,
      height: 1.6,
      letterSpacing: -0.15,
      color: PulseTokens.textPrimary,
    );
    if (answer.isError) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(answer.textIn(context.l10n), style: style),
          if (answer.canRetry) ...[
            const SizedBox(height: 18),
            PulseButton(
              label: context.l10n.assistantAskAgain,
              icon: LucideIcons.refreshCw,
              variant: PulseButtonVariant.secondary,
              onPressed: context.read<AssistantController>().retryLast,
            ),
          ],
        ],
      );
    }
    if (answer.text.trim().isEmpty && answer.isStreaming) {
      return Align(
        alignment: Alignment.centerLeft,
        child: SizedBox.square(
          dimension: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: PulseTokens.accent,
          ),
        ),
      );
    }
    return SelectionArea(
      child: AssistantMarkdown(
        text: answer.textIn(context.l10n),
        style: style,
      ),
    );
  }
}

class _Evidence extends StatelessWidget {
  const _Evidence({required this.evidence, required this.facts});

  final AssistantEvidence evidence;
  final EvidenceFacts facts;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final EvidenceFacts(:rows, :more, :problem, :page, :crashes) = facts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          facts.sentence,
          style: textTheme.bodyMedium?.copyWith(
            color: PulseTokens.textSecondary,
            height: 1.45,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 14),
        if (problem != null)
          Row(
            children: [
              Icon(
                LucideIcons.triangleAlert,
                size: 16,
                color: PulseTokens.warning,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(problem, style: textTheme.bodyMedium)),
            ],
          ),
        if (crashes != null)
          CrashOverview(history: crashes, until: evidence.readAt),
        for (final (name, value) in rows) PulseFactRow(name, value),
        if (rows.isNotEmpty) Divider(height: 1, color: PulseTokens.stroke),
        if (more != null) ...[
          const SizedBox(height: 8),
          Text(
            more,
            style: textTheme.bodySmall?.copyWith(
              color: PulseTokens.textTertiary,
              letterSpacing: 0,
            ),
          ),
        ],
        if (page != null) ...[
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: PulseButton(
              label: page.$1,
              variant: PulseButtonVariant.secondary,
              onPressed: () => context.read<ShellNavigation>().open(page.$2),
            ),
          ),
        ],
      ],
    );
  }
}
