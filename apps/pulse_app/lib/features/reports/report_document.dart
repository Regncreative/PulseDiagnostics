/// A report for people, before it becomes a PDF, a web page or the preview on
/// the Reports page. All three draw the same blocks with [ReportSheet].
class ReportDocument {
  const ReportDocument({
    required this.title,
    required this.about,
    required this.statement,
    required this.blocks,
  });

  final String title;

  /// What it covers and what made it.
  final String about;

  /// The report in a sentence or two.
  final String statement;
  final List<ReportBlock> blocks;

  /// The same report with [change] applied to every text in it.
  ReportDocument map(String Function(String text) change) => ReportDocument(
        title: title,
        about: change(about),
        statement: change(statement),
        blocks: [for (final block in blocks) block.map(change)],
      );
}

sealed class ReportBlock {
  const ReportBlock();

  ReportBlock map(String Function(String text) change);
}

/// Starts a part of the report, or with [small] a thing within it.
class ReportHeading extends ReportBlock {
  const ReportHeading(this.text, {this.small = false});

  final String text;
  final bool small;

  @override
  ReportBlock map(String Function(String text) change) =>
      ReportHeading(change(text), small: small);
}

class ReportParagraph extends ReportBlock {
  const ReportParagraph(this.text);

  final String text;

  @override
  ReportBlock map(String Function(String text) change) =>
      ReportParagraph(change(text));
}

/// Names with their values, one below the other.
class ReportFacts extends ReportBlock {
  const ReportFacts(this.facts);

  final List<(String name, String value)> facts;

  @override
  ReportBlock map(String Function(String text) change) => ReportFacts([
        for (final (name, value) in facts) (name, change(value)),
      ]);
}

/// A row of days, marked when something happened on them.
class ReportDays extends ReportBlock {
  const ReportDays({
    required this.marked,
    required this.first,
    required this.last,
  });

  final List<bool> marked;

  /// The names of the first and the last day.
  final String first;
  final String last;

  @override
  ReportBlock map(String Function(String text) change) => this;
}

class ReportTable extends ReportBlock {
  const ReportTable({required this.columns, required this.rows});

  /// The first column takes the width that the others leave.
  final List<ReportColumn> columns;
  final List<ReportRow> rows;

  @override
  ReportBlock map(String Function(String text) change) => ReportTable(
        columns: columns,
        rows: [
          for (final row in rows)
            ReportRow(
              change(row.name),
              change(row.detail),
              [for (final cell in row.cells) change(cell)],
            ),
        ],
      );
}

class ReportColumn {
  const ReportColumn(this.name, [this.width = 0]);

  final String name;

  /// In [ReportSheet] units; not used for the first column.
  final double width;
}

class ReportRow {
  const ReportRow(this.name, this.detail, this.cells);

  final String name;

  /// Below the name in the first column; can be empty.
  final String detail;

  /// The other columns.
  final List<String> cells;
}

/// Measures and colours of the sheet of paper. A unit is one pixel of the web
/// page and of the preview; [width] units are the width of an A4 page.
abstract final class ReportSheet {
  static const double width = 640;

  /// Height of an A4 page of that width.
  static const double pageHeight = width * 297 / 210;
  static const double padX = 48;
  static const double padY = 40;

  static const double titleSize = 27;
  static const double statementSize = 16;
  static const double headingSize = 16;
  static const double textSize = 13;
  static const double lineHeight = 1.4;

  static const double afterTitle = 5;
  static const double beforeStatement = 22;
  static const double beforeHeading = 26;
  static const double beforeSmallHeading = 14;
  static const double beforeText = 6;
  static const double beforeBlock = 16;

  /// A heading or table with less room below it goes to the next page.
  static const double keepAfterHeading = 90;

  static const double rowPad = 9;
  static const double columnGap = 10;
  static const double factGap = 5;
  static const double factNameWidth = 150;

  static const double dayGap = 4;
  static const double dayHeight = 34;
  static const double emptyDayHeight = 3;
  static const double dayRadius = 2;

  /// ARGB. Paper is white in every theme.
  static const int paper = 0xFFFFFFFF;
  static const int ink = 0xFF111114;
  static const int softInk = 0xFF55555E;
  static const int line = 0xFFE2E2E7;
  static const int mark = 0xFFC81E1E;
  static const int emptyDay = 0xFFD9D9DF;
}
