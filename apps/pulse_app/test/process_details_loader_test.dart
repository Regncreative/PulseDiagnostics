import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/application/process_details_loader.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/platform/file_version_strings.dart';
import 'package:pulse/platform/process_details_reader.dart';
import 'package:pulse_protocol/pulse_wire.dart';

const int _kPid = 4321;
const int _kStarted = 1766500000123;

class _FakeIpc extends PulseIpcClient {
  _FakeIpc(this.details);

  final ProcessDetails details;

  @override
  Future<ProcessDetails> getProcessDetails(int pid) async => details;
}

class _FakeReader implements ProcessDetailsReader {
  _FakeReader({
    required this.onRead,
    required this.onReadCommandLine,
    this.onReadFileVersion,
  });

  final Future<ProcessDetails?> Function() onRead;
  final Future<String?> Function() onReadCommandLine;
  final Future<FileVersionStrings?> Function()? onReadFileVersion;
  final List<int?> startTimes = [];
  final List<String> versionPaths = [];

  @override
  Future<ProcessDetails?> read(int pid, {int? startedAtUnixMs}) {
    startTimes.add(startedAtUnixMs);
    return onRead();
  }

  @override
  Future<String?> readCommandLine(int pid, {int? startedAtUnixMs}) {
    startTimes.add(startedAtUnixMs);
    return onReadCommandLine();
  }

  @override
  Future<FileVersionStrings?> readFileVersion(String path) async {
    versionPaths.add(path);
    return onReadFileVersion?.call();
  }
}

/// What the service knows about a process of the signed-in user.
ProcessDetails _fromService() => ProcessDetails(
      pid: _kPid,
      name: 'svchost.exe',
      hasPath: true,
      path: r'C:\Windows\System32\svchost.exe',
      hasCompany: true,
      company: 'Microsoft Corporation',
      hasCreateTime: true,
      createTimeUnixMs: _kStarted,
      threadCount: 12,
      hasParentPid: true,
      parentPid: 77,
    );

ProcessDetails _own() => ProcessDetails(
      pid: _kPid,
      hasPath: true,
      path: r'D:\Tools\svchost.exe',
      hasUser: true,
      user: r'PC\user',
      hasIntegrityLevel: true,
      integrityLevel: 'Medium',
      hasElevated: true,
      hasArchitecture: true,
      architecture: 'x64',
      hasCpuTime: true,
      cpuTimeMs: 90500,
    );

void main() {
  test('completes the service details with what the user may read', () async {
    final reader = _FakeReader(
      onRead: () async => _own(),
      onReadCommandLine: () async => 'svchost.exe --tool',
    );
    final loaded = await ProcessDetailsLoader(
      ipc: _FakeIpc(_fromService()),
      reader: reader,
    ).load(_kPid);

    expect(loaded.access, ProcessDetailsAccess.open);
    final details = loaded.details;
    expect(details.user, r'PC\user');
    expect(details.integrityLevel, 'Medium');
    expect(details.hasElevated, isTrue);
    expect(details.elevated, isFalse);
    expect(details.architecture, 'x64');
    expect(details.cpuTimeMs, 90500);
    expect(details.hasCommandLine, isTrue);
    expect(details.commandLine, 'svchost.exe --tool');
    // Only the service knows these.
    expect(details.name, 'svchost.exe');
    expect(details.threadCount, 12);
    expect(details.parentPid, 77);
    // Both reads must be about the process the service described.
    expect(reader.startTimes, [_kStarted, _kStarted]);
  });

  test('the path read from the process replaces the assumed one', () async {
    final reader = _FakeReader(
      onRead: () async => _own(),
      onReadCommandLine: () async => null,
      onReadFileVersion: () async =>
          (company: 'Tool maker', description: null, product: 'Tool'),
    );
    final details = (await ProcessDetailsLoader(
      ipc: _FakeIpc(_fromService()),
      reader: reader,
    ).load(_kPid))
        .details;

    expect(details.path, r'D:\Tools\svchost.exe');
    expect(reader.versionPaths, [r'D:\Tools\svchost.exe']);
    expect(details.company, 'Tool maker');
    expect(details.productName, 'Tool');
  });

  test('never shows the publisher of the assumed file', () async {
    final loaded = await ProcessDetailsLoader(
      ipc: _FakeIpc(_fromService()),
      readTimeout: const Duration(milliseconds: 20),
      reader: _FakeReader(
        onRead: () async => _own(),
        onReadCommandLine: () async => null,
        onReadFileVersion: () => Completer<FileVersionStrings?>().future,
      ),
    ).load(_kPid);

    // A file that is slow to read costs only its publisher.
    expect(loaded.access, ProcessDetailsAccess.open);
    expect(loaded.details.hasCompany, isFalse);
    expect(loaded.details.user, r'PC\user');
  });

  test('keeps the service details of a process Windows protects', () async {
    final loaded = await ProcessDetailsLoader(
      ipc: _FakeIpc(_fromService()),
      reader: _FakeReader(
        onRead: () async => null,
        onReadCommandLine: () async => null,
      ),
    ).load(_kPid);

    expect(loaded.access, ProcessDetailsAccess.protected);
    final details = loaded.details;
    expect(details.path, r'C:\Windows\System32\svchost.exe');
    expect(details.company, 'Microsoft Corporation');
    expect(details.hasUser, isFalse);
    expect(details.hasCommandLine, isFalse);
  });

  test('a command line that does not come back costs only itself', () async {
    final logger = AppLogger();
    final loaded = await ProcessDetailsLoader(
      ipc: _FakeIpc(_fromService()),
      logger: logger,
      readTimeout: const Duration(milliseconds: 20),
      reader: _FakeReader(
        onRead: () async => _own(),
        onReadCommandLine: () => Completer<String?>().future,
      ),
    ).load(_kPid);

    expect(loaded.access, ProcessDetailsAccess.open);
    expect(loaded.details.user, r'PC\user');
    expect(loaded.details.hasCommandLine, isFalse);
    expect(logger.lines.single, contains('Reading the command line'));
  });

  test('a failed read is logged and leaves the service details', () async {
    final logger = AppLogger();
    final loaded = await ProcessDetailsLoader(
      ipc: _FakeIpc(_fromService()),
      logger: logger,
      reader: _FakeReader(
        onRead: () async => throw StateError('no'),
        onReadCommandLine: () async => 'svchost.exe --tool',
      ),
    ).load(_kPid);

    expect(loaded.access, ProcessDetailsAccess.failed);
    expect(loaded.details.path, r'C:\Windows\System32\svchost.exe');
    expect(loaded.details.commandLine, 'svchost.exe --tool');
    expect(logger.lines.single, contains('Reading the details'));
  });
}
