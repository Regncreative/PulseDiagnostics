import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:win32/win32.dart';

import 'file_version_strings.dart';

/// Reads what Windows tells the signed-in user about a process.
///
/// PulseService runs as LocalService, and Windows does not let that account
/// open the programs of a signed-in user. Pulse itself runs as that user, so it
/// can read their path, account, privileges and command line without elevation.
abstract interface class ProcessDetailsReader {
  /// Details of [pid], without its command line and publisher. Null when
  /// Windows does not let Pulse open the process.
  ///
  /// Windows gives the ID of an ended process to a new one. With
  /// [startedAtUnixMs] the result is also null when the process that has the ID
  /// now started at another time.
  Future<ProcessDetails?> read(int pid, {int? startedAtUnixMs});

  /// The command line of [pid], under the same conditions as [read].
  ///
  /// Separate because it comes from WMI, which can be slow or broken on a PC
  /// where everything else still answers.
  Future<String?> readCommandLine(int pid, {int? startedAtUnixMs});

  /// Publisher and product name of a program file. Separate because it reads
  /// from disk, where an antivirus scan can hold it up.
  Future<FileVersionStrings?> readFileVersion(String path);
}

/// Read-only: opens a process with PROCESS_QUERY_LIMITED_INFORMATION at most.
class WindowsProcessDetailsReader implements ProcessDetailsReader {
  const WindowsProcessDetailsReader();

  @override
  Future<ProcessDetails?> read(int pid, {int? startedAtUnixMs}) async {
    if (!Platform.isWindows || pid <= 0) return null;
    return Isolate.run(() => _readDetails(pid, startedAtUnixMs));
  }

  @override
  Future<String?> readCommandLine(int pid, {int? startedAtUnixMs}) async {
    if (!Platform.isWindows || pid <= 0) return null;
    return Isolate.run(() => _readCommandLine(pid, startedAtUnixMs));
  }

  @override
  Future<FileVersionStrings?> readFileVersion(String path) =>
      Isolate.run(() => readFileVersionStrings(path));
}

/// Full path of the program file of an open process, or null.
String? processImagePath(int processHandle) {
  const maxAttempts = 3;
  var capacity = MAX_PATH;
  for (var attempt = 0; attempt < maxAttempts; attempt++) {
    final buffer = wsalloc(capacity);
    final size = calloc<DWORD>()..value = capacity;
    try {
      if (QueryFullProcessImageName(processHandle, 0, buffer, size) != 0) {
        final path = buffer.toDartString().trim();
        return path.isEmpty ? null : path;
      }
      if (GetLastError() != ERROR_INSUFFICIENT_BUFFER) return null;
      final needed = size.value;
      capacity = needed > capacity ? needed + 1 : capacity * 2;
    } finally {
      calloc.free(buffer);
      calloc.free(size);
    }
  }
  return null;
}

typedef _ProcessTimes = ({int startedAtUnixMs, int cpuTimeMs});

const int _k100NsPerMs = 10000;

/// 1970-01-01 as a FILETIME: 100-ns intervals since 1601-01-01.
const int _kUnixEpochAsFileTime = 116444736000000000;

/// Runs [read] while the process is open: Windows cannot give its ID to another
/// process before the handle is closed.
T? _withProcess<T>(
  int pid,
  int? startedAtUnixMs,
  T? Function(int processHandle, _ProcessTimes times) read,
) {
  final process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (process == NULL) return null;
  try {
    final times = _processTimes(process);
    if (times == null) return null;
    if (startedAtUnixMs != null && times.startedAtUnixMs != startedAtUnixMs) {
      return null;
    }
    return read(process, times);
  } finally {
    CloseHandle(process);
  }
}

_ProcessTimes? _processTimes(int process) {
  final times = calloc<FILETIME>(4);
  try {
    final created = times;
    final exited = times + 1;
    final kernel = times + 2;
    final user = times + 3;
    if (GetProcessTimes(process, created, exited, kernel, user) == 0) {
      return null;
    }
    int value(FILETIME time) =>
        (time.dwHighDateTime << 32) | time.dwLowDateTime;
    return (
      startedAtUnixMs:
          (value(created.ref) - _kUnixEpochAsFileTime) ~/ _k100NsPerMs,
      cpuTimeMs: (value(kernel.ref) + value(user.ref)) ~/ _k100NsPerMs,
    );
  } finally {
    calloc.free(times);
  }
}

ProcessDetails? _readDetails(int pid, int? startedAtUnixMs) =>
    _withProcess(pid, startedAtUnixMs, (process, times) {
      final details = ProcessDetails(
        pid: pid,
        hasCreateTime: true,
        createTimeUnixMs: times.startedAtUnixMs,
        hasCpuTime: true,
        cpuTimeMs: times.cpuTimeMs,
      );

      final path = processImagePath(process);
      if (path != null) {
        details
          ..hasPath = true
          ..path = path;
      }

      final architecture = _architecture(process);
      if (architecture != null) {
        details
          ..hasArchitecture = true
          ..architecture = architecture;
      }

      _readToken(process, details);
      return details;
    });

String? _architecture(int process) {
  final processMachine = calloc<Uint16>();
  final nativeMachine = calloc<Uint16>();
  try {
    if (IsWow64Process2(process, processMachine, nativeMachine) == 0) {
      return null;
    }
    // IMAGE_FILE_MACHINE_UNKNOWN: not emulated, so it runs as the native type.
    final machine = processMachine.value == IMAGE_FILE_MACHINE_UNKNOWN
        ? nativeMachine.value
        : processMachine.value;
    return switch (machine) {
      IMAGE_FILE_MACHINE_I386 => 'x86',
      IMAGE_FILE_MACHINE_AMD64 => 'x64',
      IMAGE_FILE_MACHINE_ARM64 => 'ARM64',
      _ => null,
    };
  } finally {
    calloc.free(processMachine);
    calloc.free(nativeMachine);
  }
}

/// Account, integrity level and elevation. An elevated process of the same user
/// does not hand out its token, so these can be missing on their own.
void _readToken(int process, ProcessDetails details) {
  final tokenPtr = calloc<HANDLE>();
  try {
    if (OpenProcessToken(process, TOKEN_QUERY, tokenPtr) == 0) return;
    final token = tokenPtr.value;
    try {
      final elevated = _tokenInformation(
        token,
        TokenElevation,
        (data) => data.cast<Uint32>().value != 0,
      );
      if (elevated != null) {
        details
          ..hasElevated = true
          ..elevated = elevated;
      }

      // TOKEN_USER and TOKEN_MANDATORY_LABEL both begin with the SID pointer.
      final user = _tokenInformation(
        token,
        TokenUser,
        (data) => _accountName(data.cast<Pointer<Void>>().value),
      );
      if (user != null) {
        details
          ..hasUser = true
          ..user = user;
      }

      final integrity = _tokenInformation(
        token,
        TokenIntegrityLevel,
        (data) => _integrityLevel(data.cast<Pointer<Void>>().value),
      );
      if (integrity != null) {
        details
          ..hasIntegrityLevel = true
          ..integrityLevel = integrity;
      }
    } finally {
      CloseHandle(token);
    }
  } finally {
    calloc.free(tokenPtr);
  }
}

T? _tokenInformation<T>(
  int token,
  int informationClass,
  T? Function(Pointer<Uint8> data) read,
) {
  final size = calloc<DWORD>();
  try {
    GetTokenInformation(token, informationClass, nullptr, 0, size);
    if (size.value == 0) return null;
    final data = calloc<Uint8>(size.value);
    try {
      final ok = GetTokenInformation(
        token,
        informationClass,
        data,
        size.value,
        size,
      );
      return ok == 0 ? null : read(data);
    } finally {
      calloc.free(data);
    }
  } finally {
    calloc.free(size);
  }
}

String? _accountName(Pointer<Void> sid) {
  const capacity = 256;
  final name = wsalloc(capacity);
  final domain = wsalloc(capacity);
  final nameLength = calloc<DWORD>()..value = capacity;
  final domainLength = calloc<DWORD>()..value = capacity;
  final use = calloc<Int32>();
  try {
    final ok = _lookupAccountSid(
      nullptr,
      sid,
      name,
      nameLength,
      domain,
      domainLength,
      use,
    );
    if (ok == 0) return null;
    final account = name.toDartString();
    if (account.isEmpty) return null;
    final authority = domain.toDartString();
    return authority.isEmpty ? account : '$authority\\$account';
  } finally {
    calloc.free(name);
    calloc.free(domain);
    calloc.free(nameLength);
    calloc.free(domainLength);
    calloc.free(use);
  }
}

String? _integrityLevel(Pointer<Void> sid) {
  final text = calloc<Pointer<Utf16>>();
  try {
    if (_convertSidToStringSid(sid, text) == 0) return null;
    try {
      // S-1-16-<level>
      final level = int.tryParse(text.value.toDartString().split('-').last);
      return level == null ? null : integrityLevelName(level);
    } finally {
      LocalFree(text.value);
    }
  } finally {
    calloc.free(text);
  }
}

/// Name of a mandatory integrity level (SECURITY_MANDATORY_*_RID), as
/// PulseService names it.
// Not translated: the page has a text for each
String integrityLevelName(int level) => switch (level) {
      >= 0x5000 => 'Protected',
      >= 0x4000 => 'System',
      >= 0x3000 => 'High',
      >= 0x2100 => 'Medium Plus',
      >= 0x2000 => 'Medium',
      >= 0x1000 => 'Low',
      _ => 'Untrusted',
    };

String? _readCommandLine(int pid, int? startedAtUnixMs) => _withProcess(
      pid,
      startedAtUnixMs,
      (_, _) => _withCom(() => _queryCommandLine(pid)),
    );

T _withCom<T>(T Function() body) {
  final initialized = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
  // RPC_E_CHANGED_MODE: COM already runs on this thread, in another mode.
  if (FAILED(initialized) && initialized != RPC_E_CHANGED_MODE) {
    throw WindowsException(initialized);
  }
  try {
    return body();
  } finally {
    if (SUCCEEDED(initialized)) CoUninitialize();
  }
}

/// Uses [object] and releases it at once. The win32 package would release it
/// from a finalizer, which can run after COM is closed on this thread.
R _using<T extends IUnknown, R>(T object, R Function(T object) body) {
  object.detach();
  try {
    return body(object);
  } finally {
    object.release();
    calloc.free(object.ptr);
  }
}

/// Calls [create] with room for a COM object and returns that object.
Pointer<COMObject> _create(int Function(Pointer<Pointer<COMObject>> out) create) {
  final object = calloc<COMObject>();
  final result = create(object.cast());
  if (FAILED(result)) {
    calloc.free(object);
    throw WindowsException(result);
  }
  return object;
}

/// `Win32_Process.CommandLine`, the documented source of a command line.
String? _queryCommandLine(int pid) {
  final namespace = BSTR.fromString(r'ROOT\CIMV2');
  final objectPath = BSTR.fromString('Win32_Process.Handle="$pid"');
  try {
    return _using(WbemLocator.createInstance(), (locator) {
      final services = IWbemServices(
        _create(
          (out) => locator.connectServer(
            namespace.ptr,
            nullptr,
            nullptr,
            nullptr,
            0,
            nullptr,
            nullptr,
            out,
          ),
        ),
      );
      return _using(services, (services) {
        final secured = CoSetProxyBlanket(
          // The interface pointer itself, which the package types as COMObject.
          services.ptr.ref.lpVtbl.cast(),
          RPC_C_AUTHN_WINNT,
          RPC_C_AUTHZ_NONE,
          nullptr,
          RPC_C_AUTHN_LEVEL_CALL,
          RPC_C_IMP_LEVEL_IMPERSONATE,
          nullptr,
          EOAC_NONE,
        );
        if (FAILED(secured)) throw WindowsException(secured);

        final process = IWbemClassObject(
          _create(
            (out) =>
                services.getObject(objectPath.ptr, 0, nullptr, out, nullptr),
          ),
        );
        return _using(process, (process) => _text(process, 'CommandLine'));
      });
    });
  } finally {
    objectPath.free();
    namespace.free();
  }
}

String? _text(IWbemClassObject object, String property) {
  final name = property.toNativeUtf16();
  final value = calloc<VARIANT>();
  try {
    final result = object.get(name, 0, value, nullptr, nullptr);
    if (FAILED(result)) throw WindowsException(result);
    if (value.ref.vt != VT_BSTR) return null;
    final text = value.ref.bstrVal.toDartString().trim();
    return text.isEmpty ? null : text;
  } finally {
    VariantClear(value);
    calloc.free(value);
    calloc.free(name);
  }
}

final _advapi32 = DynamicLibrary.open('advapi32.dll');

/// Not in the win32 package.
final _lookupAccountSid = _advapi32.lookupFunction<
    Int32 Function(
      Pointer<Utf16> systemName,
      Pointer<Void> sid,
      Pointer<Utf16> name,
      Pointer<DWORD> nameLength,
      Pointer<Utf16> domain,
      Pointer<DWORD> domainLength,
      Pointer<Int32> use,
    ),
    int Function(
      Pointer<Utf16> systemName,
      Pointer<Void> sid,
      Pointer<Utf16> name,
      Pointer<DWORD> nameLength,
      Pointer<Utf16> domain,
      Pointer<DWORD> domainLength,
      Pointer<Int32> use,
    )>('LookupAccountSidW');

/// Not in the win32 package.
final _convertSidToStringSid = _advapi32.lookupFunction<
    Int32 Function(Pointer<Void> sid, Pointer<Pointer<Utf16>> text),
    int Function(
      Pointer<Void> sid,
      Pointer<Pointer<Utf16>> text,
    )>('ConvertSidToStringSidW');
