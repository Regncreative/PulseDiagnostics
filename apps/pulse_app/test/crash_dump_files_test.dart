// What opened dump files of blue screens say together (ADR-019).

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/application/crash_dump_controller.dart';
import 'package:pulse/features/crashes/crash_dump_display.dart';
import 'package:pulse/features/crashes/crash_dump_files.dart';
import 'package:pulse/features/explanations/explanation_translations.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/platform/crash_dump_file_reader.dart';
import 'package:pulse/platform/service_file_command.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import 'screenshots/sample_dumps.dart';

CrashDumpFindings _of(List<CrashDump> dumps) => CrashDumpFindings.of([
      for (final (i, dump) in dumps.indexed)
        CrashDumpFile('C:\\Dumps\\$i.dmp', dump),
    ]);

CrashDump _withSuspect(String driver, {required int daysBefore}) =>
    sampleDump(daysBefore: daysBefore)..suspectDriver = driver;

/// Files whose name starts with "bad" cannot be read.
class _Reader extends CrashDumpFileReader {
  Completer<void>? hold;

  @override
  Future<CrashDumpFile> read(String path) async {
    await hold?.future;
    if (CrashDumpFile.fileNameOf(path).startsWith('bad')) {
      throw ServiceFileException((texts) => texts.dumpUnreadable);
    }
    return CrashDumpFile(path, sampleDump());
  }
}

void main() {
  group('one file', () {
    test('points to the first driver that is not from Microsoft', () {
      final findings = _of([sampleDump()]);
      expect(findings.suspicion, DumpSuspicion.driver);
      expect(findings.driver, sampleSuspect);
      expect(findings.driverCompany, sampleSuspectMaker);
      final words = DumpSuspicionWords.of(englishTexts, findings);
      expect(words.label, 'First suspect');
      expect(words.notes.single, contains('not proof'));
    });

    test('points to memory above its rated speed when no driver is there', () {
      final findings = _of([sampleDump(withSuspect: false, fastMemory: true)]);
      expect(findings.suspicion, DumpSuspicion.memorySpeed);
      final words = DumpSuspicionWords.of(englishTexts, findings);
      expect(words.notes.single, contains('ran at 6000 MT/s'));
      expect(words.notes.single, contains('standard speed of 4800 MT/s'));
      expect(words.advice, contains('turn off the memory profile'));
    });

    test('mentions fast memory below a suspected driver', () {
      final findings = _of([sampleDump(fastMemory: true)]);
      expect(findings.suspicion, DumpSuspicion.driver);
      final words = DumpSuspicionWords.of(englishTexts, findings);
      expect(words.notes, hasLength(2));
      expect(words.notes.last, contains('6000 MT/s'));
    });

    test('does not blame memory at or below its speed, or of unknown speed',
        () {
      for (final (speed, rated) in [(4800, 4800), (4400, 4800), (6000, 0)]) {
        final dump = sampleDump(withSuspect: false)
          ..memorySpeedMts = speed
          ..memoryRatedSpeedMts = rated;
        expect(_of([dump]).suspicion, DumpSuspicion.none);
      }
    });

    test('tells a file without a crash stack from one without a suspect', () {
      String note(CrashDump dump) =>
          DumpSuspicionWords.of(englishTexts, _of([dump])).notes.single;
      expect(
        note(sampleDump(withSuspect: false)),
        contains('No driver from another maker'),
      );
      expect(
        note(sampleDump(withSuspect: false, hasStack: false)),
        contains('does not say what was running'),
      );
    });
  });

  group('several files', () {
    test('are sorted by time, the newest first', () {
      final findings = _of([
        sampleDump(daysBefore: 3),
        sampleDump(),
        sampleDump(daysBefore: 1),
      ]);
      final times = [for (final f in findings.files) f.dump.crashUnixMs];
      expect(times, [...times]..sort((a, b) => b.compareTo(a)));
    });

    test('point to a driver that is the suspect in two or more', () {
      final findings = _of([
        _withSuspect('SampleNet.sys', daysBefore: 0),
        _withSuspect('samplenet.sys', daysBefore: 1),
        sampleDump(stopCode: 0x1A, daysBefore: 2, withSuspect: false),
      ]);
      expect(findings.suspicion, DumpSuspicion.driver);
      expect(findings.driverCount, 2);
      final words = DumpSuspicionWords.of(englishTexts, findings);
      expect(words.label, 'Strongest suspicion');
      expect(words.notes.single, contains('in 2 of 3 blue screens'));
    });

    test('do not point to a driver of one file or to one of two equals', () {
      expect(
        _of([sampleDump(), sampleDump(daysBefore: 1, withSuspect: false)])
            .suspicion,
        DumpSuspicion.none,
      );
      expect(
        _of([
          _withSuspect('a.sys', daysBefore: 0),
          _withSuspect('b.sys', daysBefore: 1),
          _withSuspect('a.sys', daysBefore: 2),
          _withSuspect('b.sys', daysBefore: 3),
        ]).suspicion,
        DumpSuspicion.none,
      );
    });

    test('of different errors point to fast memory first', () {
      final small = sampleDump(stopCode: 0x1E, withSuspect: false)
        ..memorySpeedMts = 0
        ..memoryRatedSpeedMts = 0;
      final large = sampleDump(
        stopCode: 0x1A,
        daysBefore: 1,
        withSuspect: false,
        fastMemory: true,
      );
      expect(_of([small, large]).suspicion, DumpSuspicion.memorySpeed);

      // The profile was turned off before the newest blue screen.
      final since = sampleDump(stopCode: 0x1E, withSuspect: false);
      final findings = _of([since, large]);
      expect(findings.suspicion, DumpSuspicion.differentErrors);
      expect(findings.errorCount, 2);
      expect(
        DumpSuspicionWords.of(englishTexts, findings).notes.single,
        '2 blue screens with 2 different errors, and no driver they have in '
        'common.',
      );
    });

    test('of the same blue screen count once, and the larger one stays', () {
      final small = sampleDump(withSuspect: false)..memorySpeedMts = 0;
      final findings = _of([small, sampleDump(withSuspect: false)]);
      expect(findings.files, hasLength(1));
      expect(findings.files.single.dump.memorySpeedMts, 4800);
    });
  });

  test('details leave out what the file does not say', () {
    final facts = {
      for (final (name, value) in dumpFacts(
        englishTexts,
        CrashDumpFile(r'C:\Dumps\a.dmp', sampleDump(fastMemory: true)),
      ))
        name: value,
    };
    expect(facts['Stop code'], 'DPC_WATCHDOG_VIOLATION (0x00000133)');
    expect(facts['Memory'], 'DDR5 6000 MT/s, standard 4800 MT/s');
    expect(facts['BIOS'], '4.10, 17 Oct 2024');
    expect(facts['File'], 'a.dmp');

    final empty = dumpFacts(
      englishTexts,
      CrashDumpFile('b.dmp', CrashDump(stopCode: 0xDEAD)),
    );
    expect(
      [for (final (_, value) in empty) if (value.isNotEmpty) value],
      ['0x0000DEAD', 'b.dmp'],
    );
    final findings = _of([CrashDump(stopCode: 0xDEAD)]);
    expect(dumpPeriod(englishTexts, findings), isEmpty);
  });

  test('a BIOS date that is no date stays as it is', () {
    expect(biosDate(englishTexts, '10/17/2024'), '17 Oct 2024');
    for (final odd in ['13/40/2024', '02/30/2024', '2024-10-17', '']) {
      expect(biosDate(englishTexts, odd), odd);
    }
  });

  test('the copied text has everything, the clue first', () {
    final text = dumpAsText(
      englishTexts,
      ExplanationTranslations.english,
      CrashDumpFile(r'C:\Users\me\a.dmp', sampleDump()),
    );
    expect(text, startsWith('Windows Crashed With a Blue Screen\n21 December'));
    expect(text, contains('First suspect: samplenet.sys (Contoso)'));
    expect(text, contains('Windows had been on for 2h 10m.'));
    expect(text, contains('0xFFFFF80000000000'));
    expect(text, contains('Unloaded before the blue screen: dam.sys'));
    expect(text, isNot(contains(r'C:\Users')));
  });

  group('the result of the service', () {
    final frame =
        encodeFrame(encodeEnvelope(Envelope(body: sampleDump())));

    test('is decoded', () {
      expect(decodeCrashDumpResult(frame).suspectDriver, sampleSuspect);
    });

    test('is refused when it is damaged or something else', () {
      final other = encodeFrame(encodeEnvelope(Envelope(body: Ping())));
      for (final bytes in [
        Uint8List(0),
        Uint8List.sublistView(frame, 0, frame.length - 1),
        Uint8List.fromList([...frame, 0]),
        other,
      ]) {
        expect(() => decodeCrashDumpResult(bytes), throwsFormatException);
      }
    });
  });

  group('CrashDumpController', () {
    late _Reader reader;
    late CrashDumpController controller;
    setUp(() {
      reader = _Reader();
      controller = CrashDumpController(logger: AppLogger(), reader: reader);
      addTearDown(controller.dispose);
    });

    test('opens what it can and says why the rest failed', () async {
      final failures = await controller.open(['a.dmp', 'bad.dmp']);
      expect(controller.findings!.files.single.fileName, 'a.dmp');
      expect(controller.loading, isFalse);
      expect(failures.single(englishTexts), contains('is damaged'));
    });

    test('keeps the open file when no other can be read', () async {
      await controller.open(['a.dmp']);
      final before = controller.findings;
      expect(await controller.open(['bad.dmp']), hasLength(1));
      expect(controller.findings, same(before));
    });

    test('closing while reading stays closed', () async {
      reader.hold = Completer();
      final opening = controller.open(['a.dmp', 'b.dmp']);
      expect(controller.progress, (number: 1, total: 2));
      controller.close();
      reader.hold!.complete();
      expect(await opening, isEmpty);
      expect(controller.findings, isNull);
      expect(controller.loading, isFalse);
    });
  });
}
