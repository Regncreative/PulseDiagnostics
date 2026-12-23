import 'package:pulse_protocol/pulse_wire.dart';

import 'device_words.dart';
import 'inventory_facts.dart';
import 'inventory_words.dart';

/// The parts of the inventory by the names the pages use.
extension InventoryDomainWords on InventoryDomainId {
  String get label => switch (this) {
        InventoryDomainId.services => 'Services',
        InventoryDomainId.drivers => 'Drivers',
        InventoryDomainId.software => 'Apps',
        InventoryDomainId.usb => 'USB devices',
        InventoryDomainId.pci => 'PCI devices',
        InventoryDomainId.displays => 'Displays',
        InventoryDomainId.audio => 'Audio devices',
        InventoryDomainId.bluetooth => 'Bluetooth devices',
        InventoryDomainId.printers => 'Printers',
        InventoryDomainId.battery => 'Battery',
        InventoryDomainId.motherboard => 'Motherboard',
        InventoryDomainId.bios => 'BIOS',
        InventoryDomainId.cpu => 'Processor',
        InventoryDomainId.memoryModules => 'Memory',
        InventoryDomainId.storage => 'Storage',
        InventoryDomainId.networkAdapters => 'Network',
        InventoryDomainId.unspecified => '',
      };

  /// What the three columns beside the name hold.
  List<String> get columns => switch (this) {
        InventoryDomainId.services => ['What it does', 'Starts', 'Runs as'],
        InventoryDomainId.drivers => ['File', 'Starts', 'Kind'],
        InventoryDomainId.software => ['Made by', 'Version', 'Installed'],
        InventoryDomainId.printers => ['Driver', 'Port', 'Connection'],
        InventoryDomainId.battery => ['Made by', 'Charge', 'Power'],
        InventoryDomainId.motherboard => ['Made by', 'Version', 'Kind'],
        InventoryDomainId.bios => ['Version', 'Released', 'Starts with'],
        InventoryDomainId.cpu => ['Cores', 'Base speed', 'Architecture'],
        InventoryDomainId.memoryModules => ['Module', 'Size', 'Speed'],
        InventoryDomainId.storage => ['Kind', 'Size', 'Drive number'],
        InventoryDomainId.networkAdapters => ['Adapter', 'Kind', 'State'],
        _ => ['Made by', 'Kind', 'State'],
      };
}

/// A value of a column. Values with an [order] are sorted by that, others by
/// their text.
class InventoryCell {
  const InventoryCell(this.text, [this.order]);

  final String text;
  final num? order;

  int compareTo(InventoryCell other) {
    if (order != null || other.order != null) {
      final difference = (order ?? -1).compareTo(other.order ?? -1);
      if (difference != 0) return difference;
    }
    return text.toLowerCase().compareTo(other.text.toLowerCase());
  }
}

/// One thing of a part of the inventory, ready to show.
class InventoryItem {
  InventoryItem({
    required this.domain,
    required this.id,
    required this.name,
    required this.cells,
    required this.facts,
    this.tag = '',
    this.problem = '',
    this.choices = const {},
  });

  final InventoryDomainId domain;
  final String id;
  final String name;

  /// Three, as named by [InventoryDomainWords.columns].
  final List<InventoryCell> cells;
  final InventoryFacts facts;

  /// A word after the name for what differs from the others: `Stopped`.
  final String tag;

  /// Why a device does not work, or that it is turned off; empty when fine.
  final String problem;

  /// The filters of the list that include it, besides `All`.
  final Set<String> choices;

  late final String _searchText = [
    name,
    for (final cell in cells) cell.text,
    for (final (_, value) in facts) value,
  ].join('\n').toLowerCase();

  /// Whether every word of [query] is somewhere in it.
  bool matches(String query) => query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .every((word) => _searchText.contains(word));

  /// Everything about it, for the clipboard.
  String asText() => [
        name,
        if (problem.isNotEmpty) problem,
        for (final (label, value) in facts)
          '$label: ${value.replaceAll('\n', ', ')}',
      ].join('\n');
}

/// The filters of the lists; the same words are on the chips.
abstract final class InventoryChoices {
  static const all = 'All';
  static const running = 'Running';
  static const stopped = 'Stopped';
  static const startsWithWindows = 'Start with Windows';
  static const apps = 'Apps';
  static const hiddenApps = 'Hidden in Windows Settings';
  static const newApps = 'New in 30 days';
  static const problem = 'With a problem';
  static const turnedOff = 'Turned off';
  static const connected = 'Connected';
  static const notConnected = 'Not connected';
}

/// How long an app counts as new.
const Duration _newAppAge = Duration(days: 30);

/// The things in [snapshot] by name.
List<InventoryItem> inventoryItems(
  InventoryDomainSnapshot snapshot, {
  DateTime? now,
}) {
  final newSince = (now ?? DateTime.now()).subtract(_newAppAge);
  final domain = snapshot.domain;
  final items = switch (domain) {
    InventoryDomainId.services => [
        for (final e in snapshot.services)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.displayName.isEmpty ? e.id : e.displayName,
            tag: e.state == 'running' ? '' : serviceState(e.state),
            cells: [
              InventoryCell(e.description),
              InventoryCell(serviceStart(e.startType)),
              InventoryCell(serviceAccount(e.account)),
            ],
            choices: _runningChoices(e.state, e.startType),
            facts: serviceFacts(e),
          ),
      ],
    InventoryDomainId.drivers => [
        for (final e in snapshot.drivers)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.displayName.isEmpty ? e.id : e.displayName,
            tag: e.state == 'running' ? '' : serviceState(e.state),
            cells: [
              InventoryCell(e.binaryPath.split(r'\').last),
              InventoryCell(serviceStart(e.startType)),
              InventoryCell(driverKind(e.driverType)),
            ],
            choices: _runningChoices(e.state, e.startType),
            facts: driverFacts(e),
          ),
      ],
    InventoryDomainId.software => [
        for (final e in snapshot.software)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.displayName,
            cells: [
              InventoryCell(e.publisher),
              InventoryCell(e.version),
              InventoryCell(
                installDateText(e.installDate),
                installDateOf(e.installDate)?.millisecondsSinceEpoch,
              ),
            ],
            choices: {
              if (e.systemComponent)
                InventoryChoices.hiddenApps
              else ...{
                InventoryChoices.apps,
                if (installDateOf(e.installDate)?.isAfter(newSince) ?? false)
                  InventoryChoices.newApps,
              },
            },
            facts: softwareFacts(e),
          ),
      ],
    InventoryDomainId.usb => [
        for (final e in snapshot.usb)
          _device(
            domain,
            id: e.id,
            description: e.description,
            manufacturer: e.manufacturer,
            className: e.className,
            problemCode: e.hasProblemCode ? e.problemCode : null,
            facts: usbFacts(e),
          ),
      ],
    InventoryDomainId.pci => [
        for (final e in snapshot.pci)
          _device(
            domain,
            id: e.id,
            description: e.description,
            manufacturer: e.manufacturer,
            className: e.className,
            problemCode: e.hasProblemCode ? e.problemCode : null,
            facts: pciFacts(e),
          ),
      ],
    InventoryDomainId.displays ||
    InventoryDomainId.audio ||
    InventoryDomainId.bluetooth =>
      [
        for (final e in switch (domain) {
          InventoryDomainId.displays => snapshot.displays,
          InventoryDomainId.audio => snapshot.audio,
          _ => snapshot.bluetooth,
        })
          _device(
            domain,
            id: e.id,
            description: e.description,
            manufacturer: e.manufacturer,
            className: e.className,
            problemCode: e.hasProblemCode ? e.problemCode : null,
            facts: pnpDeviceFacts(e),
          ),
      ],
    InventoryDomainId.printers => [
        for (final e in snapshot.printers)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.id,
            tag: e.isDefault ? 'Default' : '',
            cells: [
              InventoryCell(e.driverName),
              InventoryCell(e.portName),
              InventoryCell(
                [
                  e.isNetwork ? 'Network' : 'This PC',
                  if (e.isShared) 'shared',
                ].join(', '),
              ),
            ],
            facts: printerFacts(e),
          ),
      ],
    InventoryDomainId.battery => [
        for (final e in snapshot.batteries)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.description.isEmpty ? 'Battery' : e.description,
            cells: [
              InventoryCell(e.manufacturer),
              InventoryCell(
                e.hasCapacityPercent ? '${e.capacityPercent}%' : '',
                e.hasCapacityPercent ? e.capacityPercent : null,
              ),
              InventoryCell(batteryPower(e.powerState)),
            ],
            facts: batteryFacts(e),
          ),
      ],
    InventoryDomainId.motherboard => [
        for (final e in snapshot.motherboard)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.product.isEmpty ? 'Motherboard' : e.product,
            cells: [
              InventoryCell(e.manufacturer),
              InventoryCell(e.version),
              InventoryCell(e.boardType),
            ],
            facts: motherboardFacts(e),
          ),
      ],
    InventoryDomainId.bios => [
        for (final e in snapshot.bios)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.vendor.isEmpty ? 'BIOS' : e.vendor,
            cells: [
              InventoryCell(e.version),
              InventoryCell(biosDateText(e.releaseDate)),
              InventoryCell(
                !e.hasUefiCapable ? '' : (e.uefiCapable ? 'UEFI' : 'BIOS'),
              ),
            ],
            facts: biosFacts(e),
          ),
      ],
    InventoryDomainId.cpu => [
        for (final e in snapshot.cpu)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.name.isEmpty ? 'Processor' : processorName(e.name),
            cells: [
              InventoryCell(processorCores(e)),
              InventoryCell(
                e.hasBaseClockMhz ? gigahertz(e.baseClockMhz) : '',
              ),
              InventoryCell(e.architecture),
            ],
            facts: cpuFacts(e),
          ),
      ],
    InventoryDomainId.memoryModules => [
        for (final e in snapshot.memoryModules)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.bankLocator.isEmpty ? e.id : e.bankLocator,
            tag: e.populated ? '' : 'Free',
            cells: [
              InventoryCell('${e.manufacturer} ${e.partNumber}'.trim()),
              InventoryCell(
                e.hasSizeBytes && e.populated ? memorySize(e.sizeBytes) : '',
                e.sizeBytes,
              ),
              InventoryCell(
                memorySpeed(e) == 0 ? '' : '${memorySpeed(e)} MT/s',
                memorySpeed(e),
              ),
            ],
            facts: memoryModuleFacts(e),
          ),
      ],
    InventoryDomainId.storage => [
        for (final e in snapshot.storage)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.model.isEmpty ? e.id : e.model,
            cells: [
              InventoryCell(driveKind(e)),
              InventoryCell(
                e.hasSizeBytes ? driveSize(e.sizeBytes) : '',
                e.sizeBytes,
              ),
              InventoryCell(
                e.hasPhysicalDriveNumber ? '${e.physicalDriveNumber}' : '',
                e.physicalDriveNumber,
              ),
            ],
            facts: storageFacts(e),
          ),
      ],
    InventoryDomainId.networkAdapters => [
        for (final e in snapshot.networkAdapters)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.friendlyName.isNotEmpty
                ? e.friendlyName
                : (e.description.isEmpty ? e.id : e.description),
            cells: [
              InventoryCell(e.description),
              InventoryCell(e.connectionType),
              InventoryCell(
                [
                  adapterState(e),
                  if (e.operationalStatus == 'Up' &&
                      e.hasLinkSpeedBps &&
                      e.linkSpeedBps > 0)
                    linkSpeed(e.linkSpeedBps),
                ].join(', '),
              ),
            ],
            choices: {
              e.operationalStatus == 'Up'
                  ? InventoryChoices.connected
                  : InventoryChoices.notConnected,
            },
            facts: networkAdapterFacts(e),
          ),
      ],
    InventoryDomainId.unspecified => <InventoryItem>[],
  };
  return items
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

Set<String> _runningChoices(String state, String startType) => {
      if (state == 'running') InventoryChoices.running,
      if (state == 'stopped') InventoryChoices.stopped,
      if (startsWithWindows(startType)) InventoryChoices.startsWithWindows,
    };

InventoryItem _device(
  InventoryDomainId domain, {
  required String id,
  required String description,
  required String manufacturer,
  required String className,
  required int? problemCode,
  required InventoryFacts facts,
}) {
  final kind = deviceKind(className);
  final turnedOff = problemCode == deviceTurnedOffCode;
  final tag = problemCode == null ? '' : (turnedOff ? 'Turned off' : 'Problem');
  return InventoryItem(
    domain: domain,
    id: id,
    name: description.isEmpty ? id : description,
    tag: tag,
    problem: problemCode == null ? '' : deviceProblemText(problemCode),
    cells: [
      InventoryCell(manufacturer),
      InventoryCell(kind),
      InventoryCell(tag.isEmpty ? 'Works' : tag),
    ],
    choices: {
      if (problemCode != null)
        turnedOff ? InventoryChoices.turnedOff : InventoryChoices.problem,
      kind,
    },
    facts: facts,
  );
}

/// The filters of a list with how many of [items] each includes, `All`
/// included. Empty when there is nothing to choose.
List<(String choice, int count)> inventoryChoices(
  InventoryDomainId domain,
  List<InventoryItem> items,
) {
  int count(String choice) =>
      items.where((item) => item.choices.contains(choice)).length;
  final first = switch (domain) {
    InventoryDomainId.services || InventoryDomainId.drivers => const [
        InventoryChoices.running,
        InventoryChoices.stopped,
        InventoryChoices.startsWithWindows,
      ],
    InventoryDomainId.software => const [
        InventoryChoices.apps,
        InventoryChoices.newApps,
        InventoryChoices.hiddenApps,
      ],
    InventoryDomainId.networkAdapters => const [
        InventoryChoices.connected,
        InventoryChoices.notConnected,
      ],
    _ => const [InventoryChoices.problem, InventoryChoices.turnedOff],
  };
  // The kinds of devices, the most frequent first.
  final kinds = {for (final item in items) ...item.choices}
      .where((choice) => !first.contains(choice))
      .toList()
    ..sort((a, b) {
      final difference = count(b).compareTo(count(a));
      return difference != 0 ? difference : a.compareTo(b);
    });
  final all = (InventoryChoices.all, items.length);
  final choices = [
    for (final choice in first)
      if (count(choice) > 0) (choice, count(choice)),
    if (kinds.isNotEmpty) all,
    for (final kind in kinds) (kind, count(kind)),
    if (kinds.isEmpty) all,
  ];
  final others = choices.where((c) => c.$1 != InventoryChoices.all);
  return others.any((c) => c.$2 < items.length) ? choices : const [];
}

/// The filter a list opens with.
String firstInventoryChoice(List<(String choice, int count)> choices) =>
    choices.isEmpty ? InventoryChoices.all : choices.first.$1;
