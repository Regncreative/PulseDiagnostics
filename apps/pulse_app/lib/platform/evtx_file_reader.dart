import '../features/timeline/evtx_import.dart';
import 'service_file_command.dart';

/// Opens an exported .evtx. The service binary explains each event exactly
/// like live events (ADR-014).
class EvtxFileReader {
  EvtxFileReader({ServiceFileCommand? command})
      : _command = command ??
            ServiceFileCommand(
              argument: '--read-evtx',
              unreadable: (texts) => texts.logFileUnreadable,
              timedOut: (texts) => texts.logFileTimeout,
            );

  final ServiceFileCommand _command;

  /// Throws [ServiceFileException] with a user-facing message.
  Future<EvtxImport> read(String path) async {
    final decoded = await _command.run(path, decodeEvtxImport);
    return EvtxImport(
      filePath: path,
      events: decoded.events,
      eventLimit: decoded.eventLimit,
    );
  }
}
