import 'package:flutter/material.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../presentation/health/health_view_models.dart';
import '../../../presentation/health/resource_usage.dart';
import '../metric_history_view.dart';

/// Picks the resource the charts show. With [point] each one also says how
/// much of it was used.
class ResourceChips extends StatelessWidget {
  const ResourceChips({
    super.key,
    required this.selected,
    required this.onSelected,
    this.history,
    this.point,
    this.showValues = true,
  });

  final HealthPanelKind selected;
  final ValueChanged<HealthPanelKind> onSelected;
  final MetricHistory? history;
  final MetricPoint? point;
  final bool showValues;

  @override
  Widget build(BuildContext context) {
    return Padding(
      // The first dot is in line with the text of the page.
      padding: const EdgeInsets.fromLTRB(
        PulseTokens.pagePadX - _ResourceChip.padX,
        0,
        PulseTokens.pagePadX,
        0,
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final kind in kChartedResources)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: _ResourceChip(
                  kind: kind,
                  selected: kind == selected,
                  value: showValues ? _value(kind) : null,
                  onPressed: () => onSelected(kind),
                ),
              ),
          ],
        ),
      ),
    );
  }

  (String, String) _value(HealthPanelKind kind) {
    final value = point?.average(kind);
    if (value == null) return (kUnavailableDash, '');
    final maximum = historyMaximum(kind, history).label;
    return (
      formatResource(kind, value),
      kind == HealthPanelKind.cpu ||
              kind == HealthPanelKind.gpu ||
              maximum.isEmpty
          ? ''
          : 'of $maximum',
    );
  }
}

class _ResourceChip extends StatelessWidget {
  const _ResourceChip({
    required this.kind,
    required this.selected,
    required this.value,
    required this.onPressed,
  });

  static const double padX = 13;
  static const double _height = 34;
  static const double _dotSize = 9;

  final HealthPanelKind kind;
  final bool selected;

  /// The used amount and what it is measured against.
  final (String, String)? value;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: PulseTokens.textSecondary,
      height: 1.2,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final value = this.value;
    return Semantics(
      button: true,
      selected: selected,
      label: [
        kind.title,
        if (value != null) ...[value.$1, value.$2],
      ].join(' ').trim(),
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
          child: SizedBox(
            height: _height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: padX),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: _dotSize,
                    height: _dotSize,
                    decoration: BoxDecoration(
                      color: resourceColor(kind),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    kind.title,
                    style: selected
                        ? style?.copyWith(color: PulseTokens.textPrimary)
                        : style,
                  ),
                  if (value != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      value.$1,
                      style: style?.copyWith(
                        color: PulseTokens.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (value.$2.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Text(
                        value.$2,
                        style: style?.copyWith(color: PulseTokens.textTertiary),
                      ),
                    ],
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
