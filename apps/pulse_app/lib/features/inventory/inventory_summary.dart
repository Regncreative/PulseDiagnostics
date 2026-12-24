import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/dates.dart';
import '../../l10n/l10n.dart';
import '../../l10n/numbers.dart';
import 'device_words.dart';
import 'inventory_items.dart';
import 'inventory_words.dart';

/// Sentences about the inventory: the headline of the PC, one line for each
/// part of it, and the headlines of the lists.
class InventorySummary {
  InventorySummary(this._texts, this._snapshots, {this.windowsName = ''});

  final PulseLocalizations _texts;
  final Map<InventoryDomainId, InventoryDomainSnapshot> _snapshots;

  /// `Windows 11 Pro, build 26100`; empty when unknown.
  final String windowsName;

  static const builtIn = [
    InventoryDomainId.cpu,
    InventoryDomainId.memoryModules,
    InventoryDomainId.storage,
    InventoryDomainId.displays,
    InventoryDomainId.motherboard,
    InventoryDomainId.bios,
    InventoryDomainId.networkAdapters,
    InventoryDomainId.battery,
  ];
  static const connected = [
    InventoryDomainId.usb,
    InventoryDomainId.pci,
    InventoryDomainId.audio,
    InventoryDomainId.bluetooth,
    InventoryDomainId.printers,
  ];
  static const installed = [
    InventoryDomainId.software,
    InventoryDomainId.services,
    InventoryDomainId.drivers,
  ];

  /// Lists that hold devices with a state. A device can be in several.
  static const _deviceDomains = [
    InventoryDomainId.pci,
    InventoryDomainId.usb,
    InventoryDomainId.displays,
    InventoryDomainId.audio,
    InventoryDomainId.bluetooth,
  ];

  static bool _hasList(InventoryDomainSnapshot? snapshot) =>
      snapshot != null &&
      (snapshot.status == InventoryStatus.available ||
          snapshot.status == InventoryStatus.partial);

  final Map<InventoryDomainId, List<InventoryItem>> _items = {};

  /// Prepared when first asked for: the lists arrive one by one, and most
  /// of them are never opened.
  List<InventoryItem> itemsOf(InventoryDomainId domain) =>
      _items.putIfAbsent(domain, () {
        final snapshot = _snapshots[domain];
        return snapshot == null ? const [] : inventoryItems(_texts, snapshot);
      });

  /// Everything in the PC that contains [query].
  List<InventoryItem> search(String query) => [
        for (final domain in [...builtIn, ...connected, ...installed])
          ...itemsOf(domain).where((item) => item.matches(query)),
      ];

  late final List<InventoryItem> _devices = {
    for (final domain in _deviceDomains)
      for (final item in itemsOf(domain)) item.id: item,
  }.values.toList();

  static bool _broken(InventoryItem item) =>
      item.choices.contains(InventoryChoices.problem);

  bool get hasProblem => _devices.any(_broken);

  /// Whether every list of devices has arrived.
  bool get isComplete => _deviceDomains.every(_snapshots.containsKey);

  String get headline {
    if (!isComplete) return _texts.inventoryReading;
    final broken = _devices.where(_broken).length;
    final total = _devices.length;
    if (broken > 0) return _texts.inventoryBroken(broken, total);
    final readAll = _deviceDomains.every(
      (domain) =>
          _snapshots[domain]!.truncated == false &&
          (_hasList(_snapshots[domain]) ||
              _snapshots[domain]!.status == InventoryStatus.unsupported),
    );
    return readAll
        ? _texts.inventoryAllWork(total)
        : _texts.inventoryReadWork(total);
  }

  String get detail {
    final broken = _devices.where(_broken).firstOrNull;
    if (broken != null) return '${broken.name}: ${broken.problem}';
    final off = _devices.where((item) => item.problem.isNotEmpty).length;
    return [
      if (windowsName.isNotEmpty) '$windowsName.',
      if (off > 0) _texts.inventoryTurnedOff(off),
      _texts.inventoryClickHint,
    ].join(' ');
  }

  /// What the overview says about [domain]; null until it has arrived.
  InventoryLine? line(InventoryDomainId domain) {
    final snapshot = _snapshots[domain];
    if (snapshot == null) return null;
    if (!_hasList(snapshot) && domain != InventoryDomainId.battery) {
      return InventoryLine(
        '',
        switch (snapshot.status) {
          InventoryStatus.unsupported => _texts.inventoryNone,
          _ => _texts.inventoryNotAvailable,
        },
        switch (snapshot.status) {
          InventoryStatus.accessDenied => _texts.inventoryDenied,
          InventoryStatus.unsupported => _texts.inventoryNothing,
          _ => _texts.inventoryFailed,
        },
      );
    }
    final items = itemsOf(domain);
    return switch (domain) {
      InventoryDomainId.cpu => _processor(snapshot.cpu),
      InventoryDomainId.memoryModules => _memory(snapshot.memoryModules),
      InventoryDomainId.storage => _storage(snapshot.storage),
      InventoryDomainId.displays => _displays(snapshot.displays),
      InventoryDomainId.motherboard => _motherboard(snapshot.motherboard),
      InventoryDomainId.bios => _bios(snapshot.bios),
      InventoryDomainId.networkAdapters => _network(snapshot.networkAdapters),
      InventoryDomainId.battery => _battery(snapshot.batteries),
      InventoryDomainId.software => _apps(snapshot.software),
      InventoryDomainId.services || InventoryDomainId.drivers => InventoryLine(
          '${items.length}',
          domain.labelIn(_texts),
          _texts.inventoryRunning(_count(items, InventoryChoices.running)),
        ),
      _ => _deviceLine(domain, items),
    };
  }

  static int _count(List<InventoryItem> items, String choice) =>
      items.where((item) => item.choices.contains(choice)).length;

  InventoryLine _deviceLine(InventoryDomainId domain, List<InventoryItem> items) {
    final broken = items.where(_broken).toList();
    final kinds = [for (final item in items) item.deviceClass];
    final names = {for (final item in items) item.name}.toList();
    final rest = items.length - _previewNames;
    final preview = switch (domain) {
      InventoryDomainId.usb || InventoryDomainId.pci =>
        deviceKindsPreview(_texts, kinds),
      _ => [
          ...names.take(_previewNames),
          if (names.length > _previewNames) _texts.inventoryMore(rest),
        ].join(', '),
    };
    return InventoryLine(
      '${items.length}',
      domain.labelIn(_texts),
      broken.isEmpty
          ? preview
          : '${broken.first.name}: ${broken.first.problem}',
      isProblem: broken.isNotEmpty,
    );
  }

  static const int _previewNames = 2;

  InventoryLine _processor(List<InventoryCpuEntry> all) {
    final cpu = all.firstOrNull;
    if (cpu == null) return _nothing;
    return InventoryLine(
      '',
      processorName(cpu.name),
      [
        if (processorCores(_texts, cpu).isNotEmpty) processorCores(_texts, cpu),
        if (cpu.hasBaseClockMhz) gigahertz(_texts, cpu.baseClockMhz),
      ].join(', '),
    );
  }

  InventoryLine _memory(List<InventoryMemoryModuleEntry> all) {
    final used = [
      for (final module in all)
        if (module.populated && module.hasSizeBytes) module,
    ];
    if (used.isEmpty) return _nothing;
    final sizes = [for (final module in used) module.sizeBytes];
    final total = sizes.fold(0, (sum, size) => sum + size);
    final free = all.where((module) => !module.populated).length;
    final speed = memorySpeed(used.first);
    return InventoryLine(
      '',
      '${memorySize(_texts, total)} ${used.first.memoryType}'.trim(),
      [
        if (sizes.toSet().length == 1)
          _texts.inventoryModules(
            used.length,
            memorySize(_texts, sizes.first),
          )
        else
          _texts.inventoryMixedModules(
            _joined([for (final size in sizes) memorySize(_texts, size)]),
          ),
        if (speed > 0) megatransfers(speed),
        if (free > 0) _texts.inventoryFreeSlots(free),
      ].join(', '),
    );
  }

  InventoryLine _storage(List<InventoryStorageEntry> drives) {
    if (drives.isEmpty) return _nothing;
    final total = drives.fold(0, (sum, drive) => sum + drive.sizeBytes);
    return InventoryLine(
      '',
      _texts.inventoryDrives(drives.length, driveSize(_texts, total)),
      [
        for (final drive in drives)
          [
            if (drive.hasSizeBytes) driveSize(_texts, drive.sizeBytes),
            driveKind(_texts, drive),
          ].join(' '),
      ].join(', '),
    );
  }

  InventoryLine _displays(List<InventoryPnPDeviceEntry> displays) {
    if (displays.isEmpty) return _nothing;
    final cards = {
      for (final display in displays)
        if (display.adapterName.isNotEmpty) display.adapterName,
    };
    if (cards.isEmpty) {
      cards.addAll([
        for (final item in itemsOf(InventoryDomainId.pci))
          if (DeviceKind.of(item.deviceClass) == DeviceKind.graphics)
            item.name,
      ]);
    }
    return InventoryLine(
      '',
      _texts.inventoryDisplays(displays.length),
      cards.isEmpty ? '' : _texts.inventoryOnCard(_joined(cards)),
    );
  }

  InventoryLine _motherboard(List<InventoryMotherboardEntry> all) {
    final board = all.firstOrNull;
    if (board == null) return _nothing;
    return InventoryLine('', board.product, board.manufacturer);
  }

  InventoryLine _bios(List<InventoryBiosEntry> all) {
    final bios = all.firstOrNull;
    if (bios == null) return _nothing;
    final released = biosDateText(_texts, bios.releaseDate);
    return InventoryLine(
      '',
      _texts.inventoryVersion(bios.version),
      [
        if (bios.hasUefiCapable && bios.uefiCapable) 'UEFI',
        if (released.isNotEmpty) _texts.inventoryReleased(released),
      ].join(', '),
    );
  }

  InventoryLine _network(List<InventoryNetworkAdapterEntry> all) {
    final real = [
      for (final adapter in all)
        if (!adapter.isLoopback &&
            // Not translated: what PulseService sends
            const {'Ethernet', 'Wi-Fi'}.contains(adapter.connectionType))
          adapter,
    ];
    if (real.isEmpty) return _nothing;
    bool isUp(InventoryNetworkAdapterEntry adapter) =>
        adapter.operationalStatus == 'Up';
    // The adapter with a router leads to the internet; virtual ones have none.
    final used = real
            .where((adapter) =>
                isUp(adapter) && adapter.gatewayAddresses.isNotEmpty)
            .firstOrNull ??
        real.where(isUp).firstOrNull;
    if (used == null) {
      return InventoryLine(
        '',
        _texts.stateNotConnected,
        _joined({for (final adapter in real) adapter.connectionType}),
      );
    }
    final wifiIsOff = used.connectionType != 'Wi-Fi' &&
        real.any((a) => a.connectionType == 'Wi-Fi' && !isUp(a));
    return InventoryLine(
      '',
      [
        used.connectionType,
        if (used.hasLinkSpeedBps && used.linkSpeedBps > 0)
          linkSpeed(_texts, used.linkSpeedBps),
      ].join(', '),
      [
        _texts.inventoryConnected,
        if (wifiIsOff) _texts.inventoryWifiUnused,
      ].join(' '),
    );
  }

  InventoryLine _battery(List<InventoryBatteryEntry> all) {
    final battery = all.firstOrNull;
    if (battery == null) {
      return InventoryLine(
        '',
        _texts.inventoryNone,
        _texts.inventoryMainsPower,
      );
    }
    final holds = battery.hasDesignCapacity && battery.hasFullChargedCapacity
        ? (100 * battery.fullChargedCapacityMwh / battery.designCapacityMwh)
            .round()
        : null;
    return InventoryLine(
      '',
      battery.hasCapacityPercent
          ? _texts.inventoryCharged(_texts.asPercent(battery.capacityPercent))
          : _texts.inventoryBatteryBuiltIn,
      [
        batteryPower(_texts, battery.powerState),
        if (holds != null)
          _texts.inventoryBatteryHolds(_texts.asPercent(holds)),
      ].where((part) => part.isNotEmpty).join(', '),
    );
  }

  InventoryLine _apps(List<InventorySoftwareEntry> all) {
    final apps = all.where((app) => !app.systemComponent).toList();
    (InventorySoftwareEntry, DateTime)? newest;
    for (final app in apps) {
      final date = installDateOf(app.installDate);
      if (date != null && (newest == null || date.isAfter(newest.$2))) {
        newest = (app, date);
      }
    }
    return InventoryLine(
      '${apps.length}',
      InventoryDomainId.software.labelIn(_texts),
      newest == null
          ? ''
          : _texts.inventoryNewest(
              newest.$1.displayName,
              _texts.dayAndMonth(newest.$2),
            ),
    );
  }

  InventoryLine get _nothing =>
      InventoryLine('', _texts.inventoryNone, _texts.inventoryNothing);

  /// `8 GB and 16 GB`
  String _joined(Iterable<String> parts) => parts.reduce(_texts.listOfTwo);

  /// Headline and detail of the list of [domain].
  (String headline, String detail) listHeadline(InventoryDomainId domain) {
    final line = this.line(domain);
    if (line == null) return (_texts.inventoryReading, '');
    final items = itemsOf(domain);
    final total = items.length;
    if (total == 0) {
      return (
        _texts.inventoryEmptyPart(
          domain.labelIn(_texts),
          _texts.lowerCase(line.value),
        ),
        line.detail,
      );
    }
    switch (domain) {
      case InventoryDomainId.services:
      case InventoryDomainId.drivers:
        final running = _count(items, InventoryChoices.running);
        return (
          domain == InventoryDomainId.services
              ? _texts.inventoryServicesRunning(running, total)
              : _texts.inventoryDriversRunning(running, total),
          _texts.inventoryStopped(
            _count(items, InventoryChoices.stopped),
            _count(items, InventoryChoices.startsWithWindows),
          ),
        );
      case InventoryDomainId.software:
        return (
          _texts.inventoryAppsInstalled(_count(items, InventoryChoices.apps)),
          _sentence(line.detail),
        );
      case InventoryDomainId.printers:
        final printer = _snapshots[domain]!
            .printers
            .where((printer) => printer.isDefault)
            .firstOrNull;
        return (
          _texts.inventoryHas(countOf(domain)),
          printer == null ? '' : _texts.inventoryDefaultPrinter(printer.id),
        );
      case InventoryDomainId.usb:
      case InventoryDomainId.pci:
      case InventoryDomainId.audio:
      case InventoryDomainId.bluetooth:
      case InventoryDomainId.displays:
        final broken = _count(items, InventoryChoices.problem);
        final off = _count(items, InventoryChoices.turnedOff);
        return (
          _texts.inventoryHas(countOf(domain)),
          [
            if (broken == 0 && off == 0)
              total == 1
                  ? _texts.inventoryDeviceWorks
                  : _texts.inventoryDevicesWork,
            if (broken > 0) _texts.inventoryHaveProblem(broken),
            if (off > 0) _texts.inventoryTurnedOff(off),
          ].join(' '),
        );
      default:
        return ('${line.value}.', _sentence(line.detail));
    }
  }

  /// `9 USB devices`, `1 printer`.
  String countOf(InventoryDomainId domain) =>
      _texts.inventoryCount(domain.name, itemsOf(domain).length);

  static String _sentence(String detail) =>
      detail.isEmpty || detail.endsWith('.') ? detail : '$detail.';
}

/// One line of the overview: `14` *USB devices* "Keyboard, camera, 12 more",
/// or without a [count] *32 GB DDR5* "2 modules of 16 GB".
class InventoryLine {
  const InventoryLine(
    this.count,
    this.value,
    this.detail, {
    this.isProblem = false,
  });

  final String count;
  final String value;
  final String detail;
  final bool isProblem;
}
