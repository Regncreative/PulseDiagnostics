import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/dates.dart';
import '../../l10n/l10n.dart';
import 'device_words.dart';
import 'inventory_items.dart';
import 'inventory_words.dart';

/// Sentences about the inventory: the headline of the PC, one line for each
/// part of it, and the headlines of the lists.
class InventorySummary {
  InventorySummary(this._snapshots, {this.windowsName = ''});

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
        return snapshot == null ? const [] : inventoryItems(snapshot);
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
    if (!isComplete) return 'Looking at this PC…';
    final broken = _devices.where(_broken).length;
    final total = _devices.length;
    if (broken > 0) {
      return '$broken of $total devices ${broken == 1 ? 'has' : 'have'} '
          'a problem.';
    }
    final readAll = _deviceDomains.every(
      (domain) =>
          _snapshots[domain]!.truncated == false &&
          (_hasList(_snapshots[domain]) ||
              _snapshots[domain]!.status == InventoryStatus.unsupported),
    );
    return readAll
        ? 'All $total devices in this PC work.'
        : 'The $total devices Pulse could read work.';
  }

  String get detail {
    final broken = _devices.where(_broken).firstOrNull;
    if (broken != null) return '${broken.name}: ${broken.problem}';
    final off = _devices.where((item) => item.problem.isNotEmpty).length;
    return [
      if (windowsName.isNotEmpty) '$windowsName.',
      if (off > 0) '$off ${off == 1 ? 'is' : 'are'} turned off.',
      'Click a line to see everything about it.',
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
          InventoryStatus.unsupported => 'None',
          _ => 'Not available',
        },
        switch (snapshot.status) {
          InventoryStatus.accessDenied => 'Windows did not let Pulse read this',
          InventoryStatus.unsupported => 'Windows lists nothing here',
          _ => 'Pulse could not read this',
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
          domain.label,
          '${_count(items, InventoryChoices.running)} running',
        ),
      _ => _deviceLine(domain, items),
    };
  }

  static int _count(List<InventoryItem> items, String choice) =>
      items.where((item) => item.choices.contains(choice)).length;

  InventoryLine _deviceLine(InventoryDomainId domain, List<InventoryItem> items) {
    final broken = items.where(_broken).toList();
    final kinds = [for (final item in items) item.cells[1].text];
    final names = {for (final item in items) item.name}.toList();
    final rest = items.length - _previewNames;
    final preview = switch (domain) {
      InventoryDomainId.usb || InventoryDomainId.pci =>
        deviceKindsPreview(kinds),
      _ => [
          ...names.take(_previewNames),
          if (names.length > _previewNames) '$rest more',
        ].join(', '),
    };
    return InventoryLine(
      '${items.length}',
      domain.label,
      broken.isEmpty
          ? preview
          : '${broken.first.name}: ${broken.first.problem}',
      isProblem: broken.isNotEmpty,
    );
  }

  static const int _previewNames = 2;

  static InventoryLine _processor(List<InventoryCpuEntry> all) {
    final cpu = all.firstOrNull;
    if (cpu == null) return _nothing;
    return InventoryLine(
      '',
      processorName(cpu.name),
      [
        if (processorCores(cpu).isNotEmpty) processorCores(cpu),
        if (cpu.hasBaseClockMhz) gigahertz(cpu.baseClockMhz),
      ].join(', '),
    );
  }

  static InventoryLine _memory(List<InventoryMemoryModuleEntry> all) {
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
      '${memorySize(total)} ${used.first.memoryType}'.trim(),
      [
        if (used.length == 1)
          '1 module'
        else if (sizes.toSet().length == 1)
          '${used.length} modules of ${memorySize(sizes.first)}'
        else
          'Modules of ${sizes.map(memorySize).join(' and ')}',
        if (speed > 0) '$speed MT/s',
        if (free > 0) '$free ${free == 1 ? 'slot' : 'slots'} free',
      ].join(', '),
    );
  }

  static InventoryLine _storage(List<InventoryStorageEntry> drives) {
    if (drives.isEmpty) return _nothing;
    final total = drives.fold(0, (sum, drive) => sum + drive.sizeBytes);
    return InventoryLine(
      '',
      drives.length == 1
          ? '${driveSize(total)} on one drive'
          : '${driveSize(total)} on ${drives.length} drives',
      [
        for (final drive in drives)
          [
            if (drive.hasSizeBytes) driveSize(drive.sizeBytes),
            driveKind(drive),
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
          if (item.cells[1].text == 'Graphics') item.name,
      ]);
    }
    return InventoryLine(
      '',
      displays.length == 1 ? '1 display' : '${displays.length} displays',
      cards.isEmpty ? '' : 'On ${cards.join(' and ')}',
    );
  }

  static InventoryLine _motherboard(List<InventoryMotherboardEntry> all) {
    final board = all.firstOrNull;
    if (board == null) return _nothing;
    return InventoryLine('', board.product, board.manufacturer);
  }

  static InventoryLine _bios(List<InventoryBiosEntry> all) {
    final bios = all.firstOrNull;
    if (bios == null) return _nothing;
    final released = biosDateText(bios.releaseDate);
    return InventoryLine(
      '',
      'Version ${bios.version}',
      [
        if (bios.hasUefiCapable && bios.uefiCapable) 'UEFI',
        if (released.isNotEmpty) 'released $released',
      ].join(', '),
    );
  }

  static InventoryLine _network(List<InventoryNetworkAdapterEntry> all) {
    final real = [
      for (final adapter in all)
        if (!adapter.isLoopback &&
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
        'Not connected',
        {for (final adapter in real) adapter.connectionType}.join(' and '),
      );
    }
    final wifiIsOff = used.connectionType != 'Wi-Fi' &&
        real.any((a) => a.connectionType == 'Wi-Fi' && !isUp(a));
    return InventoryLine(
      '',
      [
        used.connectionType,
        if (used.hasLinkSpeedBps && used.linkSpeedBps > 0)
          linkSpeed(used.linkSpeedBps),
      ].join(', '),
      [
        'Connected.',
        if (wifiIsOff) 'Wi-Fi is not in use.',
      ].join(' '),
    );
  }

  static InventoryLine _battery(List<InventoryBatteryEntry> all) {
    final battery = all.firstOrNull;
    if (battery == null) {
      return const InventoryLine('', 'None', 'This PC runs on mains power');
    }
    final holds = battery.hasDesignCapacity && battery.hasFullChargedCapacity
        ? (100 * battery.fullChargedCapacityMwh / battery.designCapacityMwh)
            .round()
        : null;
    return InventoryLine(
      '',
      battery.hasCapacityPercent
          ? '${battery.capacityPercent}% charged'
          : 'Built in',
      [
        batteryPower(battery.powerState),
        if (holds != null) 'holds $holds% of what it held when new',
      ].where((part) => part.isNotEmpty).join(', '),
    );
  }

  static InventoryLine _apps(List<InventorySoftwareEntry> all) {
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
      InventoryDomainId.software.label,
      newest == null
          ? ''
          : 'Newest: ${newest.$1.displayName}, '
              '${englishTexts.dayAndMonth(newest.$2)}',
    );
  }

  static const _nothing =
      InventoryLine('', 'None', 'Windows lists nothing here');

  /// Headline and detail of the list of [domain].
  (String headline, String detail) listHeadline(InventoryDomainId domain) {
    final line = this.line(domain);
    if (line == null) return ('Looking at this PC…', '');
    final items = itemsOf(domain);
    final total = items.length;
    if (total == 0) return ('${domain.label}: ${_lower(line.value)}.', line.detail);
    switch (domain) {
      case InventoryDomainId.services:
      case InventoryDomainId.drivers:
        return (
          '${_count(items, InventoryChoices.running)} of $total '
              '${_lower(domain.label)} are running.',
          '${_count(items, InventoryChoices.stopped)} are stopped. '
              '${_count(items, InventoryChoices.startsWithWindows)} start '
              'together with Windows.',
        );
      case InventoryDomainId.software:
        return ('${line.count} apps are installed.', _sentence(line.detail));
      case InventoryDomainId.usb:
      case InventoryDomainId.pci:
      case InventoryDomainId.audio:
      case InventoryDomainId.bluetooth:
      case InventoryDomainId.printers:
      case InventoryDomainId.displays:
        final broken = items.where(_broken).length;
        final off = items.where((i) => i.tag == 'Turned off').length;
        final printer =
            items.where((item) => item.tag == 'Default').firstOrNull;
        return (
          'This PC has ${countOf(domain)}.',
          domain == InventoryDomainId.printers
              ? (printer == null ? '' : '${printer.name} is the default.')
              : [
                  if (broken == 0 && off == 0)
                    total == 1 ? 'It works.' : 'All of them work.',
                  if (broken > 0)
                    '$broken ${broken == 1 ? 'has' : 'have'} a problem.',
                  if (off > 0) '$off ${off == 1 ? 'is' : 'are'} turned off.',
                ].join(' '),
        );
      default:
        return ('${line.value}.', _sentence(line.detail));
    }
  }

  /// `9 USB devices`, `1 printer`.
  String countOf(InventoryDomainId domain) {
    final count = itemsOf(domain).length;
    final label = _lower(domain.label);
    return '$count ${count == 1 ? label.substring(0, label.length - 1) : label}';
  }

  /// `Services` within a sentence; `USB` and `Bluetooth` keep their capitals.
  static String _lower(String label) {
    final keeps = RegExp(r'^([A-Z]{2}|Bluetooth)').hasMatch(label);
    return keeps ? label : label.toLowerCase();
  }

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
