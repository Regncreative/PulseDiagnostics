import 'package:pulse_protocol/pulse_wire.dart';

import '../../presentation/utils/pulse_formatters.dart';

/// Plain words and sizes for the values PulseService sends (ADR-011).

String serviceState(String state) => switch (state) {
      'running' => 'Running',
      'stopped' => 'Stopped',
      'paused' => 'Paused',
      'start_pending' || 'continue_pending' => 'Starting',
      'stop_pending' => 'Stopping',
      'pause_pending' => 'Pausing',
      _ => 'Unknown',
    };

String serviceStart(String startType) => switch (startType) {
      'automatic' => 'With Windows',
      'boot' || 'system' => 'While Windows starts',
      'manual' => 'When needed',
      'disabled' => 'Never',
      _ => 'Unknown',
    };

bool startsWithWindows(String startType) =>
    const {'automatic', 'boot', 'system'}.contains(startType);

/// The account of a service without its technical spelling.
String serviceAccount(String account) => switch (account.toLowerCase()) {
      'localsystem' => 'Windows',
      r'nt authority\localservice' => 'Local service',
      r'nt authority\networkservice' => 'Network service',
      final name when name.startsWith(r'nt service\') => 'Its own account',
      _ => account,
    };

String driverKind(String driverType) => switch (driverType) {
      'kernel' => 'Device or system',
      'file_system' => 'File system',
      'recognizer' => 'File system',
      'adapter' => 'Adapter',
      _ => '',
    };

String architectureWords(String architecture) => switch (architecture) {
      'x64' => '64-bit Windows',
      'x86' => '32-bit Windows',
      _ => architecture,
    };

String batteryPower(String powerState) => switch (powerState) {
      'online' => 'Plugged in',
      'offline' => 'On battery',
      _ => '',
    };

/// Uninstall entries hold their date as `YYYYMMDD`; some apps write something
/// else, which stays unread.
DateTime? installDateOf(String installDate) {
  final match = RegExp(r'^(\d{4})(\d{2})(\d{2})$').firstMatch(installDate);
  return match == null ? null : _date(match[1]!, match[2]!, match[3]!);
}

String installDateText(String installDate) {
  final date = installDateOf(installDate);
  return date == null ? installDate : PulseFormatters.dayMonthYear(date);
}

/// SMBIOS holds the date of the BIOS as `MM/DD/YYYY`.
String biosDateText(String releaseDate) {
  final match = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(releaseDate);
  final date = match == null ? null : _date(match[3]!, match[1]!, match[2]!);
  return date == null ? releaseDate : PulseFormatters.dayMonthYear(date);
}

DateTime? _date(String year, String month, String day) {
  final date = DateTime(int.parse(year), int.parse(month), int.parse(day));
  // DateTime turns a 31 February into 3 March.
  return date.month == int.parse(month) && date.day == int.parse(day)
      ? date
      : null;
}

/// `4.5 GHz`
String gigahertz(num mhz) => '${_trimmed(mhz / 1000, 2)} GHz';

const int _bytesPerGibibyte = 1 << 30;

/// Memory in the unit it is sold in: `16 GB`.
String memorySize(int bytes) =>
    '${_trimmed(bytes / _bytesPerGibibyte, 1)} GB';

/// Drives are sold in units of 1000: `1 TB`, `512 GB`.
String driveSize(int bytes) {
  final gigabytes = bytes / 1e9;
  if (gigabytes >= 999) return '${_trimmed(gigabytes / 1000, 1)} TB';
  return '${gigabytes < 1 ? _trimmed(gigabytes, 1) : gigabytes.round()} GB';
}

String driveKind(InventoryStorageEntry drive) => switch (drive.mediaType) {
      'SSD' => '${drive.busType} SSD'.trim(),
      'HDD' => '${drive.busType} hard disk'.trim(),
      'Removable' => 'Removable ${drive.busType} drive'.replaceAll('  ', ' '),
      _ => '${drive.busType} drive'.trim(),
    };

/// `2.5 Gbps`
String linkSpeed(int bitsPerSecond) {
  const units = ['bps', 'Kbps', 'Mbps', 'Gbps', 'Tbps'];
  var value = bitsPerSecond.toDouble();
  var unit = 0;
  while (value >= 1000 && unit < units.length - 1) {
    value /= 1000;
    unit++;
  }
  return '${_trimmed(value, 1)} ${units[unit]}';
}

String adapterState(InventoryNetworkAdapterEntry adapter) =>
    switch (adapter.operationalStatus) {
      'Up' => 'Connected',
      'Down' || 'NotPresent' || 'LowerLayerDown' => 'Not connected',
      'Dormant' => 'Waiting',
      'Testing' => 'Testing',
      _ => '',
    };

/// `8 cores, 16 threads`
String processorCores(InventoryCpuEntry cpu) => [
      if (cpu.hasPhysicalCores) '${cpu.physicalCores} cores',
      if (cpu.hasLogicalProcessors) '${cpu.logicalProcessors} threads',
    ].join(', ');

/// The maker behind the vendor text of the CPUID instruction.
String processorMaker(String vendor) => switch (vendor) {
      'AuthenticAMD' => 'AMD',
      'GenuineIntel' => 'Intel',
      _ => vendor,
    };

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
String _trimmed(num value, int digits) {
  final text = value.toStringAsFixed(digits);
  return text.contains('.')
      ? text.replaceFirst(RegExp(r'\.?0+$'), '')
      : text;
}
