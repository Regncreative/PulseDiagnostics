import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/theme/pulse_theme.dart';
import '../../application/reports_controller.dart';
import '../../application/shell_navigation.dart';
import '../../features/reports/report_models.dart';
import '../../l10n/l10n.dart';
import '../components/pulse_empty_state.dart';
import '../components/pulse_page_headline.dart';
import '../components/pulse_refresh_button.dart';
import 'widgets/report_list.dart';
import 'widgets/report_paper.dart';
import 'widgets/report_save_bar.dart';

/// Saves what Pulse knows as a PDF, a web page, a CSV table or JSON, and shows
/// the file before it is saved (ADR-018).
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, required this.title});

  final String title;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  static const double _listWidth = 400;

  ShellNavigation? _navigation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_navigation != null) return;
    _navigation = context.read<ShellNavigation>()
      ..addListener(_takePendingReport);
    WidgetsBinding.instance.addPostFrameCallback((_) => _takePendingReport());
  }

  @override
  void dispose() {
    _navigation?.removeListener(_takePendingReport);
    super.dispose();
  }

  /// Another page asked for one report, such as Inventory for its list.
  void _takePendingReport() {
    final report = _navigation?.pendingReport;
    if (report == null || !mounted) return;
    _navigation?.consumeReport();
    context.read<ReportsController>().choose(report);
  }

  @override
  Widget build(BuildContext context) {
    final reports = context.watch<ReportsController>();
    final problem = reports.problem;
    final texts = context.l10n;
    Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PulsePageHeadline(
          title: texts.reportsHeadline(
            reports.template.objectIn(texts),
            reports.format.objectIn(texts),
          ),
          detail: problem == null
              ? texts.reportsHeadlineNote
              : texts.reportsNothingYet,
          actions: [
            PulseRefreshButton(
              tooltip: texts.reportsReadAgain,
              onPressed: reports.refresh,
            ),
          ],
        ),
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: PulseTokens.stroke)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: _listWidth,
                  decoration: BoxDecoration(
                    border:
                        Border(right: BorderSide(color: PulseTokens.stroke)),
                  ),
                  child: ReportList(
                    selected: reports.template,
                    onSelected: reports.choose,
                  ),
                ),
                Expanded(
                  child: problem == null
                      ? ReportPaper(draft: reports.draft)
                      : PulseEmptyState(
                          icon: LucideIcons.fileX,
                          title: texts.reportsNone,
                          message: problem(texts),
                        ),
                ),
              ],
            ),
          ),
        ),
        const ReportSaveBar(),
      ],
    );
  }
}
