import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/theme/pulse_theme.dart';
import '../../application/assistant_controller.dart';
import '../../assistant/assistant_models.dart';
import '../../features/assistant/evidence_facts.dart';
import '../../l10n/l10n.dart';
import '../components/pulse_button.dart';
import '../components/pulse_page_headline.dart';
import 'widgets/assistant_conversation.dart';
import 'widgets/assistant_question_bar.dart';
import 'widgets/assistant_setup.dart';
import 'widgets/assistant_start.dart';

/// Questions about this PC, answered by an AI that runs on it. The newest
/// question is the headline, and what was read for the answer stands beside it.
class AssistantPage extends StatefulWidget {
  const AssistantPage({super.key, required this.title});

  final String title;

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  /// An earlier question to show; null follows the newest.
  String? _shownQuestionId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<AssistantController>().unawaitedRefresh();
    });
  }

  void _show(AssistantTurn? turn) =>
      setState(() => _shownQuestionId = turn?.question.id);

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final assistant = context.watch<AssistantController>();
    final turns = assistant.turns;
    if (turns.isEmpty && !assistant.showChatUi) return const AssistantSetup();
    final turn = turns
            .where((turn) => turn.question.id == _shownQuestionId)
            .firstOrNull ??
        turns.lastOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (turn == null)
          PulsePageHeadline(
            title: texts.assistantStartTitle,
            detail: texts.assistantStartDetail,
          )
        else
          PulsePageHeadline(
            title: turn.question.text,
            detail: _progress(texts, turn.answer),
            icon: turn.answer.isError ? LucideIcons.triangleAlert : null,
            iconColor: PulseTokens.warning,
            actions: [
              PulseButton(
                label: texts.assistantNew,
                variant: PulseButtonVariant.secondary,
                onPressed: () {
                  assistant.clearConversation();
                  _show(null);
                },
              ),
            ],
          ),
        Expanded(
          child: turn == null
              ? const AssistantStart()
              : AssistantConversation(turn: turn, onShow: _show),
        ),
        AssistantQuestionBar(onSent: () => _show(null)),
      ],
    );
  }

  static String _progress(PulseLocalizations texts, AssistantMessage answer) {
    if (answer.isStreaming) {
      return switch (answer.toolActivity) {
        final tool? => readingWords(texts, tool),
        null => texts.assistantThinking,
      };
    }
    if (answer.isError) return texts.assistantNotAnswered;
    return texts.assistantAnsweredAt(
      momentWords(texts, answer.finishedAt ?? answer.createdAt),
    );
  }
}
