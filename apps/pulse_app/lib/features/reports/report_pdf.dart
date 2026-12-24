import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pulse_protocol/pulse_constants.dart';

import '../../l10n/l10n.dart';
import 'report_document.dart';

/// The fonts a PDF carries along: with those built into PDF readers, names
/// with letters such as ş or ğ would be missing.
class ReportFonts {
  const ReportFonts({
    required this.regular,
    required this.medium,
    required this.semiBold,
  });

  static Future<ReportFonts> load(AssetBundle assets) async => ReportFonts(
        regular: await assets.load('assets/fonts/Geist-Regular.ttf'),
        medium: await assets.load('assets/fonts/Geist-Medium.ttf'),
        semiBold: await assets.load('assets/fonts/Geist-SemiBold.ttf'),
      );

  final ByteData regular;
  final ByteData medium;
  final ByteData semiBold;
}

/// Points per unit of [ReportSheet].
final double _unit = PdfPageFormat.a4.width / ReportSheet.width;

/// More pages than any report has. By itself the package stops at 20 for a
/// table.
const int _maxPages = 100000;

/// [document] as an A4 file, with its number of pages.
Future<({Uint8List bytes, int pageCount})> reportPdf(
  ReportDocument document,
  ReportFonts fonts,
  PulseLocalizations texts,
) async {
  final writer = _PdfWriter(fonts, texts);
  final file = pw.Document(title: document.title, creator: kProductName);
  file.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.symmetric(
        horizontal: ReportSheet.padX * _unit,
        vertical: ReportSheet.padY * _unit,
      ),
      maxPages: _maxPages,
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      header: (page) => writer.header(document, page),
      build: (_) => [
        writer.paragraph(document.about, soft: true, before: 0),
        pw.SizedBox(height: ReportSheet.beforeStatement * _unit),
        pw.Text(document.statement, style: writer.statement),
        for (final block in document.blocks) ...writer.block(block),
      ],
    ),
  );
  final bytes = await file.save();
  return (bytes: bytes, pageCount: file.document.pdfPageList.pages.length);
}

class _PdfWriter {
  _PdfWriter(ReportFonts fonts, this.texts)
      : _regular = pw.Font.ttf(fonts.regular),
        _medium = pw.Font.ttf(fonts.medium),
        _semiBold = pw.Font.ttf(fonts.semiBold);

  final PulseLocalizations texts;
  final pw.Font _regular;
  final pw.Font _medium;
  final pw.Font _semiBold;

  static final _ink = PdfColor.fromInt(ReportSheet.ink);
  static final _softInk = PdfColor.fromInt(ReportSheet.softInk);

  /// The package adds [pw.TextStyle.lineSpacing] to the height of the font.
  static const double _fontLineHeight = 1.3;

  pw.TextStyle _style(pw.Font font, double size, [PdfColor? color]) =>
      pw.TextStyle(
        font: font,
        fontNormal: font,
        fontBold: font,
        fontSize: size * _unit,
        color: color ?? _ink,
        lineSpacing: size * (ReportSheet.lineHeight - _fontLineHeight) * _unit,
      );

  late final _title = _style(_semiBold, ReportSheet.titleSize)
      .copyWith(letterSpacing: -0.03 * ReportSheet.titleSize * _unit);
  late final statement = _style(_medium, ReportSheet.statementSize);
  late final _heading = _style(_semiBold, ReportSheet.headingSize);
  late final _strong = _style(_semiBold, ReportSheet.textSize);
  late final _text = _style(_regular, ReportSheet.textSize);
  late final _soft = _style(_regular, ReportSheet.textSize, _softInk);

  pw.Widget header(ReportDocument document, pw.Context page) {
    final isFirst = page.pageNumber == 1;
    return pw.Padding(
      padding: pw.EdgeInsets.only(
        bottom: (isFirst ? ReportSheet.afterTitle : ReportSheet.beforeBlock) *
            _unit,
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text(document.title, style: isFirst ? _title : _soft),
          pw.Text(
            texts.reportPage(page.pageNumber, page.pagesCount),
            style: _soft,
          ),
        ],
      ),
    );
  }

  pw.Widget paragraph(
    String text, {
    bool soft = false,
    double before = ReportSheet.beforeText,
  }) =>
      pw.Padding(
        padding: pw.EdgeInsets.only(top: before * _unit),
        child: pw.Text(text, style: soft ? _soft : _text),
      );

  List<pw.Widget> block(ReportBlock block) => switch (block) {
        ReportHeading(:final text, :final small) => [
            // Not at the bottom of a page, away from what it is about.
            pw.NewPage(freeSpace: ReportSheet.keepAfterHeading * _unit),
            pw.Padding(
              padding: pw.EdgeInsets.only(
                top: (small
                        ? ReportSheet.beforeSmallHeading
                        : ReportSheet.beforeHeading) *
                    _unit,
              ),
              child: pw.Text(text, style: small ? _strong : _heading),
            ),
          ],
        ReportParagraph(:final text) => [paragraph(text)],
        ReportFacts(:final facts) => [_facts(facts)],
        ReportDays() => [_days(block)],
        ReportTable() => [
            pw.NewPage(freeSpace: ReportSheet.keepAfterHeading * _unit),
            pw.SizedBox(height: ReportSheet.beforeBlock * _unit),
            _table(block),
          ],
      };

  pw.Widget _facts(List<(String, String)> facts) => pw.Table(
        columnWidths: {
          0: pw.FixedColumnWidth(
            (ReportSheet.factNameWidth + ReportSheet.columnGap) * _unit,
          ),
          1: const pw.FlexColumnWidth(),
        },
        children: [
          for (final (name, value) in facts)
            pw.TableRow(
              children: [
                for (final (text, style) in [(name, _soft), (value, _text)])
                  pw.Padding(
                    padding: pw.EdgeInsets.only(
                      top: ReportSheet.factGap * _unit,
                      right: ReportSheet.columnGap * _unit,
                    ),
                    child: pw.Text(text, style: style),
                  ),
              ],
            ),
        ],
      );

  pw.Widget _days(ReportDays days) => pw.Padding(
        padding: pw.EdgeInsets.only(top: ReportSheet.beforeBlock * _unit),
        child: pw.Column(
          children: [
            pw.SizedBox(
              height: ReportSheet.dayHeight * _unit,
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  for (final (index, marked) in days.marked.indexed) ...[
                    if (index > 0)
                      pw.SizedBox(width: ReportSheet.dayGap * _unit),
                    pw.Expanded(
                      child: pw.Container(
                        height: _unit *
                            (marked
                                ? ReportSheet.dayHeight
                                : ReportSheet.emptyDayHeight),
                        decoration: pw.BoxDecoration(
                          color: PdfColor.fromInt(
                            marked ? ReportSheet.mark : ReportSheet.emptyDay,
                          ),
                          borderRadius:
                              pw.BorderRadius.circular(
                                ReportSheet.dayRadius * _unit,
                              ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            pw.SizedBox(height: ReportSheet.beforeText * _unit),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(days.first, style: _soft),
                pw.Text(days.last, style: _soft),
              ],
            ),
          ],
        ),
      );

  pw.Widget _table(ReportTable table) => _LongTable(
        rowCount: table.rows.length,
        header: _row(table.columns, [
          for (final column in table.columns) pw.Text(column.name, style: _soft),
        ]),
        rowAt: (index) {
          final row = table.rows[index];
          return pw.Container(
            decoration: pw.BoxDecoration(
              border: pw.Border(
                top: pw.BorderSide(
                  color: PdfColor.fromInt(ReportSheet.line),
                  width: _unit,
                ),
              ),
            ),
            child: _row(table.columns, [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(row.name, style: _strong),
                  if (row.detail.isNotEmpty) pw.Text(row.detail, style: _soft),
                ],
              ),
              for (final cell in row.cells) pw.Text(cell, style: _text),
            ]),
          );
        },
      );

  static pw.Widget _row(List<ReportColumn> columns, List<pw.Widget> cells) =>
      pw.Padding(
        padding: pw.EdgeInsets.symmetric(vertical: ReportSheet.rowPad * _unit),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (final (index, cell) in cells.indexed) ...[
              if (index == 0)
                pw.Expanded(child: cell)
              else
                pw.SizedBox(width: columns[index].width * _unit, child: cell),
              pw.SizedBox(width: ReportSheet.columnGap * _unit),
            ],
          ],
        ),
      );
}

/// A table over as many pages as it needs, with [header] on each.
///
/// [pw.Table] measures all rows that are left for every page: a timeline with
/// 700 events took minutes. This one measures only what fits on the page.
class _LongTable extends pw.Widget with pw.SpanningWidget {
  _LongTable({
    required this.header,
    required this.rowCount,
    required this.rowAt,
  });

  final pw.Widget header;
  final int rowCount;
  final pw.Widget Function(int index) rowAt;

  final _LongTableContext _rows = _LongTableContext();

  /// The header and the rows of the page that was laid out last.
  final List<pw.Widget> _shown = [];

  @override
  bool get canSpan => true;

  @override
  bool get hasMoreWidgets => _rows.end < rowCount;

  @override
  pw.WidgetContext saveContext() => _rows;

  @override
  void restoreContext(_LongTableContext context) {
    _rows
      ..apply(context)
      ..first = context.end;
  }

  /// Without a limit it is measured until it is higher than any page, which is
  /// all the package needs to know to ask again with the room that is left.
  @override
  void layout(
    pw.Context context,
    pw.BoxConstraints constraints, {
    bool parentUsesSize = false,
  }) {
    final width = constraints.maxWidth;
    final isLimited = constraints.hasBoundedHeight;
    final room = isLimited ? constraints.maxHeight : PdfPageFormat.a4.height;
    final tops = <double>[];
    var height = 0.0;
    _shown.clear();

    double measure(pw.Widget child) {
      child.layout(context, pw.BoxConstraints.tightFor(width: width));
      return child.box!.height;
    }

    void add(pw.Widget child, double childHeight) {
      _shown.add(child);
      tops.add(height);
      height += childHeight;
    }

    add(header, measure(header));
    var index = _rows.first;
    while (index < rowCount && height <= room) {
      final row = rowAt(index);
      final rowHeight = measure(row);
      // A row that is higher than a page is cut off, or it would never end.
      final fits = height + rowHeight <= room || index == _rows.first;
      if (isLimited && !fits) break;
      add(row, rowHeight);
      index++;
    }
    _rows.end = index;
    if (isLimited && height > room) height = room;
    for (final (i, child) in _shown.indexed) {
      child.box = PdfRect(
        0,
        height - tops[i] - child.box!.height,
        width,
        child.box!.height,
      );
    }
    box = PdfRect(0, 0, width, height);
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    for (final child in _shown) {
      final at = child.box!;
      child
        ..box = PdfRect(box!.left, box!.bottom + at.bottom, at.width, at.height)
        ..paint(context);
    }
  }
}

/// The rows [first] to [end] (not included) are on the page.
class _LongTableContext extends pw.WidgetContext {
  int first = 0;
  int end = 0;

  @override
  void apply(_LongTableContext other) {
    first = other.first;
    end = other.end;
  }

  @override
  _LongTableContext clone() => _LongTableContext()..apply(this);
}
