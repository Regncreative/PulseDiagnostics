import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/l10n.dart';
import '../../presentation/health/health_view_models.dart';
import '../../presentation/health/resource_usage.dart';
import '../../presentation/health/widgets/process_inventory/app_group_engine.dart';
import 'metric_history_view.dart';

/// The apps of one recorded minute, ready for the lists.
///
/// PulseService stores the apps that used the most of each resource by name.
/// What is left of the total is added as *Everything else*, so the list never
/// looks as if the named apps were all there was.
List<AppUsage> recordedApps(MinuteApps minute, MetricPoint? total) {
  ResourceShares shares(double Function(HealthPanelKind) value) =>
      ResourceShares({
        for (final kind in kChartedResources)
          if (value(kind) case final v when v > 0) kind: v,
      });

  final named = [
    for (final app in minute.apps)
      AppUsage(
        id: app.executable.toLowerCase(),
        name: AppGroupEngine.displayNameOf(app.executable),
        shares: shares(app.value),
      ),
  ];
  final others = minute.otherUsers;
  double listed(HealthPanelKind kind) => [
        for (final app in minute.apps) app.value(kind),
        if (others != null) others.value(kind),
      ].fold(0, (sum, value) => sum + value);

  return [
    ...named,
    if (others != null)
      AppUsage(
        id: _otherUsersId,
        name: englishTexts.appsOfOtherUsers,
        shares: shares(others.value),
        isRest: true,
      ),
    if (total != null)
      AppUsage(
        id: _everythingElseId,
        name: englishTexts.appsEverythingElse,
        shares: shares((kind) {
          final all = total.average(kind) ?? 0;
          final rest = all - listed(kind);
          // Rounding leaves a little over.
          return rest > all * _roundingShare ? rest : 0;
        }),
        isRest: true,
      ),
  ];
}

/// What a list calls [app]. The sums have a name in the app's language.
String recordedAppName(PulseLocalizations texts, AppUsage app) =>
    switch (app.id) {
      _otherUsersId => texts.appsOfOtherUsers,
      _everythingElseId => texts.appsEverythingElse,
      _ => app.name,
    };

const String _otherUsersId = 'other-users';
const String _everythingElseId = 'everything-else';
const double _roundingShare = 0.01;
