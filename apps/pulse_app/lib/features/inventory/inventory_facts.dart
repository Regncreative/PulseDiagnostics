import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/l10n.dart';
import '../../presentation/health/health_view_models.dart'
    show formatBytesBinary;
import 'inventory_words.dart';

/// Everything Windows says about one thing of the inventory, as names with
/// their values. Shared by the Inventory page and the reports, so that they
/// never disagree. What Windows does not say is left out.
typedef InventoryFacts = List<(String name, String value)>;

InventoryFacts serviceFacts(InventoryServiceEntry e) => _known([
      ('Name in Windows', e.id),
      ('State', serviceState(e.state)),
      ('Starts', serviceStart(e.startType)),
      ('Account', e.account),
      ('File', e.binaryPath),
    ]);

InventoryFacts driverFacts(InventoryDriverEntry e) => _known([
      ('Name in Windows', e.id),
      ('State', serviceState(e.state)),
      ('Starts', serviceStart(e.startType)),
      ('Kind', driverKind(e.driverType)),
      ('File', e.binaryPath),
    ]);

InventoryFacts softwareFacts(InventorySoftwareEntry e) => _known([
      ('Version', e.version),
      ('Made by', e.publisher),
      ('Installed', installDateText(e.installDate)),
      ('Folder', e.installLocation),
      if (e.hasEstimatedSize) ('Size', formatBytesBinary(englishTexts, e.estimatedSizeBytes)),
      ('Built for', architectureWords(e.architecture)),
      if (e.systemComponent) ('Hidden in Windows Settings', 'Yes'),
      ('Name in the registry', e.id),
    ]);

InventoryFacts usbFacts(InventoryUsbEntry e) => _deviceFacts(
      manufacturer: e.manufacturer,
      className: e.className,
      driver: e.service,
      problemCode: e.hasProblemCode ? e.problemCode : null,
      hardwareId: e.hardwareId,
      instanceId: e.id,
      classGuid: e.classGuid,
    );

InventoryFacts pciFacts(InventoryPciEntry e) => _deviceFacts(
      manufacturer: e.manufacturer,
      className: e.className,
      driver: e.service,
      location: e.locationInfo,
      problemCode: e.hasProblemCode ? e.problemCode : null,
      hardwareId: e.hardwareId,
      instanceId: e.id,
      classGuid: e.classGuid,
    );

/// Displays, audio and Bluetooth devices.
InventoryFacts pnpDeviceFacts(InventoryPnPDeviceEntry e) => _deviceFacts(
      manufacturer: e.manufacturer,
      className: e.className,
      driver: e.service,
      graphicsCard: e.adapterName,
      location: e.locationInfo,
      problemCode: e.hasProblemCode ? e.problemCode : null,
      hardwareId: e.hardwareId,
      instanceId: e.id,
      classGuid: e.classGuid,
    );

InventoryFacts _deviceFacts({
  required String manufacturer,
  required String className,
  required String driver,
  required int? problemCode,
  required String hardwareId,
  required String instanceId,
  required String classGuid,
  String graphicsCard = '',
  String location = '',
}) =>
    _known([
      ('Made by', manufacturer),
      ('Kind', className),
      ('Driver', driver),
      ('Graphics card', graphicsCard),
      ('Place', location),
      if (problemCode != null) ('Problem code', '$problemCode'),
      ('Hardware ID', hardwareId),
      ('Name in Windows', instanceId),
      ('Class ID', classGuid),
    ]);

InventoryFacts printerFacts(InventoryPrinterEntry e) => _known([
      ('Driver', e.driverName),
      ('Port', e.portName),
      ('Place', e.location),
      ('Comment', e.comment),
      ('Default printer', _yesNo(e.isDefault)),
      ('Shared', _yesNo(e.isShared)),
      ('On the network', _yesNo(e.isNetwork)),
    ]);

InventoryFacts batteryFacts(InventoryBatteryEntry e) => _known([
      ('Made by', e.manufacturer),
      ('Chemistry', e.chemistry),
      if (e.hasCapacityPercent) ('Charge', '${e.capacityPercent}%'),
      ('Power', batteryPower(e.powerState)),
      if (e.hasFullChargedCapacity)
        ('Holds when full', _milliwattHours(e.fullChargedCapacityMwh)),
      if (e.hasDesignCapacity)
        ('Held when new', _milliwattHours(e.designCapacityMwh)),
      if (e.hasCycleCount) ('Charge cycles', '${e.cycleCount}'),
      ('Name in Windows', e.id),
    ]);

InventoryFacts motherboardFacts(InventoryMotherboardEntry e) => _known([
      ('Made by', e.manufacturer),
      ('Model', e.product),
      ('Version', e.version),
      ('Kind', e.boardType),
      ('Serial number', e.serialNumber),
      ('Asset tag', e.assetTag),
      ('Place', e.locationInChassis),
    ]);

InventoryFacts biosFacts(InventoryBiosEntry e) => _known([
      ('Made by', e.vendor),
      ('Version', e.version),
      ('Released', biosDateText(e.releaseDate)),
      if (e.hasMajorRelease && e.hasMinorRelease)
        ('Release number', '${e.majorRelease}.${e.minorRelease}'),
      if (e.hasRomSizeBytes)
        ('Memory chip', formatBytesBinary(englishTexts, e.romSizeBytes, fractionDigits: 0)),
      if (e.hasUefiCapable) ('UEFI', _yesNo(e.uefiCapable)),
    ]);

InventoryFacts cpuFacts(InventoryCpuEntry e) => _known([
      ('Name', e.name),
      ('Made by', processorMaker(e.manufacturer)),
      if (e.hasPhysicalCores) ('Cores', '${e.physicalCores}'),
      if (e.hasLogicalProcessors) ('Threads', '${e.logicalProcessors}'),
      if (e.hasBaseClockMhz) ('Base speed', gigahertz(e.baseClockMhz)),
      if (e.hasSockets) ('Sockets', '${e.sockets}'),
      if (e.hasNumaNodes) ('NUMA nodes', '${e.numaNodes}'),
      if (e.hasL1CacheBytes)
        ('L1 cache', formatBytesBinary(englishTexts, e.l1CacheBytes, fractionDigits: 0)),
      if (e.hasL2CacheBytes)
        ('L2 cache', formatBytesBinary(englishTexts, e.l2CacheBytes, fractionDigits: 0)),
      if (e.hasL3CacheBytes)
        ('L3 cache', formatBytesBinary(englishTexts, e.l3CacheBytes, fractionDigits: 0)),
      ('Architecture', e.architecture),
      ('Instruction sets', e.instructionSet),
      if (e.hasSmtEnabled)
        ('Two threads per core', _yesNo(e.smtEnabled)),
      ('Virtualization', e.virtualizationVendor),
    ]);

InventoryFacts memoryModuleFacts(InventoryMemoryModuleEntry e) => _known([
      ('In use', _yesNo(e.populated)),
      if (e.hasSizeBytes) ('Size', memorySize(e.sizeBytes)),
      ('Kind', e.memoryType),
      ('Form', e.formFactor),
      ('Made by', e.manufacturer),
      ('Part number', e.partNumber),
      ('Serial number', e.serialNumber),
      if (e.hasSpeedMts) ('Rated speed', '${e.speedMts} MT/s'),
      if (e.hasConfiguredSpeedMts)
        ('Speed in use', '${e.configuredSpeedMts} MT/s'),
      if (e.hasConfiguredVoltageMv)
        (
          'Voltage',
          '${(e.configuredVoltageMv / 1000).toStringAsFixed(2)} V',
        ),
      if (e.hasIsEcc) ('Error correction', _yesNo(e.isEcc)),
      if (e.hasTotalWidthBits) ('Total width', '${e.totalWidthBits} bits'),
      if (e.hasDataWidthBits) ('Data width', '${e.dataWidthBits} bits'),
    ]);

InventoryFacts storageFacts(InventoryStorageEntry e) => _known([
      ('Model', e.model),
      ('Made by', e.vendor.isNotEmpty ? e.vendor : e.manufacturer),
      ('Kind', driveKind(e)),
      if (e.hasSizeBytes)
        // The size on the box, and the one Windows shows.
        ('Size', '${driveSize(e.sizeBytes)}, ${formatBytesBinary(englishTexts, e.sizeBytes)}'),
      ('Connected by', e.busType),
      ('Partition table', e.partitionStyle),
      if (e.hasSectorSizeBytes) ('Sector size', '${e.sectorSizeBytes} B'),
      ('Firmware', e.firmwareRevision),
      if (e.hasIsRemovable) ('Removable', _yesNo(e.isRemovable)),
      if (e.hasTrimSupported) ('TRIM', _yesNo(e.trimSupported)),
      ('Serial number', e.serialNumber),
      if (e.hasPhysicalDriveNumber)
        ('Drive number', '${e.physicalDriveNumber}'),
      ('Name in Windows', e.id),
    ]);

InventoryFacts networkAdapterFacts(InventoryNetworkAdapterEntry e) => _known([
      ('Adapter', e.description),
      ('Connected by', e.connectionType),
      ('State', adapterState(e)),
      if (e.hasLinkSpeedBps && e.linkSpeedBps > 0)
        ('Speed', linkSpeed(e.linkSpeedBps)),
      ('IPv4 address', e.ipv4Addresses.join('\n')),
      ('IPv6 address', e.ipv6Addresses.join('\n')),
      ('Router', e.gatewayAddresses.join('\n')),
      ('DNS servers', e.dnsAddresses.join('\n')),
      if (e.hasDhcpEnabled) ('Address from DHCP', _yesNo(e.dhcpEnabled)),
      ('MAC address', e.macAddress),
      if (e.hasMtu) ('MTU', '${e.mtu}'),
      ('Driver by', e.driverProvider),
      ('Driver version', e.driverVersion),
      ('Driver date', e.driverDate),
      if (e.hasIfIndex) ('Interface number', '${e.ifIndex}'),
    ]);

InventoryFacts _known(InventoryFacts facts) => [
      for (final (name, value) in facts)
        if (value.trim().isNotEmpty) (name, value.trim()),
    ];

String _yesNo(bool value) => value ? 'Yes' : 'No';

String _milliwattHours(int mwh) => '${(mwh / 1000).toStringAsFixed(1)} Wh';
