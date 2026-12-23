/// Plain words for how Windows describes devices.
library;

/// `CM_PROB_DISABLED`: somebody turned the device off, nothing is broken.
const int deviceTurnedOffCode = 22;

/// What a Device Manager error code means, after "Error codes in Device
/// Manager in Windows" by Microsoft.
String deviceProblemText(int code) => switch (code) {
      1 => 'It is not set up correctly.',
      3 => 'Its driver may be damaged, or Windows is low on memory.',
      10 => 'It cannot start.',
      12 => 'It cannot find enough free resources.',
      14 => 'It works again after a restart of the PC.',
      18 => 'Its driver has to be installed again.',
      19 => 'Its settings in Windows are damaged.',
      21 => 'Windows is removing it.',
      deviceTurnedOffCode => 'It is turned off in Device Manager.',
      24 => 'It is missing, does not work or lacks a driver.',
      28 => 'Its driver is not installed.',
      31 || 37 || 39 => 'Windows cannot load its driver.',
      32 => 'Its driver is turned off.',
      38 => 'An earlier version of its driver is still in memory.',
      40 => 'The entry of its driver in Windows is damaged.',
      41 => 'Its driver is loaded, but the device was not found.',
      42 => 'Windows already runs the same device.',
      43 => 'It reported a problem, so Windows stopped it.',
      44 => 'An app or a service shut it down.',
      45 => 'It is not connected.',
      47 => 'It is ready to be unplugged.',
      48 => 'Windows blocks its driver because of known problems.',
      51 => 'It waits for another device.',
      52 => 'Windows cannot verify the signature of its driver.',
      _ => 'Windows reports a problem.',
    };

/// What kind of device a system-defined setup class of Windows holds. Other
/// classes keep their own name.
String deviceKind(String setupClass) => switch (setupClass.toLowerCase()) {
      '' => 'Other',
      'display' => 'Graphics',
      'net' => 'Network',
      'media' || 'audioendpoint' => 'Sound',
      'camera' || 'image' => 'Camera',
      'keyboard' => 'Keyboard',
      'mouse' => 'Mouse',
      'hidclass' => 'Input device',
      'bluetooth' => 'Bluetooth',
      'monitor' => 'Display',
      'printer' || 'printqueue' => 'Printer',
      'diskdrive' || 'hdc' || 'scsiadapter' || 'volume' => 'Storage',
      'cdrom' => 'Disc drive',
      'usb' || 'usbdevice' => 'USB',
      'wpd' => 'Phone or player',
      'biometric' => 'Sign-in device',
      'smartcardreader' => 'Card reader',
      'ports' => 'Port',
      'sensor' => 'Sensor',
      'battery' => 'Battery',
      'firmware' => 'Firmware',
      'securitydevices' => 'Security',
      'processor' => 'Processor',
      'system' => 'System',
      'softwaredevice' || 'softwarecomponent' => 'Software',
      _ => setupClass,
    };

/// Kinds people know a PC by, the most telling first.
const List<String> _tellingKinds = [
  'Graphics',
  'Keyboard',
  'Mouse',
  'Camera',
  'Sound',
  'Network',
  'Bluetooth',
  'Storage',
  'Phone or player',
  'Printer',
  'Input device',
];

/// The most telling of [kinds], one per device, and how many more there are:
/// `Graphics, sound, 29 more`.
String deviceKindsPreview(List<String> kinds, {int shown = 3}) {
  final named = _tellingKinds.where(kinds.contains).take(shown).toList();
  if (named.isEmpty) return '';
  final rest = kinds.where((kind) => !named.contains(kind)).length;
  return [
    named.first,
    for (final kind in named.skip(1))
      kind == 'Bluetooth' ? kind : kind.toLowerCase(),
    if (rest > 0) '$rest more',
  ].join(', ');
}
