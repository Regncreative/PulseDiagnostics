import 'dart:convert';

import '../../l10n/l10n.dart';
import 'report_document.dart';

/// [document] as one web page that needs no other file.
String reportHtml(ReportDocument document, PulseLocalizations texts) {
  final body =
      [for (final block in document.blocks) _block(block, texts)].join('\n');
  return '''
<!DOCTYPE html>
<html lang="${texts.localeName}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width">
<title>${_text(document.title)}</title>
<style>
$_style
</style>
</head>
<body>
<main>
<h1>${_text(document.title)}</h1>
<p class="about">${_text(document.about)}</p>
<p class="statement">${_text(document.statement)}</p>
$body
</main>
</body>
</html>
''';
}

/// The font of the web page: a file without attachments can only use what
/// Windows has.
const String reportHtmlFont = 'Segoe UI';

String _color(int argb) =>
    '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

final String _style = '''
body { margin: 0; background: ${_color(ReportSheet.paper)}; color: ${_color(ReportSheet.ink)};
  font: ${ReportSheet.textSize}px/${ReportSheet.lineHeight} "$reportHtmlFont", system-ui, sans-serif;
  font-variant-numeric: tabular-nums; }
main { box-sizing: border-box; max-width: ${ReportSheet.width}px; margin: 0 auto;
  padding: ${ReportSheet.padY}px ${ReportSheet.padX}px; overflow-wrap: anywhere; }
h1 { font-size: ${ReportSheet.titleSize}px; line-height: 1.2; font-weight: 600; letter-spacing: -0.03em; margin: 0; }
h2 { font-size: ${ReportSheet.headingSize}px; font-weight: 600; margin: ${ReportSheet.beforeHeading}px 0 0; }
h3 { font-size: ${ReportSheet.textSize}px; font-weight: 600; margin: ${ReportSheet.beforeSmallHeading}px 0 0; }
p { margin: ${ReportSheet.beforeText}px 0 0; }
.about { color: ${_color(ReportSheet.softInk)}; margin-top: ${ReportSheet.afterTitle}px; }
.statement { font-size: ${ReportSheet.statementSize}px; font-weight: 500; margin-top: ${ReportSheet.beforeStatement}px; }
.days { display: flex; align-items: flex-end; gap: ${ReportSheet.dayGap}px; height: ${ReportSheet.dayHeight}px; margin-top: ${ReportSheet.beforeBlock}px; }
.days i { flex: 1; height: ${ReportSheet.emptyDayHeight}px; background: ${_color(ReportSheet.emptyDay)}; border-radius: ${ReportSheet.dayRadius}px; }
.days i.on { height: 100%; background: ${_color(ReportSheet.mark)}; }
.ends { display: flex; justify-content: space-between; color: ${_color(ReportSheet.softInk)}; }
table { width: 100%; border-collapse: collapse; table-layout: fixed; margin-top: ${ReportSheet.beforeBlock}px; }
th, td { text-align: left; vertical-align: top; font-weight: 400; padding: ${ReportSheet.rowPad}px ${ReportSheet.columnGap}px ${ReportSheet.rowPad}px 0; }
th { color: ${_color(ReportSheet.softInk)}; }
tbody tr { border-top: 1px solid ${_color(ReportSheet.line)}; }
b { font-weight: 600; }
td span { color: ${_color(ReportSheet.softInk)}; display: block; }
dl { display: grid; grid-template-columns: ${ReportSheet.factNameWidth}px 1fr; gap: ${ReportSheet.factGap}px ${ReportSheet.columnGap}px; margin: ${ReportSheet.beforeText}px 0 0; }
dt { color: ${_color(ReportSheet.softInk)}; }
dd { margin: 0; white-space: pre-line; }
@media print { tr, dl { break-inside: avoid; } h2, h3 { break-after: avoid; } .days i { print-color-adjust: exact; } }''';

const _escape = HtmlEscape();

String _text(String text) => _escape.convert(text);

String _block(ReportBlock block, PulseLocalizations texts) => switch (block) {
      ReportHeading(:final text, small: true) => '<h3>${_text(text)}</h3>',
      ReportHeading(:final text) => '<h2>${_text(text)}</h2>',
      ReportParagraph(:final text) => '<p>${_text(text)}</p>',
      ReportFacts(:final facts) => [
          '<dl>',
          for (final (name, value) in facts)
            '<dt>${_text(name)}</dt><dd>${_text(value)}</dd>',
          '</dl>',
        ].join('\n'),
      ReportDays(:final marked, :final first, :final last) => [
          '<div class="days" role="img" aria-label="'
              '${_text(texts.reportDaysMarked(marked.where((m) => m).length))}">',
          for (final day in marked) day ? '<i class="on"></i>' : '<i></i>',
          '</div>',
          '<div class="ends"><span>$first</span><span>$last</span></div>',
        ].join('\n'),
      ReportTable(:final columns, :final rows) => [
          '<table>',
          '<colgroup>',
          for (final column in columns)
            column == columns.first
                ? '<col>'
                : '<col style="width: ${column.width + ReportSheet.columnGap}px">',
          '</colgroup>',
          '<thead><tr>',
          for (final column in columns) '<th>${_text(column.name)}</th>',
          '</tr></thead>',
          '<tbody>',
          for (final row in rows)
            [
              '<tr><td><b>${_text(row.name)}</b>',
              if (row.detail.isNotEmpty) '<span>${_text(row.detail)}</span>',
              '</td>',
              for (final cell in row.cells) '<td>${_text(cell)}</td>',
              '</tr>',
            ].join(),
          '</tbody>',
          '</table>',
        ].join('\n'),
    };
