import 'package:flutter/material.dart';

import '../../app/theme/pulse_theme.dart';

/// The parts of a page as a list on its left, such as the categories of
/// Settings. A line separates it from the part that is open.
class PulseSideNav extends StatelessWidget {
  const PulseSideNav({super.key, required this.children, this.width = 236});

  final List<Widget> children;
  final double width;

  @override
  Widget build(BuildContext context) {
    // Rebuild with the theme: the colours come from its tokens.
    Theme.of(context);
    return Container(
      width: width,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: PulseTokens.stroke)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListView(
          // The icons are in line with the title of the page.
          padding: const EdgeInsets.fromLTRB(
            PulseTokens.pagePadX - PulseSideNavItem.padX,
            14,
            14,
            14,
          ),
          children: children,
        ),
      ),
    );
  }
}

/// One entry of a [PulseSideNav]. The open one looks like the open page in the
/// top bar.
class PulseSideNavItem extends StatelessWidget {
  const PulseSideNavItem({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.selected = false,
    this.expanded,
    this.trailing,
  });

  static const double padX = 11;
  static const double _iconSize = 16;

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool selected;

  /// Not null for an entry that shows and hides the ones below it.
  final bool? expanded;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final color = selected || expanded != null
        ? PulseTokens.textPrimary
        : PulseTokens.textSecondary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Semantics(
        button: true,
        selected: expanded == null ? selected : null,
        expanded: expanded,
        child: Material(
          color: selected ? PulseTokens.surfaceElevated : Colors.transparent,
          borderRadius: BorderRadius.circular(PulseTokens.radiusMd),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            hoverColor: PulseTokens.surface,
            focusColor: PulseTokens.surfaceHover,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: padX, vertical: 9),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: _iconSize, color: color),
                    const SizedBox(width: 11),
                  ],
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: color,
                            fontWeight: FontWeight.w500,
                            height: 1.3,
                            letterSpacing: 0,
                          ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
