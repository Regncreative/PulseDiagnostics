import 'package:pulse_protocol/pulse_wire.dart';

/// A part of the inventory as it was read, for exports. A value that Windows
/// did not report is null.
typedef InventoryRecords = ({List<String> columns, List<List<Object?>> rows});

/// The name of [domain] in exported files.
String inventoryRecordsName(InventoryDomainId domain) => switch (domain) {
      InventoryDomainId.memoryModules => 'memory_modules',
      InventoryDomainId.networkAdapters => 'network_adapters',
      _ => domain.name,
    };

/// The names of the columns are kept between versions of Pulse.
InventoryRecords inventoryRecords(InventoryDomainSnapshot snapshot) =>
    switch (snapshot.domain) {
      InventoryDomainId.services => (
          columns: const [
            'id',
            'display_name',
            'state',
            'start_type',
            'account',
            'binary_path',
            'description',
          ],
          rows: [
            for (final e in snapshot.services)
              [
                e.id,
                e.displayName,
                e.state,
                e.startType,
                e.account,
                e.binaryPath,
                e.description,
              ],
          ],
        ),
      InventoryDomainId.drivers => (
          columns: const [
            'id',
            'display_name',
            'state',
            'start_type',
            'driver_type',
            'binary_path',
            'description',
          ],
          rows: [
            for (final e in snapshot.drivers)
              [
                e.id,
                e.displayName,
                e.state,
                e.startType,
                e.driverType,
                e.binaryPath,
                e.description,
              ],
          ],
        ),
      InventoryDomainId.software => (
          columns: const [
            'id',
            'display_name',
            'version',
            'publisher',
            'install_date',
            'architecture',
            'system_component',
            'estimated_size_bytes',
            'install_location',
          ],
          rows: [
            for (final e in snapshot.software)
              [
                e.id,
                e.displayName,
                e.version,
                e.publisher,
                e.installDate,
                e.architecture,
                e.systemComponent,
                e.hasEstimatedSize ? e.estimatedSizeBytes : null,
                e.installLocation,
              ],
          ],
        ),
      InventoryDomainId.usb => (
          columns: const [
            'id',
            'description',
            'hardware_id',
            'manufacturer',
            'service',
            'class_name',
            'class_guid',
            'problem_code',
          ],
          rows: [
            for (final e in snapshot.usb)
              [
                e.id,
                e.description,
                e.hardwareId,
                e.manufacturer,
                e.service,
                e.className,
                e.classGuid,
                e.hasProblemCode ? e.problemCode : null,
              ],
          ],
        ),
      InventoryDomainId.pci => (
          columns: _locatedDeviceColumns,
          rows: [
            for (final e in snapshot.pci)
              [
                e.id,
                e.description,
                e.hardwareId,
                e.manufacturer,
                e.service,
                e.className,
                e.classGuid,
                e.locationInfo,
                e.hasProblemCode ? e.problemCode : null,
              ],
          ],
        ),
      InventoryDomainId.displays => _pnpDevices(snapshot.displays),
      InventoryDomainId.audio => _pnpDevices(snapshot.audio),
      InventoryDomainId.bluetooth => _pnpDevices(snapshot.bluetooth),
      InventoryDomainId.printers => (
          columns: const [
            'id',
            'driver_name',
            'port_name',
            'location',
            'comment',
            'is_default',
            'is_shared',
            'is_network',
          ],
          rows: [
            for (final e in snapshot.printers)
              [
                e.id,
                e.driverName,
                e.portName,
                e.location,
                e.comment,
                e.isDefault,
                e.isShared,
                e.isNetwork,
              ],
          ],
        ),
      InventoryDomainId.battery => (
          columns: const [
            'id',
            'description',
            'manufacturer',
            'chemistry',
            'design_capacity_mwh',
            'full_charged_capacity_mwh',
            'cycle_count',
            'capacity_percent',
            'power_state',
          ],
          rows: [
            for (final e in snapshot.batteries)
              [
                e.id,
                e.description,
                e.manufacturer,
                e.chemistry,
                e.hasDesignCapacity ? e.designCapacityMwh : null,
                e.hasFullChargedCapacity ? e.fullChargedCapacityMwh : null,
                e.hasCycleCount ? e.cycleCount : null,
                e.hasCapacityPercent ? e.capacityPercent : null,
                e.powerState,
              ],
          ],
        ),
      InventoryDomainId.motherboard => (
          columns: const [
            'id',
            'manufacturer',
            'product',
            'version',
            'serial_number',
            'asset_tag',
            'location_in_chassis',
            'board_type',
          ],
          rows: [
            for (final e in snapshot.motherboard)
              [
                e.id,
                e.manufacturer,
                e.product,
                e.version,
                e.serialNumber,
                e.assetTag,
                e.locationInChassis,
                e.boardType,
              ],
          ],
        ),
      InventoryDomainId.bios => (
          columns: const [
            'id',
            'vendor',
            'version',
            'release_date',
            'major_release',
            'minor_release',
            'rom_size_bytes',
            'uefi_capable',
          ],
          rows: [
            for (final e in snapshot.bios)
              [
                e.id,
                e.vendor,
                e.version,
                e.releaseDate,
                e.hasMajorRelease ? e.majorRelease : null,
                e.hasMinorRelease ? e.minorRelease : null,
                e.hasRomSizeBytes ? e.romSizeBytes : null,
                e.hasUefiCapable ? e.uefiCapable : null,
              ],
          ],
        ),
      InventoryDomainId.cpu => (
          columns: const [
            'id',
            'name',
            'manufacturer',
            'architecture',
            'sockets',
            'physical_cores',
            'logical_processors',
            'base_clock_mhz',
            'numa_nodes',
            'l1_cache_bytes',
            'l2_cache_bytes',
            'l3_cache_bytes',
            'instruction_set',
            'smt_enabled',
            'virtualization_vendor',
          ],
          rows: [
            for (final e in snapshot.cpu)
              [
                e.id,
                e.name,
                e.manufacturer,
                e.architecture,
                e.hasSockets ? e.sockets : null,
                e.hasPhysicalCores ? e.physicalCores : null,
                e.hasLogicalProcessors ? e.logicalProcessors : null,
                e.hasBaseClockMhz ? e.baseClockMhz : null,
                e.hasNumaNodes ? e.numaNodes : null,
                e.hasL1CacheBytes ? e.l1CacheBytes : null,
                e.hasL2CacheBytes ? e.l2CacheBytes : null,
                e.hasL3CacheBytes ? e.l3CacheBytes : null,
                e.instructionSet,
                e.hasSmtEnabled ? e.smtEnabled : null,
                e.virtualizationVendor,
              ],
          ],
        ),
      InventoryDomainId.memoryModules => (
          columns: const [
            'id',
            'bank_locator',
            'manufacturer',
            'part_number',
            'serial_number',
            'size_bytes',
            'speed_mts',
            'configured_speed_mts',
            'form_factor',
            'memory_type',
            'is_ecc',
            'total_width_bits',
            'data_width_bits',
            'configured_voltage_mv',
            'populated',
          ],
          rows: [
            for (final e in snapshot.memoryModules)
              [
                e.id,
                e.bankLocator,
                e.manufacturer,
                e.partNumber,
                e.serialNumber,
                e.hasSizeBytes ? e.sizeBytes : null,
                e.hasSpeedMts ? e.speedMts : null,
                e.hasConfiguredSpeedMts ? e.configuredSpeedMts : null,
                e.formFactor,
                e.memoryType,
                e.hasIsEcc ? e.isEcc : null,
                e.hasTotalWidthBits ? e.totalWidthBits : null,
                e.hasDataWidthBits ? e.dataWidthBits : null,
                e.hasConfiguredVoltageMv ? e.configuredVoltageMv : null,
                e.populated,
              ],
          ],
        ),
      InventoryDomainId.storage => (
          columns: const [
            'id',
            'device_path',
            'physical_drive_number',
            'model',
            'vendor',
            'serial_number',
            'firmware_revision',
            'bus_type',
            'media_type',
            'size_bytes',
            'sector_size_bytes',
            'partition_style',
            'is_removable',
            'trim_supported',
            'manufacturer',
            'description',
          ],
          rows: [
            for (final e in snapshot.storage)
              [
                e.id,
                e.devicePath,
                e.hasPhysicalDriveNumber ? e.physicalDriveNumber : null,
                e.model,
                e.vendor,
                e.serialNumber,
                e.firmwareRevision,
                e.busType,
                e.mediaType,
                e.hasSizeBytes ? e.sizeBytes : null,
                e.hasSectorSizeBytes ? e.sectorSizeBytes : null,
                e.partitionStyle,
                e.hasIsRemovable ? e.isRemovable : null,
                e.hasTrimSupported ? e.trimSupported : null,
                e.manufacturer,
                e.description,
              ],
          ],
        ),
      InventoryDomainId.networkAdapters => (
          columns: const [
            'id',
            'friendly_name',
            'description',
            'mac_address',
            'connection_type',
            'if_index',
            'mtu',
            'operational_status',
            'dhcp_enabled',
            'link_speed_bps',
            'is_loopback',
            'ipv4_addresses',
            'ipv6_addresses',
            'gateway_addresses',
            'dns_addresses',
            'driver_provider',
            'driver_version',
            'driver_date',
          ],
          rows: [
            for (final e in snapshot.networkAdapters)
              [
                e.id,
                e.friendlyName,
                e.description,
                e.macAddress,
                e.connectionType,
                e.hasIfIndex ? e.ifIndex : null,
                e.hasMtu ? e.mtu : null,
                e.operationalStatus,
                e.hasDhcpEnabled ? e.dhcpEnabled : null,
                e.hasLinkSpeedBps ? e.linkSpeedBps : null,
                e.isLoopback,
                e.ipv4Addresses,
                e.ipv6Addresses,
                e.gatewayAddresses,
                e.dnsAddresses,
                e.driverProvider,
                e.driverVersion,
                e.driverDate,
              ],
          ],
        ),
      InventoryDomainId.unspecified => (columns: const [], rows: const []),
    };

const _locatedDeviceColumns = [
  'id',
  'description',
  'hardware_id',
  'manufacturer',
  'service',
  'class_name',
  'class_guid',
  'location_info',
  'problem_code',
];

InventoryRecords _pnpDevices(List<InventoryPnPDeviceEntry> devices) => (
      columns: _locatedDeviceColumns,
      rows: [
        for (final e in devices)
          [
            e.id,
            e.description,
            e.hardwareId,
            e.manufacturer,
            e.service,
            e.className,
            e.classGuid,
            e.locationInfo,
            e.hasProblemCode ? e.problemCode : null,
          ],
      ],
    );
