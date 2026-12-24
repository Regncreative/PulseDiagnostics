import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../l10n/l10n.dart';
import '../../components/pulse_link.dart';
import '../health_view_models.dart';
import '../resource_usage.dart';
import 'process_app_icon.dart';
import 'resource_chart.dart';

/// A time above the charts of [ResourceRows].
class RowTick {
  const RowTick(this.at, this.label, {this.isMarked = false});

  /// 0 at the left end of the charts, 1 at the right.
  final double at;
  final String label;

  /// Stands out, with a line down through all rows.
  final bool isMarked;
}

/// The five resources of System Health (ADR-018 B3), one row each: the value,
/// a chart on a fixed scale and the app that uses most of it. One line marks
/// the time the values belong to. The open row is larger and lists more apps.
///
/// Now and a picked moment both look like this; they differ in [ticks] and
/// [chart].
class ResourceRows extends StatelessWidget {
  const ResourceRows({
    super.key,
    required this.readings,
    required this.ticks,
    required this.chart,
    required this.apps,
    required this.waitingNote,
    required this.nobodyNote,
    required this.open,
    required this.onOpen,
    this.shownTime,
    this.onOpenDetails,
    this.onOpenApp,
  });

  static const double _numberWidth = 262;
  static const double _appsWidth = 330;
  static const double _axisHeight = 34;
  static const double _lineTop = _axisHeight - 8;
  static const double _rowHeight = 87;

  /// In a low window the closed rows give some of their height to the open
  /// one, which needs room for its value and three apps.
  static const double _rowMinHeight = 72;
  static const double _openRowMinHeight = 190;

  final List<ResourceReading> readings;
  final List<RowTick> ticks;
  final Widget Function(ResourceReading reading, bool isOpen) chart;

  /// Null while they load or when nothing was recorded; [waitingNote] says
  /// which.
  final List<AppUsage>? apps;
  final String waitingNote;

  /// Shown when no app uses the resource of the open row.
  final String nobodyNote;
  final HealthPanelKind open;
  final ValueChanged<HealthPanelKind> onOpen;

  /// Another time starts with the short list of apps again.
  final Object? shownTime;

  /// Leads from the open row to everything known about its resource.
  final ValueChanged<HealthPanelKind>? onOpenDetails;
  final ValueChanged<AppUsage>? onOpenApp;

  @override
  Widget build(BuildContext context) {
    final textScale =
        math.max(1.0, MediaQuery.textScalerOf(context).scale(1));
    final openMinHeight = _openRowMinHeight * textScale;
    final closedRows = readings.length - 1;
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight - _axisHeight;
        final rowHeight = ((height - openMinHeight) / closedRows)
            .clamp(_rowMinHeight * textScale, _rowHeight * textScale);
        final openHeight =
            math.max(height - closedRows * rowHeight, openMinHeight);
        return SingleChildScrollView(
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TimeAxis(ticks: ticks),
                  for (final reading in readings)
                    SizedBox(
                      height: reading.kind == open ? openHeight : rowHeight,
                      child: _ResourceRow(
                        key: ValueKey((reading.kind, shownTime)),
                        reading: reading,
                        chart: chart(reading, reading.kind == open),
                        apps: apps,
                        waitingNote: waitingNote,
                        nobodyNote: nobodyNote,
                        isOpen: reading.kind == open,
                        onOpen: () => onOpen(reading.kind),
                        onOpenDetails: switch (onOpenDetails) {
                          final openDetails? => () => openDetails(reading.kind),
                          null => null,
                        },
                        onOpenApp: onOpenApp,
                      ),
                    ),
                ],
              ),
              for (final tick in ticks)
                if (tick.isMarked)
                  Positioned(
                    left: _numberWidth,
                    right: _appsWidth,
                    top: _lineTop,
                    bottom: 0,
                    child: IgnorePointer(
                      child: Align(
                        alignment: Alignment(tick.at * 2 - 1, 0),
                        child: Container(width: 2, color: PulseTokens.accent),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _TimeAxis extends StatelessWidget {
  const _TimeAxis({required this.ticks});

  /// Of the space between two ticks, so that the outer ones, which stay
  /// inside the chart, never touch their neighbors.
  static const double _labelShare = 0.6;

  final List<RowTick> ticks;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      fontSize: 13,
      height: 1.2,
      color: PulseTokens.textTertiary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return SizedBox(
      height: ResourceRows._axisHeight,
      child: Padding(
        padding: const EdgeInsets.only(
          left: ResourceRows._numberWidth,
          right: ResourceRows._appsWidth,
        ),
        child: Stack(
          children: [
            for (final tick in ticks)
              Positioned.fill(
                child: CustomSingleChildLayout(
                  delegate: _TickLayout(
                    tick.at,
                    _labelShare / math.max(ticks.length - 1, 1),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: tick.isMarked
                        ? _marked(tick.label, style)
                        : Text(tick.label, style: style),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _marked(String label, TextStyle? style) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: PulseTokens.accent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: style?.copyWith(
            color: PulseTokens.onAccent,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}

/// Centers a label on its time, but keeps it inside the axis.
class _TickLayout extends SingleChildLayoutDelegate {
  const _TickLayout(this.at, this.maxShare);

  final double at;
  final double maxShare;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: constraints.maxWidth * maxShare,
        maxHeight: constraints.maxHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
        (at * size.width - childSize.width / 2)
            .clamp(0, size.width - childSize.width),
        (size.height - childSize.height) / 2,
      );

  @override
  bool shouldRelayout(_TickLayout old) =>
      old.at != at || old.maxShare != maxShare;
}

class _ResourceRow extends StatefulWidget {
  const _ResourceRow({
    super.key,
    required this.reading,
    required this.chart,
    required this.apps,
    required this.waitingNote,
    required this.nobodyNote,
    required this.isOpen,
    required this.onOpen,
    required this.onOpenDetails,
    required this.onOpenApp,
  });

  final ResourceReading reading;
  final Widget chart;
  final List<AppUsage>? apps;
  final String waitingNote;
  final String nobodyNote;
  final bool isOpen;
  final VoidCallback onOpen;
  final VoidCallback? onOpenDetails;
  final ValueChanged<AppUsage>? onOpenApp;

  @override
  State<_ResourceRow> createState() => _ResourceRowState();
}

class _ResourceRowState extends State<_ResourceRow> {
  /// Apps an open row starts with at least; a higher one shows what fits.
  static const int _fewestApps = 3;
  static const double _appGap = 13;
  static const double _listPadding = 14;

  bool _showsAll = false;

  @override
  void didUpdateWidget(_ResourceRow old) {
    super.didUpdateWidget(old);
    if (!widget.isOpen) _showsAll = false;
  }

  @override
  Widget build(BuildContext context) {
    final reading = widget.reading;
    final isOpen = widget.isOpen;
    final users = switch (widget.apps) {
      null => null,
      final apps => AppUsage.ranked(apps, reading.kind),
    };
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: ResourceRows._numberWidth,
          child: _Value(
            reading: reading,
            isOpen: isOpen,
            onOpenDetails: widget.onOpenDetails,
          ),
        ),
        Expanded(child: widget.chart),
        SizedBox(
          width: ResourceRows._appsWidth,
          child: Padding(
            padding: const EdgeInsets.only(
              left: 28,
              right: PulseTokens.pagePadX,
            ),
            child: isOpen ? _openApps(users) : _topApp(users),
          ),
        ),
      ],
    );
    final material = Material(
      color: isOpen ? PulseTokens.surface : Colors.transparent,
      shape: Border(top: BorderSide(color: PulseTokens.stroke)),
      child: isOpen
          ? row
          : InkWell(
              onTap: widget.onOpen,
              hoverColor: PulseTokens.surface.withValues(alpha: 0.6),
              focusColor: PulseTokens.surfaceHover,
              child: row,
            ),
    );
    if (isOpen) return material;
    final texts = context.l10n;
    return Semantics(
      button: true,
      expanded: false,
      label: [
        '${reading.kind.titleIn(texts)}: ${reading.sign}${reading.number} '
            '${reading.unitAndMaximum}',
        if (users != null && users.isNotEmpty)
          texts.momentMostUsedBy(
            users.first.nameIn(texts),
            reading.format(users.first.shares[reading.kind]!),
          ),
      ].join('. '),
      onTap: widget.onOpen,
      excludeSemantics: true,
      child: material,
    );
  }

  Widget _topApp(List<AppUsage>? users) => Center(
        child: users == null || users.isEmpty
            ? const SizedBox.shrink()
            : _AppUse(app: users.first, reading: widget.reading),
      );

  Widget _openApps(List<AppUsage>? users) {
    final texts = context.l10n;
    if (users == null) return _note(widget.waitingNote);
    if (users.isEmpty) {
      return _note(
        widget.reading.number == kUnavailableDash
            ? texts.appsNoValues
            : widget.nobodyNote,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) =>
          _appList(users, _appsThatFit(context, constraints.maxHeight)),
    );
  }

  int _appsThatFit(BuildContext context, double height) {
    final room = height - 2 * _listPadding - PulseLink.minHeight;
    final appHeight = _AppUse.heightOf(context) + _appGap;
    return math.max(room ~/ appHeight, _fewestApps);
  }

  Widget _appList(List<AppUsage> users, int fitting) {
    final rest = users.length - fitting;
    final more = rest <= 0
        ? null
        : PulseLink(
            label: _showsAll
                ? context.l10n.momentShowFewer
                : context.l10n.momentShowMore(rest),
            onPressed: () => setState(() => _showsAll = !_showsAll),
          );
    final shown = _showsAll ? users : users.take(fitting).toList();
    return Center(
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: _listPadding),
        itemCount: shown.length + (more == null ? 0 : 1),
        separatorBuilder: (_, _) => const SizedBox(height: _appGap),
        itemBuilder: (context, i) => i == shown.length
            ? Align(alignment: Alignment.centerLeft, child: more)
            : _AppUse(
                app: shown[i],
                reading: widget.reading,
                strong: i == 0,
                onOpen: switch (widget.onOpenApp) {
                  final openApp? => () => openApp(shown[i]),
                  null => null,
                },
              ),
      ),
    );
  }

  Widget _note(String text) => Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: PulseTokens.textTertiary),
        ),
      );
}

/// Name and value of a resource.
class _Value extends StatelessWidget {
  const _Value({
    required this.reading,
    required this.isOpen,
    required this.onOpenDetails,
  });

  static const double _dotSize = 9;
  static const double _size = 33;
  static const double _openSize = 62;

  final ResourceReading reading;
  final bool isOpen;
  final VoidCallback? onOpenDetails;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: PulseTokens.pagePadX, right: 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MergeSemantics(child: _words(context)),
            if (isOpen && onOpenDetails != null)
              PulseLink(
                label: context.l10n.appsAllDetails,
                onPressed: onOpenDetails,
              ),
          ],
        ),
      );

  Widget _words(BuildContext context) {
    final texts = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final size = isOpen ? _openSize : _size;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: _dotSize,
              height: _dotSize,
              decoration: BoxDecoration(
                color: resourceColor(reading.kind),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                reading.kind.titleIn(texts),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodyMedium?.copyWith(
                  height: 1.3,
                  color: isOpen
                      ? PulseTokens.textPrimary
                      : PulseTokens.textSecondary,
                  fontWeight: isOpen ? FontWeight.w600 : null,
                ),
              ),
            ),
          ],
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${reading.sign}${reading.number}',
                style: textTheme.headlineMedium?.copyWith(
                  fontSize: size,
                  height: 1.14,
                  letterSpacing: size * -0.045,
                  fontWeight: FontWeight.w400,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 7),
              Text(
                reading.unitAndMaximum,
                style: textTheme.bodyLarge?.copyWith(
                  fontSize: isOpen ? 18 : 15,
                  color: PulseTokens.textTertiary,
                ),
              ),
            ],
          ),
        ),
        if (isOpen && reading.detail.isNotEmpty)
          Text(
            reading.detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodyMedium?.copyWith(
              fontSize: 13.5,
              color: PulseTokens.textTertiary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );
  }
}

/// An app, what it uses, and the share of the maximum that is.
class _AppUse extends StatelessWidget {
  const _AppUse({
    required this.app,
    required this.reading,
    this.strong = false,
    this.onOpen,
  });

  static const double _iconSize = 18;
  static const double _fontSize = 14.5;
  static const double _lineHeight = 1.3;
  static const double _barGap = 6;
  static const double _barHeight = 7;

  final AppUsage app;
  final ResourceReading reading;
  final bool strong;
  final VoidCallback? onOpen;

  static double heightOf(BuildContext context) =>
      math.max(
        _iconSize,
        MediaQuery.textScalerOf(context).scale(_fontSize) * _lineHeight,
      ) +
      _barGap +
      _barHeight;

  @override
  Widget build(BuildContext context) {
    final used = app.shares[reading.kind]!;
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontSize: _fontSize,
      height: _lineHeight,
      color: app.isRest ? PulseTokens.textSecondary : PulseTokens.textPrimary,
      fontWeight: strong ? FontWeight.w600 : null,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (!app.isRest) ...[
              ExcludeSemantics(child: _icon()),
              const SizedBox(width: 9),
            ],
            Expanded(
              child: Tooltip(
                message: app.nameIn(context.l10n),
                waitDuration: const Duration(milliseconds: 600),
                excludeFromSemantics: true,
                child: Text(
                  app.nameIn(context.l10n),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              reading.format(used),
              style: strong
                  ? style
                  : style?.copyWith(color: PulseTokens.textSecondary),
            ),
          ],
        ),
        const SizedBox(height: _barGap),
        ResourceBar(
          share: used / reading.maximum.value,
          color: resourceColor(reading.kind),
          height: _barHeight,
        ),
      ],
    );
    return MergeSemantics(
      child: onOpen == null
          ? content
          : Semantics(
              button: true,
              child: InkWell(
                onTap: onOpen,
                hoverColor: PulseTokens.surfaceHover,
                focusColor: PulseTokens.surfaceHover,
                borderRadius: BorderRadius.circular(PulseTokens.radiusSm),
                child: content,
              ),
            ),
    );
  }

  /// A running app knows where its file is; a recorded one only its name.
  Widget _icon() {
    final group = switch (app) {
      RunningApp(:final group) => group,
      _ => null,
    };
    return ProcessAppIcon(
      // Another app gets a new icon at once.
      key: ValueKey(app.id),
      path: group?.iconPath ?? '',
      name: group?.iconName ?? app.id,
      pid: group?.representativePid ?? 0,
      size: _iconSize,
    );
  }
}
