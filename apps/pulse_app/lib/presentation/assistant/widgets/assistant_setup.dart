import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/assistant_controller.dart';
import '../../../application/shell_navigation.dart';
import '../../components/pulse_button.dart';
import '../../components/pulse_link.dart';
import '../../components/pulse_page_headline.dart';
import '../../settings/settings_category.dart';
import 'assistant_columns.dart';
import 'assistant_start.dart';

/// The three steps to an AI that can answer. Pulse only looks for one; it
/// never downloads or installs anything.
class AssistantSetup extends StatelessWidget {
  const AssistantSetup({super.key});

  @override
  Widget build(BuildContext context) {
    final assistant = context.watch<AssistantController>();
    final modelless = assistant.providerWithoutModels?.displayName;
    final isReady = assistant.showReadyState;
    final (title, detail) = switch (assistant) {
      AssistantController(showCheckingState: true) => (
          'Looking for an AI on this PC.',
          'Pulse asks Ollama and LM Studio, nowhere else.',
        ),
      AssistantController(showReadyState: true) => (
          'Which model should answer?',
          'These were found on this PC. You can change it at any time.',
        ),
      AssistantController(showNoModelsState: true) => (
          '${modelless ?? 'The AI program'} has no model yet.',
          'It runs on this PC, but needs a model to answer.',
        ),
      _ => (
          'No AI was found on this PC.',
          'With one, you can ask about this PC in your own words. It runs '
              'here, so nothing leaves the PC.',
        ),
    };
    final step = isReady
        ? 3
        : assistant.showNoModelsState
            ? 2
            : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PulsePageHeadline(
          title: title,
          detail: detail,
          actions: [
            PulseButton(
              label: 'Look again',
              icon: LucideIcons.refreshCw,
              variant: PulseButtonVariant.secondary,
              loading: assistant.busy,
              onPressed: assistant.busy ? null : assistant.refreshConnection,
            ),
          ],
        ),
        Expanded(
          child: assistant.showCheckingState
              ? const SizedBox.shrink()
              : AssistantColumns(
                  main: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Step(
                        number: 1,
                        current: step,
                        title: 'Install Ollama or LM Studio',
                        detail: 'Programs of other makers that run an AI on '
                            'this PC. Get one from its own website and start '
                            'it. Pulse never installs it for you.',
                      ),
                      _Step(
                        number: 2,
                        current: step,
                        title: 'Download a model in it',
                        detail: 'Take one that can use tools, such as qwen3. '
                            'Smaller models answer faster, larger ones better.',
                      ),
                      _Step(
                        number: 3,
                        current: step,
                        title: 'Choose which model answers',
                        detail: isReady
                            ? 'Pulse never chooses one by itself.'
                            : 'Pulse shows the models it finds here.',
                        child: isReady ? const _Models() : null,
                      ),
                    ],
                  ),
                  side: isReady
                      ? assistantReach(context)
                      : _whereItLooked(context, assistant),
                ),
        ),
      ],
    );
  }

  List<Widget> _whereItLooked(
    BuildContext context,
    AssistantController assistant,
  ) =>
      [
        const AssistantHeading('Where Pulse looked'),
        const SizedBox(height: 14),
        for (final line in assistant.providerStatusLines)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: PulseTokens.stroke)),
            ),
            child: Text(
              line,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: PulseTokens.textSecondary,
                    height: 1.45,
                    letterSpacing: 0,
                  ),
            ),
          ),
        Divider(height: 1, color: PulseTokens.stroke),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: PulseLink(
            label: 'Change the ports or the key',
            onPressed: () => context
                .read<ShellNavigation>()
                .openSettings(SettingsCategoryId.privacy),
          ),
        ),
      ];
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.current,
    required this.title,
    required this.detail,
    this.child,
  });

  static const double _mark = 28;

  final int number;
  final int current;
  final String title;
  final String detail;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isDone = number < current;
    final isCurrent = number == current;
    final child = this.child;
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: _mark,
            height: _mark,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isCurrent ? PulseTokens.accent : null,
              border: Border.all(
                color: isCurrent || isDone
                    ? PulseTokens.accent
                    : PulseTokens.strokeStrong,
              ),
            ),
            child: isDone
                ? Icon(
                    LucideIcons.check,
                    size: 15,
                    color: PulseTokens.accent,
                    semanticLabel: 'Done',
                  )
                : FittedBox(
                    child: Text(
                      '$number',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1,
                        color: isCurrent
                            ? PulseTokens.onAccent
                            : PulseTokens.textTertiary,
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: textTheme.titleLarge?.copyWith(
                    fontSize: 19,
                    height: 1.4,
                    letterSpacing: -0.2,
                    fontWeight: FontWeight.w600,
                    color: isCurrent
                        ? PulseTokens.textPrimary
                        : PulseTokens.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  detail,
                  style: textTheme.bodyLarge?.copyWith(
                    fontSize: 15,
                    height: 1.5,
                    letterSpacing: 0,
                    color: isCurrent
                        ? PulseTokens.textSecondary
                        : PulseTokens.textTertiary,
                  ),
                ),
                if (child != null) ...[const SizedBox(height: 16), child],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Models extends StatelessWidget {
  const _Models();

  @override
  Widget build(BuildContext context) {
    final assistant = context.watch<AssistantController>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (:provider, :model) in assistant.answeringModels)
          AssistantQuestionRow(
            question: model.displayName,
            note: provider.displayName,
            onPressed: () => assistant.chooseModel(provider.id, model.id),
          ),
        Divider(height: 1, color: PulseTokens.stroke),
      ],
    );
  }
}
