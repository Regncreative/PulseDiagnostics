import 'package:pulse_protocol/pulse_wire.dart';

import '../../presentation/health/health_sentence.dart';
import '../../presentation/health/health_view_models.dart';
import 'metric_history_view.dart';

/// The fullest of processor, graphics card and memory in percent. Disk and
/// network have no maximum to compare with.
(HealthPanelKind, double)? busiestResource(
  MetricPoint? point,
  MetricHistory history,
) =>
    point == null ? null : _fullest(point.average, history);

/// The resource to look at around [unixMs]: the one that kept the PC busy in
/// that minute, or else for [sideMinutes] on both sides of it. Null when
/// neither is worth a mention.
HealthPanelKind? busiestAround(
  MetricHistory history,
  int unixMs, {
  required int sideMinutes,
}) {
  final now = busiestResource(recordedPointAt(history, unixMs), history);
  if (now != null && now.$2 >= HealthSentence.busyPercent) return now.$1;

  final around = [
    for (var m = -sideMinutes; m <= sideMinutes; m++)
      ?recordedPointAt(history, unixMs + m * kMsPerMinute),
  ];
  final usual = _fullest(
    (kind) {
      final values = [for (final point in around) ?point.average(kind)];
      return values.isEmpty
          ? null
          : values.reduce((a, b) => a + b) / values.length;
    },
    history,
  );
  return usual != null && usual.$2 >= HealthSentence.workingPercent
      ? usual.$1
      : null;
}

(HealthPanelKind, double)? _fullest(
  double? Function(HealthPanelKind kind) valueOf,
  MetricHistory history,
) {
  final memory = valueOf(HealthPanelKind.memory);
  final candidates = [
    if (valueOf(HealthPanelKind.gpu) case final v?) (HealthPanelKind.gpu, v),
    if (valueOf(HealthPanelKind.cpu) case final v?) (HealthPanelKind.cpu, v),
    // Half-full memory is normal, not work.
    if (memory != null && history.installedMemory > 0)
      if (memory * 100 / history.installedMemory case final v
          when v >= HealthSentence.busyPercent)
        (HealthPanelKind.memory, v),
  ];
  if (candidates.isEmpty) return null;
  return candidates.reduce((a, b) => b.$2 > a.$2 ? b : a);
}
