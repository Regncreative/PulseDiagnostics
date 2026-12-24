import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/hardware_words.dart';
import '../../l10n/l10n.dart';
import '../../l10n/numbers.dart';
import '../../presentation/health/health_view_models.dart'
    show formatBytesBinary;
import 'inventory_words.dart';

/// Everything Windows says about one thing of the inventory, as names with
/// their values. Shared by the Inventory page and the reports, so that they
/// never disagree. What Windows does not say is left out.
typedef InventoryFacts = List<(String name, String value)>;

InventoryFacts serviceFacts(
  PulseLocalizations texts,
  InventoryServiceEntry e,
) => _known([
      (texts.factNameInWindows, e.id),
      (texts.factState, serviceState(texts, e.state)),
      (texts.factStarts, serviceStart(texts, e.startType)),
      (texts.factAccount, e.account),
      (texts.factFile, e.binaryPath),
    ]);

InventoryFacts driverFacts(
  PulseLocalizations texts,
  InventoryDriverEntry e,
) => _known([
      (texts.factNameInWindows, e.id),
      (texts.factState, serviceState(texts, e.state)),
      (texts.factStarts, serviceStart(texts, e.startType)),
      (texts.factKind, driverKind(texts, e.driverType)),
      (texts.factFile, e.binaryPath),
    ]);

InventoryFacts softwareFacts(
  PulseLocalizations texts,
  InventorySoftwareEntry e,
) => _known([
      (texts.factVersion, e.version),
      (texts.factPublisher, e.publisher),
      (texts.factInstalled, installDateText(texts, e.installDate)),
      (texts.factFolder, e.installLocation),
      if (e.hasEstimatedSize)
        (texts.factSize, formatBytesBinary(texts, e.estimatedSizeBytes)),
      (texts.factBuiltFor, architectureWords(texts, e.architecture)),
      if (e.systemComponent) (texts.factHidden, texts.valueYes),
      (texts.factRegistryName, e.id),
    ]);

InventoryFacts usbFacts(
  PulseLocalizations texts,
  InventoryUsbEntry e,
) => _deviceFacts(
      texts,
      manufacturer: e.manufacturer,
      className: e.className,
      driver: e.service,
      problemCode: e.hasProblemCode ? e.problemCode : null,
      hardwareId: e.hardwareId,
      instanceId: e.id,
      classGuid: e.classGuid,
    );

InventoryFacts pciFacts(
  PulseLocalizations texts,
  InventoryPciEntry e,
) => _deviceFacts(
      texts,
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
InventoryFacts pnpDeviceFacts(
  PulseLocalizations texts,
  InventoryPnPDeviceEntry e,
) => _deviceFacts(
      texts,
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

InventoryFacts _deviceFacts(
  PulseLocalizations texts, {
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
      (texts.factMadeBy, manufacturer),
      (texts.factKind, className),
      (texts.factDriver, driver),
      (texts.factGraphicsCard, graphicsCard),
      (texts.factPlace, location),
      if (problemCode != null) (texts.factProblemCode, '$problemCode'),
      (texts.factHardwareId, hardwareId),
      (texts.factNameInWindows, instanceId),
      (texts.factClassId, classGuid),
    ]);

InventoryFacts printerFacts(
  PulseLocalizations texts,
  InventoryPrinterEntry e,
) => _known([
      (texts.factDriver, e.driverName),
      (texts.factPort, e.portName),
      (texts.factPlace, e.location),
      (texts.factComment, e.comment),
      (texts.factDefaultPrinter, _yesNo(texts, e.isDefault)),
      (texts.factShared, _yesNo(texts, e.isShared)),
      (texts.factOnNetwork, _yesNo(texts, e.isNetwork)),
    ]);

InventoryFacts batteryFacts(
  PulseLocalizations texts,
  InventoryBatteryEntry e,
) => _known([
      (texts.factMadeBy, e.manufacturer),
      (texts.factChemistry, e.chemistry),
      if (e.hasCapacityPercent)
        (texts.factCharge, texts.asPercent(e.capacityPercent)),
      (texts.factPower, batteryPower(texts, e.powerState)),
      if (e.hasFullChargedCapacity)
        (
          texts.factHoldsWhenFull,
          _milliwattHours(texts, e.fullChargedCapacityMwh),
        ),
      if (e.hasDesignCapacity)
        (texts.factHeldWhenNew, _milliwattHours(texts, e.designCapacityMwh)),
      if (e.hasCycleCount) (texts.factChargeCycles, '${e.cycleCount}'),
      (texts.factNameInWindows, e.id),
    ]);

InventoryFacts motherboardFacts(
  PulseLocalizations texts,
  InventoryMotherboardEntry e,
) => _known([
      (texts.factMadeBy, e.manufacturer),
      (texts.factModel, e.product),
      (texts.factVersion, e.version),
      (texts.factKind, texts.hardwareWord(e.boardType)),
      (texts.factSerialNumber, e.serialNumber),
      (texts.factAssetTag, e.assetTag),
      (texts.factPlace, e.locationInChassis),
    ]);

InventoryFacts biosFacts(
  PulseLocalizations texts,
  InventoryBiosEntry e,
) => _known([
      (texts.factMadeBy, e.vendor),
      (texts.factVersion, e.version),
      (texts.factReleased, biosDateText(texts, e.releaseDate)),
      if (e.hasMajorRelease && e.hasMinorRelease)
        (texts.factReleaseNumber, '${e.majorRelease}.${e.minorRelease}'),
      if (e.hasRomSizeBytes)
        (
          texts.factMemoryChip,
          formatBytesBinary(texts, e.romSizeBytes, fractionDigits: 0),
        ),
      if (e.hasUefiCapable) ('UEFI', _yesNo(texts, e.uefiCapable)),
    ]);

InventoryFacts cpuFacts(
  PulseLocalizations texts,
  InventoryCpuEntry e,
) => _known([
      (texts.factName, e.name),
      (texts.factMadeBy, processorMaker(e.manufacturer)),
      if (e.hasPhysicalCores) (texts.factCores, '${e.physicalCores}'),
      if (e.hasLogicalProcessors) (texts.factThreads, '${e.logicalProcessors}'),
      if (e.hasBaseClockMhz)
        (texts.factBaseSpeed, gigahertz(texts, e.baseClockMhz)),
      if (e.hasSockets) (texts.factSockets, '${e.sockets}'),
      if (e.hasNumaNodes) (texts.factNumaNodes, '${e.numaNodes}'),
      if (e.hasL1CacheBytes)
        (
          texts.factCache('L1'),
          formatBytesBinary(texts, e.l1CacheBytes, fractionDigits: 0),
        ),
      if (e.hasL2CacheBytes)
        (
          texts.factCache('L2'),
          formatBytesBinary(texts, e.l2CacheBytes, fractionDigits: 0),
        ),
      if (e.hasL3CacheBytes)
        (
          texts.factCache('L3'),
          formatBytesBinary(texts, e.l3CacheBytes, fractionDigits: 0),
        ),
      (texts.factArchitecture, e.architecture),
      (texts.factInstructionSets, e.instructionSet),
      if (e.hasSmtEnabled)
        (texts.factTwoThreads, _yesNo(texts, e.smtEnabled)),
      (texts.factVirtualization, texts.hardwareWord(e.virtualizationVendor)),
    ]);

InventoryFacts memoryModuleFacts(
  PulseLocalizations texts,
  InventoryMemoryModuleEntry e,
) => _known([
      (texts.factInUse, _yesNo(texts, e.populated)),
      if (e.hasSizeBytes) (texts.factSize, memorySize(texts, e.sizeBytes)),
      (texts.factKind, texts.hardwareWord(e.memoryType)),
      (texts.factForm, texts.hardwareWord(e.formFactor)),
      (texts.factMadeBy, e.manufacturer),
      (texts.factPartNumber, e.partNumber),
      (texts.factSerialNumber, e.serialNumber),
      if (e.hasSpeedMts) (texts.factRatedSpeed, megatransfers(e.speedMts)),
      if (e.hasConfiguredSpeedMts)
        (texts.factSpeedInUse, megatransfers(e.configuredSpeedMts)),
      if (e.hasConfiguredVoltageMv)
        (
          texts.factVoltage,
          '${texts.decimal(e.configuredVoltageMv / 1000, 2)} V',
        ),
      if (e.hasIsEcc) (texts.factErrorCorrection, _yesNo(texts, e.isEcc)),
      if (e.hasTotalWidthBits)
        (texts.factTotalWidth, texts.factBits(e.totalWidthBits)),
      if (e.hasDataWidthBits)
        (texts.factDataWidth, texts.factBits(e.dataWidthBits)),
    ]);

InventoryFacts storageFacts(
  PulseLocalizations texts,
  InventoryStorageEntry e,
) => _known([
      (texts.factModel, e.model),
      (texts.factMadeBy, e.vendor.isNotEmpty ? e.vendor : e.manufacturer),
      (texts.factKind, driveKind(texts, e)),
      if (e.hasSizeBytes)
        // The size on the box, and the one Windows shows.
        (
          texts.factSize,
          '${driveSize(texts, e.sizeBytes)}, '
              '${formatBytesBinary(texts, e.sizeBytes)}',
        ),
      (texts.factConnectedBy, texts.hardwareWord(e.busType)),
      (texts.factPartitionTable, texts.hardwareWord(e.partitionStyle)),
      if (e.hasSectorSizeBytes)
        (texts.factSectorSize, '${e.sectorSizeBytes} B'),
      (texts.factFirmware, e.firmwareRevision),
      if (e.hasIsRemovable) (texts.factRemovable, _yesNo(texts, e.isRemovable)),
      if (e.hasTrimSupported) ('TRIM', _yesNo(texts, e.trimSupported)),
      (texts.factSerialNumber, e.serialNumber),
      if (e.hasPhysicalDriveNumber)
        (texts.factDriveNumber, '${e.physicalDriveNumber}'),
      (texts.factNameInWindows, e.id),
    ]);

InventoryFacts networkAdapterFacts(
  PulseLocalizations texts,
  InventoryNetworkAdapterEntry e,
) => _known([
      (texts.factAdapter, e.description),
      (texts.factConnectedBy, texts.hardwareWord(e.connectionType)),
      (texts.factState, adapterState(texts, e)),
      if (e.hasLinkSpeedBps && e.linkSpeedBps > 0)
        (texts.factSpeed, linkSpeed(texts, e.linkSpeedBps)),
      (texts.factAddress('IPv4'), e.ipv4Addresses.join('\n')),
      (texts.factAddress('IPv6'), e.ipv6Addresses.join('\n')),
      (texts.factRouter, e.gatewayAddresses.join('\n')),
      (texts.factDnsServers, e.dnsAddresses.join('\n')),
      if (e.hasDhcpEnabled) (texts.factDhcp, _yesNo(texts, e.dhcpEnabled)),
      (texts.factAddress('MAC'), e.macAddress),
      if (e.hasMtu) ('MTU', '${e.mtu}'),
      (texts.factDriverBy, e.driverProvider),
      (texts.factDriverVersion, e.driverVersion),
      (texts.factDriverDate, e.driverDate),
      if (e.hasIfIndex) (texts.factInterfaceNumber, '${e.ifIndex}'),
    ]);

InventoryFacts _known(InventoryFacts facts) => [
      for (final (name, value) in facts)
        if (value.trim().isNotEmpty) (name, value.trim()),
    ];

String _yesNo(PulseLocalizations texts, bool value) =>
    value ? texts.valueYes : texts.valueNo;

String _milliwattHours(PulseLocalizations texts, int mwh) =>
    '${texts.decimal(mwh / 1000, 1)} Wh'; // Not translated: a unit
