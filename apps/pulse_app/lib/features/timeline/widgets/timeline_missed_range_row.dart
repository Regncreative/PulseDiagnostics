import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../presentation/components/pulse_button.dart';
import '../../../presentation/components/pulse_focus.dart';
import '../../../presentation/utils/pulse_formatters.dart';
import '../../channels/channel_display.dart';
import '../timeline_incident_engine.dart';
import 'timeline_event_row.dart';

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

  static const double _padY = 9;
  static const double _iconSize = 16;

  String get _title {
    final from = DateTime.fromMillisecondsSinceEpoch(gap.fromUnixMs);
    final to = DateTime.fromMillisecondsSinceEpoch(gap.toUnixMs);
    final now = DateTime.now();
    final label = DateUtils.isSameDay(from, now) && DateUtils.isSameDay(to, now)
        ? PulseFormatters.clockTime
        : PulseFormatters.dateAndTime;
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
      borderRadius: BorderRadius.circular(PulseTokens.radiusSm),
      semanticsLabel: '$title. $detail ${loading ? 'Refreshing' : 'Refresh'}',
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: PulseTokens.pagePadX,
          vertical: _padY,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Under the icons of the events: here some are missing.
            const SizedBox(width: TimelineEventRow.timeWidth),
            SizedBox(
              width: TimelineEventRow.iconWidth,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Icon(
                  LucideIcons.ellipsisVertical,
                  size: _iconSize,
                  color: PulseTokens.warning,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: text.bodyLarge?.copyWith(
                      color: PulseTokens.textPrimary,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    style: text.bodyMedium
                        ?.copyWith(color: PulseTokens.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // The row is the focus stop; this is where the mouse presses it.
            ExcludeFocus(
              child: PulseButton(
                label: 'Refresh',
                icon: LucideIcons.refreshCw,
                variant: PulseButtonVariant.secondary,
                dense: true,
                loading: loading,
                onPressed: onRefresh,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
