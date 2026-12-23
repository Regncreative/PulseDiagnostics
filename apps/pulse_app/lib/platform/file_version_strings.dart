import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// Texts from the version resource of a program file; null when not set.
typedef FileVersionStrings = ({
  String? company,
  String? description,
  String? product,
});

/// Reads the version resource of [path]. Null when the file has none or cannot
/// be read. Reads from disk: call it from a worker isolate.
FileVersionStrings? readFileVersionStrings(String path) {
  if (!Platform.isWindows) return null;
  final trimmed = path.trim();
  if (trimmed.isEmpty) return null;
  final pathPtr = trimmed.toNativeUtf16();
  final ignored = calloc<DWORD>();
  try {
    final size = GetFileVersionInfoSize(pathPtr, ignored);
    if (size == 0) return null;
    final buffer = calloc<BYTE>(size);
    try {
      if (GetFileVersionInfo(pathPtr, 0, size, buffer) == 0) return null;
      return (
        company: _queryVersionValue(buffer, 'CompanyName'),
        description: _queryVersionValue(buffer, 'FileDescription'),
        product: _queryVersionValue(buffer, 'ProductName'),
      );
    } finally {
      calloc.free(buffer);
    }
  } finally {
    calloc.free(ignored);
    calloc.free(pathPtr);
  }
}

String? _queryVersionValue(Pointer<BYTE> buffer, String key) {
  final translateLen = calloc<UINT>();
  final translatePtr = calloc<Pointer<Void>>();
  try {
    final translatePath = r'\VarFileInfo\Translation'.toNativeUtf16();
    try {
      if (VerQueryValue(
            buffer,
            translatePath,
            translatePtr,
            translateLen,
          ) ==
          0) {
        return null;
      }
    } finally {
      calloc.free(translatePath);
    }
    if (translateLen.value < 4 || translatePtr.value == nullptr) return null;
    final lang = translatePtr.value.cast<Uint16>();
    final langId = lang[0];
    final codePage = lang[1];
    final sub =
        '\\StringFileInfo\\${langId.toRadixString(16).padLeft(4, '0')}'
        '${codePage.toRadixString(16).padLeft(4, '0')}\\$key';
    final valueLen = calloc<UINT>();
    final valuePtr = calloc<Pointer<Void>>();
    final subPtr = sub.toNativeUtf16();
    try {
      if (VerQueryValue(buffer, subPtr, valuePtr, valueLen) == 0) {
        return null;
      }
      if (valuePtr.value == nullptr || valueLen.value == 0) return null;
      final value = valuePtr.value.cast<Utf16>().toDartString().trim();
      return value.isEmpty ? null : value;
    } finally {
      calloc.free(subPtr);
      calloc.free(valueLen);
      calloc.free(valuePtr);
    }
  } finally {
    calloc.free(translateLen);
    calloc.free(translatePtr);
  }
}
