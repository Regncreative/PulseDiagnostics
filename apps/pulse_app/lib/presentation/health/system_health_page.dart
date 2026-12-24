import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../application/health_navigation.dart';
import '../../application/moment_controller.dart';
import '../../app/theme/pulse_theme.dart';
import '../../features/explanations/explanation_translations.dart';
import '../../features/history/busiest_resource.dart';
import '../../features/history/widgets/moment_rows.dart';
import '../../ipc/pulse_ipc_client.dart';
import '../../l10n/l10n.dart';
import '../components/pulse_app_bar.dart';
import '../components/pulse_button.dart';
import '../components/pulse_empty_state.dart';
import '../components/pulse_loading.dart';
import '../components/pulse_page_headline.dart';
import '../components/pulse_segmented_control.dart';
import '../components/service_lifecycle_controls.dart';
import '../utils/pulse_user_errors.dart';
import 'health_sentence.dart';
import 'health_view_models.dart';
import 'resource_usage.dart';
import 'widgets/all_apps_table.dart';
import 'widgets/health_details_panel.dart';
import 'widgets/live_rows.dart';
import 'widgets/process_inventory/app_group_engine.dart';
import 'widgets/process_inventory/process_inventory_store.dart';
import 'widgets/process_inventory/selected_process_details.dart';

enum _HealthList { whoUsesWhat, allApps }

/// What the PC is doing now, or did at the moment picked in the time bar: one
/// sentence, five resources on fixed scales and the apps behind them
/// (ADR-018 B3).
class SystemHealthPage extends StatefulWidget {
  const SystemHealthPage({super.key, required this.title});

  final String title;

  @override
  State<SystemHealthPage> createState() => _SystemHealthPageState();
}

class _SystemHealthPageState extends State<SystemHealthPage> {
  /// Of the rows and of the list of apps beside open details.
  static const double _contentMinWidth = 950;

  /// Seconds after which the values say what keeps the PC busy.
  static const int _settlingSamples = 5;

  PulseIpcClient? _ipc;
  HealthNavigation? _healthNav;
  StreamSubscription<HealthUpdate>? _healthSub;
  IpcConnectionState? _lastState;
  final _view = HealthViewState();
  final _processInventory = ProcessInventoryStore();
  Timer? _appWindowTimer;
  bool _loading = false;
  LocalText? _error;
  bool _monitoring = false;
  HealthPanelKind? _selectedPanel;
  _HealthList _list = _HealthList.whoUsesWhat;
  final _usage = AppUsageAverager();

  /// Null until the first list of processes has arrived.
  List<RunningApp>? _apps;

  /// The open row of now. It is picked when the page opens and then stays, so
  /// that no row moves by itself while somebody reads.
  HealthPanelKind? _liveRow;
  bool _choseLiveRow = false;

  /// The open row of a picked moment, once the user has chosen one.
  HealthPanelKind? _chosenRow;

  /// The row open last; quiet moments keep it.
  HealthPanelKind _openRow = HealthPanelKind.cpu;

  /// False while another page is open: samples are then only recorded.
  bool _visible = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible && !_visible) {
      _refreshApps();
      if (!_choseLiveRow) _liveRow = null;
    }
    _visible = visible;

    final ipc = context.read<PulseIpcClient>();
    if (!identical(_ipc, ipc)) {
      _ipc?.removeListener(_onIpcChanged);
      _healthSub?.cancel();
      _ipc = ipc;
      _ipc!.addListener(_onIpcChanged);
      _healthSub = _ipc!.healthUpdates.listen(_onHealthSample);
      _onIpcChanged();
    }

    final healthNav = context.read<HealthNavigation>();
    if (!identical(_healthNav, healthNav)) {
      _healthNav?.removeListener(_onHealthNavigation);
      _healthNav = healthNav;
      _healthNav!.addListener(_onHealthNavigation);
      _onHealthNavigation();
    }
  }

  @override
  void dispose() {
    _appWindowTimer?.cancel();
    _healthSub?.cancel();
    _ipc?.removeListener(_onIpcChanged);
    _healthNav?.removeListener(_onHealthNavigation);
    _processInventory.dispose();
    if (_monitoring) {
      unawaited(_ipc?.stopHealthMonitoring());
    }
    super.dispose();
  }

  void _onHealthNavigation() {
    if (_healthNav?.requestOverview == true) {
      _healthNav?.consumeOverview();
      if (!mounted) return;
      setState(_closeSidePanel);
      return;
    }
    final pending = _healthNav?.pendingPanel;
    if (pending == null) return;
    _healthNav?.consume();
    if (!mounted) return;
    // The details show what is measured now.
    context.read<MomentController>().backToNow();
    setState(() {
      _selectedPanel = pending;
      if (kChartedResources.contains(pending)) _setLiveRow(pending);
    });
  }

  void _onHealthSample(HealthUpdate update) {
    if (!mounted) return;
    _view.applySample(update.sample);
    final inventory = update.processInventory;
    if (inventory != null) {
      _processInventory.applyUpdate(inventory);
      _usage.add(_processInventory.allEntries());
    }
    _loading = false;
    _error = null;
    if (_visible) setState(_refreshApps);
  }

  void _refreshApps() {
    if (_processInventory.totalCount == 0) return;
    _apps = _usage.usageOf(
      AppGroupEngine.build(context.l10n, _processInventory),
      _processInventory.entry,
    );
  }

  void _ensureAppWindowTimer() {
    _appWindowTimer?.cancel();
    _appWindowTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(_processInventory.refreshAppWindows());
    });
    unawaited(_processInventory.refreshAppWindows());
  }

  void _onIpcChanged() {
    final state = _ipc!.status.state;
    if (_lastState == state) return;
    final previous = _lastState;
    _lastState = state;
    final becameConnected = state == IpcConnectionState.connected &&
        previous != IpcConnectionState.connected;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (becameConnected) {
        unawaited(_loadHealth());
        _ensureAppWindowTimer();
      } else if (state == IpcConnectionState.disconnected ||
          state == IpcConnectionState.error) {
        _appWindowTimer?.cancel();
        setState(() {
          _view.info = null;
          _view.sample = null;
          _view.cpuHistory.clear();
          _view.memoryHistory.clear();
          _view.gpuHistory.clear();
          _view.diskHistory.clear();
          _view.downloadHistory.clear();
          _view.uploadHistory.clear();
          _view.coreHistories.clear();
          _processInventory.clear();
          _usage.clear();
          _apps = null;
          _selectedPanel = null;
          _loading = false;
          _error = null;
        });
      }
    });
  }

  Future<void> _loadHealth() async {
    final ipc = _ipc;
    if (ipc == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final snapshot = await ipc.getHealthSnapshot();
      if (!mounted) return;
      setState(() {
        _view.applySnapshot(snapshot);
        _loading = false;
      });
      await ipc.startHealthMonitoring();
      if (!mounted) return;
      _monitoring = true;
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = PulseUserErrors.fromObject(e);
      });
    }
  }

  void _toggleDetails(HealthPanelKind kind) {
    setState(() {
      final open = _selectedPanel == kind;
      _closeSidePanel();
      if (!open) _selectedPanel = kind;
    });
  }

  void _closeSidePanel() {
    _selectedPanel = null;
    _processInventory.select(null);
  }

  void _showList(_HealthList list) {
    setState(() {
      _list = list;
      // Details of a process belong to the list of all apps.
      if (_selectedPanel == null) _processInventory.select(null);
    });
  }

  void _selectProcess(int pid) {
    setState(() {
      _selectedPanel = null;
      _processInventory.select(pid);
    });
  }

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    Theme.of(context);
    final state = context.select<PulseIpcClient, IpcConnectionState>(
      (c) => c.status.state,
    );
    final offline = state == IpcConnectionState.disconnected ||
        state == IpcConnectionState.error;
    final waiting = state == IpcConnectionState.connecting ||
        (_loading && _view.sample == null);
    final failed = _error != null && _view.sample == null;
    if (!offline && !waiting && !failed) {
      final moment = context.watch<MomentController>();
      if (moment.isNow) _chosenRow = null;
      return moment.isNow
          ? _buildLive(context, moment)
          : _buildMoment(context, moment);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PulseAppBar(title: widget.title),
        Expanded(
          child: offline
              ? ServiceOfflineRecovery(
                  titleFallback: texts.healthOffline,
                )
              : waiting
                  ? const _HealthConnectingState()
                  : PulseEmptyState(
                      useBrandIllustration: true,
                      title: texts.healthLoadFailed,
                      message: _error!(texts),
                      actionLabel: texts.actionRetry,
                      onAction: _loadHealth,
                    ),
        ),
      ],
    );
  }

  void _setLiveRow(HealthPanelKind kind) {
    _liveRow = kind;
    _choseLiveRow = true;
  }

  void _chooseLiveRow(HealthPanelKind kind) {
    setState(() {
      _setLiveRow(kind);
      // Open details follow to the other resource.
      if (_selectedPanel != null) _selectedPanel = kind;
    });
    context.read<MomentController>().selectResource(kind);
  }

  /// Leads from a row to the app in the list of everything that runs.
  void _openApp(RunningApp app) {
    setState(() => _list = _HealthList.allApps);
    _selectProcess(app.group.representativePid);
  }

  void _chooseRow(HealthPanelKind kind) {
    setState(() => _chosenRow = kind);
    // The time bar shows the same resource.
    context.read<MomentController>().selectResource(kind);
  }

  /// Opens the resource that was busiest, unless the user has chosen one.
  HealthPanelKind _rowToOpen(MomentController moment) {
    if (_chosenRow case final chosen?) return _openRow = chosen;
    final (history, picked) = (moment.history, moment.pickedUnixMs);
    if (history == null || picked == null) return _openRow;
    return _openRow = busiestAround(
          history,
          picked,
          sideMinutes: MomentRows.sideMinutes,
        ) ??
        _openRow;
  }

  /// A recorded minute. PulseService keeps the five totals and the apps that
  /// used the most, so there are no details, processes or temperatures.
  Widget _buildMoment(BuildContext context, MomentController moment) {
    final texts = context.l10n;
    final history = moment.history;
    final sentence = moment.sentence(context.l10n, context.explanations);
    if (history == null || sentence == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PulsePageHeadline(
            title: moment.error == null
                ? texts.healthMomentLoading
                : texts.healthMomentFailed,
            detail: moment.error?.call(context.l10n) ?? '',
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PulsePageHeadline(
          title: sentence.title,
          detail: sentence.detail,
          actions: [
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                texts.healthMomentSides(MomentRows.sideMinutes),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
        ),
        Expanded(
          child: MomentRows(
            history: history,
            pickedUnixMs: moment.pickedUnixMs!,
            apps: moment.apps,
            waitingNote: moment.point == null
                ? texts.healthMomentNothing
                : texts.healthMomentApps,
            open: _rowToOpen(moment),
            onOpen: _chooseRow,
          ),
        ),
      ],
    );
  }

  Widget _buildLive(BuildContext context, MomentController moment) {
    final texts = context.l10n;
    final readings = ResourceReading.all(
      texts,
      _view,
      highestDisk: (moment.history?.highestDisk ?? 0).toDouble(),
      highestNetwork: (moment.history?.highestNetwork ?? 0).toDouble(),
    );
    final sentence = HealthSentence.of(texts, _view, _apps ?? const []);
    final hasSettled = _view.cpuHistory.length >= _settlingSamples;
    if (_visible && !_choseLiveRow && (_liveRow == null || !hasSettled)) {
      _liveRow = sentence.resource ?? kChartedResources.first;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PulsePageHeadline(
          title: sentence.title,
          detail: sentence.detail,
          icon: sentence.level == SystemStatusLevel.healthy
              ? null
              : LucideIcons.triangleAlert,
          iconColor: sentence.level == SystemStatusLevel.critical
              ? PulseTokens.error
              : PulseTokens.warning,
          actions: [
            PulseSegmentedControl<_HealthList>(
              segments: [
                PulseSegment(
                  value: _HealthList.whoUsesWhat,
                  label: texts.healthWhoUsesWhat,
                ),
                PulseSegment(
                  value: _HealthList.allApps,
                  label: texts.healthAllApps,
                ),
              ],
              selected: _list,
              onChanged: _showList,
            ),
            PulseButton(
              label: texts.panelHardware,
              icon: LucideIcons.thermometer,
              variant: PulseButtonVariant.secondary,
              tooltip: texts.healthHardwareHint,
              onPressed: () => _toggleDetails(HealthPanelKind.hardware),
            ),
          ],
        ),
        Expanded(
          child: _buildWithSidePanel(
            _list == _HealthList.whoUsesWhat
                ? LiveRows(
                    readings: readings,
                    apps: _apps,
                    open: _liveRow ?? kChartedResources.first,
                    onOpen: _chooseLiveRow,
                    onOpenDetails: _toggleDetails,
                    onOpenApp: _openApp,
                  )
                : AllAppsTable(
                    readings: readings,
                    apps: _apps,
                    selectedPid: _processInventory.selectedPid,
                    onSelect: _selectProcess,
                  ),
          ),
        ),
      ],
    );
  }

  Widget? _buildSidePanel() {
    final kind = _selectedPanel;
    if (kind != null) {
      return HealthDetailsPanel(
        key: ValueKey(kind),
        kind: kind,
        view: _view,
        onClose: () => setState(_closeSidePanel),
        processInventory: _processInventory,
      );
    }
    if (_list == _HealthList.allApps && _processInventory.selectedPid != null) {
      return DecoratedBox(
        key: const ValueKey('process'),
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: PulseTokens.strokeSubtle)),
        ),
        child: SelectedProcessDetails(
          store: _processInventory,
          onClose: () => setState(() {}),
        ),
      );
    }
    return null;
  }

  /// The details stand beside [content] when that keeps [_contentMinWidth],
  /// and above it in a smaller window.
  Widget _buildWithSidePanel(Widget content) {
    final texts = context.l10n;
    final panel = _buildSidePanel();
    return LayoutBuilder(
      builder: (context, constraints) {
        final beside = constraints.maxWidth - HealthSidePanelHost.width >=
            _contentMinWidth;
        return Stack(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: content),
                HealthSidePanelHost(child: beside ? panel : null),
              ],
            ),
            if (panel != null && !beside) ...[
              Positioned.fill(
                child: Semantics(
                  button: true,
                  label: texts.healthCloseDetails,
                  child: GestureDetector(
                    onTap: () => setState(_closeSidePanel),
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: 0.38),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: HealthSidePanelHost.width,
                child: ColoredBox(
                  color: PulseTokens.sidebarSolid,
                  child: panel,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _HealthConnectingState extends StatelessWidget {
  const _HealthConnectingState();

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: PulseTokens.spaceXl,
            vertical: PulseTokens.space2xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const PulseInlineSpinner(size: 28),
              const SizedBox(height: PulseTokens.spaceLg),
              Text(
                texts.healthConnecting,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontSize: 22,
                      letterSpacing: -0.3,
                    ),
              ),
              const SizedBox(height: 12),
              Text(
                texts.healthConnectingNote,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: PulseTokens.textSecondary,
                      height: 1.6,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
