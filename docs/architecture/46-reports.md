# 46 — Reports

| Field | Value |
|-------|-------|
| Status | In development (branch `feat/time-bar-interface`) |
| Decision | [ADR-018](decisions/ADR-018-time-bar-and-metric-history.md) |
| Code | `lib/features/reports/`, `lib/application/reports_controller.dart`, `lib/presentation/reports/` |

A report is a file with one thing Pulse knows: the crash history, the loaded timeline, the state of this moment, or a part of the inventory. The page shows the file before it is saved, and saves exactly the bytes it shows.

## Architecture

```text
service, timeline, inventory
        ↓  ReportsController        reads what the chosen report needs
   ReportInput
        ↓  makeReport               in another isolate
  ┌─────┴──────────────┐
  │ PDF, HTML          │ CSV, JSON
  │ reportDocument     │ reportCsv, reportJson
  │   ↓                │   ↓
  │ reportPdf,         │ masked fields
  │ reportHtml         │
  └─────┬──────────────┘
   ReportDraft                      bytes, and what the page shows of them
        ↓  saveReport
   ExportWriter                     the folder of the settings, or Downloads/Pulse/Reports
```

## Responsibilities

- `report_contents.dart` decides what a report says to a person: a title, one sentence with what matters, and blocks (facts, days, tables, texts).
- `report_document.dart` holds these blocks and the measures of the sheet. PDF, HTML and the preview draw the same document with the same measures, so the preview is true.
- `report_data.dart` writes the fields for other programs. It has more fields than the PDF and keeps the spelling of Windows, such as `LocalSystem`.
- `ReportsController` reads only while the page is open, drops a draft as soon as *Hide personal details* changes, and says why a report cannot be made.

## Dependencies

- `pdf` 3.13 for the PDF, with the Geist fonts of the app embedded.
- `PersonalDataRedactor` for *Hide personal details* (on by default).
- `ExportWriter` for the folder and the messages when Windows refuses it.

## Public API

| Name | Use |
|------|-----|
| `makeReport(ReportInput, mask:, fonts:)` | Makes a `ReportDraft` |
| `saveReport(ReportDraft, template:, exportDirectory:, writer:)` | Writes it |
| `ReportTemplateX.forDomain(domain)` | The report that holds a part of the inventory |
| `ShellNavigation.openReport(template)` | Opens the page with a report chosen |

## Example

To add a report: add it to `ReportTemplate` and one `ReportGroup`, say what it reads in `ReportsController._input`, and add its content in `report_contents.dart` and `report_data.dart`. The tests fail until every format has it.

## Rules

- The first sentence says what matters, not what the file is.
- Nothing in a file refers to the internet; the HTML has no script and no linked file.
- Text from Windows is escaped in HTML and cut in a PDF table (500 characters), because a row has to fit on a page. CSV and JSON have all of it.

## Tests

`report_exporter_test.dart` (contents, masking in every format, long lists) and `reports_page_test.dart` (the page and `ReportsController`).

## Limitations

- Geist has no Chinese, Japanese, Korean, Arabic, Hebrew or Thai letters. A PDF shows a box for them; HTML, CSV and JSON have them.
- `pw.Table` measures all remaining rows for every page, which took minutes for 700 events. `report_pdf.dart` has its own table that measures one page at a time.
- Masking knows names from fields, paths and accounts. It cannot tell every name in a free text from other words, so the page asks to look through the file.

## Future improvements

- A day or a week of the recorded history as a report.
