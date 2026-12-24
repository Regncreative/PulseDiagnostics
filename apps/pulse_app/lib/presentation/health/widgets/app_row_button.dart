import 'package:material_ui/material_ui.dart';

import '../../../app/theme/pulse_theme.dart';

/// The button of an app's row, with the arrow that shows the processes of the
/// app as a second button on top of it.
///
/// The arrow must not be a child of the button: Flutter hands a button inside
/// a button to Windows as it is, and screen readers then announce two controls
/// for one place. So the row's own [InkWell] has the texts, the focus and the
/// tap action, and the arrow lies beside it in the tree. The outer [InkWell] is
/// for the pointer only. It covers both, so the row stays highlighted under
/// the arrow, and a double click there counts as one on the row.
///
/// Fills its parent, which has to give it a size.
class AppRowButton extends StatelessWidget {
  const AppRowButton({
    super.key,
    required this.selected,
    required this.onPressed,
    required this.arrow,
    required this.arrowLeft,
    required this.arrowWidth,
    required this.child,
    this.onDoubleTap,
    this.hoverColor,
    this.focusColor,
  });

  final bool selected;
  final VoidCallback onPressed;
  final VoidCallback? onDoubleTap;

  /// An [AppRowArrow], or null when the app has nothing to show.
  final Widget? arrow;
  final double arrowLeft;
  final double arrowWidth;

  /// What the row shows. It leaves the place of the arrow empty.
  final Widget child;

  /// Null takes the color of the theme.
  final Color? hoverColor;
  final Color? focusColor;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      // Without it there is no highlight. A click goes to the inner one.
      onTap: onPressed,
      onDoubleTap: onDoubleTap,
      hoverColor: hoverColor,
      focusColor: focusColor,
      canRequestFocus: false,
      excludeFromSemantics: true,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            container: true,
            button: true,
            selected: selected,
            child: InkWell(
              onTap: onPressed,
              hoverColor: Colors.transparent,
              focusColor: Colors.transparent,
              child: child,
            ),
          ),
          if (arrow != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: EdgeInsets.only(left: arrowLeft),
                child: SizedBox(width: arrowWidth, child: arrow),
              ),
            ),
        ],
      ),
    );
  }
}

/// The arrow of an [AppRowButton].
class AppRowArrow extends StatelessWidget {
  const AppRowArrow({
    super.key,
    required this.icon,
    required this.iconSize,
    required this.tooltip,
    required this.semanticsLabel,
    required this.onPressed,
  });

  static const double _minHitTarget = 24;

  final IconData icon;
  final double iconSize;
  final String tooltip;

  /// What assistive tools read. Unlike [tooltip] it names the app, because
  /// they reach the arrow without seeing the row.
  final String semanticsLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      // Windows appends a tooltip to the name.
      excludeFromSemantics: true,
      child: IconButton(
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(
          minWidth: _minHitTarget,
          minHeight: _minHitTarget,
        ),
        visualDensity: VisualDensity.compact,
        iconSize: iconSize,
        onPressed: onPressed,
        icon: Icon(icon, color: PulseTokens.textTertiary, semanticLabel: semanticsLabel),
      ),
    );
  }
}
