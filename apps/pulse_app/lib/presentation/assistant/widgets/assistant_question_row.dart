import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/pulse_theme.dart';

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
