import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// ShellExecute returns a value greater than 32 on success.
const int _kShellExecuteSuccessFloor = 32;

/// Opens [target] with the app Windows uses for it. Callers check first that
/// it is something Pulse may open.
bool shellOpen(String target) {
  final operation = 'open'.toNativeUtf16();
  final file = target.toNativeUtf16();
  try {
    final result =
        ShellExecute(NULL, operation, file, nullptr, nullptr, SW_SHOWNORMAL);
    return result > _kShellExecuteSuccessFloor;
  } finally {
    calloc.free(operation);
    calloc.free(file);
  }
}

/// Shows [path] in Windows Explorer. Only folders: opening a file would start
/// a program. Returns false when it is not there or Windows failed.
bool openFolder(String path) =>
    Platform.isWindows && Directory(path).existsSync() && shellOpen(path);
