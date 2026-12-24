import 'l10n.dart';

/// Words PulseService sends about hardware, such as how a drive is connected,
/// and the version of Windows.
extension HardwareWords on PulseLocalizations {
  /// [word] in the app's language. Names such as NVMe or DDR5 stay.
  String hardwareWord(String word) => switch (word.trim().toLowerCase()) {
        'unknown' => valueUnknown,
        'other' => wordOther,
        'virtual' => wordVirtual,
        // Not translated: what PulseService sends
        'file-backed virtual' => wordVirtualFile,
        'loopback' => wordLoopback,
        'tunnel' => wordTunnel,
        // Not translated: what PulseService sends
        'storage spaces' => wordStorageSpaces,
        // Not translated: what PulseService sends
        'unknown hypervisor' => wordUnknownHypervisor,
        'motherboard' => partMotherboard,
        'open' => wordOpenNetwork,
        // Not translated: what PulseService sends
        'shared key' => wordSharedKey,
        _ => word,
      };

  /// `Windows 11 Pro, build 26100` from `"Windows 11 Pro" 10.0 (Build 26100)`,
  /// as `Platform.operatingSystemVersion` has it; empty when it is different.
  String windowsName(String version) {
    final match =
        RegExp(r'^"([^"]+)".*\(Build (\d+)\)').firstMatch(version);
    return match == null ? '' : windowsEditionAndBuild(match[1]!, match[2]!);
  }

  /// `24H2 (Build 26100.4351)`, as PulseService sends it.
  String windowsVersion(String version) {
    final match = RegExp(r'^(.+) \(Build ([\d.]+)\)$').firstMatch(version);
    return match == null
        ? version
        : windowsVersionAndBuild(match[1]!, match[2]!);
  }
}
