import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/dates.dart';
import '../../l10n/hardware_words.dart';
import '../../l10n/l10n.dart';
import '../../l10n/numbers.dart';

/// Plain words and sizes for the values PulseService sends (ADR-011).

String serviceState(PulseLocalizations texts, String state) => switch (state) {
      'running' => texts.stateRunning,
      'stopped' => texts.stateStopped,
      'paused' => texts.statePaused,
      'start_pending' || 'continue_pending' => texts.stateStarting,
      'stop_pending' => texts.stateStopping,
      'pause_pending' => texts.statePausing,
      _ => texts.valueUnknown,
    };

/// The same for PulseService itself, which names its own state differently.
String serviceStateOfWindows(PulseLocalizations texts, String state) =>
    switch (state) {
      'Running' => texts.stateRunning,
      'Stopped' => texts.stateStopped,
      'Paused' => texts.statePaused,
      'StartPending' || 'ContinuePending' => texts.stateStarting,
      'StopPending' => texts.stateStopping,
      'PausePending' => texts.statePausing,
      'Unknown' => texts.valueUnknown,
      _ => state,
    };

String serviceStart(
  PulseLocalizations texts,
  String startType,
) => switch (startType) {
      'automatic' => texts.startsAutomatic,
      'boot' || 'system' => texts.startsAtBoot,
      'manual' => texts.startsOnDemand,
      'disabled' => texts.startsNever,
      _ => texts.valueUnknown,
    };

bool startsWithWindows(String startType) =>
    const {'automatic', 'boot', 'system'}.contains(startType);

/// The account of a service without its technical spelling.
String serviceAccount(
  PulseLocalizations texts,
  String account,
) => switch (account.toLowerCase()) {
      'localsystem' => texts.accountWindows,
      // Not translated: names of Windows
      r'nt authority\localservice' => texts.accountLocalService,
      // Not translated: names of Windows
      r'nt authority\networkservice' => texts.accountNetworkService,
      final name when name.startsWith(r'nt service\') => texts.accountOwn,
      _ => account,
    };

String driverKind(
  PulseLocalizations texts,
  String driverType,
) => switch (driverType) {
      'kernel' => texts.driverDevice,
      'file_system' => texts.driverFileSystem,
      'recognizer' => texts.driverFileSystem,
      'adapter' => texts.driverAdapter,
      _ => '',
    };

String architectureWords(
  PulseLocalizations texts,
  String architecture,
) => switch (architecture) {
      'x64' => texts.builtFor64,
      'x86' => texts.builtFor32,
      _ => architecture,
    };

String batteryPower(
  PulseLocalizations texts,
  String powerState,
) => switch (powerState) {
      'online' => texts.batteryPluggedIn,
      'offline' => texts.batteryOnBattery,
      _ => '',
    };

/// Uninstall entries hold their date as `YYYYMMDD`; some apps write something
/// else, which stays unread.
DateTime? installDateOf(String installDate) {
  final match = RegExp(r'^(\d{4})(\d{2})(\d{2})$').firstMatch(installDate);
  return match == null ? null : _date(match[1]!, match[2]!, match[3]!);
}

String installDateText(PulseLocalizations texts, String installDate) {
  final date = installDateOf(installDate);
  return date == null ? installDate : texts.dayMonthYear(date);
}

/// SMBIOS holds the date of the BIOS as `MM/DD/YYYY`.
String biosDateText(PulseLocalizations texts, String releaseDate) {
  final match = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(releaseDate);
  final date = match == null ? null : _date(match[3]!, match[1]!, match[2]!);
  return date == null ? releaseDate : texts.dayMonthYear(date);
}

DateTime? _date(String year, String month, String day) {
  final date = DateTime(int.parse(year), int.parse(month), int.parse(day));
  // DateTime turns a 31 February into 3 March.
  return date.month == int.parse(month) && date.day == int.parse(day)
      ? date
      : null;
}

/// `4.5 GHz`
String gigahertz(PulseLocalizations texts, num mhz) =>
    '${_trimmed(texts, mhz / 1000, 2)} GHz'; // Not translated: a unit

const int _bytesPerGibibyte = 1 << 30;

/// Memory in the unit it is sold in: `16 GB`.
String memorySize(PulseLocalizations texts, int bytes) =>
    // Not translated: a unit
    '${_trimmed(texts, bytes / _bytesPerGibibyte, 1)} GB';

/// Drives are sold in units of 1000: `1 TB`, `512 GB`.
String driveSize(PulseLocalizations texts, int bytes) {
  final gigabytes = bytes / 1e9;
  if (gigabytes >= 999) {
    // Not translated: a unit
    return '${_trimmed(texts, gigabytes / 1000, 1)} TB';
  }
  final size = gigabytes < 1
      ? _trimmed(texts, gigabytes, 1)
      : '${gigabytes.round()}';
  return '$size GB'; // Not translated: a unit
}

/// `NVMe SSD`; without the bus where Windows does not say it.
String driveKind(PulseLocalizations texts, InventoryStorageEntry drive) {
  final bus = texts.hardwareWord(drive.busType);
  final kind = switch (drive.mediaType) {
    'SSD' => texts.driveSsd(bus),
    'HDD' => texts.driveHardDisk(bus),
    'Removable' => texts.driveRemovable(bus),
    _ => texts.driveOther(bus),
  };
  return kind.replaceAll('  ', ' ').trim();
}

/// `2.5 Gbps`
String linkSpeed(PulseLocalizations texts, int bitsPerSecond) {
  const scales = ['', 'K', 'M', 'G', 'T'];
  var value = bitsPerSecond.toDouble();
  var unit = 0;
  while (value >= 1000 && unit < scales.length - 1) {
    value /= 1000;
    unit++;
  }
  return '${_trimmed(texts, value, 1)} ${texts.bitsPerSecond(scales[unit])}';
}

String adapterState(
  PulseLocalizations texts,
  InventoryNetworkAdapterEntry adapter,
) =>
    switch (adapter.operationalStatus) {
      'Up' => texts.stateConnected,
      // Not translated: what PulseService sends
      'Down' || 'NotPresent' || 'LowerLayerDown' => texts.stateNotConnected,
      'Dormant' => texts.stateWaiting,
      'Testing' => texts.stateTesting,
      _ => '',
    };

/// `8 cores, 16 threads`
String processorCores(PulseLocalizations texts, InventoryCpuEntry cpu) => [
      if (cpu.hasPhysicalCores) texts.processorCores(cpu.physicalCores),
      if (cpu.hasLogicalProcessors)
        texts.processorThreads(cpu.logicalProcessors),
    ].join(', ');

/// The maker behind the vendor text of the CPUID instruction.
String processorMaker(String vendor) => switch (vendor) {
      'AuthenticAMD' => 'AMD',
      'GenuineIntel' => 'Intel', // Not translated: a name
      _ => vendor,
    };

/// `6000 MT/s`
String megatransfers(int speed) => '$speed MT/s'; // Not translated: a unit

/// The speed a memory module runs at, in MT/s; 0 when unknown.
int memorySpeed(InventoryMemoryModuleEntry module) =>
    module.hasConfiguredSpeedMts ? module.configuredSpeedMts : module.speedMts;

/// `AMD Ryzen 7 7700X` from `AMD Ryzen 7 7700X 8-Core Processor`.
String processorName(String brand) => brand
    .replaceAll(RegExp(r'\((R|TM|C)\)', caseSensitive: false), '')
    .replaceAll(RegExp(r'\s+(CPU\s+)?@.*$'), '')
    .replaceAll(RegExp(r'\s+\S+-Core Processor\s*$'), '')
    .replaceAll(RegExp(r'\s+(CPU|Processor)\s*$'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// [value] with at most [digits] decimals and no zeros at the end.
String _trimmed(PulseLocalizations texts, num value, int digits) {
  final shown = num.parse(value.toStringAsFixed(digits));
  return texts.decimal(shown, _decimals(shown));
}

int _decimals(num value) {
  final text = '$value'.replaceFirst(RegExp(r'\.0+$'), '');
  return text.contains('.') ? text.length - text.indexOf('.') - 1 : 0;
}
