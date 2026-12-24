import 'package:flutter/material.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/dates.dart';
import '../../l10n/l10n.dart';
import '../../app/theme/pulse_theme.dart';
import '../../features/history/history_week.dart';
import '../../features/history/widgets/history_chart.dart';
import '../../features/timeline/timeline_display.dart';
import '../components/pulse_button.dart';
import '../health/health_view_models.dart';
import '../utils/pulse_formatters.dart';

/// One day of the History page. A click opens and closes it.
class HistoryDayRow extends StatelessWidget {
  const HistoryDayRow({
    super.key,
    required this.day,
    required this.resource,
    required this.open,
    required this.onToggle,
    required this.onPick,
    required this.onOpenEvent,
    required this.onOpenDay,
  });

  static const double _textWidth = 270;
  static const double _countWidth = 150;
  static const double _gap = 20;
  static const double _chartHeight = 58;
  static const double _openChartHeight = 146;
  static const double _padY = 13;

  final HistoryDay day;
  final HealthPanelKind resource;
  final bool open;
  final VoidCallback onToggle;

  /// Shows a moment of the opened day on the Timeline.
  final ValueChanged<int> onPick;
  final ValueChanged<TimelineEvent> onOpenEvent;
  final VoidCallback onOpenDay;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final date = englishTexts.longDate(day.date);
    final title = textTheme.titleSmall?.copyWith(
      color: PulseTokens.textPrimary,
      fontSize: 15,
      height: 1.35,
      letterSpacing: 0,
    );
    final small = textTheme.bodyMedium?.copyWith(
      color: PulseTokens.textSecondary,
      height: 1.4,
      letterSpacing: 0,
    );
    final chart = HistoryChart(
      history: day.history,
      fromUnixMs: day.fromUnixMs,
      toUnixMs: day.toUnixMs,
      resource: resource,
      events: day.events,
      style: open ? HistoryChartStyle.openDay : HistoryChartStyle.day,
      background: open ? PulseTokens.surface : null,
      onPick: open ? onPick : null,
      onOpenEvent: open ? onOpenEvent : null,
    );
    final head = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: _textWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(date, style: title),
              Text(
                day.sentence,
                maxLines: open ? 5 : 2,
                overflow: TextOverflow.ellipsis,
                style: small,
              ),
            ],
          ),
        ),
        const SizedBox(width: _gap),
        Expanded(
          child: SizedBox(
            height: open ? _openChartHeight : _chartHeight,
            child: chart,
          ),
        ),
        const SizedBox(width: _gap),
        SizedBox(
          width: _countWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(day.countLabel, textAlign: TextAlign.end, style: title),
              Text(day.recordedLabel, textAlign: TextAlign.end, style: small),
            ],
          ),
        ),
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: open ? PulseTokens.surface : null,
        border: Border(top: BorderSide(color: PulseTokens.stroke)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            label: '$date. ${day.sentence} ${day.countLabel}. '
                '${day.recordedLabel}.',
            onTap: onToggle,
            excludeSemantics: true,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onToggle,
                hoverColor: open ? Colors.transparent : PulseTokens.surface,
                focusColor: PulseTokens.surfaceHover,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: PulseTokens.pagePadX,
                    vertical: _padY,
                  ),
                  child: head,
                ),
              ),
            ),
          ),
          if (open)
            Padding(
              // The first event is in line with the chart.
              padding: const EdgeInsets.fromLTRB(
                PulseTokens.pagePadX + _textWidth + _gap - _DayEventButton.padX,
                0,
                PulseTokens.pagePadX,
                16,
              ),
              child: _DayEvents(
                day: day,
                onOpenEvent: onOpenEvent,
                onOpenDay: onOpenDay,
              ),
            ),
        ],
      ),
    );
  }
}

/// What happened on the opened day, in up to three columns.
class _DayEvents extends StatelessWidget {
  const _DayEvents({
    required this.day,
    required this.onOpenEvent,
    required this.onOpenDay,
  });

  /// More would push the other days away; the Timeline has them all.
  static const int _maxGroups = 9;
  static const double _minColumnWidth = 270;
  static const int _maxColumns = 3;

  final HistoryDay day;
  final ValueChanged<TimelineEvent> onOpenEvent;
  final VoidCallback onOpenDay;

  @override
  Widget build(BuildContext context) {
    final groups = day.groups.take(_maxGroups).toList();
    final more = day.groups.length - groups.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = (constraints.maxWidth / _minColumnWidth)
                .floor()
                .clamp(1, _maxColumns);
            final width = constraints.maxWidth / columns;
            return Wrap(
              children: [
                for (final group in groups)
                  SizedBox(
                    width: width,
                    child: _DayEventButton(
                      group: group,
                      onPressed: () => onOpenEvent(group.latest),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.only(left: _DayEventButton.padX),
          child: PulseButton(
            label: more > 0
                ? 'Show $more more on the Timeline'
                : 'Show this day on the Timeline',
            variant: PulseButtonVariant.secondary,
            dense: true,
            onPressed: onOpenDay,
          ),
        ),
      ],
    );
  }
}

class _DayEventButton extends StatelessWidget {
  const _DayEventButton({required this.group, required this.onPressed});

  static const double _iconSize = 16;
  static const double padX = 8;

  final DayEvent group;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: PulseTokens.textPrimary,
      height: 1.4,
      letterSpacing: 0,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final event = group.latest;
    final time = PulseFormatters.clockTime(
      DateTime.fromMillisecondsSinceEpoch(event.timestampUnixMs),
    );
    final (icon, color) = severityMark(event.severity);
    final times = group.count == 1 ? '' : '${group.count} times';
    return Semantics(
      button: true,
      label: '$time, ${severityName(englishTexts, event.severity)}, '
          '${event.displayTitle}, '
          '$times. Show on the Timeline',
      onTap: onPressed,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(PulseTokens.radiusSm),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          hoverColor: PulseTokens.surfaceElevated,
          focusColor: PulseTokens.surfaceHover,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: padX, vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  time,
                  style: style?.copyWith(color: PulseTokens.textSecondary),
                ),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(icon, size: _iconSize, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: event.displayTitle),
                        if (times.isNotEmpty)
                          TextSpan(
                            text: '  $times',
                            style: style?.copyWith(
                              color: PulseTokens.textTertiary,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
