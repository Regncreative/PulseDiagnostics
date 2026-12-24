import 'package:material_ui/material_ui.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../l10n/l10n.dart';
import '../../../presentation/components/pulse_dot_chips.dart';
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
    // Rebuild with the theme: the colours come from its tokens.
    Theme.of(context);
    final texts = context.l10n;
    return PulseDotChips(
      children: [
        for (final kind in kChartedResources)
          PulseDotChip(
            color: resourceColor(kind),
            label: kind.titleIn(texts),
            selected: kind == selected,
            value: showValues ? _value(texts, kind) : '',
            detail: showValues ? _maximum(texts, kind) : '',
            onPressed: () => onSelected(kind),
          ),
      ],
    );
  }

  String _value(PulseLocalizations texts, HealthPanelKind kind) {
    final value = point?.average(kind);
    return value == null ? kUnavailableDash : formatResource(
      texts,
      kind,
      value,
    );
  }

  /// What the value is measured against; percentages speak for themselves.
  String _maximum(PulseLocalizations texts, HealthPanelKind kind) {
    if (point?.average(kind) == null ||
        kind == HealthPanelKind.cpu ||
        kind == HealthPanelKind.gpu) {
      return '';
    }
    final maximum = historyMaximum(kind, history);
    return maximum.isKnown ? texts.valueOf(maximum.labelIn(texts)) : '';
  }
}
