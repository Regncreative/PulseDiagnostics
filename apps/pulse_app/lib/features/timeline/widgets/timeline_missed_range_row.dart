import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../presentation/components/pulse_button.dart';
import '../../../presentation/components/pulse_focus.dart';
import '../../../presentation/timeline/timeline_date_range_dialog.dart';
import '../../../presentation/utils/pulse_formatters.dart';
import '../../channels/channel_display.dart';
import '../timeline_incident_engine.dart';

/// The row where the story feed has a gap: when events may be missing, why,
/// and a Refresh button that loads them.
///
/// One control for assistive tools and the keyboard ([PulseFocus]): its label
/// says all of that, and pressing it refreshes.
class TimelineMissedRangeRow extends StatelessWidget {
  const TimelineMissedRangeRow({
    super.key,
    required this.gap,
    required this.loading,
    required this.onRefresh,
  });

  final TimelineMissedRangeItem gap;
  final bool loading;
  final VoidCallback onRefresh;

  // The columns of TimelineEventTile, so the rail runs through this row.
  static const double _timeColumnWidth = 52;
  static const double _railWidth = 20;
  static const double _rowRadius = 12;
  static const double _tileBorder = 1;

  String get _title {
    final from = DateTime.fromMillisecondsSinceEpoch(gap.fromUnixMs);
    final to = DateTime.fromMillisecondsSinceEpoch(gap.toUnixMs);
    final now = DateTime.now();
    final label = DateUtils.isSameDay(from, now) && DateUtils.isSameDay(to, now)
        ? PulseFormatters.clockTime
        : formatTimelineDateTime;
    final start = label(from);
    final end = label(to);
    return start == end
        ? 'Events around $start may be missing'
        : 'Events between $start and $end may be missing';
  }

  String get _detail {
    final logs = gap.logs;
    if (logs.isEmpty) {
      return 'Live monitoring was off, and Pulse could not load everything '
          'Windows logged.';
    }
    final where = logs.length == 1
        ? 'the ${shortChannelLabel(logs.first)} log'
        : '${logs.length} logs';
    return 'Live monitoring was off, and Windows wrote more to $where than '
        'Pulse loaded.';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final title = _title;
    final detail = _detail;
    return PulseFocus(
      onPressed: onRefresh,
      borderRadius: BorderRadius.circular(_rowRadius),
      semanticsLabel: '$title. $detail ${loading ? 'Refreshing' : 'Refresh'}',
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(width: _tileBorder + _timeColumnWidth),
            CustomPaint(
              size: const Size.fromWidth(_railWidth),
              painter: _BrokenRailPainter(PulseTokens.warning),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: text.titleMedium?.copyWith(
                        fontSize: 15,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      detail,
                      style: text.bodyMedium?.copyWith(
                        color: PulseTokens.textSecondary,
                        fontSize: 13.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Center(
              // The row is the focus stop; this is where the mouse presses it.
              child: ExcludeFocus(
                child: PulseButton(
                  label: 'Refresh',
                  icon: LucideIcons.refreshCw,
                  variant: PulseButtonVariant.secondary,
                  dense: true,
                  loading: loading,
                  onPressed: onRefresh,
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }
}

/// The rail of the story feed, dashed: here the story has a gap.
class _BrokenRailPainter extends CustomPainter {
  const _BrokenRailPainter(this.color);

  final Color color;

  static const double _dash = 4;
  static const double _space = 4;
  static const double _lineWidth = 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = _lineWidth;
    final x = size.width / 2;
    for (var y = _space; y + _dash <= size.height; y += _dash + _space) {
      canvas.drawLine(Offset(x, y), Offset(x, y + _dash), paint);
    }
  }

  @override
  bool shouldRepaint(_BrokenRailPainter oldDelegate) =>
      oldDelegate.color != color;
}
