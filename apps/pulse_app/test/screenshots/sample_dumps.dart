// Made-up dump files of blue screens (ADR-019). The texts are the ones
// PulseService writes for these stop codes (crash_explainer.cpp).

import 'package:pulse/features/crashes/crash_display.dart';
import 'package:pulse/features/crashes/crash_dump_files.dart';
import 'package:pulse/platform/crash_dump_file_reader.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../support/explanation_ids.dart';

const _microsoft = 'Microsoft Corporation';

/// A driver that does not exist, so that no real one is blamed.
const sampleSuspect = 'samplenet.sys';
const sampleSuspectMaker = 'Contoso';

final _newest = DateTime(2026, 12, 21, 14, 32);

/// A blue screen [daysBefore] the newest one.
CrashDump sampleDump({
  int stopCode = 0x133,
  int daysBefore = 0,
  bool withSuspect = true,
  bool fastMemory = false,
  bool hasStack = true,
}) {
  final (name, cause, advice) = switch (stopCode) {
    0x133 => (
        'DPC_WATCHDOG_VIOLATION',
        'A driver or device took too long to respond, so Windows stopped to '
            'protect itself.',
        'Update chipset, storage and graphics drivers and the BIOS, and check '
            'any recently added devices.',
      ),
    0x1A => (
        'MEMORY_MANAGEMENT',
        'Memory contents were corrupted, usually by a driver bug and sometimes '
            'by faulty RAM.',
        'Run Windows Memory Diagnostic and update drivers. If you changed RAM '
            'or memory overclock (XMP/EXPO) settings, try the defaults.',
      ),
    _ => (
        'KMODE_EXCEPTION_NOT_HANDLED',
        'This is usually caused by a faulty or outdated driver.',
        'Update or roll back recently installed drivers, especially graphics, '
            'network, audio and storage drivers.',
      ),
  };
  const title = 'Windows Crashed With a Blue Screen';
  final summary = 'Stop code: $name (${formatCrashCode(stopCode)}). $cause';
  return CrashDump(
    stopCode: stopCode,
    stopCodeName: name,
    parameters: [
      '0x0000000000000001',
      '0x0000000000001E00',
      '0xFFFFF80000000000',
      '0x0000000000000000',
    ],
    crashUnixMs:
        _newest.subtract(Duration(days: daysBefore)).millisecondsSinceEpoch,
    uptimeSeconds: const Duration(hours: 2, minutes: 10).inSeconds,
    windowsBuild: 26100,
    processorCount: 16,
    drivers: [
      CrashDumpDriver(name: 'ntoskrnl.exe', company: _microsoft),
      CrashDumpDriver(name: 'hal.dll', company: _microsoft),
      CrashDumpDriver(
        name: 'ndis.sys',
        company: _microsoft,
        stackPosition: hasStack ? 1 : 0,
      ),
      CrashDumpDriver(
        name: sampleSuspect,
        company: sampleSuspectMaker,
        stackPosition: withSuspect ? 2 : 0,
      ),
      CrashDumpDriver(
        name: 'tcpip.sys',
        company: _microsoft,
        stackPosition: hasStack ? 3 : 0,
      ),
      for (final name in const ['storport.sys', 'usbhub3.sys', 'win32k.sys'])
        CrashDumpDriver(name: name, company: _microsoft),
      CrashDumpDriver(name: 'sampleaudio.sys'),
    ],
    unloadedDrivers: ['dam.sys', 'WdBoot.sys'],
    title: title,
    summary: summary,
    recommendation: advice,
    titleTexts: explanationIdsOf(title),
    summaryTexts: explanationIdsOf(summary),
    recommendationTexts: explanationIdsOf(advice),
    suspectDriver: withSuspect ? sampleSuspect : '',
    memoryType: 'DDR5',
    memorySpeedMts: fastMemory ? 6000 : 4800,
    memoryRatedSpeedMts: 4800,
    biosVersion: '4.10',
    biosDate: '10/17/2024',
    hasStack: hasStack,
  );
}

/// The files [SampleDumpReader] knows, by name.
final sampleDumpFiles = <String, CrashDump>{
  'suspect.dmp': sampleDump(),
  'suspect-older.dmp': sampleDump(stopCode: 0x1E, daysBefore: 2),
  'memory.dmp': sampleDump(
    stopCode: 0x1A,
    daysBefore: 3,
    withSuspect: false,
    fastMemory: true,
  ),
  'no-suspect.dmp':
      sampleDump(stopCode: 0x1E, daysBefore: 4, withSuspect: false),
  'no-stack.dmp': sampleDump(daysBefore: 5, withSuspect: false, hasStack: false),
};

class SampleDumpReader extends CrashDumpFileReader {
  @override
  Future<CrashDumpFile> read(String path) async =>
      CrashDumpFile(path, sampleDumpFiles[CrashDumpFile.fileNameOf(path)]!);
}
