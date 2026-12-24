import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../l10n/l10n.dart';
import '../../../presentation/components/pulse_button.dart';
import '../../../presentation/components/pulse_facts.dart';
import '../inventory_items.dart';

/// Things of the inventory in rows of four columns. The names of the columns
/// sort; a row opens in place with everything Windows says about it.
class InventoryTable extends StatefulWidget {
  const InventoryTable({
    super.key,
    required this.columns,
    required this.items,
    required this.openId,
    required this.onOpen,
    required this.onCopy,
  });

  /// Names of the three columns beside the name.
  final List<String> columns;
  final List<InventoryItem> items;

  /// The opened item; null for none.
  final String? openId;
  final ValueChanged<InventoryItem> onOpen;
  final ValueChanged<InventoryItem> onCopy;

  @override
  State<InventoryTable> createState() => _InventoryTableState();
}

double get _rowHeight => PulseThemeScope.closeRows ? 38 : 46;

class _InventoryTableState extends State<InventoryTable> {
  /// 0 is the name, then the three columns.
  int _sortedBy = 0;
  bool _ascending = true;

  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: _offsetOfOpenItem(),
  );

  /// Rows that stay visible above an item the list starts with.
  static const int _rowsAbove = 3;

  double _offsetOfOpenItem() {
    final index = widget.items.indexWhere((item) => item.id == widget.openId);
    return index <= _rowsAbove ? 0 : (index - _rowsAbove) * _rowHeight;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<InventoryItem> _sorted() {
    if (_sortedBy == 0 && _ascending) return widget.items;
    final direction = _ascending ? 1 : -1;
    if (_sortedBy == 0) return widget.items.reversed.toList();
    // Equal values stay in the order of the names.
    final column = _sortedBy - 1;
    final indexed = widget.items.indexed.toList()
      ..sort((a, b) {
        final difference = a.$2.cells[column].compareTo(b.$2.cells[column]);
        return difference != 0 ? difference * direction : a.$1 - b.$1;
      });
    return [for (final (_, item) in indexed) item];
  }

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final items = _sorted();
    final widths = _ColumnWidths.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(
          names: [texts.columnName, ...widget.columns],
          widths: widths,
          sortedBy: _sortedBy,
          ascending: _ascending,
          onSort: (column) => setState(() {
            _ascending = column == _sortedBy ? !_ascending : true;
            _sortedBy = column;
          }),
        ),
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            itemCount: items.length,
            itemBuilder: (context, i) {
              final item = items[i];
              return _ItemRow(
                key: ValueKey((item.domain, item.id)),
                item: item,
                widths: widths,
                isOpen: item.id == widget.openId,
                onPressed: () => widget.onOpen(item),
                onCopy: () => widget.onCopy(item),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ColumnWidths {
  const _ColumnWidths(this.name, this.third, this.fourth);

  factory _ColumnWidths.of(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= _wideWindow
          ? const _ColumnWidths(372, 170, 190)
          : const _ColumnWidths(300, 150, 170);

  static const double _wideWindow = 1320;
  static const double gap = 18;

  final double name;
  final double third;
  final double fourth;

  Widget row(List<Widget> cells) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: name, child: cells[0]),
          const SizedBox(width: gap),
          Expanded(child: cells[1]),
          const SizedBox(width: gap),
          SizedBox(width: third, child: cells[2]),
          const SizedBox(width: gap),
          SizedBox(width: fourth, child: cells[3]),
        ],
      );
}

class _Header extends StatelessWidget {
  const _Header({
    required this.names,
    required this.widths,
    required this.sortedBy,
    required this.ascending,
    required this.onSort,
  });

  final List<String> names;
  final _ColumnWidths widths;
  final int sortedBy;
  final bool ascending;
  final ValueChanged<int> onSort;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(
          PulseTokens.pagePadX,
          8,
          PulseTokens.pagePadX,
          6,
        ),
        child: widths.row([
          for (final (column, name) in names.indexed) _name(context, column, name),
        ]),
      );

  Widget _name(BuildContext context, int column, String name) {
    final texts = context.l10n;
    if (name.isEmpty) return const SizedBox.shrink();
    final sorted = column == sortedBy;
    return Align(
      alignment: Alignment.centerLeft,
      child: MergeSemantics(
        child: Semantics(
          button: true,
          selected: sorted,
          hint: texts.inventorySortHint,
          child: InkWell(
            onTap: () => onSort(column),
            borderRadius: BorderRadius.circular(PulseTokens.radiusSm),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontSize: 13.5,
                            color: sorted
                                ? PulseTokens.textPrimary
                                : PulseTokens.textTertiary,
                            fontWeight: sorted ? FontWeight.w600 : null,
                          ),
                    ),
                  ),
                  if (sorted) ...[
                    const SizedBox(width: 4),
                    Icon(
                      ascending ? LucideIcons.arrowUp : LucideIcons.arrowDown,
                      size: 13,
                      color: PulseTokens.textSecondary,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    super.key,
    required this.item,
    required this.widths,
    required this.isOpen,
    required this.onPressed,
    required this.onCopy,
  });

  static double get _padY => PulseThemeScope.closeRows ? 8 : 12;

  final InventoryItem item;
  final _ColumnWidths widths;
  final bool isOpen;
  final VoidCallback onPressed;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontSize: 14.5,
          height: 1.45,
          letterSpacing: 0,
          color: PulseTokens.textSecondary,
        );
    final isBroken = item.choices.contains(InventoryChoices.problem);
    final color = isBroken ? PulseTokens.warning : PulseTokens.textTertiary;
    final row = MergeSemantics(
      child: Semantics(
        button: true,
        expanded: isOpen,
        child: InkWell(
          onTap: onPressed,
          hoverColor: isOpen ? Colors.transparent : PulseTokens.surface,
          focusColor: PulseTokens.surfaceHover,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: _rowHeight - 1),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: PulseTokens.pagePadX,
                vertical: _padY,
              ),
              child: widths.row([
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: item.name),
                      if (item.tag.isNotEmpty)
                        TextSpan(
                          text: '   ${item.tag}',
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                    ],
                  ),
                  maxLines: isOpen ? null : 1,
                  overflow: isOpen ? null : TextOverflow.ellipsis,
                  style: style?.copyWith(
                    color: PulseTokens.textPrimary,
                    fontWeight: isOpen ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
                for (final cell in item.cells)
                  Text(
                    cell.text,
                    maxLines: isOpen ? null : 1,
                    overflow: isOpen ? null : TextOverflow.ellipsis,
                    style: style,
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
    return Material(
      color: isOpen ? PulseTokens.surface : Colors.transparent,
      shape: Border(top: BorderSide(color: PulseTokens.stroke)),
      child: isOpen
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [row, _details(context.l10n, style, isBroken)],
            )
          : row,
    );
  }

  Widget _details(
    PulseLocalizations texts,
    TextStyle? style,
    bool isBroken,
  ) => Padding(
        padding: const EdgeInsets.fromLTRB(
          PulseTokens.pagePadX,
          2,
          PulseTokens.pagePadX,
          18,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SizedBox(
              width: widths.name + _ColumnWidths.gap,
              child: Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: const EdgeInsets.only(right: 24),
                  child: Text(
                    item.problem,
                    style: style?.copyWith(
                      color: isBroken ? PulseTokens.warning : null,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(child: _Facts(item)),
            const SizedBox(width: _ColumnWidths.gap),
            PulseButton(
              label: texts.inventoryCopy,
              icon: LucideIcons.copy,
              variant: PulseButtonVariant.secondary,
              tooltip: texts.inventoryCopyHint,
              onPressed: onCopy,
            ),
          ],
        ),
      );
}

/// The facts of an item; long lists in two columns.
class _Facts extends StatelessWidget {
  const _Facts(this.item);

  static const int _longList = 8;
  static const double _twoColumns = 620;

  final InventoryItem item;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final facts = item.facts;
          if (facts.length < _longList || constraints.maxWidth < _twoColumns) {
            return PulseFacts(facts);
          }
          final half = (facts.length + 1) ~/ 2;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: PulseFacts(facts.take(half).toList())),
              const SizedBox(width: 28),
              Expanded(child: PulseFacts(facts.skip(half).toList())),
            ],
          );
        },
      );
}
