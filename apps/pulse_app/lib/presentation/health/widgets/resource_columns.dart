import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme/pulse_theme.dart';
import '../health_view_models.dart';
import '../resource_usage.dart';
import 'resource_chart.dart';

/// *Who uses what* (ADR-018 B3): one column per resource with its value, its
/// chart and the apps that use most of it. Picking an app marks it in every
/// column; the top of a column opens the resource's details.
class ResourceColumns extends StatelessWidget {
  const ResourceColumns({
    super.key,
    required this.readings,
    required this.apps,
    required this.waitingNote,
    required this.markedApp,
    required this.onMarkApp,
    this.openDetails,
    this.onOpenDetails,
  });

  /// Below this width a column cannot show a name and a value side by side.
  static const double minColumnWidth = 190;

  static double get minWidth => minColumnWidth * kChartedResources.length;

  final List<ResourceReading> readings;

  /// Null until PulseService has sent them; [waitingNote] then stands in
  /// their place.
  final List<AppUsage>? apps;
  final String waitingNote;

  /// The resource whose details are open.
  final HealthPanelKind? openDetails;

  /// [AppUsage.id] of the marked app.
  final String? markedApp;

  /// Null when there are no details, as for a recorded minute.
  final ValueChanged<HealthPanelKind>? onOpenDetails;
  final ValueChanged<String> onMarkApp;

  @override
  Widget build(BuildContext context) {
    final openDetailsOf = onOpenDetails;
    final columns = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, reading) in readings.indexed)
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: PulseTokens.stroke),
                  left: i == 0
                      ? BorderSide.none
                      : BorderSide(color: PulseTokens.stroke),
                ),
              ),
              child: _ResourceColumn(
                reading: reading,
                apps: apps,
                waitingNote: waitingNote,
                detailsOpen: reading.kind == openDetails,
                markedApp: markedApp,
                onOpenDetails: openDetailsOf == null
                    ? null
                    : () => openDetailsOf(reading.kind),
                onMarkApp: onMarkApp,
              ),
            ),
          ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= minWidth
          ? columns
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(width: minWidth, child: columns),
            ),
    );
  }
}

class _ResourceColumn extends StatelessWidget {
  const _ResourceColumn({
    required this.reading,
    required this.apps,
    required this.waitingNote,
    required this.detailsOpen,
    required this.markedApp,
    required this.onOpenDetails,
    required this.onMarkApp,
  });

  /// More rows would only list apps that use next to nothing.
  static const int _maxApps = 12;

  final ResourceReading reading;
  final List<AppUsage>? apps;
  final String waitingNote;
  final bool detailsOpen;
  final String? markedApp;
  final VoidCallback? onOpenDetails;
  final ValueChanged<String> onMarkApp;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ColumnHeader(
          reading: reading,
          detailsOpen: detailsOpen,
          onPressed: onOpenDetails,
        ),
        Expanded(child: _list(context)),
      ],
    );
  }

  Widget _list(BuildContext context) {
    final all = apps;
    if (all == null) {
      return _note(context, waitingNote);
    }
    final users = AppUsage.ranked(all, reading.kind).take(_maxApps).toList();
    if (users.isEmpty) {
      return _note(
        context,
        reading.history.isEmpty
            ? 'Windows reports no values for this.'
            : reading.isNow
                ? 'No app is using it right now.'
                : 'No app was using it.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: users.length,
      itemBuilder: (context, i) {
        final app = users[i];
        return _AppRow(
          name: app.name,
          isRest: app.isRest,
          value: reading.format(app.shares[reading.kind]!),
          share: app.shares[reading.kind]! / reading.maximum.value,
          color: resourceColor(reading.kind),
          marked: app.id == markedApp,
          onPressed: () => onMarkApp(app.id),
        );
      },
    );
  }

  Widget _note(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
        child: Text(
          text,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: PulseTokens.textTertiary),
        ),
      );
}

class _ColumnHeader extends StatelessWidget {
  const _ColumnHeader({
    required this.reading,
    required this.detailsOpen,
    required this.onPressed,
  });

  static const double _padX = 20;
  static const double _numberSize = 44;
  static const double _chartHeight = 86;
  static const double _chartHeightLow = 66;

  /// Windows lower than this get the lower charts, so the lists keep room.
  static const double _lowWindow = 840;

  final ResourceReading reading;
  final bool detailsOpen;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final small = textTheme.bodySmall?.copyWith(color: PulseTokens.textTertiary);
    final name = reading.kind.title;
    final low = MediaQuery.sizeOf(context).height < _lowWindow;
    final hasDetails = onPressed != null;
    return Semantics(
      button: hasDetails,
      selected: detailsOpen,
      label: [
        '$name: ${reading.number} ${reading.unit}',
        if (reading.detail.isNotEmpty) reading.detail,
        if (hasDetails) '${detailsOpen ? 'Close' : 'Open'} details',
      ].join('. '),
      onTap: onPressed,
      excludeSemantics: true,
      child: Material(
        color: detailsOpen ? PulseTokens.surfaceElevated : Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          hoverColor: PulseTokens.surface,
          focusColor: PulseTokens.surfaceHover,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(_padX, 14, 12, 0),
                child: Row(
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: resourceColor(reading.kind),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium?.copyWith(height: 1.3),
                      ),
                    ),
                    if (hasDetails)
                      Icon(
                        LucideIcons.chevronRight,
                        size: PulseTokens.iconMd,
                        color: PulseTokens.textTertiary,
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(_padX - 1, 4, 12, 0),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: reading.number),
                        TextSpan(
                          text: ' ${reading.unit}',
                          style: textTheme.bodyLarge?.copyWith(
                            color: PulseTokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    style: textTheme.headlineMedium?.copyWith(
                      fontSize: _numberSize,
                      height: 1.12,
                      letterSpacing: _numberSize * -0.045,
                      fontWeight: FontWeight.w400,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(_padX, 4, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        reading.detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: small,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(reading.maximum.label, style: small),
                  ],
                ),
              ),
              SizedBox(
                height: low ? _chartHeightLow : _chartHeight,
                child: ResourceChart(reading: reading),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(_padX, 5, 12, 7),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        reading.startLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: small,
                      ),
                    ),
                    Text(reading.endLabel, style: small),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppRow extends StatelessWidget {
  const _AppRow({
    required this.name,
    required this.isRest,
    required this.value,
    required this.share,
    required this.color,
    required this.marked,
    required this.onPressed,
  });

  final String name;
  final bool isRest;
  final String value;
  final double share;
  final Color color;
  final bool marked;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: isRest ? PulseTokens.textSecondary : PulseTokens.textPrimary,
      height: 1.4,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Semantics(
      button: true,
      selected: marked,
      label: '$name, $value',
      onTap: onPressed,
      excludeSemantics: true,
      child: Material(
        color: marked ? PulseTokens.surfacePressed : Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          hoverColor: PulseTokens.surface,
          focusColor: PulseTokens.surfaceHover,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 7, 20, 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Tooltip(
                        message: name,
                        waitDuration: const Duration(milliseconds: 600),
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: marked
                              ? style?.copyWith(fontWeight: FontWeight.w600)
                              : style,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(value, style: style),
                  ],
                ),
                const SizedBox(height: 5),
                ResourceBar(share: share, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
