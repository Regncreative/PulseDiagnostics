import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:pulse_protocol/pulse_constants.dart';
import 'package:win32/win32.dart';

import '../l10n/l10n.dart';

/// SEE_MASK_NOCLOSEPROCESS — keep process handle so we can wait.
const int _kSeeMaskNocloseprocess = 0x00000040;

/// SEE_MASK_NOASYNC — required when the calling thread has no message loop
/// (the background isolate that runs the elevated launch).
const int _kSeeMaskNoasync = 0x00000100;

/// SEE_MASK_FLAG_NO_UI — no shell error dialogs (Pulse shows its own message);
/// the UAC security prompt is exempt and still appears.
const int _kSeeMaskFlagNoUi = 0x00000400;

/// win32 package exposes SERVICE_QUERY_STATUS but not SERVICE_QUERY_CONFIG.
const int _kServiceQueryConfig = 0x0001;

/// Locates PulseService.exe and runs elevated CLI actions.
abstract class PulseServiceLauncher {
  /// Package-local binary used for install / repair / uninstall (classic)
  /// and for start/stop when SCM ImagePath is unavailable.
  String? resolvePackageServiceExePath();

  /// Installed service ImagePath from SCM (start / stop / restart).
  String? resolveInstalledServiceExePath();

  /// Runs `PulseService.exe <args>` elevated and waits for exit.
  ///
  /// Classic: Start/stop/restart prefer the SCM-installed binary. Install/repair
  /// require a package-local `PulseService.exe` (beside Pulse or under `service\`).
  ///
  /// Store/MSIX: install/uninstall are refused; start/stop use the package-local
  /// or SCM path without CreateService.
  Future<int> runElevated(
    String args, {
    Duration timeout = const Duration(seconds: 45),
  });
}

/// Production launcher: UAC (`runas`) + wait for process exit.
class WindowsPulseServiceLauncher implements PulseServiceLauncher {
  const WindowsPulseServiceLauncher();

  @override
  String? resolvePackageServiceExePath() {
    if (!Platform.isWindows) return null;
    final dir = File(Platform.resolvedExecutable).parent.path;
    final sep = Platform.pathSeparator;
    String join(List<String> parts) => parts.join(sep);
    final candidates = <String>[
      join([dir, 'PulseService.exe']),
      join([dir, 'service', 'PulseService.exe']),
      // Dev layouts: apps/pulse_app/build/... → repo build/service
      join([dir, '..', '..', '..', '..', '..', 'build', 'service', 'PulseService.exe']),
      join([dir, '..', 'service', 'PulseService.exe']),
    ];
    for (final path in candidates) {
      final normalized = File(path).absolute.path;
      if (File(normalized).existsSync()) return normalized;
    }
    return null;
  }

  @override
  String? resolveInstalledServiceExePath() {
    if (!Platform.isWindows) return null;

    final scm = OpenSCManager(nullptr, nullptr, SC_MANAGER_CONNECT);
    if (scm == NULL) return null;

    try {
      final name = kServiceName.toNativeUtf16();
      try {
        final svc = OpenService(scm, name, _kServiceQueryConfig);
        if (svc == NULL) return null;

        try {
          final needed = calloc<DWORD>();
          try {
            QueryServiceConfig(svc, nullptr, 0, needed);
            final bytes = needed.value;
            if (bytes == 0 || bytes > 16 * 1024) return null;

            final buffer = calloc<BYTE>(bytes);
            try {
              final ok = QueryServiceConfig(
                svc,
                buffer.cast(),
                bytes,
                needed,
              );
              if (ok == FALSE) return null;
              final config = buffer.cast<QUERY_SERVICE_CONFIG>();
              final raw = config.ref.lpBinaryPathName.toDartString();
              return _exePathFromImagePath(raw);
            } finally {
              calloc.free(buffer);
            }
          } finally {
            calloc.free(needed);
          }
        } finally {
          CloseServiceHandle(svc);
        }
      } finally {
        free(name);
      }
    } finally {
      CloseServiceHandle(scm);
    }
  }

  /// Backward-compatible alias: package path, then installed SCM path.
  String? resolveServiceExePath() =>
      resolvePackageServiceExePath() ?? resolveInstalledServiceExePath();

  @override
  Future<int> runElevated(
    String args, {
    Duration timeout = const Duration(seconds: 45),
  }) async {
    if (!Platform.isWindows) {
      throw UnsupportedError('Services exist only on Windows.');
    }

    final trimmed = args.trim();
    final needsPackage = trimmed.contains('install') ||
        trimmed.contains('uninstall');
    final exe = needsPackage
        ? resolvePackageServiceExePath()
        : (resolveInstalledServiceExePath() ??
            resolvePackageServiceExePath());

    if (exe == null) {
      if (needsPackage) {
        throw PulseServiceLaunchException(
          (texts) => texts.errorServiceFileMissing,
        );
      }
      throw PulseServiceLaunchException((texts) => texts.errorNotInstalled);
    }

    return runElevatedAt(exe, args, timeout: timeout);
  }

  /// Parses SCM ImagePath (`"C:\...\PulseService.exe" --arg`) into an exe path.
  static String? _exePathFromImagePath(String imagePath) {
    var s = imagePath.trim();
    if (s.isEmpty) return null;

    String path;
    if (s.startsWith('"')) {
      final end = s.indexOf('"', 1);
      if (end <= 1) return null;
      path = s.substring(1, end);
    } else {
      final space = s.indexOf(' ');
      path = space < 0 ? s : s.substring(0, space);
    }

    path = path.trim();
    if (path.isEmpty) return null;
    if (!File(path).existsSync()) return null;
    return path;
  }

  /// Runs [exePath] elevated off the UI isolate. Prefer [runElevated].
  @visibleForTesting
  Future<int> runElevatedAt(
    String exePath,
    String args, {
    required Duration timeout,
  }) {
    // ShellExecuteEx shows UAC and runs a nested message loop, then
    // WaitForSingleObject blocks for the whole service action. On the UI
    // thread that froze the window and let Windows re-enter the Flutter engine
    // mid-call (Pulse.exe crashed with 0xc000041d in flutter_windows.dll after
    // Restart / Start service). A background isolate has its own thread.
    final timeoutMs = timeout.inMilliseconds;
    final owner = _pulseMainWindow();
    return Isolate.run(
      () => _runElevatedBlocking(exePath, args, timeoutMs, owner),
    );
  }
}

/// Window class of the Flutter runner (windows/runner/win32_window.cpp).
const String _kRunnerWindowClass = 'FLUTTER_RUNNER_WIN32_WINDOW';

/// Pulse's main window, or NULL. Owning the UAC prompt with it keeps the
/// prompt in front of Pulse; without an owner it could open behind the window
/// and look like the action failed ("Administrator approval is required").
int _pulseMainWindow() {
  final className = _kRunnerWindowClass.toNativeUtf16();
  final processId = calloc<DWORD>();
  try {
    final self = GetCurrentProcessId();
    var hwnd = FindWindowEx(NULL, NULL, className, nullptr);
    while (hwnd != NULL) {
      GetWindowThreadProcessId(hwnd, processId);
      if (processId.value == self) return hwnd;
      hwnd = FindWindowEx(NULL, hwnd, className, nullptr);
    }
    return NULL;
  } finally {
    free(className);
    calloc.free(processId);
  }
}

/// Outside of [_runElevatedBlocking], because the text goes to another isolate
/// and must not take the pointers there along.
LocalText _approvalFailed(int code) =>
    (texts) => texts.errorApprovalFailed('$code');

/// Runs `exePath args` through UAC and waits for it to exit (blocking).
///
/// Call only from a background isolate; see [WindowsPulseServiceLauncher].
int _runElevatedBlocking(
  String exePath,
  String args,
  int timeoutMs,
  int ownerWindow,
) {
  // ShellExecuteEx may delegate to Shell extensions, which require COM on the
  // calling thread.
  final comResult = CoInitializeEx(
    nullptr,
    COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE,
  );
  try {
    final info = calloc<SHELLEXECUTEINFO>();
    final verb = 'runas'.toNativeUtf16();
    final file = exePath.toNativeUtf16();
    final parameters = args.toNativeUtf16();
    try {
      info.ref.cbSize = sizeOf<SHELLEXECUTEINFO>();
      info.ref.fMask =
          _kSeeMaskNocloseprocess | _kSeeMaskNoasync | _kSeeMaskFlagNoUi;
      info.ref.hwnd = ownerWindow;
      info.ref.lpVerb = verb;
      info.ref.lpFile = file;
      info.ref.lpParameters = parameters;
      info.ref.lpDirectory = nullptr;
      info.ref.nShow = SW_HIDE;

      final ok = ShellExecuteEx(info);
      if (ok == FALSE) {
        final err = GetLastError();
        if (err == ERROR_CANCELLED) {
          throw PulseServiceLaunchException(
            (texts) => texts.errorApprovalCancelled,
          );
        }
        // Apart from "you said No": a security policy or security software
        // stood in the way.
        if (err == ERROR_ACCESS_DENIED) {
          throw PulseServiceLaunchException(
            (texts) => texts.errorApprovalBlocked,
          );
        }
        throw PulseServiceLaunchException(_approvalFailed(err));
      }

      final process = info.ref.hProcess;
      if (process == NULL) {
        throw PulseServiceLaunchException((texts) => texts.errorActionUnknown);
      }

      try {
        final wait = WaitForSingleObject(process, timeoutMs);
        if (wait == WAIT_TIMEOUT) {
          throw PulseServiceLaunchException(
            (texts) => texts.errorActionTimeout,
          );
        }
        final code = calloc<DWORD>();
        try {
          if (GetExitCodeProcess(process, code) == FALSE) {
            throw PulseServiceLaunchException(
              (texts) => texts.errorActionUnknown,
            );
          }
          return code.value;
        } finally {
          calloc.free(code);
        }
      } finally {
        CloseHandle(process);
      }
    } finally {
      free(verb);
      free(file);
      free(parameters);
      calloc.free(info);
    }
  } finally {
    if (comResult >= 0) CoUninitialize();
  }
}

class PulseServiceLaunchException extends ExplainedException {
  const PulseServiceLaunchException(super.message);
}
