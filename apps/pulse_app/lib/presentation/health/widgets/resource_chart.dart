import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/pulse_theme.dart';
import '../resource_usage.dart';

/// The last minute of one resource on a fixed scale: the top edge is
/// [ResourceReading.maximum]. Pointing at the chart reads out a second.
///
/// A minute that is not full yet starts in the middle; the empty part is not
/// drawn as zero.
class ResourceChart extends StatefulWidget {
  const ResourceChart({super.key, required this.reading});

  final ResourceReading reading;

  @override
  State<ResourceChart> createState() => _ResourceChartState();
}

class _ResourceChartState extends State<ResourceChart> {
  /// Seconds before now under the pointer.
  final ValueNotifier<int?> _pointedAt = ValueNotifier(null);

  @override
  void dispose() {
    _pointedAt.dispose();
    super.dispose();
  }

  void _point(double x, double width) {
    const last = ResourceReading.historySeconds - 1;
    final secondsAgo = last - (x / width * last).round();
    _pointedAt.value =
        secondsAgo < widget.reading.history.length ? secondsAgo : null;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => MouseRegion(
        opaque: false,
        onHover: (event) =>
            _point(event.localPosition.dx, constraints.maxWidth),
        // The exit can arrive while Flutter updates the mouse state.
        onExit: (_) => WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _pointedAt.value = null;
        }),
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _ResourceChartPainter(
              reading: widget.reading,
              pointedAt: _pointedAt,
              color: resourceColor(widget.reading.kind),
              edgeColor: PulseTokens.strokeStrong,
              labelColor: PulseTokens.textPrimary,
              labelBackground: PulseTokens.surfaceElevated,
              textStyle: Theme.of(context).textTheme.labelMedium!,
              textScaler: MediaQuery.textScalerOf(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _ResourceChartPainter extends CustomPainter {
  _ResourceChartPainter({
    required this.reading,
    required this.pointedAt,
    required this.color,
    required this.edgeColor,
    required this.labelColor,
    required this.labelBackground,
    required this.textStyle,
    required this.textScaler,
  }) : super(repaint: pointedAt);

  static const double _lineWidth = 1.8;
  static const double _fillOpacity = 0.2;
  static const double _labelPadding = 5;

  final ResourceReading reading;
  final ValueNotifier<int?> pointedAt;
  final Color color;
  final Color edgeColor;
  final Color labelColor;
  final Color labelBackground;
  final TextStyle textStyle;
  final TextScaler textScaler;

  Offset _at(int secondsAgo, Size size) {
    const last = ResourceReading.historySeconds - 1;
    final values = reading.history;
    final value = values[values.length - 1 - secondsAgo];
    final share = (value / reading.maximum.value).clamp(0.0, 1.0);
    return Offset(
      size.width * (last - secondsAgo) / last,
      size.height * (1 - share),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final edge = Paint()..color = edgeColor;
    canvas
      ..drawRect(Rect.fromLTWH(0, 0, size.width, 1), edge)
      ..drawRect(Rect.fromLTWH(0, size.height - 1, size.width, 1), edge);

    final count = reading.history.length;
    if (count < 2) return;
    final line = Path();
    for (var ago = count - 1; ago >= 0; ago--) {
      final point = _at(ago, size);
      ago == count - 1
          ? line.moveTo(point.dx, point.dy)
          : line.lineTo(point.dx, point.dy);
    }
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(_at(count - 1, size).dx, size.height)
      ..close();
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawPath(area, Paint()..color = color.withValues(alpha: _fillOpacity))
      ..drawPath(
        line,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = _lineWidth
          ..strokeJoin = StrokeJoin.round,
      )
      ..restore();

    final ago = pointedAt.value;
    if (ago != null && ago < count) _paintPointer(canvas, size, ago);
  }

  void _paintPointer(Canvas canvas, Size size, int ago) {
    final point = _at(ago, size);
    canvas
      ..drawRect(
        Rect.fromLTWH(point.dx - 0.5, 0, 1, size.height),
        Paint()..color = labelColor.withValues(alpha: 0.5),
      )
      ..drawCircle(point, 4, Paint()..color = labelBackground)
      ..drawCircle(point, 3, Paint()..color = color);

    final values = reading.history;
    final value = reading.format(values[values.length - 1 - ago]);
    final label = TextPainter(
      text: TextSpan(
        text: ago == 0 ? '$value now' : '$value, $ago s ago',
        style: textStyle.copyWith(color: labelColor),
      ),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout();
    final width = label.width + 2 * _labelPadding;
    final left = (point.dx + 8 + width <= size.width)
        ? point.dx + 8
        : point.dx - 8 - width;
    final box = Rect.fromLTWH(left, 5, width, label.height + _labelPadding);
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(4)),
      Paint()..color = labelBackground,
    );
    label
      ..paint(canvas, box.topLeft + const Offset(_labelPadding, _labelPadding / 2))
      ..dispose();
  }

  @override
  bool shouldRepaint(covariant _ResourceChartPainter old) =>
      old.reading != reading ||
      old.color != color ||
      old.edgeColor != edgeColor ||
      old.labelColor != labelColor ||
      old.labelBackground != labelBackground ||
      old.textScaler != textScaler;
}

/// The share of a resource's maximum that one app uses.
class ResourceBar extends StatelessWidget {
  const ResourceBar({
    super.key,
    required this.share,
    required this.color,
    this.height = 5,
    this.showTrack = true,
    this.alignment = Alignment.centerLeft,
  });

  /// 0 to 1; anything above fills the bar.
  final double share;
  final Color color;
  final double height;
  final bool showTrack;
  final Alignment alignment;

  /// A used resource never looks unused.
  static const double _minimumWidth = 2;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      alignment: alignment,
      decoration: BoxDecoration(
        color: showTrack ? PulseTokens.surfaceHover : null,
        borderRadius: BorderRadius.circular(2),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Container(
          width: math.max(
            constraints.maxWidth * share.clamp(0.0, 1.0),
            _minimumWidth,
          ),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }
}
