import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/pulse_theme.dart';
import '../../l10n/l10n.dart';

/// Details beside a list: a line instead of a frame separates them, as between
/// the columns of the Timeline.
class PulseSidePanel extends StatelessWidget {
  const PulseSidePanel({
    super.key,
    required this.label,
    required this.children,
    this.onClose,
    this.topLine = false,
  });

  static const double padX = 24;

  /// Small text above the details, such as what kind they are.
  final String label;
  final List<Widget> children;
  final VoidCallback? onClose;

  /// For a panel that reaches up to the top bar.
  final bool topLine;

  @override
  Widget build(BuildContext context) {
    final onClose = this.onClose;
    return Material(
      color: PulseTokens.surface,
      shape: Border(
        left: BorderSide(color: PulseTokens.stroke),
        top: topLine ? BorderSide(color: PulseTokens.stroke) : BorderSide.none,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(padX, 8, 12, 2),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: PulseTokens.textTertiary,
                          ),
                    ),
                  ),
                  if (onClose != null)
                    IconButton(
                      tooltip: context.l10n.actionClose,
                      onPressed: onClose,
                      icon: const Icon(LucideIcons.x, size: 17),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(padX, 4, padX, 28),
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}
