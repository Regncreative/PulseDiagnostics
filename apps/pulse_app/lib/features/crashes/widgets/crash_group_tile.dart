import 'package:flutter/material.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../app/theme/pulse_theme.dart';
import '../crash_display.dart';

/// One crash group: what happened in plain language, how often, and when.
class CrashGroupTile extends StatelessWidget {
  const CrashGroupTile({
    super.key,
    required this.group,
    required this.selected,
    required this.onTap,
  });

  static const double _iconColumn = 34;
  static const double _iconSize = 18;

  final CrashGroup group;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final visual = CrashKindVisual.of(group.kind);
    final textTheme = Theme.of(context).textTheme;
    final small = textTheme.bodySmall?.copyWith(
      color: PulseTokens.textTertiary,
    );

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          group.title.isNotEmpty ? group.title : visual.label,
          style: textTheme.bodyLarge?.copyWith(
            color: PulseTokens.textPrimary,
            fontWeight: FontWeight.w500,
            height: 1.35,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          group.summary,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: textTheme.bodyMedium?.copyWith(
            color: PulseTokens.textSecondary,
            height: 1.45,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          _metaLine(group, visual),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: small,
        ),
      ],
    );

    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? PulseTokens.surfaceElevated : Colors.transparent,
          shape: Border(top: BorderSide(color: PulseTokens.stroke)),
          child: InkWell(
            onTap: onTap,
            hoverColor: PulseTokens.surface,
            focusColor: PulseTokens.surfaceHover,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: PulseTokens.pagePadX,
                vertical: 14,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: _iconColumn,
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          visual.icon,
                          size: _iconSize,
                          color: visual.color,
                        ),
                      ),
                    ),
                  ),
                  Expanded(child: text),
                  const SizedBox(width: 24),
                  Semantics(
                    label: crashTimesLabel(group.count),
                    excludeSemantics: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${group.count}',
                          style: textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                            height: 1.15,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(group.count == 1 ? 'time' : 'times', style: small),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// When and what kind: "Last 2d ago · first 4 Oct · App crash".
  static String _metaLine(CrashGroup group, CrashKindVisual visual) {
    final parts = <String>[
      'Last ${formatCrashAgo(group.lastUnixMs)}',
      if (group.count > 1 && group.firstUnixMs != group.lastUnixMs)
        'first ${formatCrashAgo(group.firstUnixMs)}',
      visual.label,
    ];
    return parts.join(' · ');
  }
}
