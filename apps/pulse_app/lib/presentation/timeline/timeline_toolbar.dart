import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme/pulse_theme.dart';
import '../../features/channels/channel_display.dart';
import '../../features/timeline/timeline_query.dart';
import '../components/safe_hover.dart';
import 'timeline_date_range_dialog.dart';

/// The filters of the event list.
class TimelineToolbar extends StatelessWidget {
  const TimelineToolbar({
    super.key,
    required this.query,
    required this.advancedOpen,
    required this.onToggleAdvanced,
    required this.providerFilterController,
    required this.eventIdFilterController,
    required this.processFilterController,
    required this.filtersActive,
    required this.hiddenCount,
    required this.showHiddenTypes,
    required this.onToggleShowHiddenTypes,
    required this.onSeverity,
    required this.onSource,
    required this.onCategory,
    required this.onDateRange,
    required this.onProviderFilter,
    required this.onEventIdFilter,
    required this.onProcessFilter,
    required this.onClearFilters,
    required this.onSaveSearch,
    required this.channelFilter,
    required this.showDateRange,
  });

  final TimelineQuery query;
  final ChannelFilterOptions channelFilter;

  /// For an opened file; the events of this PC have the time window.
  final bool showDateRange;
  final bool advancedOpen;
  final VoidCallback onToggleAdvanced;
  final TextEditingController providerFilterController;
  final TextEditingController eventIdFilterController;
  final TextEditingController processFilterController;
  final bool filtersActive;
  final int hiddenCount;
  final bool showHiddenTypes;
  final VoidCallback onToggleShowHiddenTypes;
  final ValueChanged<TimelineSeverityFilter> onSeverity;
  final ValueChanged<TimelineSourceFilter> onSource;
  final ValueChanged<TimelineCategoryFilter> onCategory;
  final ValueChanged<TimelineDateRangeFilter> onDateRange;
  final ValueChanged<String> onProviderFilter;
  final ValueChanged<String> onEventIdFilter;
  final ValueChanged<String> onProcessFilter;
  final VoidCallback onClearFilters;
  final VoidCallback onSaveSearch;

  static String _severityLabel(TimelineSeverityFilter v) => switch (v) {
        TimelineSeverityFilter.all => 'All severity',
        TimelineSeverityFilter.errors => 'Errors',
        TimelineSeverityFilter.warnings => 'Warnings',
        TimelineSeverityFilter.info => 'Info',
      };

  static String _sourceLabel(TimelineSourceFilter v) => switch (v) {
        TimelineSourceFilter.all => 'All sources',
        TimelineSourceFilter.system => 'System',
        TimelineSourceFilter.application => 'Application',
        TimelineSourceFilter.security => 'Security',
        TimelineSourceFilter.other => 'Other',
      };

  static String _channelLabel(String channel) =>
      channel.trim().isEmpty ? 'All logs' : shortChannelLabel(channel);

  static String _categoryLabel(TimelineCategoryFilter v) => switch (v) {
        TimelineCategoryFilter.all => 'All types',
        TimelineCategoryFilter.crash => 'Crash',
        TimelineCategoryFilter.service => 'Service',
        TimelineCategoryFilter.power => 'Power',
        TimelineCategoryFilter.update => 'Update',
        TimelineCategoryFilter.device => 'Device',
        TimelineCategoryFilter.boot => 'Boot',
        TimelineCategoryFilter.security => 'Security',
        TimelineCategoryFilter.storage => 'Storage',
      };

  static String _dateLabel(TimelineDateRangeFilter v) => switch (v) {
        TimelineDateRangeFilter.all => 'All time',
        TimelineDateRangeFilter.last15Minutes => '15 minutes',
        TimelineDateRangeFilter.lastHour => '1 hour',
        TimelineDateRangeFilter.last24Hours => '24 hours',
        TimelineDateRangeFilter.last7Days => '7 days',
        TimelineDateRangeFilter.custom => 'Custom…',
      };

  /// Button and chip text: the picked range when a custom range is set.
  String _dateRangeLabel() {
    final from = query.customFromUnixMs;
    final to = query.customToUnixMs;
    if (query.dateRange != TimelineDateRangeFilter.custom ||
        from == null ||
        to == null) {
      return _dateLabel(query.dateRange);
    }
    return formatTimelineCustomRange(
      DateTime.fromMillisecondsSinceEpoch(from),
      DateTime.fromMillisecondsSinceEpoch(to),
    );
  }

  List<_ActiveFilterChip> _activeChips() {
    final chips = <_ActiveFilterChip>[];
    if (query.severity != TimelineSeverityFilter.all) {
      chips.add(_ActiveFilterChip(
        label: _severityLabel(query.severity),
        onRemove: () => onSeverity(TimelineSeverityFilter.all),
      ));
    }
    if (query.source != TimelineSourceFilter.all) {
      chips.add(_ActiveFilterChip(
        label: _sourceLabel(query.source),
        onRemove: () => onSource(TimelineSourceFilter.all),
      ));
    }
    if (query.channel.trim().isNotEmpty) {
      chips.add(_ActiveFilterChip(
        label: 'Log: ${shortChannelLabel(query.channel)}',
        onRemove: () => channelFilter.onChannel(''),
      ));
    }
    if (query.category != TimelineCategoryFilter.all) {
      chips.add(_ActiveFilterChip(
        label: _categoryLabel(query.category),
        onRemove: () => onCategory(TimelineCategoryFilter.all),
      ));
    }
    if (query.dateRange != TimelineDateRangeFilter.all) {
      chips.add(_ActiveFilterChip(
        label: _dateRangeLabel(),
        onRemove: () => onDateRange(TimelineDateRangeFilter.all),
      ));
    }
    final provider = query.providerContains.trim();
    if (provider.isNotEmpty) {
      chips.add(_ActiveFilterChip(
        label: 'Provider: $provider',
        onRemove: () {
          providerFilterController.clear();
          onProviderFilter('');
        },
      ));
    }
    final eventId = query.eventIdEquals.trim();
    if (eventId.isNotEmpty) {
      chips.add(_ActiveFilterChip(
        label: 'Event ID: $eventId',
        onRemove: () {
          eventIdFilterController.clear();
          onEventIdFilter('');
        },
      ));
    }
    final process = query.processContains.trim();
    if (process.isNotEmpty) {
      chips.add(_ActiveFilterChip(
        label: 'Process: $process',
        onRemove: () {
          processFilterController.clear();
          onProcessFilter('');
        },
      ));
    }
    return chips;
  }

  @override
  Widget build(BuildContext context) {
    final chips = _activeChips();
    final advancedActive = query.providerContains.trim().isNotEmpty ||
        query.eventIdEquals.trim().isNotEmpty ||
        query.processContains.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _FilterDropdown<TimelineSeverityFilter>(
                      label: _severityLabel(query.severity),
                      value: query.severity,
                      items: TimelineSeverityFilter.values,
                      itemLabel: _severityLabel,
                      onSelected: onSeverity,
                    ),
                    const SizedBox(width: 8),
                    _FilterDropdown<TimelineSourceFilter>(
                      label: _sourceLabel(query.source),
                      value: query.source,
                      items: TimelineSourceFilter.values,
                      itemLabel: _sourceLabel,
                      onSelected: onSource,
                    ),
                    const SizedBox(width: 8),
                    _FilterDropdown<String>(
                      label: _channelLabel(query.channel),
                      value: query.channel,
                      items: ['', ...channelFilter.channels],
                      itemLabel: _channelLabel,
                      onSelected: channelFilter.onChannel,
                    ),
                    for (final favorite in channelFilter.favorites) ...[
                      const SizedBox(width: 8),
                      Tooltip(
                        message: favorite,
                        child: _FilterChip(
                          label: '★ ${shortChannelLabel(favorite)}',
                          selected: sameChannel(query.channel, favorite),
                          onTap: () => channelFilter.onChannel(
                            sameChannel(query.channel, favorite) ? '' : favorite,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    _FilterDropdown<TimelineCategoryFilter>(
                      label: _categoryLabel(query.category),
                      value: query.category,
                      items: TimelineCategoryFilter.values,
                      itemLabel: _categoryLabel,
                      onSelected: onCategory,
                    ),
                    if (showDateRange) ...[
                      const SizedBox(width: 8),
                      _FilterDropdown<TimelineDateRangeFilter>(
                        label: _dateRangeLabel(),
                        value: query.dateRange,
                        items: TimelineDateRangeFilter.values,
                        itemLabel: _dateLabel,
                        onSelected: onDateRange,
                      ),
                    ],
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: advancedOpen
                          ? 'Hide advanced'
                          : (advancedActive
                              ? 'Advanced (${[
                                  if (query.providerContains.trim().isNotEmpty)
                                    1,
                                  if (query.eventIdEquals.trim().isNotEmpty) 1,
                                  if (query.processContains.trim().isNotEmpty)
                                    1,
                                ].length})'
                              : 'Advanced'),
                      selected: advancedOpen || advancedActive,
                      onTap: onToggleAdvanced,
                    ),
                    if (hiddenCount > 0) ...[
                      const SizedBox(width: 8),
                      Tooltip(
                        message: showHiddenTypes
                            ? 'Hide them again'
                            : 'Events whose type you hid. Settings lists '
                                'the hidden types.',
                        child: _FilterChip(
                          label: showHiddenTypes
                              ? 'Showing ${hiddenCountLabel(hiddenCount)}'
                              : hiddenCountLabel(hiddenCount),
                          selected: showHiddenTypes,
                          onTap: onToggleShowHiddenTypes,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (filtersActive) ...[
              IconButton(
                tooltip: 'Clear filters',
                onPressed: onClearFilters,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                icon: const Icon(LucideIcons.filterX, size: 16),
              ),
              IconButton(
                tooltip: 'Save search',
                onPressed: onSaveSearch,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                icon: const Icon(LucideIcons.save, size: 16),
              ),
            ],
          ],
        ),
        if (chips.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final chip in chips)
                _RemovableFilterChip(
                  label: chip.label,
                  onRemove: chip.onRemove,
                ),
            ],
          ),
        ],
        AnimatedCrossFade(
          firstChild: const SizedBox.shrink(),
          secondChild: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _AdvancedFilterFields(
              providerController: providerFilterController,
              eventIdController: eventIdFilterController,
              processController: processFilterController,
              onProvider: onProviderFilter,
              onEventId: onEventIdFilter,
              onProcess: onProcessFilter,
            ),
          ),
          crossFadeState: advancedOpen
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
          duration: PulseTokens.motionFast,
        ),
      ],
    );
  }
}

class _ActiveFilterChip {
  const _ActiveFilterChip({required this.label, required this.onRemove});
  final String label;
  final VoidCallback onRemove;
}

class _FilterDropdown<T> extends StatelessWidget {
  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.itemLabel,
    required this.onSelected,
  });

  final String label;
  final T value;
  final List<T> items;
  final String Function(T) itemLabel;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final active = value != items.first;
    return Semantics(
      button: true,
      child: PopupMenuButton<T>(
        tooltip: label,
        onSelected: onSelected,
        itemBuilder: (context) => [
          for (final item in items)
            PopupMenuItem(
              value: item,
              child: Row(
                children: [
                  SizedBox(
                    width: 18,
                    child: item == value
                        ? Icon(
                            LucideIcons.check,
                            size: 14,
                            color: PulseTokens.accent,
                          )
                        : null,
                  ),
                  const SizedBox(width: 6),
                  // Menus are at most 280 px wide; long log names are cut.
                  Flexible(
                    child: Text(
                      itemLabel(item),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                ],
              ),
            ),
        ],
        child: AnimatedContainer(
          duration: PulseTokens.motionFast,
          constraints: const BoxConstraints(minHeight: 28),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: active
                ? PulseTokens.accentSoft
                : PulseTokens.surface.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active
                  ? PulseTokens.accent.withValues(alpha: 0.38)
                  : PulseTokens.stroke.withValues(alpha: 0.65),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: active
                          ? PulseTokens.accent
                          : PulseTokens.textSecondary,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      fontSize: 12.5,
                    ),
              ),
              const SizedBox(width: 4),
              Icon(
                LucideIcons.chevronDown,
                size: 12,
                color: active ? PulseTokens.accent : PulseTokens.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RemovableFilterChip extends StatelessWidget {
  const _RemovableFilterChip({
    required this.label,
    required this.onRemove,
  });

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: PulseTokens.accentSoft,
      borderRadius: BorderRadius.circular(999),
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onRemove,
          borderRadius: BorderRadius.circular(999),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: PulseTokens.accent,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                ),
                const SizedBox(width: 4),
                Icon(LucideIcons.x, size: 12, color: PulseTokens.accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AdvancedFilterFields extends StatelessWidget {
  const _AdvancedFilterFields({
    required this.providerController,
    required this.eventIdController,
    required this.processController,
    required this.onProvider,
    required this.onEventId,
    required this.onProcess,
  });

  final TextEditingController providerController;
  final TextEditingController eventIdController;
  final TextEditingController processController;
  final ValueChanged<String> onProvider;
  final ValueChanged<String> onEventId;
  final ValueChanged<String> onProcess;

  @override
  Widget build(BuildContext context) {
    InputDecoration deco(String label, String hint) {
      return InputDecoration(
        labelText: label,
        hintText: hint,
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PulseTokens.radiusMd),
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          flex: 3,
          child: TextField(
            controller: providerController,
            decoration: deco('Provider', 'e.g. Kernel-Power'),
            onChanged: onProvider,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: eventIdController,
            decoration: deco('Event ID', '41'),
            keyboardType: TextInputType.number,
            onChanged: onEventId,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: TextField(
            controller: processController,
            decoration: deco('Process / PID', 'explorer.exe'),
            onChanged: onProcess,
          ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatefulWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_FilterChip> createState() => _FilterChipState();
}

class _FilterChipState extends State<_FilterChip> with SafeHoverState {
  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return Semantics(
      button: true,
      selected: selected,
      label: widget.label,
      child: MouseRegion(
        onEnter: (_) => setHovered(true),
        onExit: (_) => setHovered(false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: PulseTokens.motionFast,
            curve: PulseTokens.motionCurve,
            constraints: const BoxConstraints(minHeight: 28),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            decoration: BoxDecoration(
              color: selected
                  ? PulseTokens.accentSoft
                  : hover
                      ? PulseTokens.surfaceHover
                      : PulseTokens.surface.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected
                    ? PulseTokens.accent.withValues(alpha: 0.38)
                    : PulseTokens.stroke.withValues(alpha: 0.65),
              ),
              boxShadow: selected ? PulseTokens.elevationSoft : null,
            ),
            child: AnimatedDefaultTextStyle(
              duration: PulseTokens.motionFast,
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    color: selected
                        ? PulseTokens.accent
                        : PulseTokens.textSecondary,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 12.5,
                  ),
              child: Text(widget.label),
            ),
          ),
        ),
      ),
    );
  }
}

/// What the toolbar needs for the log (channel) filter and favorites
/// (ADR-016).
class ChannelFilterOptions {
  const ChannelFilterOptions({
    required this.channels,
    required this.favorites,
    required this.onChannel,
  });

  /// Favorites first, then the other logs present in the Timeline.
  final List<String> channels;
  final List<String> favorites;

  /// Empty string shows every log merged.
  final ValueChanged<String> onChannel;
}

/// "1 hidden event", "12 hidden events".
String hiddenCountLabel(int count) =>
    count == 1 ? '1 hidden event' : '$count hidden events';
