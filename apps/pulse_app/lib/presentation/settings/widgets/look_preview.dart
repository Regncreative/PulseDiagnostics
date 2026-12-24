import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../l10n/l10n.dart';
import '../../components/pulse_button.dart';
import '../../utils/pulse_formatters.dart';

/// A made-up moment of the Timeline, to see a look before leaving the page.
class LookPreview extends StatelessWidget {
  const LookPreview({super.key});

  static const double _padX = PulseTokens.pagePadX;
  static const double _chartHeight = 172;

  /// Of the chart, where the crash is.
  static const double _momentShare = 0.567;

  static String _clock(int hour, int minute) =>
      PulseFormatters.clockTime(DateTime(2026, 1, 1, hour, minute));

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final crash = _clock(21, 24);
    return Semantics(
      label: texts.previewLabel,
      child: ExcludeSemantics(
        child: ExcludeFocus(
          child: IgnorePointer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _padded(
                  Text(
                    texts.previewNote,
                    style: textTheme.bodySmall?.copyWith(
                      color: PulseTokens.textTertiary,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _padded(
                  Text(
                    texts.previewTitle(crash),
                    style: textTheme.headlineMedium?.copyWith(
                      fontSize: 30,
                      height: 1.15,
                      letterSpacing: -1.05,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                _padded(
                  Text(
                    texts.previewDetail,
                    style: textTheme.bodyLarge?.copyWith(
                      color: PulseTokens.textSecondary,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: _chartHeight + _ChartPainter.tagRoom,
                  child: CustomPaint(
                    painter: _ChartPainter(
                      moment: crash,
                      momentShare: _momentShare,
                      chart: PulseTokens.resources.gpu,
                      line: PulseTokens.strokeStrong,
                      accent: PulseTokens.accent,
                      onAccent: PulseTokens.onAccent,
                      textStyle: textTheme.bodySmall!,
                      textScaler: MediaQuery.textScalerOf(context),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                for (final (time, icon, color, title) in [
                  (
                    _clock(22, 3),
                    LucideIcons.check,
                    PulseTokens.success,
                    texts.previewUpdate,
                  ),
                  (
                    _clock(21, 40),
                    LucideIcons.triangleAlert,
                    PulseTokens.warning,
                    texts.previewDns,
                  ),
                  (
                    crash,
                    LucideIcons.octagonX,
                    PulseTokens.error,
                    texts.previewCrash,
                  ),
                  (
                    _clock(21, 23),
                    LucideIcons.triangleAlert,
                    PulseTokens.warning,
                    texts.previewDriver,
                  ),
                ])
                  _event(context, time, icon, color, title, time == crash),
                const SizedBox(height: 18),
                _padded(
                  Align(
                    alignment: Alignment.centerLeft,
                    child: PulseButton(
                      label: texts.previewBack,
                      onPressed: () {},
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _padded(Widget child) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: _padX),
        child: child,
      );

  Widget _event(
    BuildContext context,
    String time,
    IconData icon,
    Color color,
    String title,
    bool isPicked,
  ) {
    final style = Theme.of(context).textTheme.bodyLarge?.copyWith(
          fontSize: 14.5,
          height: 1.4,
          letterSpacing: 0,
          color: PulseTokens.textPrimary,
          fontWeight: isPicked ? FontWeight.w600 : FontWeight.w400,
        );
    return Container(
      color: isPicked ? PulseTokens.surface : null,
      padding: EdgeInsets.symmetric(
        horizontal: _padX,
        vertical: PulseThemeScope.closeRows ? 5 : 9,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 58,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                time,
                style: style?.copyWith(
                  color: PulseTokens.textSecondary,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
          ),
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 13),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  const _ChartPainter({
    required this.moment,
    required this.momentShare,
    required this.chart,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.textStyle,
    required this.textScaler,
  });

  /// Above the chart, for the time of the picked moment.
  static const double tagRoom = 34;

  /// Use of a graphics card in percent, made up.
  static const List<double> _use = [
    8, 8, 9, 8, 8, 86, 92, 95, 90, 86, 88, 94, 96, 90, 85, 88, 95, 10, //
    90, 94, 88, 84, 90, 95, 97, 92, 86, 8, 8, 9, 8,
  ];

  final String moment;
  final double momentShare;
  final Color chart;
  final Color line;
  final Color accent;
  final Color onAccent;
  final TextStyle textStyle;
  final TextScaler textScaler;

  @override
  void paint(Canvas canvas, Size size) {
    final height = size.height - tagRoom;
    final points = [
      for (final (index, use) in _use.indexed)
        Offset(
          size.width * index / (_use.length - 1),
          tagRoom + height * (1 - use / 100),
        ),
    ];
    final edge = Paint()..color = line;
    canvas
      ..drawRect(Rect.fromLTWH(0, tagRoom, size.width, 1), edge)
      ..drawRect(Rect.fromLTWH(0, size.height - 1, size.width, 1), edge)
      ..drawPath(
        Path()
          ..addPolygon(
            [
              Offset(0, size.height),
              ...points,
              Offset(size.width, size.height),
            ],
            true,
          ),
        Paint()..color = chart.withValues(alpha: 0.22),
      )
      ..drawPath(
        Path()..addPolygon(points, false),
        Paint()
          ..color = chart
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2.2,
      );

    final label = TextPainter(
      text: TextSpan(
        text: moment,
        style: textStyle.copyWith(
          color: onAccent,
          fontWeight: FontWeight.w600,
          height: 1.2,
          letterSpacing: 0,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout();
    final x = size.width * momentShare;
    final tag = Rect.fromCenter(
      center: Offset(x, (tagRoom - 10) / 2),
      width: label.width + 18,
      height: label.height + 7,
    );
    canvas
      ..drawRect(
        Rect.fromLTRB(x - 1, tag.bottom, x + 1, size.height),
        Paint()..color = accent,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(tag, const Radius.circular(5)),
        Paint()..color = accent,
      );
    label
      ..paint(canvas, tag.center - Offset(label.width / 2, label.height / 2))
      ..dispose();
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) =>
      old.moment != moment ||
      old.chart != chart ||
      old.line != line ||
      old.accent != accent ||
      old.textScaler != textScaler;
}
