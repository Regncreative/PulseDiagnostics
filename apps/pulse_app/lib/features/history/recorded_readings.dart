import 'package:pulse_protocol/pulse_wire.dart';

import '../../presentation/health/resource_usage.dart';
import 'metric_history_view.dart';

/// The five resources at the recorded minute [unixMs], each with the hour
/// before it. A minute nobody recorded is a gap in the chart, not zero.
List<ResourceReading> recordedReadings(MetricHistory history, int unixMs) {
  final picked = recordedPointAt(history, unixMs);
  final minutes = [
    for (var i = ResourceReading.historyLength - 1; i >= 0; i--)
      recordedPointAt(history, unixMs - i * kMsPerMinute),
  ];
  return [
    for (final kind in kChartedResources)
      ResourceReading.recorded(
        kind: kind,
        value: picked?.average(kind),
        highest: picked?.highest(kind),
        history: [for (final point in minutes) point?.average(kind)],
        maximum: historyMaximum(kind, history),
        unixMs: unixMs,
      ),
  ];
}
