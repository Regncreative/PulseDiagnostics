import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/platform/notification_shortcut.dart';
import 'package:win32/win32.dart';

/// How a tool stores the app id in the shortcut's PROPVARIANT.
enum _IdType {
  /// VT_BSTR, as Inno Setup writes it (Setup's shortcut).
  bstr,

  /// VT_LPWSTR, as WinToast writes it (the per-user shortcut).
  wideString,
}

/// Writes a real `.lnk`: a target and, optionally, a System.AppUserModel.ID
/// (PKEY_AppUserModel_ID in propkey.h) stored as [idType].
void _writeShortcut(
  String path,
  String target, {
  String? appUserModelId,
  _IdType idType = _IdType.bstr,
}) {
  final link = ShellLink.createInstance();
  final targetText = target.toNativeUtf16();
  final pathText = path.toNativeUtf16();
  final idText = appUserModelId?.toNativeUtf16();
  final bstr = idText != null && idType == _IdType.bstr
      ? SysAllocString(idText)
      : nullptr;
  final key = calloc<PROPERTYKEY>();
  final value = calloc<PROPVARIANT>();
  try {
    expect(SUCCEEDED(link.setPath(targetText)), isTrue);
    if (idText != null) {
      key.ref.fmtid.setGUID('{9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3}');
      key.ref.pid = 5;
      if (idType == _IdType.bstr) {
        value.ref.vt = VT_BSTR;
        value.ref.bstrVal = bstr;
      } else {
        value.ref.vt = VT_LPWSTR;
        value.ref.pwszVal = idText;
      }
      final properties = IPropertyStore.from(link);
      expect(SUCCEEDED(properties.setValue(key, value)), isTrue);
      expect(SUCCEEDED(properties.commit()), isTrue);
    }
    expect(SUCCEEDED(IPersistFile.from(link).save(pathText, TRUE)), isTrue);
  } finally {
    // setValue copied the value; the PROPVARIANT does not own the strings.
    free(targetText);
    free(pathText);
    if (idText != null) free(idText);
    if (bstr != nullptr) SysFreeString(bstr);
    calloc.free(key);
    calloc.free(value);
  }
}

/// The file's final long path, lower case. The temp folder can be a short
/// 8.3 path (GitHub runners: `C:\Users\RUNNER~1`) while a shortcut reports
/// the long form.
String _finalPath(String path) =>
    File(path).resolveSymbolicLinksSync().toLowerCase();

/// The 8.3 form of an existing [path], or [path] itself when the volume has
/// no short names.
String _shortPath(String path) {
  final long = path.toNativeUtf16();
  final buffer = calloc<Uint16>(MAX_PATH).cast<Utf16>();
  try {
    final length = GetShortPathName(long, buffer, MAX_PATH);
    return length == 0 || length >= MAX_PATH ? path : buffer.toDartString();
  } finally {
    free(long);
    calloc.free(buffer);
  }
}

void main() {
  final skip = Platform.isWindows ? false : 'Windows-only';

  setUpAll(() {
    if (Platform.isWindows) CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
  });

  /// Regression: package:win32 releases COM objects from a Finalizer. An extra
  /// manual release() freed the ShellLink twice and crashed Pulse.exe shortly
  /// after startup, once the GC ran. Exercise the reader and force collections
  /// so a double release would crash this test process.
  test(
    'reading shortcuts repeatedly survives garbage collection',
    () async {
      final missing =
          '${Directory.systemTemp.path}\\pulse-no-such-shortcut.lnk';
      for (var round = 0; round < 20; round++) {
        for (var i = 0; i < 50; i++) {
          expect(readShortcutDetails(missing), isNull);
        }
        // Allocate garbage so the GC runs and finalizers fire.
        final junk = List.generate(2000, (_) => Uint8List(4096));
        expect(junk.length, 2000);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    },
    skip: skip,
  );

  group('readShortcutDetails on real shortcuts', () {
    late Directory folder;
    late String target;

    setUp(() {
      folder = Directory.systemTemp.createTempSync('pulse_lnk_test');
      // IShellLink resolves the target, so it must exist.
      target = (File('${folder.path}\\Pulse.exe')..createSync()).path;
    });

    tearDown(() => folder.deleteSync(recursive: true));

    for (final idType in _IdType.values) {
      test(
        'reads the target and an app id stored as ${idType.name}',
        () {
          final path = '${folder.path}\\with-id-${idType.name}.lnk';
          _writeShortcut(
            path,
            target,
            appUserModelId: kNotificationAppName,
            idType: idType,
          );

          final details = readShortcutDetails(path);
          expect(details, isNotNull);
          expect(_finalPath(details!.target!), _finalPath(target));
          expect(details.appUserModelId, kNotificationAppName);
        },
        skip: skip,
      );
    }

    test(
      'a shortcut without an app id (1.6.1 Setup) reads as none',
      () {
        final path = '${folder.path}\\without-id.lnk';
        _writeShortcut(path, target);

        final details = readShortcutDetails(path);
        expect(details, isNotNull);
        expect(_finalPath(details!.target!), _finalPath(target));
        expect(details.appUserModelId, isNull);
      },
      skip: skip,
    );

    test(
      'a short 8.3 path to Pulse.exe matches the long path a shortcut reports',
      () {
        final longTarget = File(target).resolveSymbolicLinksSync();
        final appData = '${folder.path}\\Roaming';
        final shortcut = File(
          '$appData\\Microsoft\\Windows\\Start Menu\\Programs\\$kNotificationAppName.lnk',
        )..createSync(recursive: true);

        final removed = removeStaleNotificationShortcut(
          logger: AppLogger(),
          appData: appData,
          currentExecutable: _shortPath(longTarget),
          readShortcut: (_) => ShortcutDetails(target: longTarget),
        );

        expect(removed, isFalse);
        expect(shortcut.existsSync(), isTrue);
      },
      skip: skip,
    );
  });

  test(
    'the all-users Programs folder resolves',
    () {
      final folder = commonProgramsFolder();
      expect(folder, isNotNull);
      expect(Directory(folder!).existsSync(), isTrue);
    },
    skip: skip,
  );
}
