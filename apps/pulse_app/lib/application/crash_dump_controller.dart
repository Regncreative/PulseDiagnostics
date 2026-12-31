import 'package:flutter/foundation.dart';

import '../features/crashes/crash_dump_files.dart';
import '../l10n/l10n.dart';
import '../logging/app_logger.dart';
import '../platform/crash_dump_file_reader.dart';
import '../platform/service_file_command.dart';

/// Holds the opened dump files of blue screens (ADR-019). While [findings] is
/// set, the Crashes page shows them instead of this PC's crash history.
class CrashDumpController extends ChangeNotifier {
  CrashDumpController({required this.logger, CrashDumpFileReader? reader})
      : _reader = reader ?? CrashDumpFileReader();

  final AppLogger logger;
  final CrashDumpFileReader _reader;

  CrashDumpFindings? _findings;
  int _reading = 0;
  int _toRead = 0;
  int _generation = 0;

  CrashDumpFindings? get findings => _findings;
  bool get loading => _toRead > 0;

  /// The file that is read now, from 1, and how many there are.
  ({int number, int total}) get progress => (number: _reading, total: _toRead);

  /// Reads [paths] one after the other. Files that cannot be read are left
  /// out; when none can, what was open stays open.
  ///
  /// Returns why files failed, one reason each.
  Future<List<LocalText>> open(List<String> paths) async {
    if (paths.isEmpty) return const [];
    final generation = ++_generation;
    final stopwatch = Stopwatch()..start();
    final files = <CrashDumpFile>[];
    final failures = <LocalText>[];
    _toRead = paths.length;
    try {
      for (final (index, path) in paths.indexed) {
        _reading = index + 1;
        notifyListeners();
        try {
          files.add(await _reader.read(path));
        } on ServiceFileException catch (e) {
          logger.warn('CrashDump', 'Could not open a dump file: $e');
          failures.add(e.message);
        }
        // Closed, or other files were opened, while this one was read.
        if (generation != _generation) return const [];
      }
      logger.info(
        'CrashDump',
        'Opened ${files.length} of ${paths.length} dump files '
            'in ${stopwatch.elapsedMilliseconds} ms',
      );
      if (files.isNotEmpty) _findings = CrashDumpFindings.of(files);
      return failures;
    } finally {
      if (generation == _generation) {
        _toRead = 0;
        notifyListeners();
      }
    }
  }

  /// Back to this PC's crash history. Also stops reading.
  void close() {
    ++_generation;
    if (_findings == null && !loading) return;
    _findings = null;
    _toRead = 0;
    notifyListeners();
  }
}
