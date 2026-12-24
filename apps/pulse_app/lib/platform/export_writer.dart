import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../l10n/l10n.dart';

/// The folder in Downloads that holds everything Pulse saves.
const String pulseSubfolder = 'Pulse';

/// Where an export ended up.
class ExportResult {
  const ExportResult({required this.path});

  final String path;

  String get summary => englishTexts.messageSavedTo(path);
}

/// An export that could not be written; [message] is user-facing.
class ExportWriteException extends ExplainedException {
  const ExportWriteException(super.message);
}

/// Writes exports (reports, Timeline, diagnostics, settings).
///
/// The default location is **Downloads**/Pulse, not Documents. Windows
/// Security's Controlled folder access blocks apps it does not trust (Pulse
/// is not code-signed yet) from writing to Documents and Desktop, and every
/// attempt shows the user a "blocked" alert. Pulse must not work around that
/// protection, so it never tries. Revisit once releases are signed.
///
/// A folder the user chose in Settings is always used as-is; when Windows
/// refuses it, the error says so instead of picking another folder.
class ExportWriter {
  ExportWriter({Future<Directory?> Function()? downloadsDirectory})
      : _downloads = downloadsDirectory ?? getDownloadsDirectory;

  final Future<Directory?> Function() _downloads;

  /// Default export root (Downloads), or null when Windows reports none.
  Future<Directory?> defaultRoot() => _downloads();

  /// Writes [bytes] as [fileName] under [customDirectory] when it is not
  /// empty, else under Downloads/[defaultSubfolder].
  ///
  /// [customDirectory] is the export folder from Settings. It is required so
  /// that no export can leave the user's choice out by accident.
  Future<ExportResult> write({
    required String fileName,
    required List<int> bytes,
    required List<String> defaultSubfolder,
    required String customDirectory,
  }) async {
    final custom = customDirectory.trim();
    if (custom.isNotEmpty) {
      try {
        return ExportResult(
          path: await _writeInto(Directory(custom), fileName, bytes),
        );
      } on FileSystemException catch (e) {
        throw ExportWriteException(
          (texts) => texts.exportFolderRefused(custom, _reason(texts, e)),
        );
      }
    }

    final root = await _downloads();
    if (root == null) {
      throw ExportWriteException((texts) => texts.exportNoDownloads);
    }
    try {
      return ExportResult(
        path: await _writeInto(_join(root, defaultSubfolder), fileName, bytes),
      );
    } on FileSystemException catch (e) {
      throw ExportWriteException(
        (texts) => texts.exportDownloadsRefused(_reason(texts, e)),
      );
    }
  }

  static Future<String> _writeInto(
    Directory dir,
    String fileName,
    List<int> bytes,
  ) async {
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final path = '${dir.path}${Platform.pathSeparator}$fileName';
    await File(path).writeAsBytes(bytes, flush: true);
    return path;
  }

  static Directory _join(Directory root, List<String> parts) => Directory(
        [root.path, ...parts].join(Platform.pathSeparator),
      );

  static String _reason(PulseLocalizations texts, FileSystemException e) {
    final os = e.osError;
    return os == null ? e.message : texts.windowsError('${os.errorCode}');
  }
}
