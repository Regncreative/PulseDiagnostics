import 'package:material_ui/material_ui.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/assistant_controller.dart';
import '../../../l10n/l10n.dart';

/// How far the way to an AI on this PC is, for a headline.
(String title, String detail) assistantStateWords(
  AssistantController assistant,
  PulseLocalizations texts,
) =>
    switch (assistant) {
      AssistantController(showCheckingState: true) => (
          texts.assistantLookingTitle,
          texts.assistantLookingDetail,
        ),
      AssistantController(showReadyState: true) => (
          texts.assistantChooseTitle,
          texts.assistantChooseDetail,
        ),
      AssistantController(showNoModelsState: true) => (
          texts.assistantNoModelTitle(
            assistant.providerWithoutModels?.displayName(texts) ??
                texts.assistantAnyProgram,
          ),
          texts.assistantNoModelDetail,
        ),
      _ => (
          texts.assistantNoneTitle,
          texts.assistantNoneDetail,
        ),
    };

/// What one program answered when Pulse looked for it.
class AssistantStatusLine extends StatelessWidget {
  const AssistantStatusLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: PulseTokens.stroke)),
        ),
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: PulseTokens.textSecondary,
                height: 1.45,
                letterSpacing: 0,
              ),
        ),
      );
}
