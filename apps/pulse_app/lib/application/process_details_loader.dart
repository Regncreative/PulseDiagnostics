import 'package:pulse_protocol/pulse_wire.dart';

import '../ipc/pulse_ipc_client.dart';
import '../logging/app_logger.dart';
import '../platform/process_details_reader.dart';

/// Why details of a process can be missing.
enum ProcessDetailsAccess {
  /// Pulse could open the process.
  open,

  /// Windows does not let Pulse open it, such as a process of the system.
  protected,

  /// Reading it failed or took too long; another try can work.
  failed,
}

class LoadedProcessDetails {
  const LoadedProcessDetails({required this.details, required this.access});

  final ProcessDetails details;
  final ProcessDetailsAccess access;
}

/// Details of one process: what PulseService knows, completed with what only
/// the signed-in user may read.
class ProcessDetailsLoader {
  ProcessDetailsLoader({
    required this._ipc,
    this._reader = const WindowsProcessDetailsReader(),
    this._logger,
    this._readTimeout = const Duration(seconds: 5),
  });

  static const String _component = 'ProcessDetails';

  final PulseIpcClient _ipc;
  final ProcessDetailsReader _reader;
  final AppLogger? _logger;
  final Duration _readTimeout;

  /// Throws when PulseService does not answer. Details that Pulse cannot read
  /// itself stay as the service sent them.
  Future<LoadedProcessDetails> load(int pid) async {
    final details = await _ipc.getProcessDetails(pid);
    final startedAt = details.hasCreateTime ? details.createTimeUnixMs : null;
    final (access, _) = await (
      _readOwn(details, startedAt),
      _readCommandLine(details, startedAt),
    ).wait;
    return LoadedProcessDetails(details: details, access: access);
  }

  Future<ProcessDetailsAccess> _readOwn(
    ProcessDetails details,
    int? startedAt,
  ) async {
    final own = await _attempt(
      'details',
      () => _reader.read(details.pid, startedAtUnixMs: startedAt),
    );
    if (own.failed) return ProcessDetailsAccess.failed;
    final value = own.value;
    if (value == null) return ProcessDetailsAccess.protected;
    _complete(details, value);
    if (value.hasPath) await _readFileVersion(details);
    return ProcessDetailsAccess.open;
  }

  Future<void> _readCommandLine(ProcessDetails details, int? startedAt) async {
    final commandLine = await _attempt(
      'command line', // Not translated: for the log
      () => _reader.readCommandLine(details.pid, startedAtUnixMs: startedAt),
    );
    final value = commandLine.value;
    if (value == null) return;
    details
      ..hasCommandLine = true
      ..commandLine = value;
  }

  Future<void> _readFileVersion(ProcessDetails details) async {
    final version = await _attempt(
      'publisher',
      () => _reader.readFileVersion(details.path),
    );
    final company = version.value?.company;
    final product = version.value?.description ?? version.value?.product;
    if (company != null) {
      details
        ..hasCompany = true
        ..company = company;
    }
    if (product != null) {
      details
        ..hasProductName = true
        ..productName = product;
    }
  }

  Future<({T? value, bool failed})> _attempt<T>(
    String what,
    Future<T?> Function() read,
  ) async {
    try {
      return (value: await read().timeout(_readTimeout), failed: false);
    } catch (error) {
      _logger?.warn(
        _component,
        'Reading the $what of a process failed: $error',
      );
      return (value: null, failed: true);
    }
  }

  /// [own] wins: it was read from the open process, while the service falls
  /// back to the usual folder of a Windows program when it cannot open it.
  static void _complete(ProcessDetails details, ProcessDetails own) {
    if (own.hasPath) {
      if (own.path.toLowerCase() != details.path.toLowerCase()) {
        // The publisher the service sent belongs to another file.
        details
          ..hasCompany = false
          ..company = ''
          ..hasProductName = false
          ..productName = '';
      }
      details
        ..hasPath = true
        ..path = own.path;
    }
    if (own.hasCreateTime) {
      details
        ..hasCreateTime = true
        ..createTimeUnixMs = own.createTimeUnixMs;
    }
    if (own.hasCpuTime) {
      details
        ..hasCpuTime = true
        ..cpuTimeMs = own.cpuTimeMs;
    }
    if (own.hasUser) {
      details
        ..hasUser = true
        ..user = own.user;
    }
    if (own.hasIntegrityLevel) {
      details
        ..hasIntegrityLevel = true
        ..integrityLevel = own.integrityLevel;
    }
    if (own.hasElevated) {
      details
        ..hasElevated = true
        ..elevated = own.elevated;
    }
    if (own.hasArchitecture) {
      details
        ..hasArchitecture = true
        ..architecture = own.architecture;
    }
  }
}
