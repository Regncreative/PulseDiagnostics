import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/settings_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../l10n/numbers.dart';
import '../../design_system/design_system.dart';
import '../health_view_models.dart';
import '../resource_usage.dart';
import 'health_spec_rows.dart';
import 'health_sparkline.dart';
import 'process_app_icon.dart';
import 'process_inventory/memory_app_detail_panel.dart';
import 'process_inventory/process_inventory_list.dart';
import 'process_inventory/process_inventory_store.dart';
import 'process_inventory/selected_process_details.dart';
import 'process_inventory/app_group_engine.dart';

const double _kProcessInventoryHeight = 280;
const double _kHistorySectionHeight = 140;

Widget _healthPulseSection({
  required BuildContext context,
  required String kind,
  required String sectionId,
  required String title,
  required WidgetBuilder builder,
  bool defaultExpanded = true,
}) {
  final settings = context.watch<SettingsController>();
  return PulseSection(
    title: title,
    storageKey: '$kind.$sectionId',
    expanded: settings.isHealthSectionExpanded(
      kind,
      sectionId,
      defaultExpanded: defaultExpanded,
    ),
    onExpandedChanged: (v) => context
        .read<SettingsController>()
        .setHealthSectionExpanded(kind, sectionId, v),
    builder: builder,
  );
}

/// Right-side System Health details panel for a selected metric group.
class HealthDetailsPanel extends StatelessWidget {
  const HealthDetailsPanel({
    super.key,
    required this.kind,
    required this.view,
    required this.onClose,
    this.processInventory,
  });

  final HealthPanelKind kind;
  final HealthViewState view;
  final VoidCallback onClose;
  final ProcessInventoryStore? processInventory;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    return Container(
      decoration: BoxDecoration(
        color: PulseTokens.sidebarSolid.withValues(alpha: 0.98),
        border: Border(
          left: BorderSide(color: PulseTokens.strokeSubtle),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 22,
            offset: const Offset(-4, 0),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DetailsHeader(
            title: kind.titleIn(texts),
            subtitle: _subtitle(texts),
            onClose: onClose,
          ),
          Divider(height: 1, color: PulseTokens.strokeSubtle),
          Expanded(
            child: _sectionsBody(),
          ),
        ],
      ),
    );
  }

  /// Scrollable panel body with collapsible [PulseSection]s.
  Widget _sectionsBody() {
    return switch (kind) {
      HealthPanelKind.cpu => _CpuPanelBody(
            view: view,
            inventory: processInventory,
          ),
      HealthPanelKind.memory => _MemoryPanelBody(
            view: view,
            inventory: processInventory,
          ),
      HealthPanelKind.gpu => _GpuPanelBody(
            view: view,
            inventory: processInventory,
          ),
      HealthPanelKind.disk => _DiskPanelBody(view: view),
      HealthPanelKind.network => _NetworkPanelBody(
            view: view,
            inventory: processInventory,
          ),
      HealthPanelKind.hardware => _HardwarePanelBody(view: view),
    };
  }

  String? _subtitle(PulseLocalizations texts) {
    final i = view.info;
    return switch (kind) {
      HealthPanelKind.cpu => _orNull(i?.cpuModel),
      HealthPanelKind.memory => (i?.installedRamBytes ?? 0) > 0
          ? formatMemorySize(texts, i!.installedRamBytes)
          : null,
      HealthPanelKind.gpu => _orNull(i?.gpuModel),
      HealthPanelKind.disk => switch (localStorageTotals(view.sample)) {
          final totals? =>
            formatBytesBinary(texts, totals.totalBytes, fractionDigits: 0),
          null => (i?.primaryStorageBytes ?? 0) > 0
              ? formatBytesBinary(
                texts,
                i!.primaryStorageBytes,
                fractionDigits: 0,
              )
              : null,
        },
      HealthPanelKind.network => _orNull(i?.activeNetworkAdapter),
      HealthPanelKind.hardware => texts.detailsSensors,
    };
  }

  static String? _orNull(String? value) {
    final t = value?.trim() ?? '';
    return t.isEmpty ? null : t;
  }

}

class _CpuPanelBody extends StatelessWidget {
  const _CpuPanelBody({required this.view, this.inventory});
  final HealthViewState view;
  final ProcessInventoryStore? inventory;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final s = view.sample;
    final i = view.info;
    final usagePct = s != null && s.hasCpuPercent ? s.cpuPercent : null;
    final currentMhz = s != null && s.hasCpuCurrentMhz
        ? formatMhz(texts, s.cpuCurrentMhz)
        : kUnavailableDash;
    final baseMhz = (i?.cpuBaseMhz ?? 0) > 0
        ? formatMhz(texts, i!.cpuBaseMhz)
        : kUnavailableDash;
    final cores = (i?.cpuCores ?? 0) > 0
        ? i!.cpuCores.toString()
        : kUnavailableDash;
    final threads = (i?.cpuLogicalProcessors ?? 0) > 0
        ? i!.cpuLogicalProcessors.toString()
        : kUnavailableDash;
    final virt = i == null
        ? kUnavailableDash
        : formatEnabledOrDash(texts, true, i.cpuVirtualizationEnabled);
    final sockets = (i?.cpuSockets ?? 0) > 0
        ? i!.cpuSockets.toString()
        : kUnavailableDash;
    final numaNodes = (i?.cpuNumaNodes ?? 0) > 0
        ? i!.cpuNumaNodes.toString()
        : kUnavailableDash;
    final l1 = i == null
        ? kUnavailableDash
        : formatBytesOrDash(texts, i.hasCpuL1Cache, i.cpuL1CacheBytes);
    final l2 = i == null
        ? kUnavailableDash
        : formatBytesOrDash(texts, i.hasCpuL2Cache, i.cpuL2CacheBytes);
    final l3 = i == null
        ? kUnavailableDash
        : formatBytesOrDash(texts, i.hasCpuL3Cache, i.cpuL3CacheBytes);
    final architecture = orDash(i?.cpuArchitecture);
    final instructionSet = orDash(i?.cpuInstructionSet);
    final virtVendor = wordOrDash(texts, i?.cpuVirtualizationVendor);
    final smt = i == null
        ? kUnavailableDash
        : formatEnabledOrDash(
            texts,
            i.hasCpuSmt,
            i.cpuSmtEnabled,
          );
    final store = inventory;
    final selected = store?.selectedPid;
    final selectedEntry = selected == null ? null : store?.entry(selected);

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            children: [
              _healthPulseSection(
                context: context,
                kind: 'cpu',
                sectionId: 'overview',
                title: texts.detailsOverview,
                builder: (context) => Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _UsageGauge(
                      kind: HealthPanelKind.cpu,
                      percent: usagePct,
                      label: usagePct != null
                          ? texts.detailsUsageAt(texts.asPercent(usagePct))
                          : texts.detailsUsage,
                      compact: true,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: HealthSpecSection(
                        compact: true,
                        rows: [
                          HealthSpecRow(
                            label: texts.detailsModel,
                            value: orDash(i?.cpuModel),
                          ),
                          HealthSpecRow(
                            label: texts.detailsArchitecture,
                            value: architecture,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'cpu',
                sectionId: 'performance',
                title: texts.detailsPerformance,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsUtilization,
                      value: usagePct != null
                          ? texts.asPercent(usagePct, 1)
                          : kUnavailableDash,
                    ),
                    HealthSpecRow(label: texts.detailsSpeed, value: currentMhz),
                    HealthSpecRow(
                      label: texts.detailsBaseSpeed,
                      value: baseMhz,
                    ),
                    HealthSpecRow(
                      label: texts.detailsTemperature,
                      value: formatTempC(
                        texts,
                        s?.hasCpuTempC ?? false,
                        s?.cpuTempC ?? 0,
                      ),
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'cpu',
                sectionId: 'topology',
                title: texts.detailsTopology,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(label: texts.detailsSockets, value: sockets),
                    HealthSpecRow(label: texts.detailsCores, value: cores),
                    HealthSpecRow(
                      label: texts.detailsLogicalProcessors,
                      value: threads,
                    ),
                    HealthSpecRow(
                      label: texts.detailsNumaNodes,
                      value: numaNodes,
                    ),
                    HealthSpecRow(label: 'SMT', value: smt),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'cpu',
                sectionId: 'cache',
                title: texts.detailsCache,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(label: texts.detailsCacheL1, value: l1),
                    HealthSpecRow(label: texts.detailsCacheL2, value: l2),
                    HealthSpecRow(label: texts.detailsCacheL3, value: l3),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'cpu',
                sectionId: 'features',
                title: texts.detailsFeatures,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsInstructionSet,
                      value: instructionSet,
                    ),
                    HealthSpecRow(
                      label: texts.detailsVirtualization,
                      value: virt,
                    ),
                    HealthSpecRow(
                      label: texts.detailsVirtualizationVendor,
                      value: virtVendor,
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'cpu',
                sectionId: 'processes',
                title: store == null
                    ? texts.detailsProcesses
                    : texts.detailsProcessCount(store.totalCount),
                builder: (context) => SizedBox(
                  height: _kProcessInventoryHeight,
                  child: store == null
                      ? _ProcessList(
                          processes: s?.topCpu ?? const [],
                          kind: HealthPanelKind.cpu,
                          compact: true,
                        )
                      : ProcessInventoryList(store: store, compact: true),
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'cpu',
                sectionId: 'history',
                title: view.coreHistories.isNotEmpty
                    ? texts.detailsCpuHistoryPerCore
                    : texts.detailsCpuHistory,
                defaultExpanded: false,
                builder: (context) => SizedBox(
                  height: _kHistorySectionHeight,
                  child: view.coreHistories.isNotEmpty
                      ? _CoreHistoryGrid(
                          color: resourceColor(HealthPanelKind.cpu),
                          histories: view.coreHistories,
                          compact: true,
                        )
                      : _HistorySparkline(
                          values: view.cpuHistory,
                          color: resourceColor(HealthPanelKind.cpu),
                          maximum: ChartMaximum.percent.value,
                          fillHeight: true,
                        ),
                ),
              ),
            ],
          ),
        ),
        if (selectedEntry != null) ...[
          Divider(height: 1, color: PulseTokens.strokeSubtle),
          SizedBox(
            height: 260,
            child: SelectedProcessDetails(store: store!, compact: true),
          ),
        ],
      ],
    );
  }
}

class _MemoryPanelBody extends StatefulWidget {
  const _MemoryPanelBody({required this.view, this.inventory});
  final HealthViewState view;
  final ProcessInventoryStore? inventory;

  @override
  State<_MemoryPanelBody> createState() => _MemoryPanelBodyState();
}

class _MemoryPanelBodyState extends State<_MemoryPanelBody> {
  @override
  void initState() {
    super.initState();
    widget.inventory?.addListener(_onInventory);
  }

  @override
  void didUpdateWidget(covariant _MemoryPanelBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.inventory != widget.inventory) {
      oldWidget.inventory?.removeListener(_onInventory);
      widget.inventory?.addListener(_onInventory);
    }
  }

  @override
  void dispose() {
    widget.inventory?.removeListener(_onInventory);
    super.dispose();
  }

  void _onInventory() {
    if (mounted) setState(() {});
  }

  ProcessAppGroup? _selectedGroup() {
    final texts = context.l10n;
    final store = widget.inventory;
    final pid = store?.selectedPid;
    if (store == null || pid == null) return null;
    final groups = AppGroupEngine.build(texts, store);
    for (final g in groups) {
      if (g.memberPids.contains(pid)) return g;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final view = widget.view;
    final s = view.sample;
    final i = view.info;
    final used = s?.memoryUsedBytes ?? 0;
    final total = s?.memoryTotalBytes ?? 0;
    final usagePct = total > 0 ? used * 100.0 / total : null;
    final usedLabel = total > 0
        ? '${formatMemorySize(texts, used)} / ${formatMemorySize(texts, total)}'
        : kUnavailableDash;
    final available = s != null && total > 0
        ? formatMemorySize(texts, s.memoryAvailableBytes)
        : kUnavailableDash;
    final committed = s?.hasMemoryCommitted == true
        ? '${formatMemorySize(texts, s!.memoryCommittedBytes)} / '
            '${formatMemorySize(texts, s.memoryCommitLimitBytes)}'
        : kUnavailableDash;
    final cached = s?.hasMemoryCached == true
        ? formatMemorySize(texts, s!.memoryCachedBytes)
        : kUnavailableDash;
    final compressed = s?.hasMemoryCompressed == true
        ? formatMemorySize(texts, s!.memoryCompressedBytes)
        : kUnavailableDash;
    final hardwareReserved = s?.hasMemoryHardwareReserved == true
        ? formatMemorySize(texts, s!.memoryHardwareReservedBytes)
        : kUnavailableDash;
    final pagedPool = s?.hasMemoryPagedPool == true
        ? formatMemorySize(texts, s!.memoryPagedPoolBytes)
        : kUnavailableDash;
    final nonpagedPool = s?.hasMemoryNonpagedPool == true
        ? formatMemorySize(texts, s!.memoryNonpagedPoolBytes)
        : kUnavailableDash;
    final pageFaults = s?.hasMemoryPageFaultsPerSec == true
        ? texts.decimal(s!.memoryPageFaultsPerSec)
        : kUnavailableDash;

    final slotsUsed = i == null
        ? kUnavailableDash
        : formatCount(texts, i.hasMemSlotsUsed, i.memSlotsUsed);
    final moduleCount = i == null
        ? kUnavailableDash
        : formatCount(texts, i.hasMemModuleCount, i.memModuleCount);
    final channels = i == null
        ? kUnavailableDash
        : formatCount(texts, i.hasMemChannels, i.memChannels);
    final ddrGeneration = orDash(i?.memDdrGeneration);
    final speedMhz = i == null || !i.hasMemSpeedMhz || i.memSpeedMhz <= 0
        ? kUnavailableDash
        : formatMhz(texts, i.memSpeedMhz);
    final formFactor = wordOrDash(texts, i?.memFormFactor);
    final ecc = i == null
        ? kUnavailableDash
        : formatBoolOrDash(texts, i.hasMemEcc, i.memEcc);
    final dimmVendor = orDash(i?.memDimmVendor);
    final dimmPart = orDash(i?.memDimmPartNumber);
    final dimmSerial = orDash(i?.memDimmSerial);

    final store = widget.inventory;
    final selectedGroup = _selectedGroup();

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            children: [
              _healthPulseSection(
                context: context,
                kind: 'memory',
                sectionId: 'overview',
                title: texts.detailsOverview,
                builder: (context) => Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _UsageGauge(
                      kind: HealthPanelKind.memory,
                      percent: usagePct,
                      label: usagePct != null
                          ? texts.detailsInUseAt(texts.asPercent(usagePct))
                          : texts.detailsInUse,
                      compact: true,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: HealthSpecSection(
                        compact: true,
                        rows: [
                          HealthSpecRow(
                            label: texts.detailsUsedOfTotal,
                            value: usedLabel,
                          ),
                          HealthSpecRow(
                            label: texts.detailsAvailable,
                            value: available,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'memory',
                sectionId: 'commit',
                title: texts.detailsCommit,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsCommitted,
                      value: committed,
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'memory',
                sectionId: 'pools',
                title: texts.detailsPools,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsPagedPool,
                      value: pagedPool,
                    ),
                    HealthSpecRow(
                      label: texts.detailsNonPagedPool,
                      value: nonpagedPool,
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'memory',
                sectionId: 'compression',
                title: texts.detailsCompression,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsMemoryCompression,
                      value: compressed,
                    ),
                    HealthSpecRow(label: texts.detailsCached, value: cached),
                    HealthSpecRow(
                      label: texts.detailsHardwareReserved,
                      value: hardwareReserved,
                    ),
                    HealthSpecRow(
                      label: texts.detailsPageFaults,
                      value: pageFaults,
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'memory',
                sectionId: 'modules',
                title: texts.detailsModules,
                defaultExpanded: false,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsSlotsUsed,
                      value: slotsUsed,
                    ),
                    HealthSpecRow(
                      label: texts.detailsModuleCount,
                      value: moduleCount,
                    ),
                    HealthSpecRow(
                      label: texts.detailsChannels,
                      value: channels,
                    ),
                    HealthSpecRow(
                      label: texts.detailsGeneration,
                      value: ddrGeneration,
                    ),
                    HealthSpecRow(label: texts.detailsSpeed, value: speedMhz),
                    HealthSpecRow(
                      label: texts.detailsFormFactor,
                      value: formFactor,
                    ),
                    HealthSpecRow(label: 'ECC', value: ecc),
                    HealthSpecRow(
                      label: texts.detailsModuleVendor,
                      value: dimmVendor,
                    ),
                    HealthSpecRow(
                      label: texts.detailsModulePartNumber,
                      value: dimmPart,
                    ),
                    HealthSpecRow(
                      label: texts.detailsModuleSerial,
                      value: dimmSerial,
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'memory',
                sectionId: 'processes',
                title: store == null
                    ? texts.detailsProcesses
                    : texts.detailsProcessCount(store.totalCount),
                builder: (context) => SizedBox(
                  height: _kProcessInventoryHeight,
                  child: store == null
                      ? _ProcessList(
                          processes: s?.topMemory ?? const [],
                          kind: HealthPanelKind.memory,
                          compact: true,
                        )
                      : ProcessInventoryList(
                          store: store,
                          compact: true,
                          groupSort: ProcessGroupSort.memoryDescending,
                          memoryFormat: true,
                        ),
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'memory',
                sectionId: 'history',
                title: texts.detailsMemoryHistory,
                defaultExpanded: false,
                builder: (context) => SizedBox(
                  height: _kHistorySectionHeight,
                  child: _HistorySparkline(
                    values: view.memoryHistory,
                    color: resourceColor(HealthPanelKind.memory),
                    // The history is in GB.
                    maximum: (s?.memoryTotalBytes ?? 0) / (1024 * 1024 * 1024),
                    fillHeight: true,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (selectedGroup != null) ...[
          Divider(height: 1, color: PulseTokens.strokeSubtle),
          SizedBox(
            height: 220,
            child: MemoryAppDetailPanel(
              group: selectedGroup,
              store: store!,
              compact: true,
              onClose: () => store.select(null),
            ),
          ),
        ],
      ],
    );
  }
}

class _GpuPanelBody extends StatelessWidget {
  const _GpuPanelBody({required this.view, this.inventory});
  final HealthViewState view;
  final ProcessInventoryStore? inventory;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final s = view.sample;
    final i = view.info;
    final usagePct = s != null && s.hasGpuPercent ? s.gpuPercent : null;
    final store = inventory;

    final dedicatedCapacity = i?.gpuDedicatedBytes ?? 0;
    final sharedCapacity = i?.gpuSharedBytes ?? 0;
    final totalCapacity = dedicatedCapacity + sharedCapacity;
    final dedicatedUsedBytes = s?.gpuDedicatedUsedBytes ?? 0;
    final sharedUsedBytes = s?.gpuSharedUsedBytes ?? 0;
    final hasDedicatedUsed = s?.hasGpuDedicatedUsed ?? false;
    final hasSharedUsed = s?.hasGpuSharedUsed ?? false;
    final allGpus = gpuAdapterSummaries(texts, s);

    final engineHistories = <(String, List<double>)>[
      if (view.gpu3dHistory.isNotEmpty) ('3D', view.gpu3dHistory),
      if (view.gpuComputeHistory.isNotEmpty)
        (texts.detailsEngineCompute, view.gpuComputeHistory),
      if (view.gpuCopyHistory.isNotEmpty)
        (texts.detailsEngineCopy, view.gpuCopyHistory),
      if (view.gpuDecodeHistory.isNotEmpty)
        (texts.detailsChartDecode, view.gpuDecodeHistory),
      if (view.gpuEncodeHistory.isNotEmpty)
        (texts.detailsChartEncode, view.gpuEncodeHistory),
      if (view.gpuVideoProcessingHistory.isNotEmpty)
        (texts.detailsChartVideo, view.gpuVideoProcessingHistory),
      if (view.gpuDedicatedUsedHistory.isNotEmpty)
        (texts.detailsChartDedicated, view.gpuDedicatedUsedHistory),
      if (view.gpuSharedUsedHistory.isNotEmpty)
        (texts.detailsChartShared, view.gpuSharedUsedHistory),
    ];

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            children: [
              _healthPulseSection(
                context: context,
                kind: 'gpu',
                sectionId: 'overview',
                title: texts.detailsOverview,
                builder: (context) => Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _UsageGauge(
                      kind: HealthPanelKind.gpu,
                      percent: usagePct,
                      label: usagePct != null
                          ? texts.detailsUsageAt(texts.asPercent(usagePct))
                          : texts.detailsUsage,
                      compact: true,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: HealthSpecSection(
                        compact: true,
                        rows: [
                          HealthSpecRow(
                            label: texts.detailsGpuName,
                            value: orDash(i?.gpuModel),
                          ),
                          HealthSpecRow(
                            label: texts.detailsOverall,
                            value: formatPercentOrDash(
                              texts,
                              s?.hasGpuPercent ?? false,
                              s?.gpuPercent ?? 0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // One GPU is already described in full; the list is for PCs
              // with an integrated and a dedicated GPU (issue #9).
              if (allGpus.length > 1)
                _healthPulseSection(
                  context: context,
                  kind: 'gpu',
                  sectionId: 'all-gpus',
                  title: texts.detailsAllGpus(allGpus.length),
                  builder: (context) => _GpuAdapterList(gpus: allGpus),
                ),
              _healthPulseSection(
                context: context,
                kind: 'gpu',
                sectionId: 'adapter',
                title: texts.detailsAdapter,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsVendor,
                      value: orDash(i?.gpuVendor),
                    ),
                    HealthSpecRow(
                      label: texts.detailsAdapterLuid,
                      value: i != null && i.hasGpuLuid
                          ? _formatGpuLuid(i.gpuLuidHigh, i.gpuLuidLow)
                          : kUnavailableDash,
                    ),
                    HealthSpecRow(
                      label: texts.detailsHardwareScheduling,
                      value: i == null
                          ? kUnavailableDash
                          : formatEnabledOrDash(
                              texts,
                              i.hasGpuHardwareScheduling,
                              i.gpuHardwareScheduling,
                            ),
                    ),
                    HealthSpecRow(
                      // Not translated: the name of the feature
                      label: 'Resizable BAR',
                      value: formatResizableBar(
                        texts,
                        i?.hasGpuResizableBar ?? false,
                        i?.gpuResizableBar ?? false,
                      ),
                      description: (i?.hasGpuResizableBar ?? false)
                          ? null
                          : texts.gpuResizableBarNote,
                    ),
                    HealthSpecRow(
                      label: texts.detailsPcieSpeed,
                      value: orDash(i?.gpuPcieLinkSpeed),
                    ),
                    HealthSpecRow(
                      label: texts.detailsPcieWidth,
                      value: orDash(i?.gpuPcieLinkWidth),
                    ),
                    HealthSpecRow(
                      label: texts.detailsPciLocation,
                      value: orDash(i?.gpuPciLocation),
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'gpu',
                sectionId: 'driver',
                title: texts.detailsDriver,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsDriverVersion,
                      value: orDash(i?.gpuDriverVersion),
                    ),
                    HealthSpecRow(
                      label: texts.detailsDriverDate,
                      value: orDash(i?.gpuDriverDate),
                    ),
                    HealthSpecRow(
                      label: 'DirectX',
                      value: orDash(i?.gpuDirectxVersion),
                    ),
                    HealthSpecRow(
                      label: 'WDDM',
                      value: orDash(i?.gpuWddmVersion),
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'gpu',
                sectionId: 'vram',
                title: 'VRAM',
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsDedicatedVram,
                      value: dedicatedCapacity > 0
                          ? formatBytesBinary(
                              texts,
                              dedicatedCapacity,
                              fractionDigits: 0,
                            )
                          : kUnavailableDash,
                    ),
                    HealthSpecRow(
                      label: texts.detailsSharedMemory,
                      value: sharedCapacity > 0
                          ? formatBytesBinary(
                              texts,
                              sharedCapacity,
                              fractionDigits: 0,
                            )
                          : kUnavailableDash,
                    ),
                    HealthSpecRow(
                      label: texts.detailsGraphicsMemory,
                      value: totalCapacity > 0
                          ? formatBytesBinary(
                              texts,
                              totalCapacity,
                              fractionDigits: 0,
                            )
                          : kUnavailableDash,
                    ),
                    HealthSpecRow(
                      label: texts.detailsDedicatedUsed,
                      value: formatBytesOrDash(
                        texts,
                        hasDedicatedUsed,
                        dedicatedUsedBytes,
                      ),
                      description: hasDedicatedUsed
                          ? _vramUsagePercent(
                              texts,
                              dedicatedUsedBytes,
                              dedicatedCapacity,
                            )
                          : null,
                    ),
                    HealthSpecRow(
                      label: texts.detailsSharedUsed,
                      value: formatBytesOrDash(
                        texts,
                        hasSharedUsed,
                        sharedUsedBytes,
                      ),
                      description: hasSharedUsed
                          ? _vramUsagePercent(
                              texts,
                              sharedUsedBytes,
                              sharedCapacity,
                            )
                          : null,
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'gpu',
                sectionId: 'engines',
                title: texts.detailsEngines,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: '3D',
                      value: formatPercentOrNotSupported(
                        texts,
                        s?.hasGpuUtil3d ?? false,
                        s?.gpuUtil3d ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsEngineCompute,
                      value: formatPercentOrNotSupported(
                        texts,
                        s?.hasGpuUtilCompute ?? false,
                        s?.gpuUtilCompute ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsEngineCopy,
                      value: formatPercentOrNotSupported(
                        texts,
                        s?.hasGpuUtilCopy ?? false,
                        s?.gpuUtilCopy ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsEngineDecode,
                      value: formatPercentOrNotSupported(
                        texts,
                        s?.hasGpuUtilVideoDecode ?? false,
                        s?.gpuUtilVideoDecode ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsEngineEncode,
                      value: formatPercentOrNotSupported(
                        texts,
                        s?.hasGpuUtilVideoEncode ?? false,
                        s?.gpuUtilVideoEncode ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsEngineVideo,
                      value: formatPercentOrNotSupported(
                        texts,
                        s?.hasGpuUtilVideoProcessing ?? false,
                        s?.gpuUtilVideoProcessing ?? 0,
                      ),
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'gpu',
                sectionId: 'sensors',
                title: texts.detailsClocksAndSensors,
                defaultExpanded: false,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsCoreClock,
                      value: formatMhzOrNotSupported(
                        texts,
                        s?.hasGpuClockMhz ?? false,
                        s?.gpuClockMhz ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsMemoryClock,
                      value: formatMhzOrNotSupported(
                        texts,
                        s?.hasGpuMemoryClockMhz ?? false,
                        s?.gpuMemoryClockMhz ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsFanSpeed,
                      value: formatRpm(
                        texts,
                        s?.hasGpuFanRpm ?? false,
                        s?.gpuFanRpm ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsPower,
                      value: formatPercentOrNotSupported(
                        texts,
                        s?.hasGpuPowerPercent ?? false,
                        s?.gpuPowerPercent ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsPowerUsage,
                      value: texts.notSupported,
                    ),
                    HealthSpecRow(
                      label: texts.detailsTemperature,
                      value: formatTempC(
                        texts,
                        s?.hasGpuTempC ?? false,
                        s?.gpuTempC ?? 0,
                      ),
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'gpu',
                sectionId: 'processes',
                title: store == null
                    ? texts.detailsProcesses
                    : texts.detailsProcessCount(store.totalCount),
                builder: (context) => Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Only the inventory list has the memory columns.
                    if (store != null) ...const [
                      _GpuProcessMemoryNote(),
                      SizedBox(height: 8),
                    ],
                    SizedBox(
                      height: _kProcessInventoryHeight,
                      child: store == null
                          ? _ProcessList(
                              processes: s?.topGpu ?? const [],
                              kind: HealthPanelKind.gpu,
                              compact: true,
                            )
                          : ProcessInventoryList(
                              store: store,
                              compact: true,
                              groupSort: ProcessGroupSort.gpuDescending,
                              metrics: ProcessListMetrics.gpu,
                            ),
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'gpu',
                sectionId: 'history',
                title: engineHistories.isNotEmpty
                    ? texts.detailsGpuHistoryByEngine
                    : texts.detailsGpuHistory,
                defaultExpanded: false,
                builder: (context) => SizedBox(
                  height: _kHistorySectionHeight,
                  child: engineHistories.isNotEmpty
                      ? _CoreHistoryGrid(
                          color: resourceColor(HealthPanelKind.gpu),
                          histories: [
                            for (final e in engineHistories) e.$2,
                          ],
                          labels: [
                            for (final e in engineHistories) e.$1,
                          ],
                          compact: true,
                        )
                      : _HistorySparkline(
                          values: view.gpuHistory,
                          color: resourceColor(HealthPanelKind.gpu),
                          maximum: ChartMaximum.percent.value,
                          fillHeight: true,
                        ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The note above the GPU process list.
class _GpuProcessMemoryNote extends StatelessWidget {
  const _GpuProcessMemoryNote();

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    return Text(
      texts.gpuMemoryNote,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: PulseTokens.textTertiary,
            fontSize: 11,
            height: 1.35,
          ),
    );
  }
}

/// Every hardware GPU with its load and memory (issue #9). The memory line
/// can be long, so it gets its own line instead of a spec row description.
class _GpuAdapterList extends StatelessWidget {
  const _GpuAdapterList({required this.gpus});

  final List<GpuAdapterSummary> gpus;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final theme = Theme.of(context);
    final strong = theme.textTheme.bodyMedium?.copyWith(
      color: PulseTokens.textPrimary,
      fontWeight: FontWeight.w600,
      fontSize: 11.5,
    );
    final detail = theme.textTheme.bodySmall?.copyWith(
      color: PulseTokens.textTertiary,
      fontSize: 10,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < gpus.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  gpus[i].name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: strong,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                gpus[i].usage,
                style: strong?.copyWith(
                  color: gpus[i].usage == kUnavailableDash
                      ? PulseTokens.textDisabled
                      : null,
                ),
              ),
            ],
          ),
          if (gpus[i].memory.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(gpus[i].memory, style: detail),
          ],
          if (gpus[i].isPrimary) ...[
            const SizedBox(height: 2),
            Text(texts.gpuMainNote, style: detail),
          ],
        ],
      ],
    );
  }
}

/// GPU adapter LUID formatted as a hex pair (high:low), matching how
/// Windows tooling (e.g. dxdiag) presents `LUID` values.
String _formatGpuLuid(int high, int low) {
  String hex(int v) =>
      (v & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0').toUpperCase();
  return '${hex(high)}:${hex(low)}';
}

String? _vramUsagePercent(
  PulseLocalizations texts,
  int usedBytes,
  int capacityBytes,
) {
  if (capacityBytes <= 0) return null;
  final pct = usedBytes * 100.0 / capacityBytes;
  return texts.detailsOfCapacity(texts.asPercent(pct));
}

class _DiskPanelBody extends StatelessWidget {
  const _DiskPanelBody({required this.view});
  final HealthViewState view;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final s = view.sample;
    final i = view.info;
    final volumes = s?.volumes ?? const <HealthVolume>[];
    final disks = s?.disks ?? const <HealthPhysicalDisk>[];
    final diskHealth = s?.diskHealth ?? const <HealthDiskHealth>[];
    // Every local drive together; the system drive alone when volumes are
    // not reported.
    final totals = localStorageTotals(s);
    final total =
        totals?.totalBytes ?? s?.diskTotalBytes ?? i?.primaryStorageBytes ?? 0;
    final used = totals?.usedBytes ?? s?.diskUsedBytes ?? 0;
    final free = total > used ? total - used : 0;
    final usagePct = total > 0 ? used * 100.0 / total : null;
    final capacity = total > 0
        ? formatBytesBinary(texts, total, fractionDigits: 0)
        : kUnavailableDash;
    final freeLabel =
        total > 0 ? formatBytesBinary(texts, free) : kUnavailableDash;
    final capacityLabel = (totals?.driveCount ?? 1) > 1
        ? texts.detailsDrives(totals!.driveCount)
        : texts.detailsPrimaryDrive;
    final read = s?.hasDiskReadBps == true
        ? formatDiskRate(texts, s!.diskReadBps)
        : texts.notSupported;
    final write = s?.hasDiskWriteBps == true
        ? formatDiskRate(texts, s!.diskWriteBps)
        : texts.notSupported;

    final volumeSpec = <(String, String)>[
      for (final v in volumes)
        if (v.hasCapacity && v.totalBytes > 0)
          (
            _diskPanelVolumeTitle(v),
            '${formatBytesBinary(texts, v.usedBytes)} / ${formatBytesBinary(texts, v.totalBytes, fractionDigits: 0)}',
          )
        else
          (
            _diskPanelVolumeTitle(v),
            _diskPanelVolumeUnavailable(texts, v),
          ),
    ];
    final diskSpec = <(String, String)>[
      for (final d in disks)
        (
          d.name.trim().isEmpty ? d.id : d.name,
          [
            if (d.hasReadBps) texts.detailsReadShort(
              formatDiskRate(texts, d.readBps),
            ),
            if (d.hasWriteBps) texts.detailsWriteShort(
              formatDiskRate(texts, d.writeBps),
            ),
          ].join(' · ').ifEmpty(kUnavailableDash),
        ),
    ];

    final driveIdentityRows = [
      HealthSpecRow(
        label: texts.detailsInterface,
        value: wordOrDash(texts, i?.diskInterface),
      ),
      HealthSpecRow(
        label: texts.detailsBus,
        value: wordOrDash(texts, i?.diskBus),
      ),
      HealthSpecRow(label: texts.detailsModel, value: orDash(i?.diskModel)),
      HealthSpecRow(
        label: texts.detailsSerialNumber,
        value: orDash(i?.diskSerial),
      ),
      HealthSpecRow(
        label: texts.detailsFirmware,
        value: orDash(i?.diskFirmware),
      ),
      HealthSpecRow(
        label: texts.detailsPartitionStyle,
        value: wordOrDash(texts, i?.diskPartitionStyle),
      ),
      HealthSpecRow(
        label: texts.detailsSectorSize,
        value: i == null
            ? kUnavailableDash
            : (i.hasDiskSectorSize
                ? formatBytesBinary(texts, i.diskSectorSize, fractionDigits: 0)
                : kUnavailableDash),
      ),
      HealthSpecRow(
        label: texts.detailsRotation,
        value: i == null
            ? kUnavailableDash
            : formatRotationRate(
              texts,
              i.hasDiskRotationRate,
              i.diskRotationRate,
            ),
      ),
      HealthSpecRow(
        label: 'TRIM',
        value: i == null
            ? kUnavailableDash
            : formatSupportOrDash(texts, i.hasDiskTrim, i.diskTrimSupported),
      ),
    ];

    final smartRows = [
      HealthSpecRow(
        label: texts.detailsTemperature,
        value: formatTempC(texts, s?.hasSsdTempC ?? false, s?.ssdTempC ?? 0),
      ),
      HealthSpecRow(
        label: texts.detailsSmartHealth,
        value: formatSmartHealth(
          texts,
          s?.hasDiskSmartOk ?? false,
          s?.diskSmartOk ?? false,
        ),
      ),
      HealthSpecRow(
        label: texts.detailsPowerOnTime,
        value: formatPowerOnHours(
          texts,
          s?.hasDiskPowerOnHours ?? false,
          s?.diskPowerOnHours ?? 0,
        ),
      ),
      HealthSpecRow(
        label: texts.detailsDataRead,
        value: s?.hasDiskTotalBytesRead == true
            ? formatBytesBinary(texts, s!.diskTotalBytesRead)
            : texts.notSupported,
      ),
      HealthSpecRow(
        label: texts.detailsDataWritten,
        value: s?.hasDiskTotalBytesWritten == true
            ? formatBytesBinary(texts, s!.diskTotalBytesWritten)
            : texts.notSupported,
      ),
    ];

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            children: [
              _healthPulseSection(
                context: context,
                kind: 'disk',
                sectionId: 'overview',
                title: texts.detailsOverview,
                builder: (context) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _UsageGauge(
                          kind: HealthPanelKind.disk,
                          percent: usagePct,
                          label: usagePct != null
                              ? texts.detailsUsed(texts.asPercent(usagePct))
                              : texts.detailsUsage,
                          compact: true,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _SpecList(
                            compact: true,
                            rows: [
                              (capacityLabel, capacity),
                              (texts.detailsFree, freeLabel),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    HealthSpecSection(
                      title: texts.detailsSystemDisk,
                      compact: true,
                      rows: driveIdentityRows,
                    ),
                  ],
                ),
              ),
              if (volumeSpec.isNotEmpty)
                _healthPulseSection(
                  context: context,
                  kind: 'disk',
                  sectionId: 'volumes',
                  title: texts.detailsVolumes,
                  builder: (context) => _SpecList(compact: true, rows: volumeSpec),
                ),
              _healthPulseSection(
                context: context,
                kind: 'disk',
                sectionId: 'smart',
                title: 'SMART',
                builder: (context) => diskHealth.isEmpty
                    ? HealthSpecSection(compact: true, rows: smartRows)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (index, disk) in diskHealth.indexed) ...[
                            if (index > 0) const SizedBox(height: 12),
                            HealthSpecSection(
                              title: diskHealthTitle(texts, disk),
                              compact: true,
                              rows: [
                                for (final (label, value)
                                    in diskHealthRows(texts, disk))
                                  HealthSpecRow(label: label, value: value),
                              ],
                            ),
                          ],
                        ],
                      ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'disk',
                sectionId: 'performance',
                title: texts.detailsPerformance,
                builder: (context) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SpecList(
                      compact: true,
                      rows: [
                        (texts.detailsReadTotal, read),
                        (texts.detailsWriteTotal, write),
                      ],
                    ),
                    if (diskSpec.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      HealthSpecSection(
                        title: texts.detailsPhysicalDisks,
                        compact: true,
                        rows: [
                          for (final row in diskSpec)
                            HealthSpecRow(label: row.$1, value: row.$2),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'disk',
                sectionId: 'processes',
                title: texts.detailsTopProcesses,
                builder: (context) => SizedBox(
                  height: _kProcessInventoryHeight,
                  child: _ProcessList(
                    processes: s?.topDisk ?? const [],
                    kind: HealthPanelKind.disk,
                    compact: true,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _diskPanelVolumeTitle(HealthVolume v) {
  final id = v.id.trim().isEmpty ? v.mountPoint.trim() : v.id.trim();
  final label = v.label.trim();
  return label.isEmpty ? id : '$id · $label';
}

String _diskPanelVolumeUnavailable(PulseLocalizations texts, HealthVolume v) {
  return switch (v.kind) {
    HealthDriveKind.remote => texts.panelNetwork,
    HealthDriveKind.removable || HealthDriveKind.cdrom => texts.detailsNoMedia,
    _ => kUnavailableDash,
  };
}

extension on String {
  String ifEmpty(String fallback) => trim().isEmpty ? fallback : this;
}

/// Phase 3 Hardware sensors panel — SpecRow layout; honest Not supported.
class _HardwarePanelBody extends StatelessWidget {
  const _HardwarePanelBody({required this.view});
  final HealthViewState view;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final s = view.sample;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            children: [
              _healthPulseSection(
                context: context,
                kind: 'hardware',
                sectionId: 'sensors',
                title: texts.detailsSensors,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsCpuPackageTemperature,
                      value: formatTempC(
                        texts,
                        s?.hasCpuTempC ?? false,
                        s?.cpuTempC ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsCpuFrequency,
                      value: formatMhzOrNotSupported(
                        texts,
                        s?.hasCpuCurrentMhz ?? false,
                        s?.cpuCurrentMhz ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsGpuTemperature,
                      value: formatTempC(
                        texts,
                        s?.hasGpuTempC ?? false,
                        s?.gpuTempC ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsSsdTemperature,
                      value: formatTempC(
                        texts,
                        s?.hasSsdTempC ?? false,
                        s?.ssdTempC ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsGpuHotspot,
                      value: texts.notSupported,
                    ),
                    HealthSpecRow(
                      label: texts.detailsVramTemperature,
                      value: texts.notSupported,
                    ),
                    HealthSpecRow(
                      label: texts.detailsSmartHealth,
                      value: formatSmartHealth(
                        texts,
                        s?.hasDiskSmartOk ?? false,
                        s?.diskSmartOk ?? false,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsPowerOnTime,
                      value: formatPowerOnHours(
                        texts,
                        s?.hasDiskPowerOnHours ?? false,
                        s?.diskPowerOnHours ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsDataRead,
                      value: s?.hasDiskTotalBytesRead == true
                          ? formatBytesBinary(texts, s!.diskTotalBytesRead)
                          : texts.notSupported,
                    ),
                    HealthSpecRow(
                      label: texts.detailsDataWritten,
                      value: s?.hasDiskTotalBytesWritten == true
                          ? formatBytesBinary(texts, s!.diskTotalBytesWritten)
                          : texts.notSupported,
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'hardware',
                sectionId: 'motherboard',
                title: texts.detailsMotherboard,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsMotherboardTemperature,
                      value: texts.notSupported,
                    ),
                    HealthSpecRow(
                      label: texts.detailsVrmTemperature,
                      value: texts.notSupported,
                    ),
                    HealthSpecRow(
                      label: texts.detailsCpuVoltage,
                      value: texts.notSupported,
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'hardware',
                sectionId: 'cooling',
                title: texts.detailsCooling,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsChassisFans,
                      value: texts.notSupported,
                    ),
                    HealthSpecRow(
                      label: texts.detailsGpuFan,
                      value: formatRpm(
                        texts,
                        s?.hasGpuFanRpm ?? false,
                        s?.gpuFanRpm ?? 0,
                      ),
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'hardware',
                sectionId: 'power',
                title: texts.detailsPower,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsCpuPower,
                      value: texts.notSupported,
                    ),
                    HealthSpecRow(
                      label: texts.detailsGpuPower,
                      value: formatPercentOrNotSupported(
                        texts,
                        s?.hasGpuPowerPercent ?? false,
                        s?.gpuPowerPercent ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsGpuPowerWatts,
                      value: texts.notSupported,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _NetworkPanelBody extends StatelessWidget {
  const _NetworkPanelBody({required this.view, this.inventory});
  final HealthViewState view;
  final ProcessInventoryStore? inventory;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final s = view.sample;
    final i = view.info;
    final store = inventory;
    final adapter = i?.activeNetworkAdapter.trim() ?? '';
    final downloadValue = s?.hasNetDownloadBps == true
        ? formatThroughputBps(texts, s!.netDownloadBps)
        : kUnavailableDash;
    final uploadValue = s?.hasNetUploadBps == true
        ? formatThroughputBps(texts, s!.netUploadBps)
        : kUnavailableDash;

    final hasWifi = (s?.netSsid.trim().isNotEmpty ?? false) ||
        (s?.netWifiChannel.trim().isNotEmpty ?? false) ||
        (s?.hasNetSignalPercent ?? false);

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            children: [
              _healthPulseSection(
                context: context,
                kind: 'network',
                sectionId: 'overview',
                title: texts.detailsOverview,
                builder: (context) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    HealthSpecSection(
                      compact: true,
                      rows: [
                        HealthSpecRow(
                          label: texts.detailsAdapter,
                          value: adapter.isEmpty ? kUnavailableDash : adapter,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _NetworkHeroValues(
                      download: downloadValue,
                      upload: uploadValue,
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'network',
                sectionId: 'live_traffic',
                title: texts.detailsLiveTraffic,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsPeakDownload,
                      value: s?.hasNetPeakDownloadBps == true
                          ? formatThroughputBps(texts, s!.netPeakDownloadBps)
                          : kUnavailableDash,
                    ),
                    HealthSpecRow(
                      label: texts.detailsPeakUpload,
                      value: s?.hasNetPeakUploadBps == true
                          ? formatThroughputBps(texts, s!.netPeakUploadBps)
                          : kUnavailableDash,
                    ),
                    HealthSpecRow(
                      label: texts.detailsAverageDownload,
                      value: s?.hasNetAvgDownloadBps == true
                          ? formatThroughputBps(texts, s!.netAvgDownloadBps)
                          : kUnavailableDash,
                    ),
                    HealthSpecRow(
                      label: texts.detailsAverageUpload,
                      value: s?.hasNetAvgUploadBps == true
                          ? formatThroughputBps(texts, s!.netAvgUploadBps)
                          : kUnavailableDash,
                    ),
                    HealthSpecRow(
                      label: texts.detailsUtilization,
                      value: formatPercentOrDash(
                        texts,
                        s?.hasNetUtilizationPercent ?? false,
                        s?.netUtilizationPercent ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsConnectionTime,
                      value: formatConnectionDuration(
                        texts,
                        s?.hasNetConnectionMs ?? false,
                        s?.netConnectionMs ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsBytesSent,
                      value: formatBytesOrDash(
                        texts,
                        s?.hasNetBytesSent ?? false,
                        s?.netBytesSent ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsBytesReceived,
                      value: formatBytesOrDash(
                        texts,
                        s?.hasNetBytesReceived ?? false,
                        s?.netBytesReceived ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsPacketsSent,
                      value: formatCount(
                        texts,
                        s?.hasNetPacketsSent ?? false,
                        s?.netPacketsSent ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsPacketsReceived,
                      value: formatCount(
                        texts,
                        s?.hasNetPacketsReceived ?? false,
                        s?.netPacketsReceived ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsErrors,
                      value: formatCount(
                        texts,
                        s?.hasNetErrors ?? false,
                        s?.netErrors ?? 0,
                      ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsDrops,
                      value: formatCount(
                        texts,
                        s?.hasNetDrops ?? false,
                        s?.netDrops ?? 0,
                      ),
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'network',
                sectionId: 'connection',
                title: texts.detailsConnection,
                builder: (context) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    HealthSpecSection(
                      compact: true,
                      rows: [
                        HealthSpecRow(
                          label: 'IPv4',
                          value: orDash(s?.ipv4),
                        ),
                        HealthSpecRow(
                          label: 'IPv6',
                          value: orDash(s?.ipv6),
                        ),
                        HealthSpecRow(
                          label: texts.detailsGateway,
                          value: orDash(s?.gateway),
                        ),
                        HealthSpecRow(
                          label: 'DNS',
                          value: orDash(s?.dns),
                        ),
                        HealthSpecRow(
                          label: 'DHCP',
                          value: i == null
                              ? kUnavailableDash
                              : formatEnabledOrDash(
                                  texts,
                                  i.hasNetDhcp,
                                  i.netDhcpEnabled,
                                ),
                        ),
                        HealthSpecRow(
                          label: texts.detailsDhcpServer,
                          value: orDash(i?.netDhcpServer),
                        ),
                        HealthSpecRow(
                          label: texts.detailsLeaseObtained,
                          value: i == null
                              ? kUnavailableDash
                              : formatUnixMsDateTime(
                                  i.hasNetLeaseObtained,
                                  i.netLeaseObtainedUnixMs,
                                ),
                        ),
                        HealthSpecRow(
                          label: texts.detailsLeaseExpires,
                          value: i == null
                              ? kUnavailableDash
                              : formatUnixMsDateTime(
                                  i.hasNetLeaseExpires,
                                  i.netLeaseExpiresUnixMs,
                                ),
                        ),
                      ],
                    ),
                    if (hasWifi) ...[
                      const SizedBox(height: 12),
                      HealthSpecSection(
                        title: texts.detailsWireless,
                        compact: true,
                        rows: [
                          HealthSpecRow(
                            label: 'SSID',
                            value: orDash(s?.netSsid),
                          ),
                          HealthSpecRow(
                            label: texts.detailsSignal,
                            value: s?.hasNetSignalPercent == true
                                ? texts.asPercent(s!.netSignalPercent)
                                : kUnavailableDash,
                          ),
                          HealthSpecRow(
                            label: texts.detailsWifiChannel,
                            value: orDash(s?.netWifiChannel),
                          ),
                          HealthSpecRow(
                            label: texts.detailsFrequency,
                            value: orDash(s?.netWifiFrequency),
                          ),
                          HealthSpecRow(
                            label: texts.detailsSecurity,
                            value: wordOrDash(texts, s?.netWifiSecurity),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'network',
                sectionId: 'adapter',
                title: texts.detailsAdapter,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsManufacturer,
                      value: orDash(i?.netManufacturer),
                    ),
                    HealthSpecRow(
                      label: texts.detailsDescription,
                      value: orDash(i?.netDescription),
                    ),
                    HealthSpecRow(
                      label: texts.detailsMacAddress,
                      value: orDash(i?.netMacAddress),
                    ),
                    HealthSpecRow(
                      label: 'MTU',
                      value: i == null
                          ? kUnavailableDash
                          : formatCount(texts, i.hasNetMtu, i.netMtu),
                    ),
                    HealthSpecRow(
                      label: texts.detailsConnectionType,
                      value: wordOrDash(texts, i?.netConnectionType),
                    ),
                    HealthSpecRow(
                      label: texts.detailsLinkSpeed,
                      value: i == null
                          ? kUnavailableDash
                          : formatLinkSpeedBps(
                              texts,
                              i.hasNetLinkSpeedBps,
                              i.netLinkSpeedBps,
                            ),
                    ),
                    HealthSpecRow(
                      label: texts.detailsDuplex,
                      value: orDash(i?.netDuplex),
                    ),
                    HealthSpecRow(
                      label: texts.detailsInterfaceIndex,
                      value: i == null
                          ? kUnavailableDash
                          : formatCount(texts, i.hasNetIfIndex, i.netIfIndex),
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'network',
                sectionId: 'driver',
                title: texts.detailsDriver,
                builder: (context) => HealthSpecSection(
                  compact: true,
                  rows: [
                    HealthSpecRow(
                      label: texts.detailsDriverVersion,
                      value: orDash(i?.netDriverVersion),
                    ),
                    HealthSpecRow(
                      label: texts.detailsDriverDate,
                      value: orDash(i?.netDriverDate),
                    ),
                  ],
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'network',
                sectionId: 'processes',
                title: store == null
                    ? texts.detailsProcesses
                    : texts.detailsProcessCount(store.totalCount),
                builder: (context) => SizedBox(
                  height: _kProcessInventoryHeight,
                  child: store == null
                      ? _ProcessList(
                          processes: s?.topNetwork ?? const [],
                          kind: HealthPanelKind.network,
                          compact: true,
                        )
                      : ProcessInventoryList(
                          store: store,
                          compact: true,
                          groupSort: ProcessGroupSort.networkDescending,
                          metrics: ProcessListMetrics.network,
                        ),
                ),
              ),
              _healthPulseSection(
                context: context,
                kind: 'network',
                sectionId: 'activity',
                title: texts.detailsActivity,
                defaultExpanded: false,
                builder: (context) => SizedBox(
                  height: 100,
                  child: Row(
                    children: [
                      Expanded(
                        child: _MiniCoreSparkline(
                          label: texts.detailsDownload,
                          values: view.downloadHistory,
                          color: resourceColor(HealthPanelKind.network),
                          maximum: ChartMaximum.network(
                            view.downloadHistory.fold(0, math.max),
                          ),
                          compact: true,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _MiniCoreSparkline(
                          label: texts.detailsUpload,
                          values: view.uploadHistory,
                          color: resourceColor(HealthPanelKind.network),
                          maximum: ChartMaximum.network(
                            view.uploadHistory.fold(0, math.max),
                          ),
                          compact: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DetailsHeader extends StatelessWidget {
  const _DetailsHeader({
    required this.title,
    required this.onClose,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: PulseTokens.textTertiary,
                          height: 1.35,
                        ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: texts.actionClose,
            onPressed: onClose,
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            icon: Icon(
              LucideIcons.x,
              size: 17,
              semanticLabel: texts.detailsClose,
            ),
          ),
        ],
      ),
    );
  }
}

class _UsageGauge extends StatelessWidget {
  const _UsageGauge({
    required this.kind,
    required this.percent,
    required this.label,
    this.compact = false,
  });

  final HealthPanelKind kind;
  final double? percent;
  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final pct = percent?.clamp(0.0, 100.0);
    final size = compact ? 96.0 : 148.0;
    final valueText =
        pct != null ? texts.asPercent(pct) : kUnavailableDash;
    final semanticsLabel = pct != null
        ? texts.detailsRingPercent(label, texts.decimal(pct))
        : texts.detailsRingUnavailable(label);
    return Semantics(
      label: semanticsLabel,
      value: valueText,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: _UsageDonutPainter(
                percent: pct ?? 0,
                hasValue: pct != null,
                accent: resourceColor(kind),
                track: PulseTokens.strokeSubtle,
                strokeWidth: compact ? 8 : 11,
              ),
              child: Center(
                child: Text(
                  valueText,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontSize: compact ? 20 : 28,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.6,
                        color: PulseTokens.textPrimary,
                      ),
                ),
              ),
            ),
          ),
          SizedBox(height: compact ? 6 : 12),
          SizedBox(
            width: size,
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: PulseTokens.textSecondary,
                    fontWeight: FontWeight.w500,
                    fontSize: compact ? 11.5 : null,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UsageDonutPainter extends CustomPainter {
  _UsageDonutPainter({
    required this.percent,
    required this.hasValue,
    required this.accent,
    required this.track,
    this.strokeWidth = 11.0,
  });

  final double percent;
  final bool hasValue;
  final Color accent;
  final Color track;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);

    if (!hasValue || percent <= 0) return;

    final sweep = (percent / 100.0).clamp(0.0, 1.0) * math.pi * 2;
    final fillPaint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    // Start at top (-pi/2).
    canvas.drawArc(rect, -math.pi / 2, sweep, false, fillPaint);
  }

  @override
  bool shouldRepaint(covariant _UsageDonutPainter oldDelegate) {
    return oldDelegate.percent != percent ||
        oldDelegate.hasValue != hasValue ||
        oldDelegate.accent != accent ||
        oldDelegate.track != track ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

class _NetworkHeroValues extends StatelessWidget {
  const _NetworkHeroValues({
    required this.download,
    required this.upload,
  });

  final String download;
  final String upload;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    return Row(
      children: [
        Expanded(
          child: _ThroughputHero(
            label: texts.detailsDownload,
            value: download,
            icon: LucideIcons.download,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _ThroughputHero(
            label: texts.detailsUpload,
            value: upload,
            icon: LucideIcons.upload,
          ),
        ),
      ],
    );
  }
}

class _ThroughputHero extends StatelessWidget {
  const _ThroughputHero({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label $value',
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        decoration: BoxDecoration(
          color: PulseTokens.surface.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(PulseTokens.radiusMd),
          border: Border.all(color: PulseTokens.strokeSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 14, color: PulseTokens.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: PulseTokens.textTertiary,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Tooltip(
              message: value,
              waitDuration: const Duration(milliseconds: 450),
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: PulseTokens.textPrimary,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.4,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpecList extends StatelessWidget {
  const _SpecList({required this.rows, this.compact = false});

  final List<(String, String)> rows;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    if (rows.isEmpty) {
      return Center(
        child: Text(
          texts.detailsEmpty,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: PulseTokens.textTertiary,
              ),
        ),
      );
    }
    return Column(
      mainAxisAlignment:
          compact ? MainAxisAlignment.center : MainAxisAlignment.start,
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) SizedBox(height: compact ? 5 : 10),
          Builder(
            builder: (context) {
              final label = rows[i].$1;
              final value = rows[i].$2;
              final isPlaceholder =
                  value == texts.notSupported || value == kUnavailableDash;
              final valueText = Text(
                value,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: isPlaceholder
                          ? PulseTokens.textDisabled
                          : PulseTokens.textPrimary,
                      fontWeight: FontWeight.w500,
                      fontSize: compact ? 11.5 : null,
                    ),
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: PulseTokens.textTertiary,
                            fontSize: compact ? 11.5 : null,
                          ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: isPlaceholder
                        ? valueText
                        : Tooltip(
                            message: value,
                            waitDuration: const Duration(milliseconds: 450),
                            child: valueText,
                          ),
                  ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

class _ProcessList extends StatelessWidget {
  const _ProcessList({
    required this.processes,
    required this.kind,
    this.compact = false,
  });

  final List<HealthProcessEntry> processes;
  final HealthPanelKind kind;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    if (processes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            texts.detailsNoTopProcesses,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: PulseTokens.textTertiary,
                  height: 1.45,
                ),
          ),
        ),
      );
    }

    final primaryLabel = kind.titleIn(texts);
    final secondaryLabel = processSecondaryColumn(kind)?.titleIn(texts);
    final shown = processes.take(5).toList();

    final rows = Column(
      children: [
        for (var i = 0; i < shown.length; i++) ...[
          if (i > 0) SizedBox(height: compact ? 4 : 8),
          if (compact)
            Expanded(
              child: _ProcessRow(
                entry: shown[i],
                kind: kind,
                compact: compact,
              ),
            )
          else
            _ProcessRow(entry: shown[i], kind: kind),
        ],
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ProcessColumnHeader(
          primaryLabel: primaryLabel,
          secondaryLabel: secondaryLabel,
        ),
        SizedBox(height: compact ? 4 : 8),
        if (compact) Expanded(child: rows) else rows,
      ],
    );
  }
}

class _ProcessColumnHeader extends StatelessWidget {
  const _ProcessColumnHeader({
    required this.primaryLabel,
    this.secondaryLabel,
  });

  final String primaryLabel;
  final String? secondaryLabel;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: PulseTokens.textDisabled,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        );
    return Row(
      children: [
        Expanded(
          child: Text(texts.columnProcess, style: style),
        ),
        SizedBox(
          width: 72,
          child: Text(
            primaryLabel,
            textAlign: TextAlign.right,
            style: style,
          ),
        ),
        if (secondaryLabel != null)
          SizedBox(
            width: 72,
            child: Text(
              secondaryLabel!,
              textAlign: TextAlign.right,
              style: style,
            ),
          ),
      ],
    );
  }
}

class _ProcessRow extends StatelessWidget {
  const _ProcessRow({
    required this.entry,
    required this.kind,
    this.compact = false,
  });

  final HealthProcessEntry entry;
  final HealthPanelKind kind;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final name = entry.name.trim().isEmpty ? kUnavailableDash : entry.name;
    final metric = formatProcessPrimaryMetric(texts, entry, kind);
    final secondary = formatProcessSecondaryMetric(texts, entry, kind);
    final showSecondary = processSecondaryColumn(kind) != null;
    // Match ProcessInventoryList row icons (20 logical px).
    const iconSize = 20.0;
    final secondaryValue = secondary ?? kUnavailableDash;

    Widget metricText(String text, Color color) {
      final child = Text(
        text,
        textAlign: TextAlign.right,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: color,
              fontSize: compact ? 12 : null,
            ),
      );
      if (text == kUnavailableDash || text == texts.notSupported) return child;
      return Tooltip(
        message: text,
        waitDuration: const Duration(milliseconds: 450),
        child: child,
      );
    }

    return Row(
      children: [
        ProcessAppIcon(
          path: entry.path,
          name: name,
          pid: entry.pid,
          size: iconSize,
        ),
        SizedBox(width: compact ? 8 : 10),
        Expanded(
          child: Tooltip(
            message: name,
            waitDuration: const Duration(milliseconds: 450),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: PulseTokens.textPrimary,
                    fontWeight: FontWeight.w500,
                    fontSize: compact ? 12 : null,
                  ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: compact ? 56 : 72,
          child: metricText(metric, PulseTokens.textSecondary),
        ),
        if (showSecondary)
          SizedBox(
            width: compact ? 56 : 72,
            child: metricText(secondaryValue, PulseTokens.textTertiary),
          ),
      ],
    );
  }
}

class _CoreHistoryGrid extends StatelessWidget {
  const _CoreHistoryGrid({
    required this.histories,
    required this.color,
    this.labels,
    this.compact = false,
  });

  final List<List<double>> histories;
  final Color color;

  /// Custom tile labels (e.g. GPU engine names); defaults to "Core N".
  final List<String>? labels;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = histories.length;
        if (count == 0) {
          return Center(
            child: Text(
              texts.detailsCollectingHistory,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: PulseTokens.textTertiary,
                  ),
            ),
          );
        }

        final gap = compact ? 6.0 : 10.0;
        final minTileHeight = compact ? 36.0 : 52.0;
        final maxColumns = compact ? 6 : 4;

        // Grow columns until tiles fit the available height (any core count).
        var columns = count <= 4 ? 2 : 3;
        columns = columns.clamp(1, maxColumns);
        for (var c = columns; c <= maxColumns; c++) {
          final rows = (count / c).ceil();
          final tileH =
              (constraints.maxHeight - gap * (rows - 1).clamp(0, 99)) / rows;
          if (tileH >= minTileHeight || c == maxColumns) {
            columns = c;
            if (tileH >= minTileHeight) break;
          }
        }

        final rows = (count / columns).ceil().clamp(1, 999);
        final availableH = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : minTileHeight * rows;
        final rawTileH =
            (availableH - gap * (rows - 1).clamp(0, 999)) / rows;
        final needsScroll = rawTileH < minTileHeight;
        final tileHeight = needsScroll
            ? minTileHeight
            : rawTileH.clamp(minTileHeight, availableH);
        final tileWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;

        final grid = Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var i = 0; i < count; i++)
              SizedBox(
                width: tileWidth,
                height: tileHeight,
                child: _MiniCoreSparkline(
                  label: labels != null && i < labels!.length
                      ? labels![i]
                      : texts.detailsCore('${i + 1}'),
                  values: histories[i],
                  color: color,
                  maximum: ChartMaximum.percent,
                  compact: compact,
                ),
              ),
          ],
        );

        if (!needsScroll) return grid;
        return SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: grid,
        );
      },
    );
  }
}

class _MiniCoreSparkline extends StatelessWidget {
  const _MiniCoreSparkline({
    required this.label,
    required this.values,
    required this.color,
    required this.maximum,
    this.compact = false,
  });

  final String label;
  final List<double> values;
  final Color color;
  final ChartMaximum maximum;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    return Container(
      padding: EdgeInsets.fromLTRB(
        compact ? 8 : 10,
        compact ? 4 : 8,
        compact ? 8 : 10,
        compact ? 4 : 8,
      ),
      decoration: BoxDecoration(
        color: PulseTokens.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(PulseTokens.radiusSm),
        border: Border.all(color: PulseTokens.strokeSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            texts.chartMaximum(label, maximum.labelIn(texts)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: PulseTokens.textTertiary,
                  fontSize: compact ? 10 : null,
                  height: 1.1,
                ),
          ),
          SizedBox(height: compact ? 2 : 6),
          Expanded(
            child: values.length < 2
                ? Center(
                    child: Text(
                      kUnavailableDash,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: PulseTokens.textDisabled,
                          ),
                    ),
                  )
                : CustomPaint(
                    painter: HealthSparklinePainter(
                      values: values,
                      color: color,
                      maximum: maximum.value,
                    ),
                    child: const SizedBox.expand(),
                  ),
          ),
        ],
      ),
    );
  }
}

class _HistorySparkline extends StatelessWidget {
  const _HistorySparkline({
    required this.values,
    required this.color,
    required this.maximum,
    this.fillHeight = false,
  });

  final List<double> values;
  final Color color;

  /// Value at the top edge.
  final double maximum;
  final bool fillHeight;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    if (values.length < 2) {
      return Center(
        child: Text(
          texts.detailsCollectingHistory,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: PulseTokens.textTertiary,
              ),
        ),
      );
    }

    if (fillHeight) {
      return CustomPaint(
        painter: HealthSparklinePainter(
          values: values,
          color: color,
          maximum: maximum,
        ),
        child: const SizedBox.expand(),
      );
    }

    return SizedBox(
      height: 88,
      width: double.infinity,
      child: CustomPaint(
        painter: HealthSparklinePainter(
          values: values,
          color: color,
          maximum: maximum,
        ),
      ),
    );
  }
}

/// Slides [child] in at the right edge and out again when it is null. A child
/// with another key replaces the one before.
class HealthSidePanelHost extends StatelessWidget {
  const HealthSidePanelHost({super.key, required this.child});

  static const double width = 420;

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return ClipRect(
      child: AnimatedAlign(
        duration: still ? Duration.zero : PulseTokens.motionSlow,
        curve: PulseTokens.motionEmphasized,
        alignment: Alignment.centerRight,
        widthFactor: child == null ? 0 : 1,
        child: SizedBox(
          width: width,
          child: AnimatedSwitcher(
            duration: still ? Duration.zero : PulseTokens.motionNormal,
            switchInCurve: PulseTokens.motionCurve,
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}
