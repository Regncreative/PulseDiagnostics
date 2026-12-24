import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../l10n/dates.dart';
import '../../../l10n/l10n.dart';
import '../../explanations/explanation_translations.dart';
import '../../history/widgets/history_chart.dart';
import '../timeline_display.dart';

/// One event of the Timeline: when, how bad, and what happened in one line.
/// The opened row shows [details] below it.
class TimelineEventRow extends StatelessWidget {
  const TimelineEventRow({
    super.key,
    required this.event,
    required this.onPressed,
    this.details,
    this.indent = 0,
    this.pinned = false,
    this.bookmarked = false,
    this.showDate = false,
  });

  /// Where a row of the list puts its columns; other rows line up with them.
  static const double timeWidth = 58;
  static const double iconWidth = 30;

  /// Without details, at the normal text size.
  static double get height => _lineHeight + 2 * _padY;

  static const double _lineHeight = 21;
  static double get _padY => PulseThemeScope.closeRows ? 5 : 9;
  static const double _iconSize = 16;
  static const double _dotSize = 6;

  final TimelineEvent event;
  final VoidCallback onPressed;

  /// Not null while the event is open.
  final Widget? details;
  final double indent;
  final bool pinned;
  final bool bookmarked;

  /// Writes the date instead of the time, for a row outside its day.
  final bool showDate;

  bool get _open => details != null;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final texts = context.l10n;
    final eventTitle = context.explanations.eventTitle(event);
    final title = textTheme.bodyLarge?.copyWith(
      color: PulseTokens.textPrimary,
      fontWeight: FontWeight.w500,
      height: 1.4,
      letterSpacing: 0,
    );
    final time = showDate && event.timestampUnixMs > 0
        ? texts.shortDate(
            DateTime.fromMillisecondsSinceEpoch(event.timestampUnixMs),
          )
        : event.clockLabel;
    final row = Padding(
      padding: EdgeInsets.fromLTRB(
        PulseTokens.pagePadX + indent,
        _padY,
        PulseTokens.pagePadX,
        _padY,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: timeWidth,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                time,
                style: title?.copyWith(
                  color: PulseTokens.textSecondary,
                  fontWeight: FontWeight.w400,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          SizedBox(
            width: iconWidth,
            height: _iconSize + 5,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _severityIcon(),
            ),
          ),
          Expanded(
            child: Text(
              eventTitle,
              maxLines: _open ? null : 1,
              overflow: _open ? null : TextOverflow.ellipsis,
              style: title,
            ),
          ),
          for (final (shown, icon, name) in [
            (pinned, LucideIcons.pin, texts.eventPinned),
            (bookmarked, LucideIcons.bookmark, texts.eventBookmarked),
          ])
            if (shown)
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 3),
                child: Icon(
                  icon,
                  size: 14,
                  color: PulseTokens.textTertiary,
                  semanticLabel: name,
                ),
              ),
        ],
      ),
    );
    return Material(
      color: _open ? PulseTokens.surfaceElevated : Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _open,
            label: [
              '$time, ${severityName(texts, event.severity)}: $eventTitle',
              if (pinned) texts.eventPinned,
              if (bookmarked) texts.eventBookmarked,
            ].join(', '),
            onTap: onPressed,
            excludeSemantics: true,
            child: InkWell(
              onTap: onPressed,
              hoverColor: PulseTokens.surface,
              focusColor: PulseTokens.surfaceHover,
              child: row,
            ),
          ),
          if (details case final details?)
            Padding(
              padding: EdgeInsets.fromLTRB(
                PulseTokens.pagePadX + indent + timeWidth + iconWidth,
                0,
                PulseTokens.pagePadX,
                14,
              ),
              child: details,
            ),
        ],
      ),
    );
  }

  Widget _severityIcon() {
    if (severityRank(event.severity) < severityRank(Severity.warning)) {
      return Container(
        width: _dotSize,
        height: _dotSize,
        margin: const EdgeInsets.only(left: 5),
        decoration: BoxDecoration(
          color: PulseTokens.textTertiary,
          shape: BoxShape.circle,
        ),
      );
    }
    final (icon, color) = severityMark(event.severity);
    return Icon(icon, size: _iconSize, color: color);
  }
}
