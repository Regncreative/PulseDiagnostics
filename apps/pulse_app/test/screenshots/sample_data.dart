// Sample data for the README and website screenshots. No value comes from a
// real PC. Titles, summaries and recommendations are the wording PulseService
// writes for these events (event_intelligence.cpp, crash_explainer.cpp,
// app_crash_explainer.cpp), so the screenshots show what Pulse really says.

import 'dart:math';

import 'package:pulse_protocol/pulse_wire.dart';

const _gib = 1024 * 1024 * 1024;

int _ago(DateTime now, Duration d) => now.subtract(d).millisecondsSinceEpoch;

TimelineEvent _event(
  DateTime now, {
  required Duration ago,
  required int record,
  required String channel,
  required String provider,
  required int id,
  required int severity,
  required String title,
  required String summary,
  String recommendation = '',
  bool actionRequired = false,
  String category = '',
  int importance = Importance.low,
  String processName = '',
}) {
  final ms = _ago(now, ago);
  final level = switch (severity) {
    Severity.critical => 'Critical',
    Severity.error => 'Error',
    Severity.warning => 'Warning',
    _ => 'Information',
  };
  return TimelineEvent(
    eventId: '$channel|$record',
    timestampUnixMs: ms,
    timestampIso: DateTime.fromMillisecondsSinceEpoch(ms).toUtc().toIso8601String(),
    severity: severity,
    channel: channel,
    providerName: provider,
    winEventId: id,
    recordId: record,
    computerName: 'DESKTOP-SAMPLE',
    title: title,
    summary: summary,
    recommendation: recommendation,
    actionRequired: actionRequired,
    importance: importance,
    category: category,
    technicalSummary: '$provider Event ID $id · $channel',
    message: summary,
    levelName: level,
    processName: processName,
  );
}

/// The last day of a quiet PC: one app crash, one DNS timeout, the rest
/// routine. The Discord crash is the newest event of the Crashes sample.
List<TimelineEvent> sampleTimelineEvents(DateTime now) => [
      _event(
        now,
        ago: const Duration(minutes: 3),
        record: 48211,
        channel: 'System',
        provider: 'Microsoft-Windows-WindowsUpdateClient',
        id: 19,
        severity: Severity.info,
        title: 'Windows Update Installed Successfully',
        summary: 'Windows successfully installed an update.',
        category: 'Update',
      ),
      _event(
        now,
        ago: const Duration(minutes: 26),
        record: 48207,
        channel: 'System',
        provider: 'Microsoft-Windows-DNS-Client',
        id: 1014,
        severity: Severity.warning,
        title: 'DNS Name Resolution Timed Out',
        summary: 'Windows timed out resolving a DNS name.',
        recommendation: 'Check network connectivity and DNS server settings.',
        category: 'Network',
        importance: Importance.medium,
      ),
      _event(
        now,
        ago: const Duration(minutes: 42),
        record: 9137,
        channel: 'Application',
        provider: 'Application Error',
        id: 1000,
        severity: Severity.error,
        title: 'Discord Crashed',
        summary:
            'Discord closed unexpectedly after a memory access error. The error '
            'happened in nvwgf2umx.dll, part of a device driver.',
        recommendation:
            "Update or reinstall the driver from the device maker's website.",
        actionRequired: true,
        category: 'Crash',
        importance: Importance.high,
        processName: 'Discord.exe',
      ),
      _event(
        now,
        ago: const Duration(minutes: 43),
        record: 48203,
        channel: 'System',
        provider: 'Display',
        id: 4101,
        severity: Severity.warning,
        title: 'Display Driver Reset',
        summary: 'The display driver stopped responding and Windows recovered '
            'it (TDR).',
        recommendation: 'Note the driver name in the message. Update GPU '
            'drivers and check thermals if this repeats.',
        actionRequired: true,
        category: 'Device',
        importance: Importance.medium,
      ),
      _event(
        now,
        ago: const Duration(hours: 2, minutes: 4),
        record: 48190,
        channel: 'System',
        provider: 'Microsoft-Windows-Kernel-Power',
        id: 107,
        severity: Severity.info,
        title: 'Windows Resumed From Sleep',
        summary: 'The system has resumed from sleep.',
        category: 'Power',
      ),
      _event(
        now,
        ago: const Duration(hours: 4, minutes: 31),
        record: 48177,
        channel: 'System',
        provider: 'Microsoft-Windows-Kernel-Power',
        id: 42,
        severity: Severity.info,
        title: 'Windows Entered Sleep',
        summary: 'The system is entering a sleep state.',
        category: 'Power',
      ),
      _event(
        now,
        ago: const Duration(hours: 6, minutes: 12),
        record: 48160,
        channel: 'System',
        provider: 'Microsoft-Windows-TPM-WMI',
        id: 1808,
        severity: Severity.info,
        title: 'Secure Boot Certificates Up to Date',
        summary:
            'This PC has the 2023 Secure Boot certificates and boot manager. '
            'Nothing else needs to be done.',
        category: 'Security',
      ),
      _event(
        now,
        ago: const Duration(hours: 9, minutes: 2),
        record: 48122,
        channel: 'System',
        provider: 'Microsoft-Windows-Kernel-General',
        id: 12,
        severity: Severity.info,
        title: 'Windows Started',
        summary: 'Windows has started successfully.',
        category: 'Boot',
      ),
      _event(
        now,
        ago: const Duration(hours: 9, minutes: 3),
        record: 48120,
        channel: 'System',
        provider: 'EventLog',
        id: 6005,
        severity: Severity.info,
        title: 'Event Log Service Started',
        summary: 'The Windows Event Log service started (typical at boot).',
        category: 'Boot',
      ),
      _event(
        now,
        ago: const Duration(hours: 9, minutes: 6),
        record: 48117,
        channel: 'System',
        provider: 'User32',
        id: 1074,
        severity: Severity.info,
        title: 'Shutdown or Restart Initiated',
        summary: 'A user or application initiated a shutdown or restart.',
        category: 'Boot',
      ),
      _event(
        now,
        ago: const Duration(hours: 13, minutes: 40),
        record: 48095,
        channel: 'System',
        provider: 'Microsoft-Windows-WindowsUpdateClient',
        id: 44,
        severity: Severity.info,
        title: 'Windows Update Download Started',
        summary: 'Windows Update started downloading an update.',
        category: 'Update',
      ),
      _event(
        now,
        ago: const Duration(hours: 13, minutes: 52),
        record: 48061,
        channel: 'System',
        provider: 'Service Control Manager',
        id: 7000,
        severity: Severity.error,
        title: 'Windows Service Failed to Start',
        summary: 'A Windows service failed to start.',
        recommendation:
            'Open the service name from the event and check its dependencies and '
            'recent software changes.',
        actionRequired: true,
        category: 'Service',
        importance: Importance.high,
      ),
    ];

/// Twelve crashes in five groups over the last month, newest first.
CrashHistory sampleCrashHistory(DateTime now, int days) {
  List<int> times(List<Duration> agos) => [for (final a in agos) _ago(now, a)];
  CrashGroup group({
    required CrashKind kind,
    required String key,
    required String title,
    required String summary,
    String recommendation = '',
    String subject = '',
    String moduleName = '',
    String modulePath = '',
    String moduleCompany = '',
    FaultingModuleOrigin origin = FaultingModuleOrigin.unknown,
    int? code,
    required List<Duration> agos,
    List<CrashVersion> versions = const [],
    String channel = 'System',
  }) {
    final when = times(agos);
    return CrashGroup(
      kind: kind,
      key: key,
      subject: subject,
      moduleName: moduleName,
      modulePath: modulePath,
      moduleCompany: moduleCompany,
      moduleOrigin: origin,
      code: code ?? 0,
      hasCode: code != null,
      title: title,
      summary: summary,
      recommendation: recommendation,
      count: when.length,
      firstUnixMs: when.last,
      lastUnixMs: when.first,
      occurrenceUnixMs: when,
      versions: List.of(versions),
      recent: [
        for (final (i, t) in when.indexed)
          CrashOccurrence(
            timestampUnixMs: t,
            channel: channel,
            recordId: 9137 - i * 41,
            version: versions.isEmpty ? '' : versions.first.version,
          ),
      ],
    );
  }

  const discordPath =
      r'C:\Windows\System32\DriverStore\FileRepository\nv_dispi.inf_amd64_5c3e1b0f9d2a4e77\nvwgf2umx.dll';
  final groups = [
    group(
      kind: CrashKind.appCrash,
      key: 'app|discord.exe|nvwgf2umx.dll|0xc0000005',
      title: 'Discord Crashed',
      summary:
          'Discord closed unexpectedly after a memory access error. The error '
          'happened in nvwgf2umx.dll, part of a device driver from NVIDIA '
          'Corporation.',
      recommendation:
          "Update or reinstall the driver from the device maker's website.",
      subject: 'Discord.exe',
      moduleName: 'nvwgf2umx.dll',
      modulePath: discordPath,
      moduleCompany: 'NVIDIA Corporation',
      origin: FaultingModuleOrigin.driver,
      code: 0xC0000005,
      channel: 'Application',
      agos: const [
        Duration(minutes: 42),
        Duration(days: 3, hours: 5),
        Duration(days: 9, hours: 2),
        Duration(days: 14, hours: 7),
        Duration(days: 21, hours: 1),
      ],
      versions: [
        CrashVersion(version: '1.0.9175.0', count: 3, lastUnixMs: _ago(now, const Duration(minutes: 42))),
        CrashVersion(version: '1.0.9168.0', count: 2, lastUnixMs: _ago(now, const Duration(days: 14))),
      ],
    ),
    group(
      kind: CrashKind.blueScreen,
      key: 'bsod|0x0000009f',
      title: 'Windows Crashed With a Blue Screen',
      summary:
          'Stop code: DRIVER_POWER_STATE_FAILURE (0x0000009F). A driver or '
          'device took too long to respond, so Windows stopped to protect '
          'itself.',
      recommendation:
          'Update chipset, storage and graphics drivers and the BIOS, and check '
          'any recently added devices.',
      subject: 'DRIVER_POWER_STATE_FAILURE',
      code: 0x0000009F,
      agos: const [Duration(days: 4, hours: 6)],
    ),
    group(
      kind: CrashKind.appHang,
      key: 'hang|photoshop.exe',
      title: 'Photoshop Stopped Responding',
      summary: 'Photoshop stopped responding and was closed.',
      recommendation:
          'If this repeats, update the app and check its add-ons or plugins.',
      subject: 'Photoshop.exe',
      channel: 'Application',
      agos: const [Duration(days: 6, hours: 3), Duration(days: 13, hours: 8)],
    ),
    group(
      kind: CrashKind.unexpectedRestart,
      key: 'restart|power_loss',
      title: 'PC Lost Power or Stopped Suddenly',
      summary:
          'The PC turned off without recording an error. This usually means a '
          'power cut, a drained battery, a faulty or underpowered power supply, '
          'overheating, or a complete freeze.',
      recommendation:
          'If it repeats, check the power supply and cables, temperatures and '
          'any overclocking. New hardware such as a CPU or graphics card may '
          'need a stronger power supply.',
      agos: const [Duration(days: 8, hours: 1), Duration(days: 23, hours: 4)],
    ),
    group(
      kind: CrashKind.appCrash,
      key: 'app|explorer.exe|ntdll.dll|0xc0000005',
      title: 'explorer Crashed',
      summary:
          'explorer closed unexpectedly after a memory access error. The error '
          'surfaced in ntdll.dll, a Windows file. This usually means the app '
          'itself, or something running inside it, caused it.',
      recommendation:
          'Update the app. If several different apps crash with memory errors, '
          'test the memory with Windows Memory Diagnostic and undo any '
          'overclock.',
      subject: 'explorer.exe',
      moduleName: 'ntdll.dll',
      modulePath: r'C:\Windows\SYSTEM32\ntdll.dll',
      moduleCompany: 'Microsoft Corporation',
      origin: FaultingModuleOrigin.windows,
      code: 0xC0000005,
      channel: 'Application',
      agos: const [Duration(days: 10, hours: 2), Duration(days: 24, hours: 6)],
    ),
  ];
  final cutoff = _ago(now, Duration(days: days));
  return CrashHistory(
    days: days,
    collectedUnixMs: now.millisecondsSinceEpoch,
    groups: [
      for (final g in groups)
        if (g.lastUnixMs >= cutoff) g,
    ],
    scannedEvents: 214,
  );
}

const _cpuModel = 'AMD Ryzen 7 7700X 8-Core Processor';
const _gpuModel = 'NVIDIA GeForce RTX 4070';
const _netAdapter = 'Intel(R) Ethernet Controller I225-V';

HealthStaticInfo sampleHealthInfo() => HealthStaticInfo(
      windowsEdition: 'Windows 11 Pro',
      windowsVersion: '24H2 (Build 26100.4351)',
      cpuModel: _cpuModel,
      gpuModel: _gpuModel,
      installedRamBytes: 32 * _gib,
      primaryStorageBytes: 931 * _gib,
      activeNetworkAdapter: _netAdapter,
      cpuBaseMhz: 4500,
      cpuSockets: 1,
      cpuCores: 8,
      cpuLogicalProcessors: 16,
      cpuVirtualizationEnabled: true,
      gpuDedicatedBytes: 12 * _gib,
      gpuSharedBytes: 16 * _gib,
      cpuArchitecture: 'x64',
      gpuVendor: 'NVIDIA',
      gpuDriverVersion: '32.0.15.6094',
      netManufacturer: 'Intel',
      netDescription: _netAdapter,
      netConnectionType: 'Ethernet',
      hasNetLinkSpeedBps: true,
      netLinkSpeedBps: 2500000000,
    );

/// One second of a calm desktop; [i] walks a smooth, repeatable curve.
HealthSample sampleHealthSample(DateTime now, int i, {int total = 60}) {
  final rng = Random(i * 7919 + 13);
  double wave(double base, double amp, double period, double noise) =>
      max(0, base + amp * sin(i / period) + (rng.nextDouble() - 0.5) * noise);
  final cpu = wave(11, 6, 5, 5);
  final gpu = wave(9, 5, 7, 4);
  const total32 = 32 * _gib;
  final used = (13.4 * _gib + wave(0, 0.25 * _gib, 9, 0.05 * _gib)).round();
  return HealthSample(
    unixMs: now.subtract(Duration(seconds: total - 1 - i)).millisecondsSinceEpoch,
    hasCpuPercent: true,
    cpuPercent: cpu,
    memoryUsedBytes: used,
    memoryTotalBytes: total32,
    memoryAvailableBytes: total32 - used,
    hasGpuPercent: true,
    gpuPercent: gpu,
    hasNetDownloadBps: true,
    netDownloadBps: wave(180000, 140000, 4, 90000),
    hasNetUploadBps: true,
    netUploadBps: wave(42000, 25000, 6, 20000),
    hasDiskReadBps: true,
    diskReadBps: wave(2.4e6, 2.0e6, 3, 1.5e6),
    hasDiskWriteBps: true,
    diskWriteBps: wave(1.1e6, 0.9e6, 4, 0.8e6),
    diskUsedBytes: 412 * _gib,
    diskTotalBytes: 931 * _gib,
    uptimeMs: const Duration(hours: 9, minutes: 2).inMilliseconds + i * 1000,
    hasCpuCurrentMhz: true,
    cpuCurrentMhz: 4700 + 300 * sin(i / 6),
    hasCpuTempC: true,
    cpuTempC: 52 + 4 * sin(i / 8),
    hasGpuTempC: true,
    gpuTempC: 41 + 2 * sin(i / 9),
    hasSsdTempC: true,
    ssdTempC: 38,
    ipv4: '192.168.1.24',
    gateway: '192.168.1.1',
    dns: '192.168.1.1',
    cpuCorePercent: [for (var c = 0; c < 16; c++) wave(9.0 + c % 5, 7, 4.0 + c, 8)],
    volumes: [
      HealthVolume(
        id: 'C:',
        mountPoint: r'C:\',
        label: 'Windows',
        fileSystem: 'NTFS',
        kind: HealthDriveKind.fixed,
        usedBytes: 412 * _gib,
        totalBytes: 931 * _gib,
        hasCapacity: true,
        includedInSummary: true,
      ),
      HealthVolume(
        id: 'D:',
        mountPoint: r'D:\',
        label: 'Games',
        fileSystem: 'NTFS',
        kind: HealthDriveKind.fixed,
        usedBytes: 1210 * _gib,
        totalBytes: 1863 * _gib,
        hasCapacity: true,
        includedInSummary: true,
      ),
    ],
    gpus: [
      HealthGpuAdapter(
        name: _gpuModel,
        vendor: 'NVIDIA',
        isPrimary: true,
        dedicatedTotalBytes: 12 * _gib,
        sharedTotalBytes: 16 * _gib,
        hasPercent: true,
        percent: gpu,
        hasDedicatedUsed: true,
        dedicatedUsedBytes: (1.9 * _gib).round(),
        hasSharedUsed: true,
        sharedUsedBytes: (0.3 * _gib).round(),
      ),
    ],
  );
}

/// Invented apps: file name, whether it has a window, number of processes and
/// the share each app has of what the PC uses (processor, memory, disk,
/// network, graphics card).
const _apps = <(String, bool, int, double, double, double, double, double)>[
  ('chrome.exe', true, 14, .24, .19, .10, .52, .16),
  ('Code.exe', true, 9, .15, .12, .07, .03, .07),
  ('Discord.exe', true, 6, .07, .05, .02, .16, .08),
  ('Spotify.exe', true, 5, .05, .04, .03, .14, .04),
  ('explorer.exe', true, 1, .04, .03, .05, 0, .03),
  ('Notepad.exe', true, 1, 0, .01, 0, 0, 0),
  ('steam.exe', false, 7, .05, .06, .30, .09, .03),
  ('OneDrive.exe', false, 1, .03, .02, .16, .05, 0),
  ('MsMpEng.exe', false, 1, .11, .04, .19, 0, 0),
  ('SearchIndexer.exe', false, 1, .02, .01, .05, 0, 0),
  ('PulseService.exe', false, 1, .01, .002, .003, 0, 0),
  ('dwm.exe', false, 1, .07, .02, 0, 0, .55),
  ('svchost.exe', false, 38, .12, .11, .02, .01, 0),
  ('lsass.exe', false, 1, .01, .003, 0, 0, 0),
];

const _firstAppPid = 1200;

/// PID of the first process of the sample app [name].
int samplePid(String name) {
  var pid = _firstAppPid;
  for (final (app, _, count, _, _, _, _, _) in _apps) {
    if (app == name) return pid;
    pid += count * 4;
  }
  throw ArgumentError.value(name, 'name', 'is not a sample app');
}

/// Processes of the sample apps that own a window.
Set<int> sampleWindowPids() => {
      for (final (app, hasWindow, _, _, _, _, _, _) in _apps)
        if (hasWindow) samplePid(app),
    };

/// The processes behind [sample]: their use adds up to at most what it says.
HealthProcessInventoryUpdate sampleProcesses(HealthSample sample, int i) {
  final disk = sample.diskReadBps + sample.diskWriteBps;
  final net = sample.netDownloadBps + sample.netUploadBps;
  final entries = <HealthProcessEntry>[];
  for (final (app, _, count, cpu, memory, io, traffic, gpu) in _apps) {
    for (var n = 0; n < count; n++) {
      // The first process of an app does half of its work.
      final part = count == 1 ? 1.0 : (n == 0 ? .5 : .5 / (count - 1));
      final sway = 1 + .15 * sin((i + n * 7) / 4);
      entries.add(
        HealthProcessEntry(
          pid: samplePid(app) + n * 4,
          name: app,
          // With a path, no icon is looked up by PID on the PC this runs on.
          path: 'C:\\Program Files\\Sample\\$app',
          hasCreateTime: true,
          createTimeUnixMs: sample.unixMs - i * 1000 - 3600000 - n * 1000,
          hasCpuPercent: true,
          cpuPercent: sample.cpuPercent * cpu * part * sway,
          hasMemoryBytes: true,
          memoryBytes: (sample.memoryUsedBytes * memory * part).round(),
          hasDiskBps: true,
          diskBps: disk * io * part * sway,
          hasNetBps: traffic > 0,
          netBps: net * traffic * part * sway,
          hasGpuPercent: gpu > 0,
          gpuPercent: sample.gpuPercent * gpu * part * sway,
          threadCount: 12 + n,
          handleCount: 340 + n * 11,
        ),
      );
    }
  }
  return HealthProcessInventoryUpdate(
    seq: i + 1,
    fullResync: i == 0,
    upserts: entries,
  );
}

InventoryDomainSnapshot sampleInventory(DateTime now, InventoryDomainId domain) {
  String day(int daysAgo) {
    final date = now.subtract(Duration(days: daysAgo));
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}${two(date.month)}${two(date.day)}';
  }

  final base = InventoryDomainSnapshot(
    domain: domain,
    status: InventoryStatus.available,
    generation: 3,
    generatedAtUnixMs: now.millisecondsSinceEpoch,
    cacheTtlMs: 60000,
  );
  switch (domain) {
    case InventoryDomainId.services:
      base.services.addAll([
        for (final (name, display, what, state, start, account) in _services)
          InventoryServiceEntry(
            id: name,
            displayName: display,
            description: what,
            state: state,
            startType: start,
            account: account,
            binaryPath: name == 'PulseService'
                ? r'"C:\Program Files\Pulse\service\PulseService.exe"'
                : r'C:\Windows\system32\svchost.exe -k netsvcs -p',
          ),
      ]);
    case InventoryDomainId.drivers:
      base.drivers.addAll([
        for (final (name, display, state, start, type) in _drivers)
          InventoryDriverEntry(
            id: name,
            displayName: display,
            state: state,
            startType: start,
            driverType: type,
            binaryPath: r'\SystemRoot\System32\drivers\' '${name.toLowerCase()}.sys',
          ),
      ]);
    case InventoryDomainId.software:
      base.software.addAll([
        for (final (name, maker, version, daysAgo) in _software)
          InventorySoftwareEntry(
            id: 'uninstall:x64:$name',
            displayName: name,
            publisher: maker,
            version: version,
            installDate: day(daysAgo),
            architecture: 'x64',
          ),
      ]);
    case InventoryDomainId.usb:
      base.usb.addAll([
        for (final (index, (name, maker, kind)) in _usbDevices.indexed)
          InventoryUsbEntry(
            id: 'USB\\VID_1000&PID_${1000 + index}\\$index',
            description: name,
            manufacturer: maker,
            className: kind,
            hardwareId: 'USB\\VID_1000&PID_${1000 + index}',
          ),
      ]);
    case InventoryDomainId.pci:
      base.pci.addAll([
        for (final (index, (name, maker, kind)) in _pciDevices.indexed)
          InventoryPciEntry(
            id: 'PCI\\VEN_1000&DEV_${1000 + index}\\$index',
            description: name,
            manufacturer: maker,
            className: kind,
            hardwareId: 'PCI\\VEN_1000&DEV_${1000 + index}',
            locationInfo: 'PCI bus ${index ~/ 4}, device ${index % 4}',
          ),
      ]);
    case InventoryDomainId.displays:
      base.displays.addAll([
        for (final (index, name) in ['Dell U2723QE', 'LG 27GP850'].indexed)
          InventoryPnPDeviceEntry(
            id: 'DISPLAY\\SAMPLE\\$index',
            description: name,
            manufacturer: '(Standard monitor types)',
            className: 'Monitor',
          ),
      ]);
    case InventoryDomainId.audio:
      base.audio.addAll([
        for (final (index, (name, maker)) in const [
          ('Realtek High Definition Audio', 'Realtek'),
          ('NVIDIA High Definition Audio', 'NVIDIA'),
          ('USB Audio Device', '(Generic USB Audio)'),
        ].indexed)
          InventoryPnPDeviceEntry(
            id: 'HDAUDIO\\SAMPLE\\$index',
            description: name,
            manufacturer: maker,
            className: 'MEDIA',
          ),
      ]);
    case InventoryDomainId.bluetooth:
      base.bluetooth.addAll([
        for (final (index, (name, maker)) in const [
          ('Intel Wireless Bluetooth', 'Intel'),
          ('Headset', 'Microsoft'),
          ('Gamepad', 'Microsoft'),
        ].indexed)
          InventoryPnPDeviceEntry(
            id: 'BTHENUM\\SAMPLE\\$index',
            description: name,
            manufacturer: maker,
            className: 'Bluetooth',
          ),
      ]);
    case InventoryDomainId.printers:
      base.printers.addAll([
        InventoryPrinterEntry(
          id: 'Office printer',
          driverName: 'Microsoft IPP Class Driver',
          portName: 'WSD-1',
          isDefault: true,
          isNetwork: true,
        ),
        InventoryPrinterEntry(
          id: 'Microsoft Print to PDF',
          driverName: 'Microsoft Print To PDF',
          portName: 'PORTPROMPT:',
        ),
      ]);
    case InventoryDomainId.battery:
      base.status = InventoryStatus.unsupported;
    case InventoryDomainId.motherboard:
      base.motherboard.add(InventoryMotherboardEntry(
        id: 'motherboard',
        manufacturer: 'Gigabyte Technology Co., Ltd.',
        product: 'B650M GAMING X AX',
        version: 'x.x',
        boardType: 'Motherboard',
      ));
    case InventoryDomainId.bios:
      base.bios.add(InventoryBiosEntry(
        id: 'bios',
        vendor: 'American Megatrends International, LLC.',
        version: 'F31',
        releaseDate: '08/12/2026',
        uefiCapable: true,
        hasUefiCapable: true,
      ));
    case InventoryDomainId.cpu:
      base.cpu.add(InventoryCpuEntry(
        id: 'CPU0',
        name: _cpuModel,
        manufacturer: 'AuthenticAMD',
        architecture: 'x64',
        sockets: 1,
        hasSockets: true,
        physicalCores: 8,
        hasPhysicalCores: true,
        logicalProcessors: 16,
        hasLogicalProcessors: true,
        baseClockMhz: 4500,
        hasBaseClockMhz: true,
        smtEnabled: true,
        hasSmtEnabled: true,
        virtualizationVendor: 'AMD-V',
      ));
    case InventoryDomainId.memoryModules:
      base.memoryModules.addAll([
        for (final slot in ['DIMM_A2', 'DIMM_B2'])
          InventoryMemoryModuleEntry(
            id: slot,
            bankLocator: slot,
            populated: true,
            manufacturer: 'Kingston',
            partNumber: 'KF560C36-16',
            memoryType: 'DDR5',
            formFactor: 'DIMM',
            sizeBytes: 16 * (1 << 30),
            hasSizeBytes: true,
            speedMts: 6000,
            hasSpeedMts: true,
            configuredSpeedMts: 6000,
            hasConfiguredSpeedMts: true,
          ),
      ]);
    case InventoryDomainId.storage:
      base.storage.addAll([
        for (final (index, (model, bus, size)) in const [
          ('Samsung SSD 990 PRO 1TB', 'NVMe', 1000204886016),
          ('Samsung SSD 870 EVO 2TB', 'SATA', 2000398934016),
        ].indexed)
          InventoryStorageEntry(
            id: 'disk$index',
            model: model,
            vendor: 'Samsung',
            busType: bus,
            mediaType: 'SSD',
            partitionStyle: 'GPT',
            sizeBytes: size,
            hasSizeBytes: true,
            physicalDriveNumber: index,
            hasPhysicalDriveNumber: true,
            trimSupported: true,
            hasTrimSupported: true,
          ),
      ]);
    case InventoryDomainId.networkAdapters:
      base.networkAdapters.addAll([
        InventoryNetworkAdapterEntry(
          id: '{sample-1}',
          friendlyName: 'Ethernet',
          description: 'Realtek Gaming 2.5GbE Family Controller',
          connectionType: 'Ethernet',
          operationalStatus: 'Up',
          linkSpeedBps: 2500000000,
          hasLinkSpeedBps: true,
          gatewayAddresses: ['192.0.2.1'],
          ipv4Addresses: ['192.0.2.14'],
        ),
        InventoryNetworkAdapterEntry(
          id: '{sample-2}',
          friendlyName: 'Wi-Fi',
          description: 'Intel Wi-Fi 6E AX210',
          connectionType: 'Wi-Fi',
          operationalStatus: 'Down',
        ),
      ]);
    case InventoryDomainId.unspecified:
      break;
  }
  return base;
}

const _localService = r'NT AUTHORITY\LocalService';
const _networkService = r'NT AUTHORITY\NetworkService';

const _services = [
  ('AudioSrv', 'Windows Audio', 'Plays sound for every app.', 'running', 'automatic', _localService),
  ('BITS', 'Background Intelligent Transfer Service', 'Downloads files while the network is idle.', 'running', 'manual', 'LocalSystem'),
  ('BthAvctpSvc', 'AVCTP service', 'Bluetooth audio and video control.', 'running', 'manual', _localService),
  ('CryptSvc', 'Cryptographic Services', 'Checks the signatures of Windows files.', 'running', 'automatic', _networkService),
  ('Dhcp', 'DHCP Client', 'Gets a network address for this PC.', 'running', 'automatic', _localService),
  ('Dnscache', 'DNS Client', 'Looks up and remembers internet names.', 'running', 'automatic', _networkService),
  ('EventLog', 'Windows Event Log', 'Stores the events that Pulse reads.', 'running', 'automatic', _localService),
  ('LanmanWorkstation', 'Workstation', 'Connects to shared folders on the network.', 'running', 'automatic', _networkService),
  ('mpssvc', 'Windows Defender Firewall', 'Filters network traffic.', 'running', 'automatic', _localService),
  ('PulseService', 'Pulse', 'Reads Windows event logs and system health for the Pulse app. Read-only.', 'running', 'automatic', _localService),
  ('Schedule', 'Task Scheduler', 'Starts tasks at set times.', 'running', 'automatic', 'LocalSystem'),
  ('Spooler', 'Print Spooler', 'Sends documents to printers.', 'running', 'automatic', 'LocalSystem'),
  ('W32Time', 'Windows Time', 'Keeps the clock right.', 'stopped', 'manual', _localService),
  ('WinDefend', 'Microsoft Defender Antivirus Service', 'Protects against malware.', 'running', 'automatic', 'LocalSystem'),
  ('wuauserv', 'Windows Update', 'Finds and installs updates.', 'running', 'manual', 'LocalSystem'),
  ('Fax', 'Fax', 'Sends and receives faxes.', 'stopped', 'manual', _networkService),
  ('RemoteRegistry', 'Remote Registry', 'Lets other PCs change the registry.', 'stopped', 'disabled', _localService),
];

const _drivers = [
  ('nvlddmkm', 'NVIDIA GeForce graphics driver', 'running', 'manual', 'kernel'),
  ('stornvme', 'Microsoft Standard NVM Express Driver', 'running', 'boot', 'kernel'),
  ('Tcpip', 'TCP/IP Protocol Driver', 'running', 'boot', 'kernel'),
  ('Ntfs', 'NTFS', 'running', 'manual', 'file_system'),
  ('cdrom', 'CD-ROM Driver', 'stopped', 'system', 'kernel'),
];

const _software = [
  ('Blender', 'Blender Foundation', '4.4.0', 5),
  ('Discord', 'Discord Inc.', '1.0.9175', 21),
  ('Google Chrome', 'Google LLC', '143.0.7499', 12),
  ('Adobe Photoshop 2026', 'Adobe Inc.', '27.1.0', 74),
  ('Pulse Diagnostics', 'Pulse', '1.7.0', 2),
  ('Steam', 'Valve Corporation', '2.10.91', 210),
  ('Visual Studio Code', 'Microsoft Corporation', '1.107.0', 34),
];

const _usbDevices = [
  ('USB Input Device', '(Standard system devices)', 'HIDClass'),
  ('USB Input Device', '(Standard system devices)', 'HIDClass'),
  ('Logitech BRIO', 'Logitech', 'Camera'),
  ('USB Audio Device', '(Generic USB Audio)', 'MEDIA'),
  ('Intel Wireless Bluetooth', 'Intel', 'Bluetooth'),
  ('USB Composite Device', '(Standard USB Host Controller)', 'USB'),
  ('USB Composite Device', '(Standard USB Host Controller)', 'USB'),
  ('Generic USB Hub', '(Standard USB HUBs)', 'USB'),
  ('USB Root Hub (USB 3.0)', '(Standard USB HUBs)', 'USB'),
];

const _pciDevices = [
  ('NVIDIA GeForce RTX 4070', 'NVIDIA', 'Display'),
  ('NVIDIA High Definition Audio', 'NVIDIA', 'MEDIA'),
  ('Realtek Gaming 2.5GbE Family Controller', 'Realtek', 'Net'),
  ('Intel Wi-Fi 6E AX210', 'Intel', 'Net'),
  ('Standard NVM Express Controller', 'Microsoft', 'SCSIAdapter'),
  ('Standard SATA AHCI Controller', 'Microsoft', 'HDC'),
  ('AMD USB 3.1 eXtensible Host Controller', 'AMD', 'USB'),
  ('PCI Express Root Port', 'AMD', 'System'),
  ('PCI standard host CPU bridge', 'AMD', 'System'),
  ('PCI standard ISA bridge', 'AMD', 'System'),
  ('AMD PSP 11.0 Device', 'AMD', 'SecurityDevices'),
];

DiagnosticsSnapshot sampleDiagnostics(DateTime now, String version) {
  final start = now.subtract(const Duration(hours: 9, minutes: 1));
  return DiagnosticsSnapshot(
    serviceVersion: version,
    protocolVersion: 1,
    serviceStartUnixMs: start.millisecondsSinceEpoch,
    serviceUptimeMs: now.difference(start).inMilliseconds,
    runMode: 'Windows Service',
    ipcListening: true,
    liveSubscribed: true,
    liveChannel: 'System',
    liveEventsPushed: 37,
    lastLiveEventUnixMs: _ago(now, const Duration(minutes: 3)),
    lastLiveEventTitle: 'Windows Update Installed Successfully',
    liveQueueCapacity: 1024,
    ipcMessagesReceived: 1843,
    ipcMessagesSent: 1851,
    connectedClients: 1,
    servicePid: 4316,
    hasCpuPercent: true,
    cpuPercent: 0.2,
    workingSetBytes: 21 * 1024 * 1024,
    threadCount: 14,
    handleCount: 312,
    windowsEdition: 'Windows 11 Pro',
    windowsVersion: '24H2 (Build 26100.4351)',
    executablePath: r'C:\Program Files\Pulse\service\PulseService.exe',
    buildVersion: version,
    installPath: r'C:\Program Files\Pulse\service\PulseService.exe',
    hasPathsMatch: true,
    pathsMatch: true,
    scmState: 'Running',
    scmStartupType: 'Automatic',
    healthMonitoringActive: true,
    healthSampleRateHz: 1,
  );
}

/// One event log for every state the list of logs can show.
List<EventLogChannelInfo> sampleEventLogs() {
  EventLogChannelInfo log(
    String path, {
    EventLogChannelType type = EventLogChannelType.operational,
    EventLogChannelAccess access = EventLogChannelAccess.readable,
    bool enabled = true,
    int records = 0,
    bool builtIn = false,
    bool tracked = false,
  }) =>
      EventLogChannelInfo(
        path: path,
        type: type,
        enabled: enabled,
        access: access,
        recordCount: records,
        hasRecordCount: access == EventLogChannelAccess.readable,
        builtIn: builtIn,
        tracked: tracked,
      );
  const windows = 'Microsoft-Windows';
  return [
    log(
      'Application',
      type: EventLogChannelType.admin,
      records: 14210,
      builtIn: true,
    ),
    log('$windows-DNS-Client/Operational', enabled: false),
    log(
      '$windows-LSA/Operational',
      access: EventLogChannelAccess.denied,
    ),
    log('$windows-PrintService/Admin', type: EventLogChannelType.admin),
    log('$windows-Shell-Core/Operational', access: EventLogChannelAccess.error),
    log('$windows-TaskScheduler/Operational', records: 8123, tracked: true),
    log(
      '$windows-WLAN-AutoConfig/Operational',
      access: EventLogChannelAccess.notFound,
    ),
    log(
      'System',
      type: EventLogChannelType.admin,
      records: 21087,
      builtIn: true,
    ),
  ];
}

const sampleAssistantQuestions = {
  'en': 'What crashed on this PC this month?',
  'tr': 'Bu ay bu bilgisayarda neler çöktü?',
  'fr': "Qu'est-ce qui a planté sur ce PC ce mois-ci\u00A0?",
};

/// What a local model answers from the crash_history tool result above.
const sampleAssistantAnswers = {
  'en': """**Discord crashed 5 times**, each time in the same file of the NVIDIA graphics driver. The last one was 42 minutes ago.

There was also **one blue screen** 4 days ago, because a driver or device took too long to respond. Photoshop stopped responding twice, Windows Explorer crashed twice, and the PC lost power twice.

Start with the graphics driver: update or reinstall it from NVIDIA's website. If the blue screen comes back, update the chipset and storage drivers too.""",
  'tr': """**Discord 5 kez çöktü**, her seferinde NVIDIA ekran kartı sürücüsünün aynı dosyasında. Sonuncusu 42 dakika önceydi.

4 gün önce **bir mavi ekran** da oldu, çünkü bir sürücü veya aygıt çok geç yanıt verdi. Photoshop iki kez yanıt vermedi, Windows Gezgini iki kez çöktü ve bilgisayarın gücü iki kez kesildi.

Ekran kartı sürücüsüyle başlayın: NVIDIA'nın sitesinden güncelleyin veya yeniden kurun. Mavi ekran yinelenirse yonga seti ve depolama sürücülerini de güncelleyin.""",
  'fr': """**Discord a planté 5 fois**, toujours dans le même fichier du pilote graphique NVIDIA. La dernière fois, c'était il y a 42 minutes.

Il y a aussi eu **un écran bleu** il y a 4 jours, car un pilote ou un périphérique a mis trop de temps à répondre. Photoshop a cessé de répondre deux fois, l'Explorateur Windows a planté deux fois et le PC s'est éteint brusquement deux fois.

Commencez par le pilote graphique\u00A0: mettez-le à jour ou réinstallez-le depuis le site de NVIDIA. Si l'écran bleu revient, mettez aussi à jour les pilotes du chipset et de stockage.""",
};
