import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../presentation/health/health_view_models.dart';
import '../../../presentation/health/resource_usage.dart';
import '../../../presentation/health/widgets/process_app_icon.dart';
import '../../../presentation/health/widgets/resource_chart.dart';
import '../../../presentation/utils/pulse_formatters.dart';
import '../metric_history_view.dart';
import '../recorded_readings.dart';
import 'history_chart.dart';

/// What the PC did around a picked minute (ADR-018 B3): one row per resource
/// with its value, half an hour before and after on a fixed scale, and the app
/// that used most of it. One line marks the minute through all rows; the open
/// row is larger and lists more apps.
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

  static const double _numberWidth = 262;
  static const double _appsWidth = 330;
  static const double _axisHeight = 34;
  static const double _rowHeight = 87;

  /// In a low window the closed rows give some of their height to the open
  /// one, which needs room for its value and three apps.
  static const double _rowMinHeight = 72;
  static const double _openRowMinHeight = 190;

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
    final textScale =
        math.max(1.0, MediaQuery.textScalerOf(context).scale(1));
    final openMinHeight = _openRowMinHeight * textScale;
    final closedRows = kChartedResources.length - 1;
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
                  _TimeAxis(pickedUnixMs: pickedUnixMs),
                  for (final reading in recordedReadings(history, pickedUnixMs))
                    SizedBox(
                      height: reading.kind == open ? openHeight : rowHeight,
                      child: _MomentRow(
                        // Another moment starts with the short list again.
                        key: ValueKey((reading.kind, pickedUnixMs)),
                        reading: reading,
                        history: history,
                        fromUnixMs: middle - sideMinutes * kMsPerMinute,
                        toUnixMs: middle + sideMinutes * kMsPerMinute,
                        apps: apps,
                        waitingNote: waitingNote,
                        isOpen: reading.kind == open,
                        onOpen: () => onOpen(reading.kind),
                      ),
                    ),
                ],
              ),
              Positioned(
                left: _numberWidth,
                right: _appsWidth,
                top: _axisHeight - 8,
                bottom: 0,
                child: IgnorePointer(
                  child: Center(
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

/// Every ten minutes around the picked one, which stands out.
class _TimeAxis extends StatelessWidget {
  const _TimeAxis({required this.pickedUnixMs});

  static const int _stepMinutes = 10;
  static const double _labelWidth = 60;

  final int pickedUnixMs;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      fontSize: 13,
      height: 1.2,
      color: PulseTokens.textTertiary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    const side = MomentRows.sideMinutes;
    return SizedBox(
      height: MomentRows._axisHeight,
      child: Padding(
        padding: const EdgeInsets.only(
          left: MomentRows._numberWidth,
          right: MomentRows._appsWidth,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) => Stack(
            children: [
              for (var m = -side; m <= side; m += _stepMinutes)
                Positioned(
                  // The first and last label stay inside the chart.
                  left: ((m + side) / (2 * side) * constraints.maxWidth -
                          _labelWidth / 2)
                      .clamp(0, constraints.maxWidth - _labelWidth),
                  width: _labelWidth,
                  top: 0,
                  bottom: 0,
                  child: Center(child: m == 0 ? _picked(style) : _tick(m, style)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _clock(int minutes) => PulseFormatters.clockTime(
        DateTime.fromMillisecondsSinceEpoch(
          pickedUnixMs + minutes * kMsPerMinute,
        ),
      );

  Widget _tick(int minutes, TextStyle? style) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(_clock(minutes), style: style),
      );

  Widget _picked(TextStyle? style) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(
            color: PulseTokens.accent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            _clock(0),
            style: style?.copyWith(
              color: PulseTokens.onAccent,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
}

class _MomentRow extends StatefulWidget {
  const _MomentRow({
    super.key,
    required this.reading,
    required this.history,
    required this.fromUnixMs,
    required this.toUnixMs,
    required this.apps,
    required this.waitingNote,
    required this.isOpen,
    required this.onOpen,
  });

  final ResourceReading reading;
  final MetricHistory history;
  final int fromUnixMs;
  final int toUnixMs;
  final List<AppUsage>? apps;
  final String waitingNote;
  final bool isOpen;
  final VoidCallback onOpen;

  @override
  State<_MomentRow> createState() => _MomentRowState();
}

class _MomentRowState extends State<_MomentRow> {
  /// Apps an open row starts with.
  static const int _firstApps = 3;

  bool _showsAll = false;

  @override
  void didUpdateWidget(_MomentRow old) {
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
          width: MomentRows._numberWidth,
          child: MergeSemantics(
            child: _Value(reading: reading, isOpen: isOpen),
          ),
        ),
        Expanded(
          child: HistoryChart(
            history: widget.history,
            fromUnixMs: widget.fromUnixMs,
            toUnixMs: widget.toUnixMs,
            resource: reading.kind,
            style: HistoryChartStyle.row,
            background: isOpen ? PulseTokens.surface : null,
          ),
        ),
        SizedBox(
          width: MomentRows._appsWidth,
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
    return Semantics(
      button: true,
      expanded: false,
      label: [
        '${reading.kind.title}: ${reading.number} ${reading.unitAndMaximum}',
        if (users != null && users.isNotEmpty)
          'Most used by ${users.first.name}, '
              '${reading.format(users.first.shares[reading.kind]!)}',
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
    if (users == null) return _note(widget.waitingNote);
    if (users.isEmpty) return _note('No app was using it.');
    final rest = users.length - _firstApps;
    final more = rest <= 0
        ? null
        : TextButton(
            onPressed: () => setState(() => _showsAll = !_showsAll),
            style: TextButton.styleFrom(
              foregroundColor: PulseTokens.accent,
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 28),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              alignment: Alignment.centerLeft,
            ),
            child: Text(_showsAll ? 'Show fewer' : 'Show $rest more'),
          );
    final shown = _showsAll ? users : users.take(_firstApps).toList();
    return Center(
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 14),
        itemCount: shown.length + (more == null ? 0 : 1),
        separatorBuilder: (_, _) => const SizedBox(height: 13),
        itemBuilder: (context, i) => i == shown.length
            ? Align(alignment: Alignment.centerLeft, child: more)
            : _AppUse(
                app: shown[i],
                reading: widget.reading,
                strong: i == 0,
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

/// Name and value of a resource in the picked minute.
class _Value extends StatelessWidget {
  const _Value({required this.reading, required this.isOpen});

  static const double _dotSize = 9;
  static const double _size = 33;
  static const double _openSize = 62;

  final ResourceReading reading;
  final bool isOpen;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final size = isOpen ? _openSize : _size;
    return Padding(
      padding: const EdgeInsets.only(left: PulseTokens.pagePadX, right: 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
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
                  reading.kind.title,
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
                  reading.number,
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
              ),
            ),
        ],
      ),
    );
  }
}

/// An app, what it used, and the share of the maximum that is.
class _AppUse extends StatelessWidget {
  const _AppUse({
    required this.app,
    required this.reading,
    this.strong = false,
  });

  static const double _iconSize = 18;
  static const double _barHeight = 7;

  final AppUsage app;
  final ResourceReading reading;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final used = app.shares[reading.kind]!;
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontSize: 14.5,
      height: 1.3,
      color: app.isRest ? PulseTokens.textSecondary : PulseTokens.textPrimary,
      fontWeight: strong ? FontWeight.w600 : null,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return MergeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (!app.isRest) ...[
                ExcludeSemantics(
                  child: ProcessAppIcon(
                    // Another app gets a new icon at once.
                    key: ValueKey(app.id),
                    path: '',
                    name: app.id,
                    size: _iconSize,
                  ),
                ),
                const SizedBox(width: 9),
              ],
              Expanded(
                child: Tooltip(
                  message: app.name,
                  waitDuration: const Duration(milliseconds: 600),
                  excludeFromSemantics: true,
                  child: Text(
                    app.name,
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
          const SizedBox(height: 6),
          ResourceBar(
            share: used / reading.maximum.value,
            color: resourceColor(reading.kind),
            height: _barHeight,
          ),
        ],
      ),
    );
  }
}
