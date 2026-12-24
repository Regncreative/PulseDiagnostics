import 'package:pulse_protocol/pulse_wire.dart';

import '../../presentation/health/resource_usage.dart';
import 'metric_history_view.dart';

/// The five resources at the recorded minute [unixMs].
List<ResourceReading> recordedReadings(MetricHistory history, int unixMs) {
  final picked = recordedPointAt(history, unixMs);
  return [
    for (final kind in kChartedResources)
      ResourceReading.recorded(
        kind: kind,
        value: picked?.average(kind),
        highest: picked?.highest(kind),
        maximum: historyMaximum(kind, history),
      ),
  ];
}
