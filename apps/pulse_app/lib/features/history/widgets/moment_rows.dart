import 'package:material_ui/material_ui.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../l10n/l10n.dart';
import '../../../presentation/health/health_view_models.dart';
import '../../../presentation/health/resource_usage.dart';
import '../../../presentation/health/widgets/resource_rows.dart';
import '../../../presentation/utils/pulse_formatters.dart';
import '../metric_history_view.dart';
import '../recorded_readings.dart';
import 'history_chart.dart';

/// What the PC did around a picked minute (ADR-018 B3): [ResourceRows] with
/// half an hour before and after it, and the minute in the middle.
class MomentRows extends StatelessWidget {
  const MomentRows({
    super.key,
    required this.history,
    required this.pickedUnixMs,
    required this.apps,
    required this.waitingNote,
    required this.open,
    required this.onOpen,
  });

  /// Shown on each side of the picked minute.
  static const int sideMinutes = 30;
  static const int _tickMinutes = 10;

  final MetricHistory history;

  /// Start of the picked minute.
  final int pickedUnixMs;

  /// Null while they load or when nothing was recorded; [waitingNote] says
  /// which.
  final List<AppUsage>? apps;
  final String waitingNote;
  final HealthPanelKind open;
  final ValueChanged<HealthPanelKind> onOpen;

  @override
  Widget build(BuildContext context) {
    // The line is in the middle of the minute, and that in the middle.
    final middle = pickedUnixMs + kMsPerMinute ~/ 2;
    return ResourceRows(
      readings: recordedReadings(context.l10n, history, pickedUnixMs),
      ticks: [
        for (var m = -sideMinutes; m <= sideMinutes; m += _tickMinutes)
          RowTick(
            (m + sideMinutes) / (2 * sideMinutes),
            PulseFormatters.clockTime(
              DateTime.fromMillisecondsSinceEpoch(
                pickedUnixMs + m * kMsPerMinute,
              ),
            ),
            isMarked: m == 0,
          ),
      ],
      chart: (reading, isOpen) => HistoryChart(
        history: history,
        fromUnixMs: middle - sideMinutes * kMsPerMinute,
        toUnixMs: middle + sideMinutes * kMsPerMinute,
        resource: reading.kind,
        style: HistoryChartStyle.row,
        background: isOpen ? PulseTokens.surface : null,
      ),
      apps: apps,
      waitingNote: waitingNote,
      nobodyNote: context.l10n.momentNoApp,
      open: open,
      onOpen: onOpen,
      shownTime: pickedUnixMs,
    );
  }
}
