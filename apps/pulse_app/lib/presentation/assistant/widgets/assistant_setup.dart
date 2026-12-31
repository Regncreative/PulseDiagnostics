import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/assistant_controller.dart';
import '../../../application/shell_navigation.dart';
import '../../../l10n/l10n.dart';
import '../../components/pulse_button.dart';
import '../../components/pulse_link.dart';
import '../../components/pulse_page_headline.dart';
import '../../components/pulse_two_columns.dart';
import '../../settings/settings_category.dart';
import 'assistant_question_row.dart';
import 'assistant_start.dart';
import 'assistant_state_words.dart';

/// The three steps to an AI that can answer. Pulse only looks for one; it
/// never downloads or installs anything.
class AssistantSetup extends StatelessWidget {
  const AssistantSetup({super.key});

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final assistant = context.watch<AssistantController>();
    final isReady = assistant.showReadyState;
    final (title, detail) = assistantStateWords(assistant, texts);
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
              label: texts.assistantLookAgain,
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
              : PulseTwoColumns(
                  main: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Step(
                        number: 1,
                        current: step,
                        title: texts.assistantStepInstall,
                        detail: texts.assistantStepInstallNote,
                      ),
                      _Step(
                        number: 2,
                        current: step,
                        title: texts.assistantStepModel,
                        detail: texts.assistantStepModelNote,
                      ),
                      _Step(
                        number: 3,
                        current: step,
                        title: texts.assistantStepChoose,
                        detail: isReady
                            ? texts.assistantNeverChooses
                            : texts.assistantStepChooseNote,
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
        PulseHeading(context.l10n.assistantLookedGroup),
        const SizedBox(height: 14),
        for (final line in assistant.providerStatusLines(context.l10n))
          AssistantStatusLine(line),
        Divider(height: 1, color: PulseTokens.stroke),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: PulseLink(
            label: context.l10n.assistantChangePorts,
            onPressed: () => context
                .read<ShellNavigation>()
                .openSettings(SettingsCategoryId.assistant),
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
                    semanticLabel: context.l10n.assistantStepDone,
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
            note: provider.displayName(context.l10n),
            onPressed: () => assistant.chooseModel(provider.id, model.id),
          ),
        Divider(height: 1, color: PulseTokens.stroke),
      ],
    );
  }
}
