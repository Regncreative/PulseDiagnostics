import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/crash_history_controller.dart';
import '../../../application/inventory_controller.dart';
import '../../../application/timeline_session_controller.dart';
import '../../../features/inventory/inventory_summary.dart';
import '../../../features/reports/report_models.dart';
import '../../../l10n/l10n.dart';
import '../../../l10n/numbers.dart';

/// Everything that can be saved, in groups, each with how much is in it.
class ReportList extends StatelessWidget {
  const ReportList({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final ReportTemplate selected;
  final ValueChanged<ReportTemplate> onSelected;

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: PulseTokens.textTertiary,
          fontWeight: FontWeight.w500,
        );
    return ListView(
      padding: const EdgeInsets.only(bottom: PulseTokens.spaceLg),
      children: [
        for (final group in ReportGroup.values) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PulseTokens.pagePadX,
              18,
              PulseTokens.spaceLg,
              7,
            ),
            child: Semantics(
              header: true,
              child: Text(group.labelIn(context.l10n), style: titleStyle),
            ),
          ),
          for (final template in group.templates)
            _ReportRow(
              template: template,
              isSelected: template == selected,
              onPressed: () => onSelected(template),
            ),
        ],
      ],
    );
  }
}

class _ReportRow extends StatelessWidget {
  const _ReportRow({
    required this.template,
    required this.isSelected,
    required this.onPressed,
  });

  static const double _minHeight = 42;
  static const double _markWidth = 3;

  final ReportTemplate template;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: isSelected,
        child: Material(
          color: isSelected ? PulseTokens.surface : Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            child: Container(
              constraints: const BoxConstraints(minHeight: _minHeight),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    width: _markWidth,
                    color:
                        isSelected ? PulseTokens.accent : Colors.transparent,
                  ),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(
                PulseTokens.pagePadX - _markWidth,
                6,
                PulseTokens.spaceLg,
                6,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      template.titleIn(context.l10n),
                      style: textTheme.bodyLarge?.copyWith(
                        fontSize: 15,
                        letterSpacing: 0,
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Text(
                    _howMuch(context),
                    style: textTheme.bodyMedium?.copyWith(
                      color: PulseTokens.textTertiary,
                      letterSpacing: 0,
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

  /// Empty until it is read.
  String _howMuch(BuildContext context) {
    final texts = context.l10n;
    switch (template) {
      case ReportTemplate.crashHistory:
        final crashes = context.watch<CrashHistoryController>();
        final history = crashes.history;
        final days = texts.reportDays(crashes.days);
        if (history == null || history.days != crashes.days) return days;
        final count = history.groups.fold(0, (sum, group) => sum + group.count);
        return texts.reportDaysAndCrashes(days, count);
      case ReportTemplate.timeline:
        final count = context.select<TimelineSessionController, int>(
          (timeline) => timeline.events.length,
        );
        return texts.reportLoaded(texts.grouped(count));
      case ReportTemplate.healthSnapshot:
        return texts.reportThisMoment;
      case ReportTemplate.diagnostics:
        return texts.reportForBugReport;
      case ReportTemplate.systemInventory:
        final summary = _summary(context, texts);
        final parts = template.domains
            .where((domain) => summary.itemsOf(domain).isNotEmpty)
            .length;
        return parts == 0 ? '' : texts.reportParts(parts);
      case ReportTemplate.hardwareInventory ||
            ReportTemplate.softwareInventory ||
            ReportTemplate.serviceInventory ||
            ReportTemplate.driverInventory:
        final summary = _summary(context, texts);
        final count = template.domains.fold(
          0,
          (sum, domain) => sum + summary.itemsOf(domain).length,
        );
        return count == 0 ? '' : texts.grouped(count);
    }
  }

  static InventorySummary _summary(
    BuildContext context,
    PulseLocalizations texts,
  ) =>
      context.select<InventoryController, InventorySummary>(
        (inventory) => inventory.summaryIn(texts),
      );
}
