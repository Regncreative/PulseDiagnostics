import 'package:material_ui/material_ui.dart';

import '../../app/theme/pulse_theme.dart';

/// The bar along the bottom of a page for what belongs to all of it: the time
/// of the last day, saving a report, or asking a question.
class PulseBottomBar extends StatelessWidget {
  const PulseBottomBar({
    super.key,
    required this.child,
    this.growsWithText = true,
    this.padding = const EdgeInsets.symmetric(horizontal: PulseTokens.pagePadX),
  });

  static const double height = 92;

  final Widget child;

  /// Off for a [child] that fills the height it is given, such as a chart.
  final bool growsWithText;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return Container(
      constraints: BoxConstraints(
        minHeight: height,
        maxHeight: growsWithText ? double.infinity : height,
      ),
      decoration: BoxDecoration(
        color: PulseTokens.surface,
        border: Border(top: BorderSide(color: PulseTokens.stroke)),
      ),
      padding: padding,
      alignment: Alignment.center,
      child: child,
    );
  }
}
