import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme/pulse_theme.dart';

/// The two columns every state of the Assistant has: what to do or read on the
/// left, what it rests on at the right.
class AssistantColumns extends StatelessWidget {
  const AssistantColumns({super.key, required this.main, required this.side});

  static const double _sideShare = 0.35;
  static const double _sideMin = 380;
  static const double _sideMax = 500;
  static const double _mainPadRight = 64;
  static const double _padTop = 26;
  static const double _padBottom = 16;

  /// Fills at least the height of the page; [Column] with space between keeps
  /// its last child at the bottom.
  final Widget main;
  final List<Widget> side;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: PulseTokens.stroke)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    PulseTokens.pagePadX,
                    _padTop,
                    _mainPadRight,
                    _padBottom,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (constraints.maxHeight -
                              _padTop -
                              _padBottom -
                              1)
                          .clamp(0.0, double.infinity),
                    ),
                    child: main,
                  ),
                ),
              ),
              Container(
                width: (constraints.maxWidth * _sideShare)
                    .clamp(_sideMin, _sideMax),
                decoration: BoxDecoration(
                  border: Border(left: BorderSide(color: PulseTokens.stroke)),
                ),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    PulseTokens.pagePadX,
                    _padTop,
                    PulseTokens.pagePadX,
                    _padBottom,
                  ),
                  children: side,
                ),
              ),
            ],
          ),
        ),
      );
}

/// Name of a part of the page.
class AssistantHeading extends StatelessWidget {
  const AssistantHeading(this.text, {super.key, this.isQuiet = false});

  final String text;

  /// For a list that is only offered, such as further questions.
  final bool isQuiet;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                fontSize: isQuiet ? 14 : 16,
                height: 1.35,
                letterSpacing: 0,
                fontWeight: isQuiet ? FontWeight.w500 : FontWeight.w600,
                color: isQuiet
                    ? PulseTokens.textTertiary
                    : PulseTokens.textPrimary,
              ),
        ),
      );
}

/// A question that is asked, or shown again, with one click.
class AssistantQuestionRow extends StatelessWidget {
  const AssistantQuestionRow({
    super.key,
    required this.question,
    required this.onPressed,
    this.note,
  });

  static const double _minHeight = 46;

  final String question;
  final VoidCallback? onPressed;

  /// Such as when it was asked.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final note = this.note;
    final style = Theme.of(context).textTheme.bodyLarge?.copyWith(
          fontSize: 15,
          height: 1.35,
          letterSpacing: 0,
          color: PulseTokens.textSecondary,
        );
    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        shape: Border(top: BorderSide(color: PulseTokens.stroke)),
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _minHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(child: Text(question, style: style)),
                  if (note != null) ...[
                    const SizedBox(width: 16),
                    Text(
                      note,
                      style: style?.copyWith(
                        fontSize: 13.5,
                        color: PulseTokens.textTertiary,
                      ),
                    ),
                  ],
                  const SizedBox(width: 12),
                  Icon(
                    LucideIcons.chevronRight,
                    size: 17,
                    color: PulseTokens.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
