import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../app/theme/pulse_theme.dart';
import '../../application/inventory_controller.dart';
import '../../application/shell_navigation.dart';
import '../../features/inventory/inventory_items.dart';
import '../../features/inventory/inventory_summary.dart';
import '../../features/reports/report_models.dart';
import '../../features/inventory/widgets/inventory_overview.dart';
import '../../features/inventory/widgets/inventory_table.dart';
import '../../ipc/pulse_ipc_client.dart';
import '../../l10n/l10n.dart';
import '../components/pulse_app_bar.dart';
import '../components/pulse_button.dart';
import '../components/pulse_dot_chips.dart';
import '../components/pulse_empty_state.dart';
import '../components/pulse_link.dart';
import '../components/pulse_page_headline.dart';
import '../components/pulse_refresh_button.dart';
import '../components/pulse_search_field.dart';
import '../components/service_lifecycle_controls.dart';
import '../utils/pulse_snack.dart';

/// What is built in, connected and installed (ADR-011). Starts with the whole
/// PC on one page; a line of it, or a result of the search, opens the list.
class InventoryPage extends StatefulWidget {
  const InventoryPage({super.key, required this.title});

  final String title;

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  /// The list that is open; null shows the whole PC.
  InventoryDomainId? _domain;

  /// The search of the whole PC; kept while one of its results is open.
  String _pcQuery = '';
  String _listQuery = '';

  /// Null until the user picks one: the first that the list offers.
  String? _choice;

  /// Null until the user opens or closes one, empty when all are closed.
  String? _openId;

  void _openList(InventoryDomainId domain, {String? itemId}) => setState(() {
        _domain = domain;
        _listQuery = '';
        _openId = itemId;
        // The item can be outside of the first choice.
        _choice = itemId == null ? null : InventoryChoices.all;
      });

  Future<void> _copy(InventoryItem item) async {
    await Clipboard.setData(ClipboardData(text: item.asText()));
    if (mounted) PulseSnack.success(context, context.l10n.messageCopied);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<InventoryController>();
    final isConnected = context.select<PulseIpcClient, bool>(
      (c) => c.status.state == IpcConnectionState.connected,
    );
    if (!isConnected) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PulseAppBar(title: widget.title),
          Expanded(
            child: ServiceOfflineRecovery(
              titleFallback: context.l10n.healthOffline,
            ),
          ),
        ],
      );
    }
    final domain = _domain;
    return domain == null
        ? _overview(controller)
        : _list(controller, domain);
  }

  List<Widget> _actions(
    InventoryController controller, {
    required String? searchHint,
    required String query,
    required ValueChanged<String> onSearch,
  }) {
    final texts = context.l10n;
    return [
        if (searchHint != null)
          PulseSearchField(hint: searchHint, query: query, onChanged: onSearch),
        PulseButton(
          label: texts.inventoryExport,
          icon: LucideIcons.download,
          variant: PulseButtonVariant.secondary,
          tooltip: texts.inventoryExportHint,
          onPressed: () =>
              context.read<ShellNavigation>().openReport(
                    ReportTemplateX.forDomain(_domain),
                  ),
        ),
        PulseRefreshButton(
          tooltip: texts.inventoryRefresh,
          onPressed: controller.loading ? null : controller.refresh,
        ),
      ];
  }

  /// Why something is missing, below the headline.
  Widget _notice(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(
          PulseTokens.pagePadX,
          0,
          PulseTokens.pagePadX,
          12,
        ),
        child: Text(
          text,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: PulseTokens.warning),
        ),
      );

  Widget _overview(InventoryController controller) {
    final texts = context.l10n;
    final summary = controller.summaryIn(texts);
    final query = _pcQuery.trim();
    final error = controller.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PulsePageHeadline(
          title: summary.headline,
          detail: summary.detail,
          icon: summary.hasProblem ? LucideIcons.triangleAlert : null,
          iconColor: PulseTokens.warning,
          actions: _actions(
            controller,
            searchHint: texts.inventorySearchPc,
            query: _pcQuery,
            onSearch: (text) => setState(() => _pcQuery = text),
          ),
        ),
        if (error != null) _notice(texts.inventoryIncomplete(error(texts))),
        const SizedBox(height: 6),
        Expanded(
          child: query.isEmpty
              ? InventoryOverview(summary: summary, onOpen: _openList)
              : _results(summary, query),
        ),
      ],
    );
  }

  Widget _results(InventorySummary summary, String query) {
    final texts = context.l10n;
    final found = summary.search(query);
    if (found.isEmpty) return _nothingFound(query);
    return InventoryTable(
      key: ValueKey(query),
      columns: [texts.factAbout, '', texts.factFoundIn],
      items: [
        for (final item in found)
          InventoryItem(
            domain: item.domain,
            id: item.id,
            name: item.name,
            tag: item.tag,
            cells: [
              item.cells.first,
              const InventoryCell(''),
              InventoryCell(item.domain.labelIn(texts)),
            ],
            facts: item.facts,
          ),
      ],
      openId: null,
      onOpen: (item) => _openList(item.domain, itemId: item.id),
      onCopy: _copy,
    );
  }

  Widget _nothingFound(String query) => PulseEmptyState(
        icon: LucideIcons.search,
        title: context.l10n.inventoryNothingFound,
        message: context.l10n.inventoryNothingFoundNote(query),
      );

  Widget _list(InventoryController controller, InventoryDomainId domain) {
    final texts = context.l10n;
    final summary = controller.summaryIn(texts);
    final (headline, detail) = summary.listHeadline(domain);
    final query = _listQuery.trim();
    final all = summary.itemsOf(domain);
    final matching = query.isEmpty
        ? all
        : all.where((item) => item.matches(query)).toList();
    final choices = inventoryChoices(texts, domain, matching);
    final wanted = _choice ??
        firstInventoryChoice(inventoryChoices(texts, domain, all));
    final choice =
        choices.any((c) => c.$1 == wanted) ? wanted : InventoryChoices.all;
    final items = choice == InventoryChoices.all
        ? matching
        : matching.where((item) => item.choices.contains(choice)).toList();
    // A single thing has nothing to choose from.
    final openId = _openId ?? (all.length == 1 ? all.single.id : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            // The arrow is in line with the text of the page.
            padding: const EdgeInsets.only(left: PulseTokens.pagePadX - 4),
            child: PulseLink(
              label: texts.inventoryBack,
              icon: LucideIcons.chevronLeft,
              onPressed: () => setState(() => _domain = null),
            ),
          ),
        ),
        PulsePageHeadline(
          title: headline,
          detail: detail,
          actions: _actions(
            controller,
            searchHint: all.length > 1
                ? texts.inventorySearchPart(domain.labelIn(texts))
                : null,
            query: _listQuery,
            onSearch: (text) => setState(() {
              // Whoever searches does not know which choice holds it.
              if (_listQuery.isEmpty) _choice = InventoryChoices.all;
              _listQuery = text;
            }),
          ),
        ),
        if (controller.snapshot(domain)?.truncated ?? false)
          _notice(texts.inventoryTruncated),
        if (choices.isNotEmpty)
          PulseDotChips(
            children: [
              for (final (id, count) in choices)
                PulseDotChip(
                  label: InventoryChoices.labelIn(texts, id),
                  detail: '$count',
                  selected: id == choice,
                  onPressed: () => setState(() => _choice = id),
                ),
            ],
          ),
        Expanded(
          child: items.isEmpty
              ? (query.isEmpty
                  ? _emptyList(controller, domain)
                  : _nothingFound(query))
              : InventoryTable(
                  key: ValueKey((domain, choice)),
                  columns: domain.columnsIn(texts),
                  items: items,
                  openId: openId,
                  onOpen: (item) => setState(
                    () => _openId = item.id == openId ? '' : item.id,
                  ),
                  onCopy: _copy,
                ),
        ),
      ],
    );
  }

  Widget _emptyList(InventoryController controller, InventoryDomainId domain) {
    final texts = context.l10n;
    final snapshot = controller.snapshot(domain);
    final failed = snapshot == null
        ? controller.error != null
        : snapshot.status == InventoryStatus.error ||
            snapshot.status == InventoryStatus.accessDenied;
    if (snapshot == null && !failed) {
      return PulseEmptyState(
        icon: LucideIcons.loader,
        title: texts.inventoryLoading,
        message: texts.inventoryLoadingNote,
      );
    }
    return PulseEmptyState(
      icon: failed ? LucideIcons.triangleAlert : LucideIcons.packageSearch,
      title: failed ? texts.inventoryListFailed : texts.inventoryEmpty,
      message: failed
          ? controller.error?.call(texts) ??
              (snapshot?.status == InventoryStatus.accessDenied
                  ? texts.inventoryListDenied
                  : texts.inventoryNoAnswer)
          : texts.inventoryEmptyNote,
      actionLabel: texts.inventoryTryAgain,
      onAction: controller.refresh,
    );
  }
}
