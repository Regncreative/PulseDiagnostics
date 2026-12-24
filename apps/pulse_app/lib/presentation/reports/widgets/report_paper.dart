import 'package:material_ui/material_ui.dart';

import '../../../features/reports/report_document.dart';
import '../../../features/reports/report_exporter.dart';
import '../../../features/reports/report_html.dart';
import '../../../features/reports/report_models.dart';
import '../../../l10n/l10n.dart';

/// The file of [draft] as a sheet of paper: the first page of a PDF, or all of
/// a web page, a table or a JSON file. Null while the report is made.
class ReportPaper extends StatelessWidget {
  const ReportPaper({super.key, required this.draft});

  final ReportDraft? draft;

  static const double _margin = 26;

  @override
  Widget build(BuildContext context) {
    final draft = this.draft;
    // The size of the text in the file does not follow the settings.
    return MediaQuery.withNoTextScaling(
      child: switch (draft?.format) {
        null => const _Pages(pageCount: 1, child: SizedBox.shrink()),
        ReportFormat.pdf => _Pages(
            pageCount: draft!.pageCount,
            child: _FirstPage(
              document: draft.document!,
              pageCount: draft.pageCount,
            ),
          ),
        ReportFormat.html => _LongSheet(
            pieces: _DocumentPieces(draft!.document!, reportHtmlFont).all,
          ),
        ReportFormat.csv || ReportFormat.json => _LongSheet(
            pieces: [
              for (final line in draft!.lines)
                _Piece((_) => Text(line, softWrap: false, style: _codeStyle)),
            ],
          ),
      },
    );
  }

  static const _codeStyle = TextStyle(
    fontFamily: 'GeistMono',
    fontSize: 12,
    height: 1.5,
    letterSpacing: 0,
    color: Color(ReportSheet.ink),
  );
}

const _sheetPadding = EdgeInsets.symmetric(
  horizontal: ReportSheet.padX,
  vertical: ReportSheet.padY,
);

const _sheetShadow = [
  BoxShadow(color: Color(0x47000000), blurRadius: 50, offset: Offset(0, 18)),
];

/// A page of paper, with the next one behind it when there are more.
class _Pages extends StatelessWidget {
  const _Pages({required this.pageCount, required this.child});

  static const double _nextPageOffset = 14;

  final int pageCount;
  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: ReportPaper._margin),
          child: Center(
            child: SizedBox(
              width: ReportSheet.width + _nextPageOffset,
              height: ReportSheet.pageHeight + _nextPageOffset,
              child: Stack(
                children: [
                  if (pageCount > 1)
                    const Positioned(
                      left: _nextPageOffset,
                      top: _nextPageOffset,
                      width: ReportSheet.width,
                      height: ReportSheet.pageHeight,
                      child: Opacity(
                        opacity: 0.5,
                        child: ColoredBox(color: Color(ReportSheet.paper)),
                      ),
                    ),
                  Container(
                    width: ReportSheet.width,
                    height: ReportSheet.pageHeight,
                    decoration: const BoxDecoration(
                      color: Color(ReportSheet.paper),
                      boxShadow: _sheetShadow,
                    ),
                    padding: _sheetPadding,
                    child: child,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

/// As many pieces of [document] as fit on one page, like in the PDF.
class _FirstPage extends StatelessWidget {
  const _FirstPage({required this.document, required this.pageCount});

  /// More than fit on a page when each is a single line.
  static const int _mostPieces = 60;

  final ReportDocument document;
  final int pageCount;

  @override
  Widget build(BuildContext context) {
    final pieces = _DocumentPieces(document, 'Geist', pageCount: pageCount)
        .all
        .take(_mostPieces)
        .toList();
    return ClipRect(
      child: CustomMultiChildLayout(
        delegate: _PageLayout([for (final piece in pieces) piece.needs]),
        children: [
          for (final (index, piece) in pieces.indexed)
            LayoutId(id: index, child: piece.build(context)),
        ],
      ),
    );
  }
}

/// Below each other until one does not fit; it and the rest are on the next
/// page.
class _PageLayout extends MultiChildLayoutDelegate {
  _PageLayout(this.needs);

  /// How much room has to be left for each piece.
  final List<double> needs;

  @override
  void performLayout(Size size) {
    var y = 0.0;
    var isFull = false;
    for (final (id, needed) in needs.indexed) {
      final child = layoutChild(id, BoxConstraints.tightFor(width: size.width));
      isFull = isFull || y + child.height > size.height || size.height - y < needed;
      positionChild(id, Offset(0, isFull ? size.height : y));
      y += child.height;
    }
  }

  @override
  bool shouldRelayout(_PageLayout oldDelegate) => true;
}

/// A sheet as long as what is on it.
class _LongSheet extends StatelessWidget {
  const _LongSheet({required this.pieces});

  final List<_Piece> pieces;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) => CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.symmetric(
                vertical: ReportPaper._margin,
                horizontal: ((constraints.maxWidth - ReportSheet.width) / 2)
                    .clamp(0, double.infinity),
              ),
              sliver: DecoratedSliver(
                decoration: const BoxDecoration(
                  color: Color(ReportSheet.paper),
                  boxShadow: _sheetShadow,
                ),
                sliver: SliverPadding(
                  padding: _sheetPadding,
                  sliver: SliverList.builder(
                    itemCount: pieces.length,
                    itemBuilder: (context, index) =>
                        ClipRect(child: pieces[index].build(context)),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}

/// Something on the sheet that is never split.
class _Piece {
  const _Piece(this.build, {this.needs = 0});

  final WidgetBuilder build;

  /// It starts on the next page when less than this is left.
  final double needs;
}

/// Draws a document with the measures of the files (see [ReportSheet]).
class _DocumentPieces {
  _DocumentPieces(this.document, this.fontFamily, {this.pageCount});

  final ReportDocument document;
  final String fontFamily;

  /// Null for a web page, which has no pages.
  final int? pageCount;

  TextStyle _style(
    double size, {
    FontWeight weight = FontWeight.w400,
    int color = ReportSheet.ink,
  }) =>
      TextStyle(
        fontFamily: fontFamily,
        fontSize: size,
        fontWeight: weight,
        height: ReportSheet.lineHeight,
        letterSpacing: 0,
        color: Color(color),
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  late final _text = _style(ReportSheet.textSize);
  late final _soft = _style(ReportSheet.textSize, color: ReportSheet.softInk);
  late final _strong = _style(ReportSheet.textSize, weight: FontWeight.w600);
  late final _heading =
      _style(ReportSheet.headingSize, weight: FontWeight.w600);

  static _Piece _padded(Widget child, double top, {double needs = 0}) => _Piece(
        (_) => Padding(padding: EdgeInsets.only(top: top), child: child),
        needs: needs,
      );

  List<_Piece> get all => [
        _Piece((_) => _title()),
        _padded(Text(document.about, style: _soft), ReportSheet.afterTitle),
        _padded(
          Text(
            document.statement,
            style: _style(ReportSheet.statementSize, weight: FontWeight.w500),
          ),
          ReportSheet.beforeStatement,
        ),
        for (final block in document.blocks) ..._block(block),
      ];

  Widget _title() {
    final title = Text(
      document.title,
      style: _style(ReportSheet.titleSize, weight: FontWeight.w600).copyWith(
        height: 1.2,
        letterSpacing: -0.03 * ReportSheet.titleSize,
      ),
    );
    final pages = pageCount;
    return pages == null
        ? title
        : Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: title),
              Builder(
                builder: (context) => Text(
                  context.l10n.reportPage(1, pages),
                  style: _soft,
                ),
              ),
            ],
          );
  }

  Iterable<_Piece> _block(ReportBlock block) => switch (block) {
        ReportHeading(:final text, :final small) => [
            _padded(
              Text(text, style: small ? _strong : _heading),
              small ? ReportSheet.beforeSmallHeading : ReportSheet.beforeHeading,
              needs: ReportSheet.keepAfterHeading,
            ),
          ],
        ReportParagraph(:final text) => [
            _padded(Text(text, style: _text), ReportSheet.beforeText),
          ],
        ReportFacts(:final facts) => [
            for (final (name, value) in facts)
              _padded(
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: ReportSheet.factNameWidth,
                      child: Text(name, style: _soft),
                    ),
                    const SizedBox(width: ReportSheet.columnGap),
                    Expanded(child: Text(value, style: _text)),
                  ],
                ),
                ReportSheet.factGap,
              ),
          ],
        ReportDays() => [_padded(_days(block), ReportSheet.beforeBlock)],
        ReportTable(:final columns, :final rows) => [
            _padded(
              _row(columns, [
                for (final column in columns) Text(column.name, style: _soft),
              ]),
              ReportSheet.beforeBlock,
              needs: ReportSheet.keepAfterHeading,
            ),
            for (final row in rows) _Piece((_) => _tableRow(columns, row)),
          ],
      };

  Widget _tableRow(List<ReportColumn> columns, ReportRow row) => DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(ReportSheet.line))),
        ),
        child: _row(columns, [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(row.name, style: _strong),
              if (row.detail.isNotEmpty) Text(row.detail, style: _soft),
            ],
          ),
          for (final cell in row.cells) Text(cell, style: _text),
        ]),
      );

  static Widget _row(List<ReportColumn> columns, List<Widget> cells) => Padding(
        padding: const EdgeInsets.symmetric(vertical: ReportSheet.rowPad),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (index, cell) in cells.indexed) ...[
              if (index == 0)
                Expanded(child: cell)
              else
                SizedBox(width: columns[index].width, child: cell),
              const SizedBox(width: ReportSheet.columnGap),
            ],
          ],
        ),
      );

  Widget _days(ReportDays days) => Column(
        children: [
          SizedBox(
            height: ReportSheet.dayHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (index, marked) in days.marked.indexed) ...[
                  if (index > 0) const SizedBox(width: ReportSheet.dayGap),
                  Expanded(
                    child: Container(
                      height: marked
                          ? ReportSheet.dayHeight
                          : ReportSheet.emptyDayHeight,
                      decoration: BoxDecoration(
                        color: Color(
                          marked ? ReportSheet.mark : ReportSheet.emptyDay,
                        ),
                        borderRadius:
                            BorderRadius.circular(ReportSheet.dayRadius),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: ReportSheet.beforeText),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(days.first, style: _soft),
              Text(days.last, style: _soft),
            ],
          ),
        ],
      );
}
