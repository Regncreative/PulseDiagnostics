import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/crash_history_controller.dart';
import '../../../presentation/components/pulse_dot_chips.dart';
import '../../../presentation/components/pulse_page_headline.dart';
import '../../../presentation/components/pulse_segmented_control.dart';
import '../../../presentation/utils/pulse_formatters.dart';
import '../crash_display.dart';
import '../crash_history_summary.dart';

/// Top of the Crashes page: the period in a sentence, one count per category
/// (each filters the list) and a bar per day.
class CrashOverviewHeader extends StatelessWidget {
  const CrashOverviewHeader({
    super.key,
    required this.summary,
    required this.selectedDays,
    required this.selectedCategory,
    required this.onCategory,
    required this.onDays,
    this.onRefresh,
  });

  final CrashHistorySummary summary;

  /// The period picked, which may still be loading.
  final int selectedDays;

  /// Null shows every category.
  final CrashCategory? selectedCategory;
  final ValueChanged<CrashCategory?> onCategory;
  final ValueChanged<int> onDays;

  /// Null while reading.
  final VoidCallback? onRefresh;

  static const double _stripHeight = 72;

  @override
  Widget build(BuildContext context) {
    final axis = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: PulseTokens.textTertiary,
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PulsePageHeadline(
          title: summary.headline,
          detail: [
            summary.detail,
            if (summary.lastCrashUnixMs > 0)
              'Last crash: ${formatCrashAgo(summary.lastCrashUnixMs)}.',
          ].join(' '),
          actions: [
            PulseSegmentedControl<int>(
              segments: [
                for (final days in CrashHistoryController.periods)
                  PulseSegment(value: days, label: '$days days'),
              ],
              selected: selectedDays,
              onChanged: onDays,
            ),
            IconButton(
              tooltip: 'Read the crash history again',
              onPressed: onRefresh,
              icon: const Icon(LucideIcons.refreshCw, size: 16),
            ),
          ],
        ),
        PulseDotChips(
          children: [
            for (final category in CrashCategory.values)
              _categoryChip(
                category,
                summary.counts[category] ?? 0,
                selected: selectedCategory == category,
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            PulseTokens.pagePadX,
            18,
            PulseTokens.pagePadX,
            16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                label: 'Crashes per day over the last ${summary.days} days. '
                    '${summary.total} in total.',
                child: ExcludeSemantics(
                  child: SizedBox(
                    height: _stripHeight,
                    child: _DayStrip(summary: summary),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${summary.days} days ago', style: axis),
                  Text('${summary.days ~/ 2} days ago', style: axis),
                  Text('Today', style: axis),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _categoryChip(
    CrashCategory category,
    int count, {
    required bool selected,
  }) =>
      PulseDotChip(
        color: count == 0
            ? PulseTokens.strokeStrong
            : switch (category) {
                CrashCategory.blueScreens => PulseTokens.severityCritical,
                CrashCategory.appCrashes ||
                CrashCategory.restarts =>
                  PulseTokens.severityError,
                CrashCategory.notResponding ||
                CrashCategory.other =>
                  PulseTokens.severityWarning,
              },
        label: category.label,
        value: '$count',
        selected: selected,
        semanticsLabel: '${category.label}: $count. '
            '${selected ? 'Showing only these. Tap to show all.' : 'Tap to show only these.'}',
        onPressed: () => onCategory(selected ? null : category),
      );
}

class _DayStrip extends StatelessWidget {
  const _DayStrip({required this.summary});

  final CrashHistorySummary summary;

  static const double _minBarHeight = 4;

  @override
  Widget build(BuildContext context) {
    final peak = summary.peakBucketCount;
    final buckets = summary.buckets;
    // Narrower gaps when there are many days, so 90 bars still fit.
    final gap = buckets.length > 45 ? 1.5 : 3.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < buckets.length; i++) ...[
          if (i > 0) SizedBox(width: gap),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final bucket = buckets[i];
                final ratio = peak == 0 ? 0.0 : bucket.count / peak;
                final height = _minBarHeight +
                    ratio * (constraints.maxHeight - _minBarHeight);
                final worst = bucket.worst;
                return Tooltip(
                  message: '${PulseFormatters.longDate(bucket.day)}: '
                      '${bucket.count == 0 ? 'no crashes' : crashTimesLabel(bucket.count)}',
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      height: height,
                      decoration: BoxDecoration(
                        color: worst == null
                            ? PulseTokens.strokeStrong
                            : CrashKindVisual.of(worst).color,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}
