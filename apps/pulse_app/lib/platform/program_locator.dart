import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:win32/win32.dart';

import 'process_details_reader.dart';

/// Finds the program file of an app that is only known by its file name.
///
/// The recorded history holds no paths (ADR-018 A2), but its lists should show
/// the icons of the apps. This looks at the programs that run now and at those
/// that registered themselves with Windows under *App Paths*, and reads both
/// without changing anything.
///
/// Limitation: an app that is not running and not registered is not found, and
/// of two programs with the same file name only one is.
abstract final class ProgramLocator {
  /// Reading every process for each unknown name would be wasteful.
  static const Duration _processesKnownFor = Duration(seconds: 30);

  static final RegExp _programFile = RegExp(r'^[^\\/:*?"<>|]+\.exe$');
  static final Map<String, String> _found = {};
  static Future<Map<String, String>>? _running;
  static DateTime _runningReadAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Full path of [fileName], or null when it is not found.
  static Future<String?> find(String fileName) async {
    final name = fileName.trim().toLowerCase();
    if (!_programFile.hasMatch(name)) return null;
    if (_found[name] case final known?) return known;
    final now = DateTime.now();
    if (_running == null ||
        now.difference(_runningReadAt) > _processesKnownFor) {
      _runningReadAt = now;
      _running = compute(_runningPrograms, null);
    }
    final path = (await _running!)[name] ?? registeredProgramPath(name);
    if (path != null) _found[name] = path;
    return path;
  }
}

/// Whether [path] is a file on a drive. A path to another computer would make
/// Windows connect to it only to show an icon.
@visibleForTesting
bool isOnDrive(String path) => RegExp(r'^[A-Za-z]:\\').hasMatch(path);

/// The programs that run now: lowercase file name to full path. Processes
/// Windows does not let Pulse open are left out.
Map<String, String> _runningPrograms(void _) {
  final programs = <String, String>{};
  for (final pid in _processIds()) {
    final process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (process == 0) continue;
    try {
      final path = processImagePath(process);
      if (path == null || !isOnDrive(path)) continue;
      programs[path.substring(path.lastIndexOf(r'\') + 1).toLowerCase()] = path;
    } finally {
      CloseHandle(process);
    }
  }
  return programs;
}

List<int> _processIds() {
  const maxAttempts = 4;
  var capacity = 1024;
  for (var attempt = 0; attempt < maxAttempts; attempt++) {
    final ids = calloc<Uint32>(capacity);
    final usedBytes = calloc<Uint32>();
    try {
      final size = capacity * sizeOf<Uint32>();
      if (EnumProcesses(ids, size, usedBytes) == 0) return const [];
      // A full buffer may have cut off the rest.
      if (usedBytes.value < size) {
        return List.of(ids.asTypedList(usedBytes.value ~/ sizeOf<Uint32>()));
      }
      capacity *= 2;
    } finally {
      calloc
        ..free(ids)
        ..free(usedBytes);
    }
  }
  return const [];
}

/// The path an app registered for [fileName] under *App Paths*, or null.
String? registeredProgramPath(String fileName) {
  final key = 'SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\App Paths\\'
          '$fileName'
      .toNativeUtf16();
  const capacity = 1024;
  final value = wsalloc(capacity);
  final size = calloc<Uint32>();
  try {
    for (final root in const [HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE]) {
      size.value = capacity * sizeOf<Uint16>();
      final result = RegGetValue(
        root,
        key,
        nullptr,
        RRF_RT_REG_SZ,
        nullptr,
        value,
        size,
      );
      if (result != ERROR_SUCCESS) continue;
      final path = value.toDartString().replaceAll('"', '').trim();
      if (isOnDrive(path)) return path;
    }
    return null;
  } finally {
    calloc
      ..free(key)
      ..free(value)
      ..free(size);
  }
}
