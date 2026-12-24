import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../app/theme/pulse_theme.dart';
import '../../features/timeline/timeline_incident_engine.dart';
import '../../features/timeline/timeline_incident_texts.dart';
import '../../features/timeline/widgets/timeline_event_details.dart';
import '../../features/timeline/widgets/timeline_event_row.dart';
import '../../features/timeline/widgets/timeline_missed_range_row.dart';
import '../../l10n/dates.dart';
import '../../l10n/l10n.dart';
import '../utils/pulse_formatters.dart';

/// The events of the Timeline, newest first, under a heading for each day.
/// The opened event shows its details in its place.
class TimelineEventList extends StatelessWidget {
  const TimelineEventList({
    super.key,
    required this.controller,
    required this.items,
    required this.events,
    required this.openEvent,
    required this.openHint,
    required this.expandedIncidents,
    required this.isPinned,
    required this.isBookmarked,
    required this.loadingMissedEvents,
    required this.onLoadMissedEvents,
    required this.onToggleIncident,
    required this.onOpenEvent,
    required this.empty,
    required this.footer,
  });

  final ScrollController controller;
  final List<TimelineListItem> items;

  /// All listed events, for the links between them.
  final List<TimelineEvent> events;
  final TimelineEvent? openEvent;
  final TimelineRcaHint? openHint;
  final Set<String> expandedIncidents;
  final bool Function(TimelineEvent event) isPinned;
  final bool Function(TimelineEvent event) isBookmarked;
  final bool loadingMissedEvents;
  final VoidCallback onLoadMissedEvents;
  final ValueChanged<String> onToggleIncident;

  /// Called with the pressed event, also to close the open one.
  final ValueChanged<TimelineEvent> onOpenEvent;

  /// Shown when no event is listed.
  final Widget empty;

  /// Notes below the last event.
  final List<Widget> footer;

  static const double _dayHeight = 34;

  /// The rows with their day headings. Pinned events come first and have none.
  static List<Object> _rows(
    List<TimelineListItem> items,
    bool Function(TimelineEvent) isPinned,
  ) {
    final days = <DateTime>{
      for (final item in items)
        if (_timeOf(item) case final time?) DateUtils.dateOnly(time),
    };
    if (days.length < 2) return items;
    final rows = <Object>[];
    DateTime? day;
    for (final item in items) {
      final time = _timeOf(item);
      final pinned = item is TimelineLoneEventItem && isPinned(item.event);
      if (time != null && !pinned && !DateUtils.isSameDay(day, time)) {
        day = DateUtils.dateOnly(time);
        rows.add(day);
      }
      rows.add(item);
    }
    return rows;
  }

  static DateTime? _timeOf(TimelineListItem item) {
    final unixMs = switch (item) {
      TimelineLoneEventItem(:final event) => event.timestampUnixMs,
      TimelineIncidentItem(:final incident) =>
        incident.events.first.timestampUnixMs,
      _ => 0,
    };
    return unixMs <= 0 ? null : DateTime.fromMillisecondsSinceEpoch(unixMs);
  }

  /// Scrolls so that the row of [event] is in view. The rows above have the
  /// same height, so its place is known without building them.
  static void reveal(
    ScrollController controller,
    List<TimelineListItem> items,
    TimelineEvent event, {
    required Set<String> expandedIncidents,
    required bool Function(TimelineEvent event) isPinned,
  }) {
    if (!controller.hasClients) return;
    var top = 0.0;
    for (final row in _rows(items, isPinned)) {
      if (row is TimelineLoneEventItem) {
        if (row.event.eventId == event.eventId) break;
        top += TimelineEventRow.height;
      } else if (row is TimelineIncidentItem) {
        final members = row.incident.events;
        if (members.length == 1) {
          if (members.single.eventId == event.eventId) break;
          top += TimelineEventRow.height;
          continue;
        }
        final index = members.indexWhere((e) => e.eventId == event.eventId);
        if (index >= 0) {
          top += TimelineEventRow.height * (index + 1);
          break;
        }
        top += TimelineEventRow.height *
            (expandedIncidents.contains(row.incident.id)
                ? members.length + 1
                : 1);
      } else {
        top += _dayHeight;
      }
    }
    final position = controller.position;
    final visible = top >= position.pixels &&
        top + 4 * TimelineEventRow.height <=
            position.pixels + position.viewportDimension;
    if (visible) return;
    controller.animateTo(
      (top - TimelineEventRow.height).clamp(0, position.maxScrollExtent),
      duration: PulseTokens.motionSlow,
      curve: PulseTokens.motionCurve,
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows(items, isPinned);
    final hasEvents = items.any((item) => item is! TimelineMissedRangeItem);
    final latestDay = rows.whereType<TimelineListItem>().map(_timeOf).nonNulls
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    return Scrollbar(
      controller: controller,
      child: CustomScrollView(
        controller: controller,
        slivers: [
          if (!hasEvents) SliverToBoxAdapter(child: empty),
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) => switch (rows[i]) {
              final TimelineLoneEventItem item =>
                _event(item.event, latestDay: latestDay),
              final TimelineIncidentItem item => _incident(context, item),
              final TimelineMissedRangeItem gap => TimelineMissedRangeRow(
                  key: ValueKey('missed|${gap.fromUnixMs}'),
                  gap: gap,
                  loading: loadingMissedEvents,
                  onRefresh: onLoadMissedEvents,
                ),
              final DateTime day => _DayHeading(day: day),
              _ => const SizedBox.shrink(),
            },
          ),
          SliverPadding(
            padding: const EdgeInsets.only(bottom: 16),
            sliver: SliverList.list(children: footer),
          ),
        ],
      ),
    );
  }

  Widget _event(
    TimelineEvent event, {
    double indent = 0,
    DateTime? latestDay,
  }) {
    final open = event.eventId.isNotEmpty &&
        event.eventId == openEvent?.eventId;
    final pinned = isPinned(event);
    return TimelineEventRow(
      key: event.eventId.isEmpty ? null : ValueKey(event.eventId),
      event: event,
      indent: indent,
      pinned: pinned,
      bookmarked: isBookmarked(event),
      showDate: pinned &&
          latestDay != null &&
          !DateUtils.isSameDay(
            latestDay,
            DateTime.fromMillisecondsSinceEpoch(event.timestampUnixMs),
          ),
      onPressed: () => onOpenEvent(event),
      details: open
          ? TimelineEventDetails(
              event: event,
              rcaHint: openHint,
              relatedEvents: events,
              onSelectRelated: onOpenEvent,
            )
          : null,
    );
  }

  Widget _incident(BuildContext context, TimelineIncidentItem item) {
    final incident = item.incident;
    // One event is no group; opened, it still names the possible cause.
    if (incident.events.length == 1) return _event(incident.events.single);
    final expanded = expandedIncidents.contains(incident.id) ||
        incident.events.any((e) => e.eventId == openEvent?.eventId);
    return Column(
      key: ValueKey(incident.id),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _IncidentHeading(
          incident: incident,
          expanded: expanded,
          onPressed: () => onToggleIncident(incident.id),
        ),
        if (expanded)
          for (final event in incident.events) _event(event, indent: 24),
      ],
    );
  }
}

class _DayHeading extends StatelessWidget {
  const _DayHeading({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) => Container(
        height: TimelineEventList._dayHeight,
        padding: const EdgeInsets.symmetric(horizontal: PulseTokens.pagePadX),
        alignment: Alignment.bottomLeft,
        child: Semantics(
          header: true,
          child: Text(
            context.l10n.longDate(day),
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: PulseTokens.textTertiary, height: 1.7),
          ),
        ),
      );
}

/// Events that belong together, folded into one row.
class _IncidentHeading extends StatelessWidget {
  const _IncidentHeading({
    required this.incident,
    required this.expanded,
    required this.onPressed,
  });

  final TimelineIncident incident;
  final bool expanded;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final name = incidentTexts(context.l10n, incident.ruleId).title;
    final count = context.l10n.relatedEvents(incident.memberCount);
    final time = PulseFormatters.clockTime(
      DateTime.fromMillisecondsSinceEpoch(incident.events.first.timestampUnixMs),
    );
    final title = textTheme.bodyLarge?.copyWith(
      color: PulseTokens.textPrimary,
      fontWeight: FontWeight.w500,
      height: 1.4,
      letterSpacing: 0,
    );
    return Semantics(
      button: true,
      expanded: expanded,
      label: '$time, $name, $count',
      onTap: onPressed,
      excludeSemantics: true,
      child: InkWell(
        onTap: onPressed,
        hoverColor: PulseTokens.surface,
        focusColor: PulseTokens.surfaceHover,
        child: SizedBox(
          height: TimelineEventRow.height,
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: PulseTokens.pagePadX),
            child: Row(
              children: [
                SizedBox(
                  width: TimelineEventRow.timeWidth,
                  child: Text(
                    time,
                    style: title?.copyWith(
                      color: PulseTokens.textSecondary,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
                SizedBox(
                  width: TimelineEventRow.iconWidth,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Icon(
                      expanded
                          ? LucideIcons.chevronDown
                          : LucideIcons.chevronRight,
                      size: 16,
                      color: PulseTokens.textSecondary,
                    ),
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: name),
                        TextSpan(
                          text: '   $count',
                          style: textTheme.bodySmall
                              ?.copyWith(color: PulseTokens.textTertiary),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: title,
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

/// A remark below the list, with what the user can do about it.
class TimelineListNote extends StatelessWidget {
  const TimelineListNote({
    super.key,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PulseTokens.pagePadX,
        8,
        PulseTokens.pagePadX,
        0,
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          Text(
            text,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: PulseTokens.textTertiary),
          ),
          if (actionLabel case final label?)
            TextButton(onPressed: onAction, child: Text(label)),
        ],
      ),
    );
  }
}
