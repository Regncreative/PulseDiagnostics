import '../features/crashes/crash_dump_files.dart';
import 'service_file_command.dart';

/// Opens the dump file of a blue screen (ADR-019).
class CrashDumpFileReader {
  CrashDumpFileReader({ServiceFileCommand? command})
      : _command = command ??
            ServiceFileCommand(
              argument: '--read-dump',
              unreadable: (texts) => texts.dumpUnreadable,
              timedOut: (texts) => texts.dumpTimeout,
            );

  final ServiceFileCommand _command;

  /// Throws [ServiceFileException] with a user-facing message.
  Future<CrashDumpFile> read(String path) async =>
      CrashDumpFile(path, await _command.run(path, decodeCrashDumpResult));
}
