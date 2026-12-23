import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/platform/process_details_reader.dart';

void main() {
  const reader = WindowsProcessDetailsReader();

  group('integrityLevelName', () {
    test('names the levels as PulseService does', () {
      expect(integrityLevelName(0x0000), 'Untrusted');
      expect(integrityLevelName(0x1000), 'Low');
      expect(integrityLevelName(0x2000), 'Medium');
      expect(integrityLevelName(0x2100), 'Medium Plus');
      expect(integrityLevelName(0x3000), 'High');
      expect(integrityLevelName(0x4000), 'System');
      expect(integrityLevelName(0x5000), 'Protected');
    });
  });

  group('WindowsProcessDetailsReader', () {
    test('reads a process of the signed-in user', () async {
      final details = await reader.read(pid);

      expect(details, isNotNull);
      expect(details!.pid, pid);
      expect(
        details.path.toLowerCase(),
        Platform.resolvedExecutable.toLowerCase(),
      );
      expect(details.user, isNotEmpty);
      expect(details.hasElevated, isTrue);
      expect(details.integrityLevel, isIn(['Medium', 'Medium Plus', 'High']));
      expect(details.architecture, isIn(['x64', 'ARM64']));
      expect(details.cpuTimeMs, greaterThan(0));
      final started = DateTime.fromMillisecondsSinceEpoch(
        details.createTimeUnixMs,
      );
      final age = DateTime.now().difference(started);
      expect(age, greaterThan(Duration.zero));
      expect(age, lessThan(const Duration(hours: 1)));
    });

    test('reads the publisher from the program file', () async {
      final version = await reader.readFileVersion(
        r'C:\Windows\System32\cmd.exe',
      );

      expect(version!.company, 'Microsoft Corporation');
      expect(version.description, isNotEmpty);
      expect(await reader.readFileVersion(r'C:\no\such\file.exe'), isNull);
    });

    test('reads the command line with its arguments', () async {
      final process = await Process.start('cmd.exe', ['/k', 'rem', 'çay']);
      addTearDown(process.kill);

      expect(await reader.readCommandLine(process.pid), endsWith('/k rem çay'));
    });

    test('does not read another process that took over the ID', () async {
      final started = (await reader.read(pid))!.createTimeUnixMs;

      expect(await reader.read(pid, startedAtUnixMs: started), isNotNull);
      expect(await reader.readCommandLine(pid, startedAtUnixMs: started),
          isNotNull);
      expect(await reader.read(pid, startedAtUnixMs: started - 1), isNull);
      expect(
        await reader.readCommandLine(pid, startedAtUnixMs: started - 1),
        isNull,
      );
    });

    test('returns null for an ID without a process', () async {
      expect(await reader.read(0), isNull);
      expect(await reader.readCommandLine(0), isNull);
    });
  }, skip: Platform.isWindows ? null : 'Windows only');
}
