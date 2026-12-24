import 'package:material_ui/material_ui.dart';

import '../../../l10n/l10n.dart';
import '../health_view_models.dart';
import '../resource_usage.dart';
import 'resource_chart.dart';
import 'resource_rows.dart';

/// What the PC is doing now: [ResourceRows] with the last minute of each
/// resource, second by second, and the line for now at the right.
class LiveRows extends StatelessWidget {
  const LiveRows({
    super.key,
    required this.readings,
    required this.apps,
    required this.open,
    required this.onOpen,
    required this.onOpenDetails,
    required this.onOpenApp,
  });

  /// Keeps a full load clear of the line above, as in the charts of a past
  /// moment.
  static const double _chartTop = 14;

  final List<ResourceReading> readings;

  /// Null until PulseService has sent the first list of processes.
  final List<RunningApp>? apps;
  final HealthPanelKind open;
  final ValueChanged<HealthPanelKind> onOpen;
  final ValueChanged<HealthPanelKind> onOpenDetails;
  final ValueChanged<RunningApp> onOpenApp;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    return ResourceRows(
      readings: readings,
      ticks: [
        RowTick(0, texts.secondsAgo(ResourceReading.historySeconds)),
        RowTick(0.5, texts.secondsAgo(ResourceReading.historySeconds ~/ 2)),
        RowTick(1, texts.chartNow, isMarked: true),
      ],
      chart: (reading, isOpen) => Padding(
        padding: const EdgeInsets.only(top: _chartTop),
        child: ResourceChart(reading: reading),
      ),
      apps: apps,
      waitingNote: texts.appsWaiting,
      nobodyNote: texts.appsNobody,
      open: open,
      onOpen: onOpen,
      onOpenDetails: onOpenDetails,
      onOpenApp: (app) => onOpenApp(app as RunningApp),
    );
  }
}
