import 'l10n.dart';

/// Words PulseService sends about hardware, such as how a drive is connected.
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
}
