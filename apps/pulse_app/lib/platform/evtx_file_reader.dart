import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import '../features/timeline/evtx_import.dart';
import '../l10n/l10n.dart';
import 'pulse_service_launcher.dart';

/// Exit codes of `PulseService.exe --read-evtx` (read_evtx_command.hpp).
const int _kReadEvtxReadFailed = 3;

/// A user-facing reason the file could not be opened.
class EvtxImportException extends ExplainedException {
  const EvtxImportException(super.message);
}

/// Opens an exported .evtx by running `PulseService.exe --read-evtx` as the
/// current user. The service binary explains each event exactly like live
/// events; nothing is installed, elevated or sent anywhere.
class EvtxFileReader {
  EvtxFileReader({
    this.launcher = const WindowsPulseServiceLauncher(),
    this.timeout = const Duration(minutes: 2),
  });

  final PulseServiceLauncher launcher;
  final Duration timeout;

  Future<EvtxImport> read(String path) async {
    final exe = launcher.resolvePackageServiceExePath();
    if (exe == null) {
      throw EvtxImportException((texts) => texts.logFileServiceMissing);
    }

    final outDir = await Directory.systemTemp.createTemp('pulse-evtx-');
    final outPath = '${outDir.path}${Platform.pathSeparator}events.bin';
    try {
      final ProcessResult result;
      try {
        result = await Process.run(
          exe,
          ['--read-evtx', path, '--out', outPath],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        ).timeout(timeout);
      } on TimeoutException {
        throw EvtxImportException((texts) => texts.logFileTimeout);
      }

      if (result.exitCode != 0) {
        final reason = (result.stderr as String).trim();
        final detail = reason.isEmpty ? '' : ' ($reason)';
        final exitCode = result.exitCode;
        throw EvtxImportException((texts) {
          final what = exitCode == _kReadEvtxReadFailed
              ? texts.logFileUnreadable
              : texts.logFileFailed('$exitCode');
          return '$what$detail';
        });
      }

      final bytes = await File(outPath).readAsBytes();
      final decoded = await Isolate.run(() => decodeEvtxImport(bytes));
      return EvtxImport(
        filePath: path,
        events: decoded.events,
        eventLimit: decoded.eventLimit,
      );
    } on FormatException catch (e) {
      throw EvtxImportException((texts) => texts.logFileDamaged(e.message));
    } finally {
      try {
        await outDir.delete(recursive: true);
      } on FileSystemException {
        // Temp folder cleanup is best effort; Windows clears %TEMP% later.
      }
    }
  }
}
