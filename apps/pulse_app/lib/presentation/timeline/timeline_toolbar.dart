import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/pulse_theme.dart';
import '../../features/channels/channel_display.dart';
import '../../features/timeline/timeline_query.dart';
import '../../l10n/l10n.dart';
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

  static String _severityLabel(PulseLocalizations texts, TimelineSeverityFilter v) =>
      switch (v) {
        TimelineSeverityFilter.all => texts.severityAll,
        TimelineSeverityFilter.errors => texts.severityErrors,
        TimelineSeverityFilter.warnings => texts.severityWarnings,
        TimelineSeverityFilter.info => texts.levelInfo,
      };

  static String _sourceLabel(PulseLocalizations texts, TimelineSourceFilter v) =>
      switch (v) {
        TimelineSourceFilter.all => texts.sourceAll,
        TimelineSourceFilter.system => texts.sourceSystem,
        TimelineSourceFilter.application => texts.sourceApplication,
        TimelineSourceFilter.security => texts.sourceSecurity,
        TimelineSourceFilter.other => texts.sourceOther,
      };

  static String _channelLabel(PulseLocalizations texts, String channel) =>
      channel.trim().isEmpty ? texts.logsAll : shortChannelLabel(channel);

  static String _categoryLabel(PulseLocalizations texts, TimelineCategoryFilter v) =>
      switch (v) {
        TimelineCategoryFilter.all => texts.categoryAll,
        TimelineCategoryFilter.crash => texts.categoryCrash,
        TimelineCategoryFilter.service => texts.categoryService,
        TimelineCategoryFilter.power => texts.categoryPower,
        TimelineCategoryFilter.update => texts.categoryUpdate,
        TimelineCategoryFilter.device => texts.categoryDevice,
        TimelineCategoryFilter.boot => texts.categoryBoot,
        TimelineCategoryFilter.security => texts.categorySecurity,
        TimelineCategoryFilter.storage => texts.categoryStorage,
      };

  static String _dateLabel(PulseLocalizations texts, TimelineDateRangeFilter v) =>
      switch (v) {
        TimelineDateRangeFilter.all => texts.dateAll,
        TimelineDateRangeFilter.last15Minutes => texts.dateMinutes(15),
        TimelineDateRangeFilter.lastHour => texts.spanHours(1),
        TimelineDateRangeFilter.last24Hours => texts.spanHours(24),
        TimelineDateRangeFilter.last7Days => texts.dateDays(7),
        TimelineDateRangeFilter.custom => texts.dateCustom,
      };

  /// Button and chip text: the picked range when a custom range is set.
  String _dateRangeLabel(PulseLocalizations texts) {
    final from = query.customFromUnixMs;
    final to = query.customToUnixMs;
    if (query.dateRange != TimelineDateRangeFilter.custom ||
        from == null ||
        to == null) {
      return _dateLabel(texts, query.dateRange);
    }
    return formatTimelineCustomRange(
      texts,
      DateTime.fromMillisecondsSinceEpoch(from),
      DateTime.fromMillisecondsSinceEpoch(to),
    );
  }

  List<_ActiveFilterChip> _activeChips(PulseLocalizations texts) {
    final chips = <_ActiveFilterChip>[];
    if (query.severity != TimelineSeverityFilter.all) {
      chips.add(_ActiveFilterChip(
        label: _severityLabel(texts, query.severity),
        onRemove: () => onSeverity(TimelineSeverityFilter.all),
      ));
    }
    if (query.source != TimelineSourceFilter.all) {
      chips.add(_ActiveFilterChip(
        label: _sourceLabel(texts, query.source),
        onRemove: () => onSource(TimelineSourceFilter.all),
      ));
    }
    if (query.channel.trim().isNotEmpty) {
      chips.add(_ActiveFilterChip(
        label: texts.chipLog(shortChannelLabel(query.channel)),
        onRemove: () => channelFilter.onChannel(''),
      ));
    }
    if (query.category != TimelineCategoryFilter.all) {
      chips.add(_ActiveFilterChip(
        label: _categoryLabel(texts, query.category),
        onRemove: () => onCategory(TimelineCategoryFilter.all),
      ));
    }
    if (query.dateRange != TimelineDateRangeFilter.all) {
      chips.add(_ActiveFilterChip(
        label: _dateRangeLabel(texts),
        onRemove: () => onDateRange(TimelineDateRangeFilter.all),
      ));
    }
    final provider = query.providerContains.trim();
    if (provider.isNotEmpty) {
      chips.add(_ActiveFilterChip(
        label: texts.chipProvider(provider),
        onRemove: () {
          providerFilterController.clear();
          onProviderFilter('');
        },
      ));
    }
    final eventId = query.eventIdEquals.trim();
    if (eventId.isNotEmpty) {
      chips.add(_ActiveFilterChip(
        label: texts.chipEventId(eventId),
        onRemove: () {
          eventIdFilterController.clear();
          onEventIdFilter('');
        },
      ));
    }
    final process = query.processContains.trim();
    if (process.isNotEmpty) {
      chips.add(_ActiveFilterChip(
        label: texts.chipProcess(process),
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
    final texts = context.l10n;
    final chips = _activeChips(texts);
    final advancedCount = [
      query.providerContains,
      query.eventIdEquals,
      query.processContains,
    ].where((filter) => filter.trim().isNotEmpty).length;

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
                      label: _severityLabel(texts, query.severity),
                      value: query.severity,
                      items: TimelineSeverityFilter.values,
                      itemLabel: (v) => _severityLabel(texts, v),
                      onSelected: onSeverity,
                    ),
                    const SizedBox(width: 8),
                    _FilterDropdown<TimelineSourceFilter>(
                      label: _sourceLabel(texts, query.source),
                      value: query.source,
                      items: TimelineSourceFilter.values,
                      itemLabel: (v) => _sourceLabel(texts, v),
                      onSelected: onSource,
                    ),
                    const SizedBox(width: 8),
                    _FilterDropdown<String>(
                      label: _channelLabel(texts, query.channel),
                      value: query.channel,
                      items: ['', ...channelFilter.channels],
                      itemLabel: (v) => _channelLabel(texts, v),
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
                      label: _categoryLabel(texts, query.category),
                      value: query.category,
                      items: TimelineCategoryFilter.values,
                      itemLabel: (v) => _categoryLabel(texts, v),
                      onSelected: onCategory,
                    ),
                    if (showDateRange) ...[
                      const SizedBox(width: 8),
                      _FilterDropdown<TimelineDateRangeFilter>(
                        label: _dateRangeLabel(texts),
                        value: query.dateRange,
                        items: TimelineDateRangeFilter.values,
                        itemLabel: (v) => _dateLabel(texts, v),
                        onSelected: onDateRange,
                      ),
                    ],
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: switch (advancedCount) {
                        _ when advancedOpen => texts.filtersAdvancedHide,
                        0 => texts.filtersAdvanced,
                        final count => texts.filtersAdvancedCount(count),
                      },
                      selected: advancedOpen || advancedCount > 0,
                      onTap: onToggleAdvanced,
                    ),
                    if (hiddenCount > 0) ...[
                      const SizedBox(width: 8),
                      Tooltip(
                        message: showHiddenTypes
                            ? texts.hiddenHideAgain
                            : texts.hiddenChipNote,
                        child: _FilterChip(
                          label: showHiddenTypes
                              ? texts.hiddenShowingChip(hiddenCount)
                              : texts.hiddenCount(hiddenCount),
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
                tooltip: texts.filtersClear,
                onPressed: onClearFilters,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                icon: const Icon(LucideIcons.filterX, size: 16),
              ),
              IconButton(
                tooltip: texts.saveSearchTitle,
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

    final texts = context.l10n;
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: TextField(
            controller: providerController,
            decoration: deco(texts.fieldProvider, texts.fieldProviderExample),
            onChanged: onProvider,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: eventIdController,
            decoration: deco(texts.fieldEventId, '41'),
            keyboardType: TextInputType.number,
            onChanged: onEventId,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: TextField(
            controller: processController,
            decoration: deco(texts.fieldProcess, 'explorer.exe'),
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
