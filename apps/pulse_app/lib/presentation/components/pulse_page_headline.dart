import 'package:material_ui/material_ui.dart';

import '../../app/theme/pulse_theme.dart';

/// Top of a page that starts with one sentence about Windows (ADR-018 B4).
class PulsePageHeadline extends StatelessWidget {
  const PulsePageHeadline({
    super.key,
    required this.title,
    required this.detail,
    this.icon,
    this.iconColor,
    this.actions = const [],
  });

  final String title;
  final String detail;

  /// Severity mark before [title], only when something needs attention.
  final IconData? icon;
  final Color? iconColor;
  final List<Widget> actions;

  /// Below this window width the sentence uses the smaller size.
  static const double _wideWindow = 1320;
  static const double _titleSize = 36;
  static const double _titleSizeNarrow = 30;

  /// Type of the title of every page, sentence or name.
  static TextStyle? titleStyle(BuildContext context) {
    final size = _sizeFor(context);
    return Theme.of(context).textTheme.headlineMedium?.copyWith(
          fontSize: size,
          height: 1.12,
          letterSpacing: size * -0.036,
        );
  }

  static double _sizeFor(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= _wideWindow
          ? _titleSize
          : _titleSizeNarrow;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final titleSize = _sizeFor(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PulseTokens.pagePadX,
        8,
        PulseTokens.pagePadX,
        16,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: titleSize * 0.8, color: iconColor),
                      const SizedBox(width: 12),
                    ],
                    Flexible(
                      child: Semantics(
                        header: true,
                        child: Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: titleStyle(context),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyLarge?.copyWith(
                    color: PulseTokens.textSecondary,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
          for (final action in actions) ...[const SizedBox(width: 10), action],
        ],
      ),
    );
  }
}
