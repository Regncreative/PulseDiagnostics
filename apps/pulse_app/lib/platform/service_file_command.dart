import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../l10n/l10n.dart';
import 'pulse_service_launcher.dart';

/// Exit code of a read command whose file could not be read
/// (`ReadCommandExitCode` in result_file.hpp).
const int _kReadFailed = 3;

/// A user-facing reason why a file could not be opened.
class ServiceFileException extends ExplainedException {
  const ServiceFileException(super.message);
}

/// Opens a file by running `PulseService.exe <argument> <file> --out <result>`
/// as the current user. The service binary explains what is in the file;
/// nothing is installed, elevated or sent anywhere.
class ServiceFileCommand {
  const ServiceFileCommand({
    required this.argument,
    required this.unreadable,
    required this.timedOut,
    this.launcher = const WindowsPulseServiceLauncher(),
    this.timeout = const Duration(minutes: 2),
  });

  /// `--read-evtx` or `--read-dump`.
  final String argument;

  /// Said when Windows cannot read the file; the technical reason follows.
  final LocalText unreadable;
  final LocalText timedOut;
  final PulseServiceLauncher launcher;
  final Duration timeout;

  /// The result for [path], made by [decode] in an isolate of its own. [decode]
  /// throws a [FormatException] when the result is damaged.
  ///
  /// Throws [ServiceFileException] with a user-facing message.
  Future<T> run<T>(String path, T Function(Uint8List bytes) decode) async {
    final exe = launcher.resolvePackageServiceExePath();
    if (exe == null) {
      throw ServiceFileException((texts) => texts.logFileServiceMissing);
    }

    final outDir = await Directory.systemTemp.createTemp('pulse-file-');
    final outPath = '${outDir.path}${Platform.pathSeparator}result.bin';
    try {
      final (:exitCode, :reason) = await _run(exe, path, outPath);
      if (exitCode != 0) throw _failure(exitCode, reason);
      return await _decode(await File(outPath).readAsBytes(), decode);
    } on FormatException catch (e) {
      throw ServiceFileException((texts) => texts.logFileDamaged(e.message));
    } finally {
      try {
        await outDir.delete(recursive: true);
      } on FileSystemException {
        // Temp folder cleanup is best effort; Windows clears %TEMP% later.
      }
    }
  }

  Future<({int exitCode, String reason})> _run(
    String exe,
    String path,
    String outPath,
  ) async {
    try {
      final process = await Process.start(exe, [
        argument,
        path,
        '--out',
        outPath,
      ]);
      unawaited(process.stdout.drain<void>());
      final reason = process.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .join();
      try {
        final exitCode = await process.exitCode.timeout(timeout);
        return (exitCode: exitCode, reason: (await reason).trim());
      } on TimeoutException {
        process.kill();
        await process.exitCode;
        throw ServiceFileException(timedOut);
      }
    } on ProcessException catch (e) {
      throw ServiceFileException(
        (texts) => '${texts.logFileFailed('${e.errorCode}')} (${e.message})',
      );
    }
  }

  ServiceFileException _failure(int exitCode, String reason) {
    final detail = reason.isEmpty ? '' : ' ($reason)';
    return ServiceFileException((texts) {
      final what = exitCode == _kReadFailed
          ? unreadable(texts)
          : texts.logFileFailed('$exitCode');
      return '$what$detail';
    });
  }

  /// Static, so that the isolate gets nothing but [bytes] and [decode].
  static Future<T> _decode<T>(
    Uint8List bytes,
    T Function(Uint8List bytes) decode,
  ) =>
      Isolate.run(() => decode(bytes));
}
