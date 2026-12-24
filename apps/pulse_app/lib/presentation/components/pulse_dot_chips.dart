import 'package:material_ui/material_ui.dart';

import '../../app/theme/pulse_theme.dart';

/// A row of [PulseDotChip]s below a page's headline. Scrolls sideways when the
/// window is too narrow for all of them.
class PulseDotChips extends StatelessWidget {
  const PulseDotChips({super.key, required this.children});

  static const double _gap = 4;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      // The first dot is in line with the text of the page.
      padding: const EdgeInsets.fromLTRB(
        PulseTokens.pagePadX - PulseDotChip.padX,
        0,
        PulseTokens.pagePadX,
        0,
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final child in children)
              Padding(
                padding: const EdgeInsets.only(right: _gap),
                child: child,
              ),
          ],
        ),
      ),
    );
  }
}

/// A choice with its name and optionally its amount and the colour it has in
/// the chart below it.
class PulseDotChip extends StatelessWidget {
  const PulseDotChip({
    super.key,
    this.color,
    required this.label,
    required this.selected,
    required this.onPressed,
    this.value = '',
    this.detail = '',
    this.semanticsLabel,
  });

  static const double padX = 13;
  static const double _height = 34;
  static const double _dotSize = 9;

  /// Null for a choice without a dot.
  final Color? color;
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  /// Its amount, such as `34.7%`; empty for none.
  final String value;

  /// What [value] is measured against, such as `of 32 GB`.
  final String detail;

  /// Read by screen readers instead of the texts.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: PulseTokens.textSecondary,
      height: 1.2,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Semantics(
      button: true,
      selected: selected,
      label: semanticsLabel ?? [label, value, detail].join(' ').trim(),
      onTap: onPressed,
      excludeSemantics: true,
      child: Material(
        color: selected ? PulseTokens.surfaceElevated : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PulseTokens.radiusMd),
          side: BorderSide(
            color: selected ? PulseTokens.strokeStrong : Colors.transparent,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          hoverColor: PulseTokens.surface,
          focusColor: PulseTokens.surfaceHover,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _height),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: padX),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (color != null) ...[
                    Container(
                      width: _dotSize,
                      height: _dotSize,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    label,
                    style: selected
                        ? style?.copyWith(color: PulseTokens.textPrimary)
                        : style,
                  ),
                  if (value.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(
                      value,
                      style: style?.copyWith(
                        color: PulseTokens.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (detail.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Text(
                      detail,
                      style: style?.copyWith(color: PulseTokens.textTertiary),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
