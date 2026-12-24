import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../l10n/l10n.dart';
import '../health_view_models.dart';
import '../resource_usage.dart';
import 'process_app_icon.dart';
import 'process_inventory/process_inventory_store.dart';
import 'resource_chart.dart';

/// *All apps and services* (ADR-018 B3): everything that runs with its use of
/// the five resources. By name the list keeps the Apps, Background and Windows
/// sections; ordered by a resource it is one list, the heaviest first. A bar
/// marks every value that is a noticeable share of the resource.
class AllAppsTable extends StatefulWidget {
  const AllAppsTable({
    super.key,
    required this.readings,
    required this.apps,
    required this.selectedPid,
    required this.onSelect,
  });

  final List<ResourceReading> readings;

  /// Null until PulseService has sent the first list of processes.
  final List<RunningApp>? apps;
  final int? selectedPid;
  final ValueChanged<int> onSelect;

  @override
  State<AllAppsTable> createState() => _AllAppsTableState();
}

/// Widths shared by the header and the rows.
abstract final class _Columns {
  static const double padX = 32;
  static const double value = 124;
  static const double valueNarrow = 100;
  static const double expander = 28;

  static double valueWidth(double tableWidth) =>
      tableWidth >= 1100 ? value : valueNarrow;
}

class _AllAppsTableState extends State<AllAppsTable> {
  static const double _rowHeight = 42;
  static const double _sectionHeight = 34;

  final Set<String> _expanded = {};

  /// Null orders by name.
  HealthPanelKind? _orderedBy;

  List<_Row> _rows(PulseLocalizations texts, List<RunningApp> apps) {
    final sections = [
      (texts.processesApps, ProcessCategory.application),
      (texts.processesBackgroundShort, ProcessCategory.background),
      (texts.processesWindowsShort, ProcessCategory.windows),
    ];
    Iterable<_Row> withMembers(Iterable<RunningApp> list) sync* {
      for (final app in list) {
        yield _Row.app(app);
        if (_expanded.contains(app.id)) {
          yield* app.members.map(_Row.process);
        }
      }
    }

    final orderedBy = _orderedBy;
    if (orderedBy != null) {
      final users = AppUsage.ranked(apps, orderedBy);
      final idle = apps.where((app) => (app.shares[orderedBy] ?? 0) <= 0);
      return withMembers(users.followedBy(idle)).toList();
    }
    final rows = <_Row>[];
    for (final (name, category) in sections) {
      final section = apps.where((app) => app.group.category == category);
      if (section.isEmpty) continue;
      rows
        ..add(_Row.section('$name (${section.length})'))
        ..addAll(withMembers(section));
    }
    return rows;
  }

  void _toggle(String id) => setState(() {
        if (!_expanded.remove(id)) _expanded.add(id);
      });

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final apps = widget.apps;
    if (apps == null) {
      return Center(
        child: Text(
          texts.appsWaiting,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }
    final rows = _rows(texts, apps);
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final valueWidth = _Columns.valueWidth(constraints.maxWidth);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              readings: widget.readings,
              valueWidth: valueWidth,
              orderedBy: _orderedBy,
              onOrder: (kind) => setState(() => _orderedBy = kind),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: rows.length,
                itemExtentBuilder: (index, _) => index >= rows.length
                    ? null
                    : scaler.scale(
                        rows[index].section != null
                            ? _sectionHeight
                            : _rowHeight,
                      ),
                itemBuilder: (context, index) =>
                    _buildRow(context, rows[index], valueWidth),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildRow(BuildContext context, _Row row, double valueWidth) {
    final texts = context.l10n;
    if (row.section case final section?) {
      return Container(
        color: PulseTokens.surface,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: _Columns.padX),
        child: Semantics(
          header: true,
          child: Text(section, style: Theme.of(context).textTheme.titleSmall),
        ),
      );
    }
    if (row.process case final process?) {
      final entry = process.entry;
      return _UsageRow(
        name: texts.processWithId(entry.name, '${entry.pid}'),
        isMember: true,
        iconName: entry.name,
        iconPath: entry.path,
        iconPid: entry.pid,
        shares: process.shares,
        readings: widget.readings,
        valueWidth: valueWidth,
        selected: entry.pid == widget.selectedPid,
        onPressed: () => widget.onSelect(entry.pid),
      );
    }
    final app = row.app!;
    final group = app.group;
    final expanded = _expanded.contains(app.id);
    return _UsageRow(
      name: app.name,
      fileName: group.iconName,
      count: group.memberCount,
      iconName: group.iconName,
      iconPath: group.iconPath,
      iconPid: group.representativePid,
      shares: app.shares,
      readings: widget.readings,
      valueWidth: valueWidth,
      selected: !expanded && group.memberPids.contains(widget.selectedPid),
      expanded: group.memberCount > 1 ? expanded : null,
      onToggle: () => _toggle(app.id),
      onPressed: () => widget.onSelect(group.representativePid),
    );
  }
}

/// One line of the table: a section, an app or one of its processes.
class _Row {
  const _Row.section(String this.section)
      : app = null,
        process = null;
  const _Row.app(RunningApp this.app)
      : section = null,
        process = null;
  const _Row.process(ProcessUsage this.process)
      : section = null,
        app = null;

  final String? section;
  final RunningApp? app;
  final ProcessUsage? process;
}

class _Header extends StatelessWidget {
  const _Header({
    required this.readings,
    required this.valueWidth,
    required this.orderedBy,
    required this.onOrder,
  });

  final List<ResourceReading> readings;
  final double valueWidth;
  final HealthPanelKind? orderedBy;
  final ValueChanged<HealthPanelKind?> onOrder;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.symmetric(
          horizontal: BorderSide(color: PulseTokens.stroke),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: _Columns.padX - 8),
        child: Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: _HeaderButton(
                  label: texts.columnName,
                  active: orderedBy == null,
                  icon: LucideIcons.arrowUp,
                  onPressed: () => onOrder(null),
                ),
              ),
            ),
            for (final reading in readings)
              SizedBox(
                width: valueWidth,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _HeaderButton(
                    label: reading.kind.titleIn(texts),
                    total: _total(reading),
                    active: orderedBy == reading.kind,
                    icon: LucideIcons.arrowDown,
                    onPressed: () => onOrder(reading.kind),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String? _total(ResourceReading reading) =>
      reading.history.isEmpty ? null : reading.value;
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.label,
    required this.active,
    required this.icon,
    required this.onPressed,
    this.total,
  });

  final String label;

  /// What the whole PC uses now.
  final String? total;
  final bool active;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final color = active ? PulseTokens.textPrimary : PulseTokens.textSecondary;
    final column = total == null ? label : '$label $total';
    return Semantics(
      button: true,
      selected: active,
      label: active
          ? texts.listOrderedByThis(column)
          : texts.listOrderByThis(column),
      onTap: onPressed,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(PulseTokens.radiusSm),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Column(
              crossAxisAlignment: total == null
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (total != null)
                  Text(
                    total!,
                    maxLines: 1,
                    style: textTheme.titleMedium?.copyWith(
                      height: 1.3,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: textTheme.labelLarge?.copyWith(
                        color: color,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                    if (active) ...[
                      const SizedBox(width: 4),
                      Icon(icon, size: PulseTokens.iconSm, color: color),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UsageRow extends StatelessWidget {
  const _UsageRow({
    required this.name,
    required this.iconName,
    required this.iconPath,
    required this.iconPid,
    required this.shares,
    required this.readings,
    required this.valueWidth,
    required this.selected,
    required this.onPressed,
    this.fileName,
    this.count = 1,
    this.isMember = false,
    this.expanded,
    this.onToggle,
  });

  /// From this share of the maximum on, a value gets a bar.
  static const double _noticeableShare = 0.02;
  static const double _iconSize = 20;

  final String name;
  final String? fileName;
  final int count;

  /// A single process below its app.
  final bool isMember;
  final String iconName;
  final String iconPath;
  final int iconPid;
  final ResourceShares shares;
  final List<ResourceReading> readings;
  final double valueWidth;
  final bool selected;
  final VoidCallback onPressed;

  /// Null when there is nothing to expand.
  final bool? expanded;
  final VoidCallback? onToggle;

  String _value(ResourceReading reading) {
    final value = shares[reading.kind];
    return value == null ? kUnavailableDash : reading.format(value);
  }

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final nameStyle = textTheme.bodyMedium?.copyWith(
      color: isMember ? PulseTokens.textSecondary : PulseTokens.textPrimary,
      height: 1.3,
    );
    return Material(
      color: selected ? PulseTokens.surfacePressed : Colors.transparent,
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onPressed,
          hoverColor: PulseTokens.surface,
          focusColor: PulseTokens.surfaceHover,
          child: Padding(
            padding: EdgeInsets.only(
              left: _Columns.padX -
                  (isMember ? 0 : _Columns.expander) +
                  (isMember ? _iconSize + 10 : 0),
              right: _Columns.padX,
            ),
            child: Row(
              children: [
                if (!isMember)
                  SizedBox(
                    width: _Columns.expander,
                    child: expanded == null ? null : _expander(texts),
                  ),
                ProcessAppIcon(
                  path: iconPath,
                  name: iconName,
                  pid: iconPid,
                  size: _iconSize,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        flex: 3,
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: nameStyle,
                        ),
                      ),
                      if (count > 1) ...[
                        const SizedBox(width: 8),
                        _CountPill(count: count),
                      ],
                      if (fileName != null) ...[
                        const SizedBox(width: 10),
                        Flexible(
                          flex: 2,
                          child: Text(
                            fileName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                for (final reading in readings)
                  SizedBox(width: valueWidth, child: _cell(context, reading)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _expander(PulseLocalizations texts) => IconButton(
        tooltip: expanded! ? texts.processesHide : texts.processesShow,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        visualDensity: VisualDensity.compact,
        iconSize: PulseTokens.iconMd,
        onPressed: onToggle,
        icon: Icon(
          expanded! ? LucideIcons.chevronDown : LucideIcons.chevronRight,
          color: PulseTokens.textTertiary,
        ),
      );

  Widget _cell(BuildContext context, ResourceReading reading) {
    final value = shares[reading.kind];
    final share = (value ?? 0) / reading.maximum.value;
    final noticeable = share >= _noticeableShare;
    return Padding(
      padding: const EdgeInsets.only(left: 12),
      child: Stack(
        alignment: Alignment.centerRight,
        fit: StackFit.expand,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              _value(reading),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                height: 1.2,
                color: noticeable
                    ? PulseTokens.textPrimary
                    : PulseTokens.textTertiary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (noticeable)
            Positioned(
              left: 0,
              right: 0,
              bottom: 4,
              child: ResourceBar(
                share: share,
                color: resourceColor(reading.kind),
                height: 3,
                showTrack: false,
                alignment: Alignment.centerRight,
              ),
            ),
        ],
      ),
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    return Semantics(
      label: texts.processesCount(count),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: PulseTokens.surfaceHover,
          borderRadius: BorderRadius.circular(PulseTokens.radiusPill),
        ),
        child: Text(
          '$count',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(height: 1.2),
        ),
      ),
    );
  }
}
