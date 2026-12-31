import 'dart:typed_data';

import 'package:pulse_protocol/pulse_wire.dart';

/// One opened dump file of a blue screen.
class CrashDumpFile {
  const CrashDumpFile(this.path, this.dump);

  final String path;
  final CrashDump dump;

  String get fileName => fileNameOf(path);

  static String fileNameOf(String path) => path.split(RegExp(r'[\\/]')).last;
}

extension CrashDumpFacts on CrashDump {
  bool get memoryAboveRated =>
      memoryRatedSpeedMts > 0 && memorySpeedMts > memoryRatedSpeedMts;

  /// The drivers at work when Windows stopped, the last one first.
  List<CrashDumpDriver> get driversAtWork => [
        for (final driver in drivers)
          if (driver.stackPosition > 0) driver,
      ]..sort((a, b) => a.stackPosition.compareTo(b.stackPosition));

  String companyOf(String driver) =>
      drivers.where((d) => d.name == driver).firstOrNull?.company ?? '';
}

/// What dump files point to. Always a clue, never proof.
enum DumpSuspicion {
  /// One driver, in the file or in several of them.
  driver,

  /// The memory ran above its rated speed, and no driver stands out.
  memorySpeed,

  /// Several stop codes without a driver in common.
  differentErrors,
  none,
}

/// The opened dump files and what they say together (ADR-019).
class CrashDumpFindings {
  CrashDumpFindings._({
    required this.files,
    required this.suspicion,
    required this.driver,
    required this.driverCompany,
    required this.driverCount,
    required this.errorCount,
    required this.fastMemory,
  });

  /// [opened] must not be empty.
  factory CrashDumpFindings.of(Iterable<CrashDumpFile> opened) {
    final files = _onePerBlueScreen(opened);
    final suspect = _commonSuspect(files);
    final errorCount = {for (final f in files) f.dump.stopCode}.length;
    // The newest file that knows the speed: the setting may have changed since.
    final memory =
        files.where((f) => f.dump.memorySpeedMts > 0).firstOrNull?.dump;
    final fastMemory =
        memory != null && memory.memoryAboveRated ? memory : null;
    return CrashDumpFindings._(
      files: files,
      suspicion: suspect != null
          ? DumpSuspicion.driver
          : fastMemory != null
              ? DumpSuspicion.memorySpeed
              : errorCount > 1
                  ? DumpSuspicion.differentErrors
                  : DumpSuspicion.none,
      driver: suspect?.name ?? '',
      driverCompany: suspect?.company ?? '',
      driverCount: suspect?.count ?? 0,
      errorCount: errorCount,
      fastMemory: fastMemory,
    );
  }

  /// One per blue screen, the newest first. Never empty.
  final List<CrashDumpFile> files;
  final DumpSuspicion suspicion;

  /// The suspected driver file; empty for another [suspicion].
  final String driver;
  final String driverCompany;

  /// In how many of [files] [driver] is the first suspect.
  final int driverCount;

  /// Number of different stop codes.
  final int errorCount;

  /// The file that says how fast the memory ran, when that was above its rated
  /// speed. Also set when a driver is the stronger suspicion.
  final CrashDump? fastMemory;

  /// Windows can write two files for one blue screen, a small one and
  /// MEMORY.DMP. The one that says more is kept.
  static List<CrashDumpFile> _onePerBlueScreen(Iterable<CrashDumpFile> opened) {
    final kept = <String, CrashDumpFile>{};
    for (final file in opened) {
      final dump = file.dump;
      final blueScreen =
          '${dump.crashUnixMs}|${dump.stopCode}|${dump.parameters.join('|')}';
      final other = kept[blueScreen];
      if (other == null ||
          (other.dump.memorySpeedMts == 0 && dump.memorySpeedMts > 0)) {
        kept[blueScreen] = file;
      }
    }
    return kept.values.toList()
      ..sort((a, b) => b.dump.crashUnixMs.compareTo(a.dump.crashUnixMs));
  }

  /// The driver that is the first suspect most often. Of several files it must
  /// be in two at least, and no other driver in as many.
  static ({String name, String company, int count})? _commonSuspect(
    List<CrashDumpFile> files,
  ) {
    final byDriver = <String, List<CrashDump>>{};
    for (final CrashDumpFile(:dump) in files) {
      if (dump.suspectDriver.isEmpty) continue;
      (byDriver[dump.suspectDriver.toLowerCase()] ??= []).add(dump);
    }
    final ranked = byDriver.values.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final most = ranked.firstOrNull;
    if (most == null || (files.length > 1 && most.length < 2)) return null;
    if (ranked.length > 1 && ranked[1].length == most.length) return null;
    final name = most.first.suspectDriver;
    return (
      name: name,
      company: most.first.companyOf(name),
      count: most.length,
    );
  }
}

/// Decodes the `--read-dump` output: one CrashDump frame. Throws
/// [FormatException] when the file is cut short or holds anything else.
CrashDump decodeCrashDumpResult(Uint8List bytes) {
  final frame = tryDecodeFrame(bytes);
  if (frame == null || frame.consumed != bytes.length) {
    throw const FormatException('The result has the wrong length.');
  }
  final body = decodeEnvelope(frame.payload).body;
  if (body is! CrashDump) {
    throw const FormatException('Unexpected message in the result.');
  }
  return body;
}
