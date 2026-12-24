import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/l10n.dart';
import '../../presentation/health/resource_usage.dart';
import 'metric_history_view.dart';

/// The five resources at the recorded minute [unixMs].
List<ResourceReading> recordedReadings(
  PulseLocalizations texts,
  MetricHistory history,
  int unixMs,
) {
  final picked = recordedPointAt(history, unixMs);
  return [
    for (final kind in kChartedResources)
      ResourceReading.recorded(
        texts,
        kind: kind,
        value: picked?.average(kind),
        highest: picked?.highest(kind),
        maximum: historyMaximum(kind, history),
      ),
  ];
}
