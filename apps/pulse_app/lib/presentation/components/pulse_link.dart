import 'package:material_ui/material_ui.dart';

import '../../app/theme/pulse_theme.dart';

/// An action written as text in the accent colour, for steps beside or below
/// what they belong to.
class PulseLink extends StatelessWidget {
  const PulseLink({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  static const double minHeight = 28;
  static const double _iconSize = 16;

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: PulseTokens.accent,
        disabledForegroundColor: PulseTokens.textDisabled,
        padding: EdgeInsets.zero,
        minimumSize: const Size(0, minHeight),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
              height: 1.2,
              letterSpacing: 0,
            ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PulseTokens.radiusSm),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: _iconSize, color: PulseTokens.accent),
            const SizedBox(width: 6),
          ],
          Flexible(child: Text(label)),
        ],
      ),
    );
  }
}
