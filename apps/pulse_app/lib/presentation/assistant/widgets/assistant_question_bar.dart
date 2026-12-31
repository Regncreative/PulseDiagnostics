import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/assistant_controller.dart';
import '../../../l10n/l10n.dart';
import '../../components/pulse_bottom_bar.dart';
import '../../components/pulse_link.dart';

/// Where questions are written, and who answers them.
class AssistantQuestionBar extends StatelessWidget {
  const AssistantQuestionBar({super.key, required this.onSent});

  static const double _answererWidth = 236;

  final VoidCallback onSent;

  @override
  Widget build(BuildContext context) => PulseBottomBar(
        padding: const EdgeInsets.symmetric(
          horizontal: PulseTokens.pagePadX,
          vertical: 16,
        ),
        child: Row(
          children: [
            Expanded(child: _QuestionField(onSent: onSent)),
            const SizedBox(width: 24),
            const SizedBox(width: _answererWidth, child: _Answerer()),
          ],
        ),
      );
}

class _QuestionField extends StatefulWidget {
  const _QuestionField({required this.onSent});

  final VoidCallback onSent;

  @override
  State<_QuestionField> createState() => _QuestionFieldState();
}

class _QuestionFieldState extends State<_QuestionField> {
  static const double _minHeight = 52;
  static const double _buttonSize = 38;
  static const int _maxLines = 4;

  late final _text = TextEditingController(
    text: context.read<AssistantController>().draft,
  );
  late final _focus = FocusNode(onKeyEvent: _onKey);

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Enter sends, Shift+Enter adds a line. A field of several lines would
  /// otherwise take Enter as a new line and never submit. While an input
  /// method is composing text, Enter confirms it instead.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final isEnter = event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (event is! KeyDownEvent ||
        !isEnter ||
        HardwareKeyboard.instance.isShiftPressed ||
        _text.value.composing.isValid) {
      return KeyEventResult.ignored;
    }
    _send();
    return KeyEventResult.handled;
  }

  void _send() {
    final assistant = context.read<AssistantController>()..setDraft(_text.text);
    if (!assistant.canSend) return;
    unawaited(assistant.sendDraft());
    _text.clear();
    widget.onSent();
  }

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final assistant = context.watch<AssistantController>();
    final style = Theme.of(context).textTheme.bodyLarge?.copyWith(
          fontSize: 16,
          height: 1.4,
          letterSpacing: 0,
          color: PulseTokens.textPrimary,
        );
    return ListenableBuilder(
      listenable: _focus,
      builder: (context, child) => Container(
        constraints: const BoxConstraints(minHeight: _minHeight),
        padding: const EdgeInsets.fromLTRB(18, 0, 7, 0),
        decoration: BoxDecoration(
          color: PulseTokens.canvas,
          borderRadius: BorderRadius.circular(PulseTokens.radiusMd),
          border: Border.all(
            color:
                _focus.hasFocus ? PulseTokens.accent : PulseTokens.strokeStrong,
          ),
        ),
        child: child,
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _text,
              focusNode: _focus,
              minLines: 1,
              maxLines: _maxLines,
              style: style,
              cursorColor: PulseTokens.accent,
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                hintText: texts.assistantHint,
                hintStyle: style?.copyWith(color: PulseTokens.textTertiary),
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
              onChanged: assistant.setDraft,
            ),
          ),
          const SizedBox(width: 10),
          if (assistant.canCancel)
            _button(
              tooltip: texts.actionStop,
              icon: LucideIcons.square,
              onPressed: assistant.cancelGeneration,
              background: PulseTokens.surfaceElevated,
              foreground: PulseTokens.textPrimary,
            )
          else
            _button(
              tooltip: texts.assistantSend,
              icon: LucideIcons.send,
              onPressed: assistant.canSend ? _send : null,
              background: PulseTokens.accent,
              foreground: PulseTokens.onAccent,
            ),
        ],
      ),
    );
  }

  Widget _button({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
    required Color background,
    required Color foreground,
  }) =>
      IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          fixedSize: const Size.square(_buttonSize),
          minimumSize: const Size.square(_buttonSize),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor: background,
          foregroundColor: foreground,
          disabledBackgroundColor: PulseTokens.surfaceElevated,
          disabledForegroundColor: PulseTokens.textTertiary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(PulseTokens.radiusSm),
          ),
        ),
        icon: Icon(icon, size: 17),
      );
}

/// The model that answers, with the others to choose from.
class _Answerer extends StatelessWidget {
  const _Answerer();

  static const double _menuWidth = 280;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final assistant = context.watch<AssistantController>();
    final textTheme = Theme.of(context).textTheme;
    final small = textTheme.bodySmall?.copyWith(
      color: PulseTokens.textTertiary,
      letterSpacing: 0,
    );
    final provider = assistant.selectedProvider;
    final selected = assistant.selectedModel;
    if (provider == null || selected == null) {
      final isLooking = assistant.showCheckingState;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isLooking ? texts.assistantLooking : texts.assistantSilent,
            style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          if (!isLooking)
            PulseLink(
              label: texts.assistantLookAgain,
              onPressed: assistant.refreshConnection,
            ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MenuAnchor(
          alignmentOffset: const Offset(0, 6),
          menuChildren: [
            for (final (provider: from, :model) in assistant.answeringModels)
              MenuItemButton(
                onPressed: () => assistant.chooseModel(from.id, model.id),
                trailingIcon: model == selected && from.id == provider.id
                    ? Icon(
                        LucideIcons.check,
                        size: PulseTokens.iconMd,
                        color: PulseTokens.accent,
                        semanticLabel: texts.assistantChosen,
                      )
                    : null,
                child: SizedBox(
                  width: _menuWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        model.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w500),
                      ),
                      Text(from.displayName(texts), style: small),
                    ],
                  ),
                ),
              ),
            const PopupMenuDivider(),
            MenuItemButton(
              onPressed: assistant.refreshConnection,
              leadingIcon:
                  const Icon(LucideIcons.refreshCw, size: PulseTokens.iconMd),
              child: Text(texts.assistantLookForModels),
            ),
          ],
          builder: (context, menu, _) => Tooltip(
            message: texts.assistantStepChoose,
            child: TextButton(
              onPressed: assistant.awaitingReply
                  ? null
                  : () => menu.isOpen ? menu.close() : menu.open(),
              style: TextButton.styleFrom(
                foregroundColor: PulseTokens.textPrimary,
                disabledForegroundColor: PulseTokens.textSecondary,
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 26),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      // The model first: a long name of the program is cut.
                      '${selected.displayName}, ${provider.displayName(texts)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(LucideIcons.chevronDown, size: 15),
                ],
              ),
            ),
          ),
        ),
        Row(
          children: [
            Icon(LucideIcons.lock, size: 13, color: PulseTokens.textTertiary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(texts.assistantStaysHere, style: small),
            ),
          ],
        ),
      ],
    );
  }
}
