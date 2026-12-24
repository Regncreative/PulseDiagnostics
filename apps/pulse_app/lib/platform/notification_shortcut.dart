import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import '../logging/app_logger.dart';

/// App name passed to `localNotifier.setup`. WinToast uses it as the
/// AppUserModelID and as the name of the Start menu shortcut it creates
/// (`%APPDATA%\Microsoft\Windows\Start Menu\Programs\<name>.lnk`).
/// Setup's shortcut carries the same id (MyAppName in Pulse.iss).
const String kNotificationAppName = 'Pulse Diagnostics';

/// APPMODEL_ERROR_NO_APPLICATION: the process is not a packaged app.
const int _kAppModelErrorNoApplication = 15703;

typedef _GetAumidNative = Int32 Function(Pointer<Uint32>, Pointer<Utf16>);
typedef _GetAumidDart = int Function(Pointer<Uint32>, Pointer<Utf16>);

/// The Store (MSIX) package's AppUserModelID, e.g.
/// `Regncreative.PulseDiagnostics_epm7qp6hnh3h0!pulse`, or null outside a
/// package.
///
/// Toasts from a packaged app must use this id. With [kNotificationAppName]
/// WinToast set the process id to "Pulse Diagnostics", Windows read it as
/// `<package>!Pulse Diagnostics`, found no such app in the manifest and showed
/// that raw string instead of the app name and icon.
/// GetCurrentApplicationUserModelId is in kernel32 (appmodel.h, Windows 8+);
/// package:win32 has no binding for it.
String? packagedAppUserModelId() {
  if (!Platform.isWindows) return null;
  final _GetAumidDart getAumid;
  try {
    getAumid = DynamicLibrary.open('kernel32.dll')
        .lookupFunction<_GetAumidNative, _GetAumidDart>(
      'GetCurrentApplicationUserModelId',
    );
  } on ArgumentError {
    return null;
  }
  final length = calloc<Uint32>();
  try {
    final probe = getAumid(length, nullptr);
    if (probe == _kAppModelErrorNoApplication) return null;
    if (probe != ERROR_INSUFFICIENT_BUFFER || length.value == 0) return null;
    final buffer = calloc<Uint16>(length.value).cast<Utf16>();
    try {
      if (getAumid(length, buffer) != ERROR_SUCCESS) return null;
      final id = buffer.toDartString();
      return id.isEmpty ? null : id;
    } finally {
      calloc.free(buffer);
    }
  } finally {
    calloc.free(length);
  }
}

/// SLGP_UNCPRIORITY: return the target path in its standard form.
const int _kSlgpUncPriority = 0x2;

/// PKEY_AppUserModel_ID (propkey.h): the System.AppUserModel.ID property of a
/// shortcut, as format id and property id.
const String _kAppUserModelIdFormatId = '{9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3}';
const int _kAppUserModelIdPropertyId = 5;

/// What Pulse needs to know about a `.lnk` file.
class ShortcutDetails {
  const ShortcutDetails({this.target, this.appUserModelId});

  /// The file the shortcut opens, or null when it cannot be read.
  final String? target;

  /// The shortcut's System.AppUserModel.ID, or null when it has none.
  final String? appUserModelId;
}

/// Reads a `.lnk` file, or returns null when it cannot be opened.
typedef ShortcutReader = ShortcutDetails? Function(String shortcutPath);

/// The per-user shortcut WinToast checks and creates:
/// `%APPDATA%\Microsoft\Windows\Start Menu\Programs\<name>.lnk`.
File? _appShortcut(String? appData) {
  final roaming = appData ?? Platform.environment['APPDATA'];
  if (roaming == null || roaming.isEmpty) return null;
  return File(
    '$roaming\\Microsoft\\Windows\\Start Menu\\Programs\\$kNotificationAppName.lnk',
  );
}

/// The shortcut Setup creates for all users: `{group}\{#MyAppName}` in
/// tools/installer/Pulse.iss, where the Start menu folder cannot be changed
/// (DisableProgramGroupPage=yes). Both names are [kNotificationAppName].
File? _installerShortcut(String? commonPrograms) {
  final programs = commonPrograms ?? commonProgramsFolder();
  if (programs == null || programs.isEmpty) return null;
  return File('$programs\\$kNotificationAppName\\$kNotificationAppName.lnk');
}

/// Prepares the Start menu shortcut toasts need in the classic (non-Store)
/// build. Returns true when the installer's shortcut serves, so WinToast must
/// not create its own (`ShortcutPolicy.ignore`); false when WinToast has to
/// create one (`ShortcutPolicy.requireCreate`).
///
/// Windows shows toasts from an unpackaged app only when a Start menu shortcut
/// carries the app's AppUserModelID. WinToast only looks for its own per-user
/// shortcut, so next to the installer's shortcut it created a second "Pulse
/// Diagnostics" entry in the Start menu (#60). Setup now puts the id on its
/// shortcut (Pulse.iss, [Icons]). When that shortcut opens this executable and
/// carries the id, the per-user one is a duplicate and is removed. The zip
/// build, a dev build and a 1.6.1 shortcut without the id keep the per-user
/// shortcut.
bool prepareNotificationShortcut({
  required AppLogger logger,
  String? appData,
  String? commonPrograms,
  String? currentExecutable,
  ShortcutReader readShortcut = readShortcutDetails,
}) {
  final current = currentExecutable ?? Platform.resolvedExecutable;
  final installer = _installerShortcut(commonPrograms);
  final installerDetails = installer != null && installer.existsSync()
      ? _readSafely(installer.path, readShortcut, logger)
      : null;
  final installerTarget = installerDetails?.target;
  final installerServes = installerTarget != null &&
      _samePath(installerTarget, current) &&
      installerDetails?.appUserModelId == kNotificationAppName;

  if (!installerServes) {
    if (installerDetails != null) {
      logger.info(
        'Notifications',
        'Setup shortcut not used for toasts (target: '
            '${installerTarget ?? 'unreadable'}, app id: '
            '${installerDetails.appUserModelId ?? 'none'}); using the per-user '
            'shortcut',
      );
    }
    removeStaleNotificationShortcut(
      logger: logger,
      appData: appData,
      currentExecutable: current,
      readShortcut: readShortcut,
    );
    return false;
  }

  final duplicate = _appShortcut(appData);
  if (duplicate != null && duplicate.existsSync()) {
    _deleteShortcut(
      duplicate,
      logger: logger,
      // Not translated: for the log
      reason: 'Removed the per-user shortcut; the Setup shortcut carries the '
          'app id',
    );
  }
  return true;
}

/// Removes the notification shortcut when it points to another `Pulse.exe`.
///
/// WinToast only checks that the shortcut exists, not where it points. Because
/// the taskbar takes Pulse's icon from the shortcut that carries its
/// AppUserModelID, a stale one (Pulse reinstalled elsewhere, a deleted dev
/// build) showed a blank taskbar icon. Deleting it lets `localNotifier.setup`
/// recreate it for the running executable. Returns true when it was removed.
bool removeStaleNotificationShortcut({
  required AppLogger logger,
  String? appData,
  String? currentExecutable,
  ShortcutReader readShortcut = readShortcutDetails,
}) {
  final shortcut = _appShortcut(appData);
  if (shortcut == null || !shortcut.existsSync()) return false;

  final current = currentExecutable ?? Platform.resolvedExecutable;
  final target = _readSafely(shortcut.path, readShortcut, logger)?.target;
  if (target != null && _samePath(target, current)) return false;

  return _deleteShortcut(
    shortcut,
    logger: logger,
    // Not translated: for the log
    reason: 'Removed stale shortcut (target: ${target ?? 'unreadable'}); it '
        'is recreated for $current',
  );
}

/// Reads a shortcut; a COM failure counts as unreadable instead of stopping
/// the notification setup.
ShortcutDetails? _readSafely(
  String path,
  ShortcutReader readShortcut,
  AppLogger logger,
) {
  try {
    return readShortcut(path);
  } on COMException catch (e) {
    final hr = e.hr.toUnsigned(32).toRadixString(16).padLeft(8, '0');
    logger.warn('Notifications', 'Could not read $path (HRESULT 0x$hr)');
    return null;
  }
}

bool _deleteShortcut(
  File shortcut, {
  required AppLogger logger,
  required String reason,
}) {
  try {
    shortcut.deleteSync();
    logger.info('Notifications', reason);
    return true;
  } on FileSystemException catch (e) {
    logger.warn('Notifications', 'Could not remove ${shortcut.path}: $e');
    return false;
  }
}

/// True when both paths name the same file. Existing files are compared by
/// their final path, so a short 8.3 name (`C:\PROGRA~1\...`) matches its long
/// form, which is what a shortcut reports; other paths are compared as
/// absolute paths. Windows paths ignore case.
bool _samePath(String a, String b) => _comparablePath(a) == _comparablePath(b);

String _comparablePath(String path) {
  final file = File(path);
  try {
    return file.resolveSymbolicLinksSync().toLowerCase();
  } on FileSystemException {
    return file.absolute.path.toLowerCase();
  }
}

/// The all-users Start menu Programs folder (FOLDERID_CommonPrograms), or null
/// when Windows cannot resolve it.
String? commonProgramsFolder() {
  final folderId = GUIDFromString(FOLDERID_CommonPrograms);
  final pathOut = calloc<Pointer<Utf16>>();
  try {
    final hr = SHGetKnownFolderPath(folderId, KF_FLAG_DEFAULT, NULL, pathOut);
    if (FAILED(hr) || pathOut.value == nullptr) return null;
    final path = pathOut.value.toDartString();
    return path.isEmpty ? null : path;
  } finally {
    // The caller frees the string with CoTaskMemFree, whether or not
    // SHGetKnownFolderPath succeeded.
    if (pathOut.value != nullptr) CoTaskMemFree(pathOut.value);
    calloc.free(pathOut);
    free(folderId);
  }
}

/// Reads a shortcut's target and AppUserModelID with the Shell's IShellLink
/// and IPropertyStore (COM must already be initialized on this thread; the
/// Flutter runner does so for the UI thread).
///
/// Do not call `release()` on the COM objects: package:win32 releases them
/// from a Finalizer, and an extra manual release is a use-after-free that
/// crashed Pulse.exe a few seconds after startup once the GC ran.
ShortcutDetails? readShortcutDetails(String shortcutPath) {
  final link = ShellLink.createInstance();
  final persist = IPersistFile.from(link);
  final path = shortcutPath.toNativeUtf16();
  final buffer = calloc<Uint16>(MAX_PATH).cast<Utf16>();
  final key = calloc<PROPERTYKEY>();
  final value = calloc<PROPVARIANT>();
  try {
    if (FAILED(persist.load(path, STGM_READ))) return null;

    String? target;
    if (SUCCEEDED(link.getPath(buffer, MAX_PATH, nullptr, _kSlgpUncPriority))) {
      final text = buffer.toDartString();
      if (text.isNotEmpty) target = text;
    }

    String? appUserModelId;
    key.ref.fmtid.setGUID(_kAppUserModelIdFormatId);
    key.ref.pid = _kAppUserModelIdPropertyId;
    final properties = IPropertyStore.from(link);
    if (SUCCEEDED(properties.getValue(key, value))) {
      // Inno Setup writes the id as a BSTR; WinToast and most tools as a
      // wide string. Both are null-terminated UTF-16.
      final text = switch (value.ref.vt) {
        VT_LPWSTR => value.ref.pwszVal,
        VT_BSTR => value.ref.bstrVal,
        _ => nullptr,
      };
      if (text != nullptr) {
        final id = text.toDartString();
        if (id.isNotEmpty) appUserModelId = id;
      }
      PropVariantClear(value);
    }
    return ShortcutDetails(target: target, appUserModelId: appUserModelId);
  } finally {
    free(path);
    calloc.free(buffer);
    calloc.free(key);
    calloc.free(value);
  }
}
