import 'dart:io';

/// Files Pulse saved for the user in a folder.
class SavedFiles {
  const SavedFiles({required this.folder, this.count = 0, this.oldest});

  final Directory folder;
  final int count;

  /// When the oldest one was written last; null without files.
  final DateTime? oldest;
}

/// Every file Pulse writes for the user has a name that starts like this.
const String _namePrefix = 'pulse-';

/// Counts what Pulse saved in [folder], and in the folders inside it when
/// they are its own too ([withSubfolders]). Nothing is opened. A folder that
/// is missing or closed to the user counts as empty.
Future<SavedFiles> findSavedFiles(
  Directory folder, {
  required bool withSubfolders,
}) async {
  var count = 0;
  DateTime? oldest;
  try {
    final entries =
        folder.list(recursive: withSubfolders, followLinks: false);
    await for (final entry in entries) {
      if (entry is! File) continue;
      final name = entry.path.split(Platform.pathSeparator).last;
      if (!name.toLowerCase().startsWith(_namePrefix)) continue;
      count++;
      final written = (await entry.stat()).modified;
      if (oldest == null || written.isBefore(oldest)) oldest = written;
    }
  } on FileSystemException {
    // Also when it is taken away while it is read: what was found counts.
  }
  return SavedFiles(folder: folder, count: count, oldest: oldest);
}
