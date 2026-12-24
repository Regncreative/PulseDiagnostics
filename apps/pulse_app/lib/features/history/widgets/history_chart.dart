import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../l10n/l10n.dart';
import '../../../presentation/components/safe_hover.dart';
import '../../../presentation/health/health_view_models.dart';
import '../../../presentation/health/resource_usage.dart';
import '../../../presentation/utils/pulse_formatters.dart';
import '../../timeline/timeline_display.dart';
import '../../explanations/explanation_translations.dart';
import '../metric_history_view.dart';
import '../time_axis.dart';

/// What a [HistoryChart] shows besides the recorded resource.
class HistoryChartStyle {
  const HistoryChartStyle({
    this.otherResources = false,
    this.grid = false,
    this.maximumLabel = false,
    this.axis = true,
    this.gaps = true,
    this.pickedTime = false,
    this.markHeight = 22,
    this.tickSpacing = 110,
  });

  /// The big chart of the Timeline.
  static const big = HistoryChartStyle(
    otherResources: true,
    grid: true,
    maximumLabel: true,
    pickedTime: true,
    markHeight: 26,
  );

  /// The time bar.
  static const strip = HistoryChartStyle();

  /// One of the resources around a picked moment.
  static const row = HistoryChartStyle(axis: false, markHeight: 14);

  /// One day of the week, small.
  static const day = HistoryChartStyle(axis: false, gaps: false);

  /// One day of the week, opened.
  static const openDay = HistoryChartStyle(maximumLabel: true, gaps: false);

  /// Thin lines for the resources that are not selected.
  final bool otherResources;
  final bool grid;
  final bool maximumLabel;
  final bool axis;

  /// Hatches times without values and says why.
  final bool gaps;

  /// Writes the picked time below its line.
  final bool pickedTime;

  /// Room for the event icons above the chart.
  final double markHeight;
  final double tickSpacing;
}

/// A recorded resource over time on a fixed scale, with the problems Windows
/// logged above it. Pointing reads out a minute; clicking or dragging picks
/// one with [onPick].
class HistoryChart extends StatefulWidget {
  const HistoryChart({
    super.key,
    required this.history,
    required this.fromUnixMs,
    required this.toUnixMs,
    required this.resource,
    this.events = const [],
    this.style = HistoryChartStyle.big,
    this.background,
    this.pickedUnixMs,
    this.window,
    this.onPick,
    this.onOpenEvent,
    this.semanticLabel,
  });

  /// Null while it loads: only the axis is drawn.
  final MetricHistory? history;
  final int fromUnixMs;
  final int toUnixMs;
  final HealthPanelKind resource;

  /// Events to mark, in any order.
  final List<TimelineEvent> events;
  final HistoryChartStyle style;

  /// What the chart stands on; the canvas of the app when null.
  final Color? background;

  /// Start of the picked minute.
  final int? pickedUnixMs;

  /// The part another chart of the page shows.
  final ({int fromUnixMs, int toUnixMs})? window;
  final ValueChanged<int>? onPick;

  /// Called for a click on a marked event.
  final ValueChanged<TimelineEvent>? onOpenEvent;
  final String? semanticLabel;

  @override
  State<HistoryChart> createState() => _HistoryChartState();
}

class _HistoryChartState extends State<HistoryChart> {
  /// Icons closer than this would cover each other.
  static const double _markDistance = 18;

  final ValueNotifier<double?> _pointerX = ValueNotifier(null);
  List<HistoryGap> _gaps = const [];
  List<TimelineEvent> _worstFirst = const [];

  @override
  void initState() {
    super.initState();
    _readHistory();
  }

  @override
  void didUpdateWidget(HistoryChart old) {
    super.didUpdateWidget(old);
    if (old.history != widget.history ||
        old.fromUnixMs != widget.fromUnixMs ||
        old.toUnixMs != widget.toUnixMs ||
        old.events != widget.events) {
      _readHistory();
    }
  }

  void _readHistory() {
    final history = widget.history;
    _gaps = history == null
        ? const []
        : historyGaps(
            history,
            fromUnixMs: widget.fromUnixMs,
            // What is not loaded, such as the future, is no gap.
            toUnixMs: math.min(widget.toUnixMs, history.toUnixMs),
          );
    _worstFirst = [
      for (final event in widget.events)
        if (event.timestampUnixMs >= widget.fromUnixMs &&
            event.timestampUnixMs <= widget.toUnixMs)
          event,
    ]..sort((a, b) {
        final bySeverity =
            severityRank(b.severity).compareTo(severityRank(a.severity));
        return bySeverity != 0
            ? bySeverity
            : b.timestampUnixMs.compareTo(a.timestampUnixMs);
      });
  }

  @override
  void dispose() {
    _pointerX.dispose();
    super.dispose();
  }

  double _xOf(int unixMs, double width) =>
      (unixMs - widget.fromUnixMs) /
      (widget.toUnixMs - widget.fromUnixMs) *
      width;

  /// Of events that are close together only the worst is marked.
  List<({double x, TimelineEvent event})> _marks(double width) {
    final marks = <({double x, TimelineEvent event})>[];
    for (final event in _worstFirst) {
      final x = _xOf(event.timestampUnixMs, width);
      if (marks.any((mark) => (mark.x - x).abs() < _markDistance)) continue;
      marks.add((x: x, event: event));
    }
    return marks;
  }

  void _click(
    double x,
    double width,
    List<({double x, TimelineEvent event})> marks,
  ) {
    final event = _markAt(x, marks);
    final onOpenEvent = widget.onOpenEvent;
    if (event != null && onOpenEvent != null) {
      onOpenEvent(event);
    } else {
      _pick(x, width);
    }
  }

  void _pick(double x, double width) {
    final share = (x / width).clamp(0.0, 1.0);
    widget.onPick!(
      widget.fromUnixMs +
          (share * (widget.toUnixMs - widget.fromUnixMs)).round(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final onPick = widget.onPick;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final marks = _marks(width);
        final chart = RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _HistoryChartPainter(
              widget: widget,
              gaps: _gaps,
              marks: marks,
              pointerX: _pointerX,
              texts: context.l10n,
              explanations: context.explanations,
              colors: _ChartColors.of(
                widget.resource,
                background: widget.background ?? PulseTokens.canvas,
              ),
              textStyle: Theme.of(context).textTheme.labelMedium!,
              textScaler: MediaQuery.textScalerOf(context),
            ),
          ),
        );
        return Semantics(
          label: widget.semanticLabel,
          image: widget.semanticLabel != null,
          excludeSemantics: true,
          child: MouseRegion(
            opaque: false,
            cursor: onPick == null
                ? MouseCursor.defer
                : SystemMouseCursors.click,
            onHover: (event) => _pointerX.value = event.localPosition.dx,
            onExit: (_) => afterNextFrame(() {
              if (mounted) _pointerX.value = null;
            }),
            child: onPick == null
                ? chart
                : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTapUp: (details) =>
                        _click(details.localPosition.dx, width, marks),
                    onHorizontalDragUpdate: (details) {
                      _pointerX.value = details.localPosition.dx;
                      _pick(details.localPosition.dx, width);
                    },
                    child: chart,
                  ),
          ),
        );
      },
    );
  }
}

/// The marked event within reach of the pointer.
TimelineEvent? _markAt(
  double x,
  List<({double x, TimelineEvent event})> marks,
) {
  const reach = 8;
  TimelineEvent? nearest;
  var distance = double.infinity;
  for (final mark in marks) {
    final d = (mark.x - x).abs();
    if (d <= reach && d < distance) {
      nearest = mark.event;
      distance = d;
    }
  }
  return nearest;
}

/// Icon and color of a warning or worse, as in the event list.
(IconData, Color) severityMark(int severity) => switch (severity) {
      Severity.critical => (LucideIcons.octagonAlert, PulseTokens.error),
      Severity.error => (LucideIcons.circleX, PulseTokens.error),
      _ => (LucideIcons.triangleAlert, PulseTokens.warning),
    };

class _ChartColors {
  const _ChartColors({
    required this.resource,
    required this.others,
    required this.edge,
    required this.grid,
    required this.hatch,
    required this.text,
    required this.strongText,
    required this.background,
    required this.label,
    required this.picked,
    required this.onPicked,
  });

  factory _ChartColors.of(
    HealthPanelKind kind, {
    required Color background,
  }) =>
      _ChartColors(
        resource: resourceColor(kind),
        others: {
          for (final other in kChartedResources)
            if (other != kind) other: resourceColor(other),
        },
        edge: PulseTokens.strokeStrong,
        grid: PulseTokens.strokeSubtle,
        hatch: PulseTokens.stroke,
        text: PulseTokens.textTertiary,
        strongText: PulseTokens.textPrimary,
        background: background,
        label: PulseTokens.surfaceElevated,
        picked: PulseTokens.accent,
        onPicked: PulseTokens.onAccent,
      );

  final Color resource;
  final Map<HealthPanelKind, Color> others;
  final Color edge;
  final Color grid;
  final Color hatch;
  final Color text;
  final Color strongText;
  final Color background;
  final Color label;
  final Color picked;
  final Color onPicked;

  @override
  bool operator ==(Object other) =>
      other is _ChartColors &&
      other.resource == resource &&
      other.edge == edge &&
      other.background == background &&
      other.picked == picked;

  @override
  int get hashCode => Object.hash(resource, edge, background, picked);
}

class _HistoryChartPainter extends CustomPainter {
  _HistoryChartPainter({
    required this.widget,
    required this.gaps,
    required this.marks,
    required this.pointerX,
    required this.texts,
    required this.explanations,
    required this.colors,
    required this.textStyle,
    required this.textScaler,
  }) : super(repaint: pointerX);

  static const double _axisHeight = 24;
  static const double _lineWidth = 1.8;
  static const double _otherLineWidth = 1.1;
  static const double _fillOpacity = 0.24;
  static const double _otherOpacity = 0.6;
  static const double _hatchDistance = 9;
  static const double _markIconSize = 15;
  static const double _labelPadX = 7;
  static const double _labelPadY = 3;
  static const double _gridShare = 0.5;

  final HistoryChart widget;
  final List<HistoryGap> gaps;
  final List<({double x, TimelineEvent event})> marks;
  final ValueNotifier<double?> pointerX;
  final PulseLocalizations texts;
  final ExplanationTranslations explanations;
  final _ChartColors colors;
  final TextStyle textStyle;
  final TextScaler textScaler;

  HistoryChartStyle get style => widget.style;

  double _xOf(num unixMs, Size size) =>
      (unixMs - widget.fromUnixMs) /
      (widget.toUnixMs - widget.fromUnixMs) *
      size.width;

  int _timeAt(double x, Size size) =>
      widget.fromUnixMs +
      (x / size.width * (widget.toUnixMs - widget.fromUnixMs)).round();

  @override
  void paint(Canvas canvas, Size size) {
    if (widget.toUnixMs <= widget.fromUnixMs) return;
    final plot = Rect.fromLTRB(
      0,
      style.markHeight,
      size.width,
      size.height - (style.axis ? _axisHeight : 0),
    );
    if (plot.height <= 0) return;

    _paintAxis(canvas, size, plot);
    final history = widget.history;
    if (history != null) {
      canvas
        ..save()
        ..clipRect(plot);
      if (style.gaps) _paintGaps(canvas, size, plot);
      if (style.otherResources) {
        for (final MapEntry(key: kind, value: color) in colors.others.entries) {
          _paintValues(canvas, size, plot, history, kind, color, thin: true);
        }
      }
      _paintValues(
        canvas,
        size,
        plot,
        history,
        widget.resource,
        colors.resource,
      );
      canvas.restore();
      if (style.gaps) _paintGapNames(canvas, size, plot);
    }
    _paintMarks(canvas, plot);
    _paintWindow(canvas, size, plot);
    if (style.maximumLabel) _paintMaximum(canvas, plot);
    final pickedX = _paintPicked(canvas, size, plot);
    final x = pointerX.value;
    if (x != null &&
        history != null &&
        x != pickedX &&
        _timeAt(x, size) < history.toUnixMs) {
      _paintPointer(canvas, size, plot, history, x.clamp(0, size.width));
    }
  }

  void _paintAxis(Canvas canvas, Size size, Rect plot) {
    final edge = Paint()..color = colors.edge;
    if (style.maximumLabel) {
      canvas.drawRect(Rect.fromLTWH(0, plot.top, size.width, 1), edge);
    }
    canvas.drawRect(Rect.fromLTWH(0, plot.bottom, size.width, 1), edge);
    final grid = Paint()..color = colors.grid;
    if (style.grid) {
      canvas.drawRect(
        Rect.fromLTWH(0, plot.top + plot.height * _gridShare, size.width, 1),
        grid,
      );
    }
    if (!style.axis) return;
    for (final tick in timeTicks(
      texts,
      fromUnixMs: widget.fromUnixMs,
      toUnixMs: widget.toUnixMs,
      width: size.width,
      minSpacing: style.tickSpacing,
    )) {
      final x = _xOf(tick.unixMs, size);
      if (style.grid) {
        canvas.drawRect(Rect.fromLTWH(x, plot.top, 1, plot.height), grid);
      }
      final text = _text(tick.label, colors.text);
      final left = x - text.width / 2;
      if (left >= 0 && left + text.width <= size.width) {
        text.paint(canvas, Offset(left, plot.bottom + 6));
      }
      text.dispose();
    }
  }

  void _paintValues(
    Canvas canvas,
    Size size,
    Rect plot,
    MetricHistory history,
    HealthPanelKind kind,
    Color color, {
    bool thin = false,
  }) {
    final maximum = historyMaximum(kind, history).value;
    final pointMs = history.minutesPerPoint * kMsPerMinute;
    final line = Path();
    final area = Path();
    // The value stands for the whole point, so it is drawn in its middle.
    double? firstX;
    double? lastX;
    int? lastStart;
    var lastY = 0.0;
    void endRun() {
      final from = firstX;
      final to = lastX;
      if (from == null || to == null) return;
      if (from == to) {
        // A single minute between two gaps is still visible.
        final half = math.max(pointMs / 2, 0) /
            (widget.toUnixMs - widget.fromUnixMs) *
            size.width;
        line
          ..moveTo(from - half, lastY)
          ..lineTo(from + half, lastY);
      }
      area
        ..lineTo(to, plot.bottom)
        ..lineTo(from, plot.bottom)
        ..close();
      firstX = null;
    }

    for (final point in history.points) {
      final start = point.startUnixMs;
      if (start + pointMs < widget.fromUnixMs) continue;
      if (start > widget.toUnixMs) break;
      final value = point.average(kind);
      if (value == null) {
        endRun();
        lastStart = null;
        continue;
      }
      final x = _xOf(start + pointMs / 2, size);
      final y = plot.bottom -
          plot.height * (value / maximum).clamp(0.0, 1.0);
      if (lastStart == null || start - lastStart > pointMs) {
        endRun();
        firstX = x;
        line.moveTo(x, y);
        area
          ..moveTo(x, plot.bottom)
          ..lineTo(x, y);
      } else {
        line.lineTo(x, y);
        area.lineTo(x, y);
      }
      lastStart = start;
      lastX = x;
      lastY = y;
    }
    endRun();

    if (!thin) {
      canvas.drawPath(
        area,
        Paint()..color = color.withValues(alpha: _fillOpacity),
      );
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = thin ? color.withValues(alpha: _otherOpacity) : color
        ..style = PaintingStyle.stroke
        ..strokeWidth = thin ? _otherLineWidth : _lineWidth
        ..strokeJoin = StrokeJoin.round,
    );
  }

  Rect _gapRect(HistoryGap gap, Size size, Rect plot) => Rect.fromLTRB(
        _xOf(gap.fromUnixMs, size),
        plot.top,
        _xOf(gap.toUnixMs, size),
        plot.bottom,
      );

  void _paintGaps(Canvas canvas, Size size, Rect plot) {
    final hatch = Paint()
      ..color = colors.hatch
      ..strokeWidth = 1;
    for (final gap in gaps) {
      final rect = _gapRect(gap, size, plot);
      canvas
        ..save()
        ..clipRect(rect);
      for (var x = rect.left - rect.height; x < rect.right; x += _hatchDistance) {
        canvas.drawLine(
          Offset(x, rect.bottom),
          Offset(x + rect.height, rect.top),
          hatch,
        );
      }
      canvas.restore();
    }
  }

  void _paintGapNames(Canvas canvas, Size size, Rect plot) {
    for (final gap in gaps) {
      final rect = _gapRect(gap, size, plot);
      final text = _text(gapName(texts, gap.reason), colors.text);
      if (text.width + 4 * _labelPadX <= rect.width) {
        final box = Rect.fromCenter(
          center: rect.center,
          width: text.width + 2 * _labelPadX,
          height: text.height + 2 * _labelPadY,
        );
        canvas.drawRect(box, Paint()..color = colors.background);
        text.paint(canvas, box.topLeft + const Offset(_labelPadX, _labelPadY));
      }
      text.dispose();
    }
  }

  void _paintMarks(Canvas canvas, Rect plot) {
    for (final mark in marks) {
      final (icon, color) = severityMark(mark.event.severity);
      final glyph = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            fontSize: _markIconSize,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      glyph
        ..paint(
          canvas,
          Offset(
            mark.x - glyph.width / 2,
            (plot.top - glyph.height) / 2 - 1,
          ),
        )
        ..dispose();
      if (style.grid) _paintStem(canvas, plot, mark.x);
    }
  }

  void _paintStem(Canvas canvas, Rect plot, double x) {
    const dash = 3.0;
    final paint = Paint()
      ..color = colors.edge
      ..strokeWidth = 1;
    for (var y = plot.top; y < plot.bottom; y += 2 * dash) {
      canvas.drawLine(
        Offset(x, y),
        Offset(x, math.min(y + dash, plot.bottom)),
        paint,
      );
    }
  }

  void _paintWindow(Canvas canvas, Size size, Rect plot) {
    final window = widget.window;
    if (window == null) return;
    final rect = Rect.fromLTRB(
      _xOf(window.fromUnixMs, size).clamp(0, size.width),
      plot.top,
      _xOf(window.toUnixMs, size).clamp(0, size.width),
      plot.bottom,
    );
    if (rect.width <= 0) return;
    final frame = RRect.fromRectAndRadius(rect, const Radius.circular(3));
    canvas
      ..drawRRect(frame, Paint()..color = colors.picked.withValues(alpha: 0.14))
      ..drawRRect(
        frame,
        Paint()
          ..color = colors.picked
          ..style = PaintingStyle.stroke,
      );
  }

  void _paintMaximum(Canvas canvas, Rect plot) {
    final resource = widget.resource.titleIn(texts);
    final maximum = historyMaximum(widget.resource, widget.history);
    final text = _text(
      maximum.isKnown
          ? texts.chartMaximum(resource, maximum.labelIn(texts))
          : resource,
      colors.text,
    );
    // On the big chart the text is in line with the page's text; there the
    // icons above the chart need the room.
    final left = style.grid ? PulseTokens.pagePadX : 0.0;
    final top = style.grid ? plot.top + 9 : plot.top - text.height - 4;
    canvas.drawRect(
      Rect.fromLTWH(left, top, text.width, text.height),
      Paint()
        ..color = style.grid
            ? colors.background.withValues(alpha: 0.7)
            : Colors.transparent,
    );
    text
      ..paint(canvas, Offset(left, top))
      ..dispose();
  }

  double? _paintPicked(Canvas canvas, Size size, Rect plot) {
    final picked = widget.pickedUnixMs;
    if (picked == null ||
        picked < widget.fromUnixMs ||
        picked >= widget.toUnixMs) {
      return null;
    }
    final x = _xOf(picked + kMsPerMinute / 2, size);
    canvas.drawRect(
      Rect.fromLTRB(x - 1, plot.top - 6, x + 1, plot.bottom + 1),
      Paint()..color = colors.picked,
    );
    if (style.pickedTime) {
      final text = _text(
        PulseFormatters.clockTime(DateTime.fromMillisecondsSinceEpoch(picked)),
        colors.onPicked,
        weight: FontWeight.w600,
      );
      final width = text.width + 2 * _labelPadX + 4;
      final box = Rect.fromLTWH(
        (x - width / 2).clamp(0, math.max(0, size.width - width)),
        plot.bottom + 2,
        width,
        _axisHeight - 3,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(5)),
        Paint()..color = colors.picked,
      );
      text
        ..paint(
          canvas,
          box.center - Offset(text.width / 2, text.height / 2),
        )
        ..dispose();
    }
    return x;
  }

  void _paintPointer(
    Canvas canvas,
    Size size,
    Rect plot,
    MetricHistory history,
    double x,
  ) {
    canvas.drawRect(
      Rect.fromLTRB(x - 0.5, plot.top, x + 0.5, plot.bottom),
      Paint()..color = colors.strongText.withValues(alpha: 0.5),
    );
    final text = _text(_readout(history, x, size), colors.strongText);
    final width = text.width + 2 * _labelPadX;
    final height = text.height + 2 * _labelPadY;
    final right = x + 8 + width <= size.width;
    final box = Rect.fromLTWH(
      math.max(0, right ? x + 8 : x - 8 - width),
      // The low charts have no room beside their line.
      style.grid ? plot.top + 8 : math.max(0, plot.top - height),
      width,
      height,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(4)),
      Paint()..color = colors.label,
    );
    text
      ..paint(canvas, box.topLeft + const Offset(_labelPadX, _labelPadY))
      ..dispose();
  }

  String _readout(MetricHistory history, double x, Size size) {
    final event = _markAt(x, marks);
    if (event != null) {
      return '${event.clockLabel}  ${explanations.eventTitle(event)}';
    }
    final unixMs = _timeAt(x, size);
    final time = PulseFormatters.clockTime(
      DateTime.fromMillisecondsSinceEpoch(unixMs),
    );
    final value =
        recordedPointAt(history, unixMs)?.average(widget.resource);
    if (value != null) {
      return '$time  ${widget.resource.titleIn(texts)} '
          '${formatResource(texts, widget.resource, value)}';
    }
    final gap = gaps.where((gap) => gap.contains(unixMs)).firstOrNull;
    return '$time  '
        '${gapName(texts, gap?.reason ?? HistoryGapReason.notRecorded)}';
  }

  TextPainter _text(String text, Color color, {FontWeight? weight}) =>
      TextPainter(
        text: TextSpan(
          text: text,
          style: textStyle.copyWith(
            color: color,
            fontWeight: weight,
            letterSpacing: 0,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        maxLines: 1,
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      )..layout();

  @override
  bool shouldRepaint(covariant _HistoryChartPainter old) =>
      old.widget.history != widget.history ||
      old.widget.fromUnixMs != widget.fromUnixMs ||
      old.widget.toUnixMs != widget.toUnixMs ||
      old.widget.resource != widget.resource ||
      old.widget.pickedUnixMs != widget.pickedUnixMs ||
      old.widget.window != widget.window ||
      old.widget.events != widget.events ||
      old.texts != texts ||
      old.explanations != explanations ||
      old.colors != colors ||
      old.textScaler != textScaler;
}

/// The reason for an empty stretch, as written on the chart.
String gapName(PulseLocalizations texts, HistoryGapReason reason) =>
    switch (reason) {
      HistoryGapReason.off => texts.gapOff,
      HistoryGapReason.asleep => texts.gapAsleepOrOff,
      HistoryGapReason.beforeRecording ||
      HistoryGapReason.notRecorded =>
        texts.gapNotRecorded,
    };
