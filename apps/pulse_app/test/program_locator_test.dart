import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/platform/program_locator.dart';

void main() {
  test('finds a running program by its file name', () async {
    // The test runs in a program of its own.
    final running = Platform.resolvedExecutable;
    final name = running.substring(running.lastIndexOf(r'\') + 1);
    final found = await ProgramLocator.find(name.toUpperCase());
    expect(found, isNotNull);
    expect(found!.toLowerCase(), endsWith('\\${name.toLowerCase()}'));
    expect(File(found).existsSync(), isTrue);
  });

  test('answers null for what is no program or not there', () async {
    expect(await ProgramLocator.find('no-such-program-pulse.exe'), isNull);
    expect(await ProgramLocator.find('System'), isNull);
    expect(await ProgramLocator.find(r'..\..\evil.exe'), isNull);
    expect(await ProgramLocator.find(''), isNull);
  });

  test('takes only files on a drive', () {
    expect(isOnDrive(r'C:\Program Files\App\app.exe'), isTrue);
    expect(isOnDrive(r'\\server\share\app.exe'), isFalse);
    expect(isOnDrive(r'\\?\UNC\server\app.exe'), isFalse);
    expect(isOnDrive('app.exe'), isFalse);
  });
}
