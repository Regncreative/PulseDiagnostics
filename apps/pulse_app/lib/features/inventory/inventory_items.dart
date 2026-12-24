import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/hardware_words.dart';
import '../../l10n/l10n.dart';
import '../../l10n/numbers.dart';
import 'device_words.dart';
import 'inventory_facts.dart';
import 'inventory_words.dart';

/// The parts of the inventory by the names the pages use.
extension InventoryDomainWords on InventoryDomainId {
  String labelIn(PulseLocalizations texts) => switch (this) {
        InventoryDomainId.services => texts.partServices,
        InventoryDomainId.drivers => texts.partDrivers,
        InventoryDomainId.software => texts.partApps,
        InventoryDomainId.usb => texts.partUsb,
        InventoryDomainId.pci => texts.partPci,
        InventoryDomainId.displays => texts.partDisplays,
        InventoryDomainId.audio => texts.partAudio,
        InventoryDomainId.bluetooth => texts.partBluetooth,
        InventoryDomainId.printers => texts.partPrinters,
        InventoryDomainId.battery => texts.partBattery,
        InventoryDomainId.motherboard => texts.partMotherboard,
        InventoryDomainId.bios => texts.partBios,
        InventoryDomainId.cpu => texts.partProcessor,
        InventoryDomainId.memoryModules => texts.partMemory,
        InventoryDomainId.storage => texts.partStorage,
        InventoryDomainId.networkAdapters => texts.partNetwork,
        InventoryDomainId.unspecified => '',
      };

  /// What the three columns beside the name hold.
  List<String> columnsIn(PulseLocalizations texts) => switch (this) {
        InventoryDomainId.services => [
            texts.factPurpose,
            texts.factStarts,
            texts.factRunsAs,
          ],
        InventoryDomainId.drivers => [
            texts.factFile,
            texts.factStarts,
            texts.factKind,
          ],
        InventoryDomainId.software => [
            texts.factPublisher,
            texts.factVersion,
            texts.factInstalled,
          ],
        InventoryDomainId.printers => [
            texts.factDriver,
            texts.factPort,
            texts.factConnection,
          ],
        InventoryDomainId.battery => [
            texts.factMadeBy,
            texts.factCharge,
            texts.factPower,
          ],
        InventoryDomainId.motherboard => [
            texts.factMadeBy,
            texts.factVersion,
            texts.factKind,
          ],
        InventoryDomainId.bios => [
            texts.factVersion,
            texts.factReleased,
            texts.factStartsWith,
          ],
        InventoryDomainId.cpu => [
            texts.factCores,
            texts.factBaseSpeed,
            texts.factArchitecture,
          ],
        InventoryDomainId.memoryModules => [
            texts.factModule,
            texts.factSize,
            texts.factSpeed,
          ],
        InventoryDomainId.storage => [
            texts.factKind,
            texts.factSize,
            texts.factDriveNumber,
          ],
        InventoryDomainId.networkAdapters => [
            texts.factAdapter,
            texts.factKind,
            texts.factState,
          ],
        _ => [
            texts.factMadeBy,
            texts.factKind,
            texts.factState,
          ],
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
    this.deviceClass = '',
    this.choices = const {},
  });

  final InventoryDomainId domain;
  final String id;
  final String name;

  /// Three, as named by [InventoryDomainWords.columnsIn].
  final List<InventoryCell> cells;
  final InventoryFacts facts;

  /// A word after the name for what differs from the others: `Stopped`.
  final String tag;

  /// Why a device does not work, or that it is turned off; empty when fine.
  final String problem;

  /// The setup class of a device; empty for everything else.
  final String deviceClass;

  /// The filters of the list that include it ([InventoryChoices]), besides
  /// [InventoryChoices.all].
  final Set<String> choices;

  late final String _searchText = foldForSearch(
    [
      name,
      for (final cell in cells) cell.text,
      for (final (_, value) in facts) value,
    ].join('\n'),
  );

  /// Whether every word of [query] is somewhere in it.
  bool matches(String query) => foldForSearch(query)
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

/// The filters of the lists. A kind of device is one as well, by the name of
/// its [DeviceKind] or, when only its maker knows it, by its setup class.
abstract final class InventoryChoices {
  static const all = 'all';
  static const running = 'running';
  static const stopped = 'stopped';
  static const startsWithWindows = 'startsWithWindows';
  static const apps = 'apps';
  static const hiddenApps = 'hiddenApps';
  static const newApps = 'newApps';
  static const problem = 'problem';
  static const turnedOff = 'turnedOff';
  static const connected = 'connected';
  static const notConnected = 'notConnected';

  static String ofDevice(String setupClass) =>
      DeviceKind.of(setupClass)?.name ?? setupClass;

  /// The words on the chip of [choice].
  static String labelIn(PulseLocalizations texts, String choice) =>
      switch (choice) {
        all => texts.filterAll,
        running => texts.filterRunning,
        stopped => texts.filterStopped,
        startsWithWindows => texts.filterStartsWithWindows,
        apps => texts.filterApps,
        hiddenApps => texts.filterHidden,
        newApps => texts.filterNew,
        problem => texts.filterProblem,
        turnedOff => texts.filterTurnedOff,
        connected => texts.filterConnected,
        notConnected => texts.filterNotConnected,
        _ => DeviceKind.values.asNameMap()[choice]?.nameIn(texts) ?? choice,
      };
}

/// How long an app counts as new.
const Duration _newAppAge = Duration(days: 30);

/// The things in [snapshot] by name.
List<InventoryItem> inventoryItems(
  PulseLocalizations texts,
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
            tag: e.state == 'running' ? '' : serviceState(texts, e.state),
            cells: [
              InventoryCell(e.description),
              InventoryCell(serviceStart(texts, e.startType)),
              InventoryCell(serviceAccount(texts, e.account)),
            ],
            choices: _runningChoices(e.state, e.startType),
            facts: serviceFacts(texts, e),
          ),
      ],
    InventoryDomainId.drivers => [
        for (final e in snapshot.drivers)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.displayName.isEmpty ? e.id : e.displayName,
            tag: e.state == 'running' ? '' : serviceState(texts, e.state),
            cells: [
              InventoryCell(e.binaryPath.split(r'\').last),
              InventoryCell(serviceStart(texts, e.startType)),
              InventoryCell(driverKind(texts, e.driverType)),
            ],
            choices: _runningChoices(e.state, e.startType),
            facts: driverFacts(texts, e),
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
                installDateText(texts, e.installDate),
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
            facts: softwareFacts(texts, e),
          ),
      ],
    InventoryDomainId.usb => [
        for (final e in snapshot.usb)
          _device(
            texts,
            domain,
            id: e.id,
            description: e.description,
            manufacturer: e.manufacturer,
            className: e.className,
            problemCode: e.hasProblemCode ? e.problemCode : null,
            facts: usbFacts(texts, e),
          ),
      ],
    InventoryDomainId.pci => [
        for (final e in snapshot.pci)
          _device(
            texts,
            domain,
            id: e.id,
            description: e.description,
            manufacturer: e.manufacturer,
            className: e.className,
            problemCode: e.hasProblemCode ? e.problemCode : null,
            facts: pciFacts(texts, e),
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
            texts,
            domain,
            id: e.id,
            description: e.description,
            manufacturer: e.manufacturer,
            className: e.className,
            problemCode: e.hasProblemCode ? e.problemCode : null,
            facts: pnpDeviceFacts(texts, e),
          ),
      ],
    InventoryDomainId.printers => [
        for (final e in snapshot.printers)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.id,
            tag: e.isDefault ? texts.tagDefault : '',
            cells: [
              InventoryCell(e.driverName),
              InventoryCell(e.portName),
              InventoryCell(
                _printerConnection(texts, e),
              ),
            ],
            facts: printerFacts(texts, e),
          ),
      ],
    InventoryDomainId.battery => [
        for (final e in snapshot.batteries)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.description.isEmpty ? texts.partBattery : e.description,
            cells: [
              InventoryCell(e.manufacturer),
              InventoryCell(
                e.hasCapacityPercent ? texts.asPercent(e.capacityPercent) : '',
                e.hasCapacityPercent ? e.capacityPercent : null,
              ),
              InventoryCell(batteryPower(texts, e.powerState)),
            ],
            facts: batteryFacts(texts, e),
          ),
      ],
    InventoryDomainId.motherboard => [
        for (final e in snapshot.motherboard)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.product.isEmpty ? texts.partMotherboard : e.product,
            cells: [
              InventoryCell(e.manufacturer),
              InventoryCell(e.version),
              InventoryCell(texts.hardwareWord(e.boardType)),
            ],
            facts: motherboardFacts(texts, e),
          ),
      ],
    InventoryDomainId.bios => [
        for (final e in snapshot.bios)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.vendor.isEmpty ? texts.partBios : e.vendor,
            cells: [
              InventoryCell(e.version),
              InventoryCell(biosDateText(texts, e.releaseDate)),
              InventoryCell(
                !e.hasUefiCapable ? '' : (e.uefiCapable ? 'UEFI' : 'BIOS'),
              ),
            ],
            facts: biosFacts(texts, e),
          ),
      ],
    InventoryDomainId.cpu => [
        for (final e in snapshot.cpu)
          InventoryItem(
            domain: domain,
            id: e.id,
            name:
                e.name.isEmpty ? texts.partProcessor : processorName(e.name),
            cells: [
              InventoryCell(processorCores(texts, e)),
              InventoryCell(
                e.hasBaseClockMhz ? gigahertz(texts, e.baseClockMhz) : '',
              ),
              InventoryCell(e.architecture),
            ],
            facts: cpuFacts(texts, e),
          ),
      ],
    InventoryDomainId.memoryModules => [
        for (final e in snapshot.memoryModules)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.bankLocator.isEmpty ? e.id : e.bankLocator,
            tag: e.populated ? '' : texts.tagFree,
            cells: [
              InventoryCell('${e.manufacturer} ${e.partNumber}'.trim()),
              InventoryCell(
                e.hasSizeBytes && e.populated ? memorySize(
                  texts,
                  e.sizeBytes,
                ) : '',
                e.sizeBytes,
              ),
              InventoryCell(
                memorySpeed(e) == 0 ? '' : megatransfers(memorySpeed(e)),
                memorySpeed(e),
              ),
            ],
            facts: memoryModuleFacts(texts, e),
          ),
      ],
    InventoryDomainId.storage => [
        for (final e in snapshot.storage)
          InventoryItem(
            domain: domain,
            id: e.id,
            name: e.model.isEmpty ? e.id : e.model,
            cells: [
              InventoryCell(driveKind(texts, e)),
              InventoryCell(
                e.hasSizeBytes ? driveSize(texts, e.sizeBytes) : '',
                e.sizeBytes,
              ),
              InventoryCell(
                e.hasPhysicalDriveNumber ? '${e.physicalDriveNumber}' : '',
                e.physicalDriveNumber,
              ),
            ],
            facts: storageFacts(texts, e),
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
              InventoryCell(texts.hardwareWord(e.connectionType)),
              InventoryCell(
                [
                  adapterState(texts, e),
                  if (e.operationalStatus == 'Up' &&
                      e.hasLinkSpeedBps &&
                      e.linkSpeedBps > 0)
                    linkSpeed(texts, e.linkSpeedBps),
                ].join(', '),
              ),
            ],
            choices: {
              e.operationalStatus == 'Up'
                  ? InventoryChoices.connected
                  : InventoryChoices.notConnected,
            },
            facts: networkAdapterFacts(texts, e),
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
  PulseLocalizations texts,
  InventoryDomainId domain, {
  required String id,
  required String description,
  required String manufacturer,
  required String className,
  required int? problemCode,
  required InventoryFacts facts,
}) {
  final turnedOff = problemCode == deviceTurnedOffCode;
  final tag = switch (problemCode) {
    null => '',
    deviceTurnedOffCode => texts.tagTurnedOff,
    _ => texts.tagProblem,
  };
  return InventoryItem(
    domain: domain,
    id: id,
    name: description.isEmpty ? id : description,
    tag: tag,
    problem:
        problemCode == null ? '' : deviceProblemText(texts, problemCode),
    deviceClass: className,
    cells: [
      InventoryCell(manufacturer),
      InventoryCell(deviceKind(texts, className)),
      InventoryCell(tag.isEmpty ? texts.tagWorks : tag),
    ],
    choices: {
      if (problemCode != null)
        turnedOff ? InventoryChoices.turnedOff : InventoryChoices.problem,
      InventoryChoices.ofDevice(className),
    },
    facts: facts,
  );
}

String _printerConnection(PulseLocalizations texts, InventoryPrinterEntry e) {
  final connection = e.isNetwork ? texts.printerNetwork : texts.printerThisPc;
  return e.isShared ? texts.printerShared(connection) : connection;
}

/// The filters of a list with how many of [items] each includes, all of them
/// included. Empty when there is nothing to choose.
List<(String choice, int count)> inventoryChoices(
  PulseLocalizations texts,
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
      if (difference != 0) return difference;
      String label(String choice) => InventoryChoices.labelIn(texts, choice);
      return label(a).compareTo(label(b));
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
