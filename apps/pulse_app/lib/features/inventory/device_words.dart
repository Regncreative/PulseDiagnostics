/// Plain words for how Windows describes devices.
library;

import '../../l10n/l10n.dart';

/// `CM_PROB_DISABLED`: somebody turned the device off, nothing is broken.
const int deviceTurnedOffCode = 22;

/// What a Device Manager error code means, after "Error codes in Device
/// Manager in Windows" by Microsoft.
String deviceProblemText(PulseLocalizations texts, int code) => switch (code) {
      1 => texts.problemNotSetUp,
      3 => texts.problemDriverDamaged,
      10 => texts.problemCannotStart,
      12 => texts.problemNoResources,
      14 => texts.problemNeedsRestart,
      18 => texts.problemReinstallDriver,
      19 => texts.problemSettingsDamaged,
      21 => texts.problemBeingRemoved,
      deviceTurnedOffCode => texts.problemTurnedOff,
      24 => texts.problemMissing,
      28 => texts.problemNoDriver,
      31 || 37 || 39 => texts.problemDriverNotLoaded,
      32 => texts.problemDriverOff,
      38 => texts.problemOldDriver,
      40 => texts.problemDriverEntry,
      41 => texts.problemNotFound,
      42 => texts.problemTwice,
      43 => texts.problemStopped,
      44 => texts.problemShutDown,
      45 => texts.problemNotConnected,
      47 => texts.problemUnplug,
      48 => texts.problemBlocked,
      51 => texts.problemWaits,
      52 => texts.problemSignature,
      _ => texts.problemOther,
    };

/// A kind of device by the name the app shows it with.
enum DeviceKind {
  graphics,
  keyboard,
  mouse,
  camera,
  sound,
  network,
  bluetooth,
  storage,
  phone,
  printer,
  input,
  display,
  disc,
  usb,
  signIn,
  cardReader,
  port,
  sensor,
  battery,
  firmware,
  security,
  processor,
  system,
  software,
  other;

  /// Null for a setup class that only its maker knows.
  static DeviceKind? of(String setupClass) =>
      switch (setupClass.toLowerCase()) {
        '' => other,
        'display' => graphics,
        'net' => network,
        'media' || 'audioendpoint' => sound,
        'camera' || 'image' => camera,
        'keyboard' => keyboard,
        'mouse' => mouse,
        'hidclass' => input,
        'bluetooth' => bluetooth,
        'monitor' => display,
        'printer' || 'printqueue' => printer,
        'diskdrive' || 'hdc' || 'scsiadapter' || 'volume' => storage,
        'cdrom' => disc,
        'usb' || 'usbdevice' => usb,
        'wpd' => phone,
        'biometric' => signIn,
        'smartcardreader' => cardReader,
        'ports' => port,
        'sensor' => sensor,
        'battery' => battery,
        'firmware' => firmware,
        'securitydevices' => security,
        'processor' => processor,
        'system' => system,
        'softwaredevice' || 'softwarecomponent' => software,
        _ => null,
      };

  /// Kinds people know a PC by, the most telling first.
  static const _telling = [
    graphics,
    keyboard,
    mouse,
    camera,
    sound,
    network,
    bluetooth,
    storage,
    phone,
    printer,
    input,
  ];

  String nameIn(PulseLocalizations texts) => switch (this) {
        graphics => texts.deviceGraphics,
        keyboard => texts.deviceKeyboard,
        mouse => texts.deviceMouse,
        camera => texts.deviceCamera,
        sound => texts.deviceSound,
        network => texts.deviceNetwork,
        bluetooth => 'Bluetooth', // Not translated: a name
        storage => texts.deviceStorage,
        phone => texts.devicePhone,
        printer => texts.devicePrinter,
        input => texts.deviceInput,
        display => texts.deviceDisplay,
        disc => texts.deviceDisc,
        usb => 'USB', // Not translated: a name
        signIn => texts.deviceSignIn,
        cardReader => texts.deviceCardReader,
        port => texts.devicePort,
        sensor => texts.deviceSensor,
        battery => texts.deviceBattery,
        firmware => texts.deviceFirmware,
        security => texts.deviceSecurity,
        processor => texts.deviceProcessor,
        system => texts.deviceSystem,
        software => texts.deviceSoftware,
        other => texts.deviceOther,
      };
}

/// What kind of device a system-defined setup class of Windows holds. Other
/// classes keep their own name.
String deviceKind(PulseLocalizations texts, String setupClass) =>
    DeviceKind.of(setupClass)?.nameIn(texts) ?? setupClass;

/// The most telling of [setupClasses], one per device, and how many more there
/// are: `Graphics, sound, 29 more`.
String deviceKindsPreview(
  PulseLocalizations texts,
  List<String> setupClasses, {
  int shown = 3,
}) {
  final kinds = setupClasses.map(DeviceKind.of).toList();
  final named = DeviceKind._telling.where(kinds.contains).take(shown).toList();
  if (named.isEmpty) return '';
  final rest = kinds.where((kind) => !named.contains(kind)).length;
  return [
    named.first.nameIn(texts),
    for (final kind in named.skip(1))
      kind == DeviceKind.bluetooth
          ? kind.nameIn(texts)
          : texts.lowerCase(kind.nameIn(texts)),
    if (rest > 0) texts.inventoryMore(rest),
  ].join(', ');
}
