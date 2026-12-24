import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../features/inventory/inventory_summary.dart';
import '../ipc/pulse_ipc_client.dart';
import '../l10n/l10n.dart';
import '../logging/app_logger.dart';
import '../presentation/utils/pulse_user_errors.dart';

/// What is built in, connected and installed (ADR-011), for the Inventory and
/// the Reports page. Nothing is read until one of them is shown; then the parts
/// are read again that PulseService no longer keeps in its cache.
class InventoryController extends ChangeNotifier {
  InventoryController({
    required this.ipc,
    required this.logger,
    String? windowsVersion,
  }) : _windowsVersion = windowsVersion ?? Platform.operatingSystemVersion {
    ipc.addListener(_onIpcChanged);
  }

  static const String _scope = 'Inventory'; // Not translated: for the log

  /// One after the other in this order: PulseService reads one part at a time
  /// anyway, and other requests get their turn in between. Devices come first
  /// because the headline needs them; printers can take long.
  static const List<InventoryDomainId> _order = [
    InventoryDomainId.cpu,
    InventoryDomainId.memoryModules,
    InventoryDomainId.motherboard,
    InventoryDomainId.bios,
    InventoryDomainId.pci,
    InventoryDomainId.usb,
    InventoryDomainId.displays,
    InventoryDomainId.audio,
    InventoryDomainId.bluetooth,
    InventoryDomainId.storage,
    InventoryDomainId.networkAdapters,
    InventoryDomainId.battery,
    InventoryDomainId.software,
    InventoryDomainId.services,
    InventoryDomainId.drivers,
    InventoryDomainId.printers,
  ];

  final PulseIpcClient ipc;
  final AppLogger logger;

  /// As `Platform.operatingSystemVersion` has it.
  final String _windowsVersion;

  final Map<InventoryDomainId, InventoryDomainSnapshot> _snapshots = {};
  final Map<InventoryDomainId, DateTime> _loadedAt = {};

  /// By language, made when first asked for.
  final Map<String, InventorySummary> _summaries = {};
  Future<void>? _running;
  bool _pageVisible = false;
  bool _disposed = false;
  LocalText? _error;
  IpcConnectionState _lastState = IpcConnectionState.disconnected;

  /// What is known so far, in the language of [texts].
  InventorySummary summaryIn(PulseLocalizations texts) =>
      _summaries[texts.localeName] ??= InventorySummary(
        texts,
        Map.of(_snapshots),
        windowsName: windowsNameIn(texts),
      );

  /// `Windows 11 Pro, build 26100`; empty when unknown.
  String windowsNameIn(PulseLocalizations texts) =>
      windowsNameOf(texts, _windowsVersion);

  bool get loading => _running != null;

  /// Why the last attempt stopped; null when it did not.
  LocalText? get error => _error;

  InventoryDomainSnapshot? snapshot(InventoryDomainId domain) =>
      _snapshots[domain];

  /// Called by the shell when the Inventory page shows or hides.
  void setPageVisible(bool visible) {
    _pageVisible = visible;
    if (visible) unawaited(load());
  }

  /// Reads the parts that are missing or old. Ends when they are read, also
  /// when another call had started that.
  Future<void> load() => _running ?? _start(force: false);

  /// Reads everything again, also what PulseService still has in its cache.
  Future<void> refresh() => _running ?? _start(force: true);

  bool _isStale(InventoryDomainId domain) {
    final loadedAt = _loadedAt[domain];
    if (loadedAt == null) return true;
    final keeps = Duration(milliseconds: _snapshots[domain]?.cacheTtlMs ?? 0);
    return DateTime.now().difference(loadedAt) > keeps;
  }

  Future<void> _start({required bool force}) async {
    if (ipc.status.state != IpcConnectionState.connected) return;
    final domains = _order.where((d) => force || _isStale(d)).toList();
    if (domains.isEmpty) return;
    _error = null;
    final run = _read(domains, force: force);
    _running = run;
    notifyListeners();
    await run;
    _running = null;
    if (!_disposed) notifyListeners();
  }

  /// Never fails: what went wrong is in [error].
  Future<void> _read(
    List<InventoryDomainId> domains, {
    required bool force,
  }) async {
    final watch = Stopwatch()..start();
    try {
      for (final domain in domains) {
        final snapshot = await ipc.getInventoryDomain(
          domain: domain,
          forceRefresh: force,
        );
        if (_disposed) return;
        _snapshots[domain] = snapshot;
        _loadedAt[domain] = DateTime.now();
        _summaries.clear();
        if (snapshot.status == InventoryStatus.error ||
            snapshot.status == InventoryStatus.accessDenied) {
          logger.warn(
            _scope,
            '${domain.name}: ${snapshot.status.name} ${snapshot.statusDetail}',
          );
        }
        notifyListeners();
      }
      logger.info(
        _scope,
        'Loaded parts=${domains.length} force=$force '
            'ms=${watch.elapsedMilliseconds}',
      );
    } catch (e) {
      if (_disposed) return;
      _error = PulseUserErrors.fromObject(e);
      logger.warn(_scope, 'Load failed: $e');
    }
  }

  /// Loads as soon as the service connects while the page is shown.
  void _onIpcChanged() {
    final state = ipc.status.state;
    if (state == _lastState) return;
    _lastState = state;
    if (state == IpcConnectionState.connected && _pageVisible) {
      unawaited(load());
    }
  }

  /// `Windows 11 Pro, build 26100` from `"Windows 11 Pro" 10.0 (Build 26100)`,
  /// as `Platform.operatingSystemVersion` has it.
  static String windowsNameOf(PulseLocalizations texts, String version) {
    final match =
        RegExp(r'^"([^"]+)".*\(Build (\d+)\)').firstMatch(version);
    return match == null
        ? ''
        : texts.windowsEditionAndBuild(match[1]!, match[2]!);
  }

  @override
  void dispose() {
    _disposed = true;
    ipc.removeListener(_onIpcChanged);
    super.dispose();
  }
}
