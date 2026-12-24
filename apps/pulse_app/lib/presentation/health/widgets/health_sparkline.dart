import 'package:material_ui/material_ui.dart';

/// Small line chart of the details panel.
class HealthSparklinePainter extends CustomPainter {
  HealthSparklinePainter({
    required this.values,
    required this.color,
    required this.maximum,
  });

  final List<double> values;
  final Color color;

  /// Value at the top edge; the bottom edge is zero. A fixed scale keeps a
  /// 4 % line near the floor instead of stretching it over the chart.
  final double maximum;

  static const double _strokeWidth = 1.75;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || maximum <= 0) return;

    const padY = 4.0;

    Offset pointAt(int i) {
      final x = size.width * (i / (values.length - 1));
      final n = (values[i] / maximum).clamp(0.0, 1.0);
      final y = size.height - padY - (n * (size.height - padY * 2));
      return Offset(x, y);
    }

    final path = Path()..moveTo(pointAt(0).dx, pointAt(0).dy);
    for (var i = 1; i < values.length; i++) {
      path.lineTo(pointAt(i).dx, pointAt(i).dy);
    }

    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.22),
            color.withValues(alpha: 0.02),
          ],
        ).createShader(Offset.zero & size),
    );

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = _strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant HealthSparklinePainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.color != color ||
        oldDelegate.maximum != maximum;
  }
}
