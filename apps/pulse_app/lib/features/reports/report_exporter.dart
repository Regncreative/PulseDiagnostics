import 'dart:convert';
import 'dart:typed_data';

import 'package:pulse_protocol/pulse_wire.dart';

import '../../platform/export_writer.dart';
import '../privacy/personal_data_redactor.dart';
import 'report_contents.dart';
import 'report_data.dart';
import 'report_document.dart';
import 'report_html.dart';
import 'report_input.dart';
import 'report_models.dart';
import 'report_pdf.dart';

/// A finished report: the preview shows it, and saving writes [bytes] as they
/// are.
class ReportDraft {
  const ReportDraft({
    required this.format,
    required this.bytes,
    this.document,
    this.lines = const [],
    this.pageCount = 0,
  });

  final ReportFormat format;
  final Uint8List bytes;

  /// What the file shows; null for the formats made of [lines].
  final ReportDocument? document;

  /// The text of a CSV or JSON file, its beginning when it is long.
  final List<String> lines;

  /// Of a PDF.
  final int pageCount;
}

/// How much of a CSV or JSON file the preview shows.
const int _previewLines = 2000;

/// Makes the report. With [mask] personal details are replaced first, so
/// nothing of them reaches the file or the preview.
Future<ReportDraft> makeReport(
  ReportInput input, {
  required bool mask,
  required ReportFonts fonts,
}) async {
  final redactor = mask ? reportRedactor(input) : null;
  String clean(String text) => redactor?.redact(text) ?? text;
  switch (input.format) {
    case ReportFormat.pdf || ReportFormat.html:
      final texts = input.language.texts;
      final document = reportDocument(input).map(clean);
      if (input.format == ReportFormat.html) {
        return ReportDraft(
          format: input.format,
          document: document,
          bytes: utf8.encode(reportHtml(document, texts)),
        );
      }
      final pdf = await reportPdf(document, fonts, texts);
      return ReportDraft(
        format: input.format,
        document: document,
        bytes: pdf.bytes,
        pageCount: pdf.pageCount,
      );
    case ReportFormat.csv || ReportFormat.json:
      final text = input.format == ReportFormat.json
          ? reportJson(input, redactor: redactor)
          : clean(reportCsv(input));
      return ReportDraft(
        format: input.format,
        lines: const LineSplitter().convert(text).take(_previewLines).toList(),
        bytes: utf8.encode(text),
      );
  }
}

/// Knows the personal details in [input] (Settings, Hide personal details).
PersonalDataRedactor reportRedactor(ReportInput input) =>
    PersonalDataRedactor.forThisPc(
      events: input.events,
      serviceAccounts: [
        for (final service
            in input.inventory[InventoryDomainId.services]?.services ??
                const <InventoryServiceEntry>[])
          service.account,
      ],
      secrets: _serialNumbers(input.inventory),
    );

/// Serial numbers and asset tags of the hardware.
Iterable<String> _serialNumbers(
  Map<InventoryDomainId, InventoryDomainSnapshot> inventory,
) sync* {
  for (final snapshot in inventory.values) {
    for (final e in snapshot.motherboard) {
      yield e.serialNumber;
      yield e.assetTag;
    }
    for (final e in snapshot.memoryModules) {
      yield e.serialNumber;
    }
    for (final e in snapshot.storage) {
      yield e.serialNumber;
    }
  }
}

/// `pulse-crashes-2026-12-23-2154.pdf`: a report of the same day does not
/// replace an earlier one.
String reportFileName(
  ReportTemplate template,
  ReportFormat format,
  DateTime now,
) {
  final stamp = now
      .toIso8601String()
      .split('.')
      .first
      .replaceAll(':', '')
      .replaceAll('T', '-');
  return '${template.fileStem}-$stamp.${format.fileExtension}';
}

/// Writes [draft] to the export folder of the settings, or to
/// Downloads/Pulse/Reports without one (see [ExportWriter]).
Future<ExportResult> saveReport(
  ReportDraft draft, {
  required ReportTemplate template,
  required String exportDirectory,
  required ExportWriter writer,
  DateTime? now,
}) =>
    writer.write(
      fileName: reportFileName(template, draft.format, now ?? DateTime.now()),
      bytes: draft.bytes,
      defaultSubfolder: reportsSubfolder,
      customDirectory: exportDirectory,
    );

/// Below Downloads.
// Not translated: the name of a folder
const List<String> reportsSubfolder = [pulseSubfolder, 'Reports'];
