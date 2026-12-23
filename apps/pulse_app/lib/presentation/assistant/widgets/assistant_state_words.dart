import 'package:flutter/material.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/assistant_controller.dart';

/// How far the way to an AI on this PC is, for a headline.
(String title, String detail) assistantStateWords(
  AssistantController assistant,
) =>
    switch (assistant) {
      AssistantController(showCheckingState: true) => (
          'Looking for an AI on this PC.',
          'Pulse asks Ollama and LM Studio, nowhere else.',
        ),
      AssistantController(showReadyState: true) => (
          'Which model should answer?',
          'These were found on this PC. You can change it at any time.',
        ),
      AssistantController(showNoModelsState: true) => (
          '${assistant.providerWithoutModels?.displayName ?? 'The AI program'} '
              'has no model yet.',
          'It runs on this PC, but needs a model to answer.',
        ),
      _ => (
          'No AI was found on this PC.',
          'With one, you can ask about this PC in your own words. It runs '
              'here, so nothing leaves the PC.',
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
