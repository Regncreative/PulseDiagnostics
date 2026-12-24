import 'package:material_ui/material_ui.dart';

import '../../../app/theme/pulse_theme.dart';

/// Pulse in small, painted with the colours of a theme.
class ThemePicture extends StatelessWidget {
  const ThemePicture({super.key, required this.left, required this.right});

  static const double aspectRatio = 212 / 132;

  /// Two halves for a theme that follows Windows, otherwise the same.
  final PulseThemeData left;
  final PulseThemeData right;

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: aspectRatio,
        child: CustomPaint(painter: _PicturePainter(left, right)),
      );
}

class _PicturePainter extends CustomPainter {
  const _PicturePainter(this.left, this.right);

  /// The measures below are on a sheet of this size.
  static const Size _sheet = Size(212, 132);
  static const List<Offset> _use = [
    Offset(0, 78),
    Offset(40, 78),
    Offset(44, 48),
    Offset(70, 44),
    Offset(96, 50),
    Offset(100, 78),
    Offset(103, 48),
    Offset(140, 44),
    Offset(168, 49),
    Offset(172, 78),
    Offset(212, 78),
  ];

  final PulseThemeData left;
  final PulseThemeData right;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _sheet.width, size.height / _sheet.height);
    _paint(canvas, left);
    if (left == right) return;
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTRB(_sheet.width / 2, 0, _sheet.width, _sheet.height),
      );
    _paint(canvas, right);
    canvas.restore();
  }

  void _paint(Canvas canvas, PulseThemeData theme) {
    void box(double x, double y, double w, double h, double r, Color color) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
          Paint()..color = color,
        );
    final chart = theme.resources.gpu;
    canvas.drawRect(Offset.zero & _sheet, Paint()..color = theme.canvas);
    box(14, 9, 8, 8, 2, theme.accent);
    box(14, 24, 92, 8, 2, theme.textPrimary);
    canvas
      ..drawPath(
        Path()..addPolygon(
          const [Offset(0, 80), ..._use, Offset(212, 80)],
          true,
        ),
        Paint()..color = chart.withValues(alpha: 0.25),
      )
      ..drawPath(
        Path()..addPolygon(_use, false),
        Paint()
          ..color = chart
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    box(14, 94, 54, 3, 1.5, theme.textTertiary);
    box(14, 103, 40, 3, 1.5, theme.textTertiary);
    box(118, 94, 76, 4, 1, chart);
    box(118, 103, 22, 4, 1, chart);
    canvas.drawRect(
      const Rect.fromLTWH(0, 116, 212, 16),
      Paint()..color = theme.surface,
    );
    box(170, 120, 30, 8, 2.5, theme.accent);
  }

  @override
  bool shouldRepaint(covariant _PicturePainter old) =>
      old.left != left || old.right != right;
}
