import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../app/dev_flags.dart';
import '../../app/theme/pulse_theme.dart';
import '../../application/evtx_import_controller.dart';
import '../../application/metric_recording_controller.dart';
import '../../application/moment_controller.dart';
import '../../application/settings_controller.dart';
import '../../application/timeline_library_controller.dart';
import '../../application/timeline_session_controller.dart';
import '../../application/timeline_window_controller.dart';
import '../../features/channels/channel_display.dart';
import '../../features/explanations/explanation_translations.dart';
import '../../features/history/widgets/moment_apps.dart';
import '../../features/timeline/timeline_activity.dart';
import '../../features/privacy/personal_data_redactor.dart';
import '../../features/timeline/evtx_import.dart';
import '../../features/timeline/timeline_catch_up.dart';
import '../../features/timeline/timeline_display.dart';
import '../../features/timeline/timeline_export.dart';
import '../../features/timeline/timeline_incident_engine.dart';
import '../../features/timeline/timeline_empty_copy.dart';
import '../../features/timeline/timeline_query.dart';
import '../../features/timeline/widgets/timeline_event_row.dart';
import '../../ipc/pulse_ipc_client.dart';
import '../../platform/evtx_file_reader.dart';
import '../../platform/export_writer.dart';
import '../components/pulse_app_bar.dart';
import '../components/pulse_button.dart';
import '../components/pulse_empty_state.dart';
import '../components/pulse_loading.dart';
import '../components/pulse_page_headline.dart';
import '../components/service_lifecycle_controls.dart';
import '../utils/pulse_snack.dart';
import '../utils/pulse_user_errors.dart';
import 'manage_channels_dialog.dart';
import 'timeline_date_range_dialog.dart';
import 'timeline_event_list.dart';
import 'timeline_moment_header.dart';
import 'timeline_toolbar.dart';

/// What happened, and when (ADR-018 B3): the picked moment in a sentence, the
/// recorded resources around it, what Windows reported and which apps were
/// behind it. An opened .evtx file shows its events alone.
class TimelinePage extends StatefulWidget {
  const TimelinePage({super.key, required this.title});

  final String title;

  @override
  State<TimelinePage> createState() => _TimelinePageState();
}

class _TimelinePageState extends State<TimelinePage> {
  /// The opened event of an .evtx file. For this PC's events see
  /// [MomentController.openEvent].
  TimelineEvent? _openFileEvent;
  TimelineQuery _query = const TimelineQuery();
  final _listScrollController = ScrollController();
  final _providerFilterController = TextEditingController();
  final _eventIdFilterController = TextEditingController();
  final _processFilterController = TextEditingController();
  final _incidentEngine = TimelineIncidentEngine();
  final Set<String> _expandedIncidents = {};
  final _searchFocus = FocusNode();
  final _searchController = TextEditingController();
  bool _advancedFiltersOpen = false;
  bool _searchOpen = false;
  bool _filtersOpen = false;

  /// Shows events whose type the user hid (issue #25). Not saved: hidden
  /// types are hidden again next time.
  bool _showHiddenTypes = false;

  TimelineSessionController? _session;
  MomentController? _moment;
  TimelineEvent? _revealedEvent;
  EvtxImport? _shownImport;
  String? _lastTopEventId;
  int _lastEventCount = 0;

  bool get _filtersActive => _query.isActive;

  @override
  void initState() {
    super.initState();
    _listScrollController.addListener(_onScroll);
    // Visibility is owned by AppShell (IndexedStack keeps this State alive).
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = context.read<TimelineSessionController>();
    if (!identical(_session, session)) {
      _session = session;
      final events = session.events;
      _lastEventCount = events.length;
      _lastTopEventId = events.isNotEmpty ? events.first.eventId : null;
    }
    final moment = context.read<MomentController>();
    if (!identical(_moment, moment)) {
      _moment?.removeListener(_onMoment);
      _moment = moment..addListener(_onMoment);
    }
  }

  /// An event picked on a chart, the time bar or the History page scrolls
  /// into view once it is in the list.
  void _onMoment() {
    final event = _moment?.openEvent;
    if (event == null) _revealedEvent = null;
    if (event == null || event == _revealedEvent) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _moment?.openEvent != event) return;
      final items = _items;
      final listed = items.any((item) => switch (item) {
            TimelineLoneEventItem(event: final e) =>
              e.eventId == event.eventId,
            TimelineIncidentItem(:final incident) =>
              incident.events.any((e) => e.eventId == event.eventId),
            _ => false,
          });
      // Its window is still loading; the next notification comes then.
      if (!listed) return;
      _revealedEvent = event;
      TimelineEventList.reveal(
        _listScrollController,
        items,
        event,
        expandedIncidents: _expandedIncidents,
        isPinned: _isPinned,
      );
    });
  }

  /// The rows of the last build.
  List<TimelineListItem> _items = const [];

  bool _isPinned(TimelineEvent event) =>
      context.read<TimelineLibraryController>().isPinned(event.eventId);

  @override
  void dispose() {
    _moment?.removeListener(_onMoment);
    _listScrollController.removeListener(_onScroll);
    _listScrollController.dispose();
    _searchFocus.dispose();
    _searchController.dispose();
    _providerFilterController.dispose();
    _eventIdFilterController.dispose();
    _processFilterController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_listScrollController.hasClients) return;
    final atTop = _listScrollController.position.pixels <= 48;
    context.read<TimelineSessionController>().setStickToTop(atTop);
  }

  void _handleEventsChanged(TimelineSessionController session) {
    final events = session.events;
    final newTopId = events.isNotEmpty ? events.first.eventId : null;
    final isSingleLivePrepend = _lastTopEventId != null &&
        newTopId != null &&
        newTopId != _lastTopEventId &&
        events.length == _lastEventCount + 1 &&
        events.length > 1 &&
        events[1].eventId == _lastTopEventId;

    if (isSingleLivePrepend) {
      final stick = session.stickToTop;
      final beforePixels =
          _listScrollController.hasClients ? _listScrollController.offset : 0.0;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || !_listScrollController.hasClients) return;
        if (stick) {
          await _listScrollController.animateTo(
            0,
            duration: PulseTokens.motionFast,
            curve: PulseTokens.motionCurve,
          );
        } else {
          final target = beforePixels + TimelineEventRow.height;
          await _listScrollController.animateTo(
            target,
            duration: PulseTokens.motionFast,
            curve: PulseTokens.motionCurve,
          );
        }
      });
    }

    _lastEventCount = events.length;
    _lastTopEventId = newTopId;
  }

  Future<void> _jumpToNewest() async {
    context.read<TimelineSessionController>().setStickToTop(true);
    if (_listScrollController.hasClients) {
      await _listScrollController.animateTo(
        0,
        duration: PulseTokens.motionSlow,
        curve: PulseTokens.motionEmphasized,
      );
    }
  }

  /// Refresh on the row that marks a gap in the list.
  Future<void> _loadMissedEvents() async {
    try {
      final complete =
          await context.read<TimelineSessionController>().loadMissedEvents();
      if (complete || !mounted) return;
      PulseSnack.info(
        context,
        'Some events are still missing. Windows logged more than Pulse can '
        'load at once.',
      );
    } catch (e) {
      if (mounted) PulseSnack.error(context, PulseUserErrors.fromObject(e));
    }
  }

  bool get _viewingFile =>
      context.read<EvtxImportController>().current != null;

  /// What the page shows, before filters: the opened .evtx file's events, or
  /// this PC's in the time window. Pinned ones stay, whenever they were.
  List<TimelineEvent> get _shownEvents {
    final imported = context.read<EvtxImportController>().current;
    if (imported != null) return imported.events;
    final window = context.read<TimelineWindowController>();
    final session = context.read<TimelineSessionController>();
    return [
      for (final event in session.events)
        if (_isPinned(event) && !window.contains(event)) event,
      ...window.events,
    ];
  }

  TimelineEvent? get _openEvent => _viewingFile
      ? _openFileEvent
      : context.read<MomentController>().openEvent;

  /// The search also looks in the explanation on screen.
  bool _matches(TimelineEvent event) =>
      _query.matches(event, explanations: context.explanations);

  /// Closes the open event when a filter leaves it out.
  void _pruneSelection() {
    final open = _openEvent;
    if (open != null && !_matches(open)) _closeEvent();
  }

  void _closeEvent() {
    if (_viewingFile) {
      setState(() => _openFileEvent = null);
    } else {
      context.read<MomentController>().closeEvent();
    }
  }

  /// Opens [event], or closes it when it is open.
  void _toggleEvent(TimelineEvent event) {
    if (event.eventId == _openEvent?.eventId) {
      _closeEvent();
    } else if (_viewingFile) {
      setState(() => _openFileEvent = event);
    } else {
      // It was pressed, so it is in view already.
      _revealedEvent = event;
      context.read<MomentController>().openEventAt(event);
    }
  }

  void _onSeverity(TimelineSeverityFilter f) {
    setState(() {
      _query = _query.copyWith(severity: f);
      _pruneSelection();
    });
  }

  void _onSource(TimelineSourceFilter f) {
    setState(() {
      _query = _query.copyWith(source: f);
      _pruneSelection();
    });
  }

  void _onChannel(String channel) {
    setState(() {
      _query = _query.copyWith(channel: channel);
      _pruneSelection();
    });
  }

  /// Opens Manage channels; reloads the snapshot when the followed logs
  /// changed so their recent history shows up, not only new events.
  Future<void> _openManageChannels() async {
    final session = context.read<TimelineSessionController>();
    final changed = await showManageChannelsDialog(context);
    if (changed && mounted && !_viewingFile) {
      await session.reloadSnapshot();
      if (mounted) await context.read<TimelineWindowController>().reload();
    }
  }

  void _onCategory(TimelineCategoryFilter f) {
    setState(() {
      _query = _query.copyWith(category: f);
      _pruneSelection();
    });
  }

  /// The date filter of an opened file.
  void _onDateRange(TimelineDateRangeFilter f) {
    if (f == TimelineDateRangeFilter.custom) {
      unawaited(_pickCustomDateRange());
      return;
    }
    setState(() {
      _query = _query.copyWith(dateRange: f);
      _pruneSelection();
    });
  }

  /// Opens the from / to picker for the file or the time window; keeps what
  /// is shown when cancelled.
  Future<void> _pickCustomDateRange() async {
    final now = DateTime.now();
    final window = context.read<TimelineWindowController>();
    final from = _viewingFile ? _query.customFromUnixMs : window.fromUnixMs;
    final to = _viewingFile ? _query.customToUnixMs : window.toUnixMs;
    final picked = await showTimelineDateRangeDialog(
      context,
      initialFrom: from != null
          ? DateTime.fromMillisecondsSinceEpoch(from)
          : now.subtract(const Duration(hours: 1)),
      initialTo: to != null ? DateTime.fromMillisecondsSinceEpoch(to) : now,
    );
    if (picked == null || !mounted) return;
    // The picker works in minutes; include the whole "to" minute.
    final end = picked.to.add(const Duration(minutes: 1));
    if (!_viewingFile) {
      window.setCustomRange(picked.from, end);
      return;
    }
    setState(() {
      _query = _query.copyWith(
        dateRange: TimelineDateRangeFilter.custom,
        customFromUnixMs: picked.from.millisecondsSinceEpoch,
        customToUnixMs: end.millisecondsSinceEpoch - 1,
      );
      _pruneSelection();
    });
  }

  void _onSearch(String q) {
    setState(() {
      _query = _query.copyWith(searchQuery: q);
      _pruneSelection();
    });
  }

  void _onProviderFilter(String v) {
    setState(() {
      _query = _query.copyWith(providerContains: v);
      _pruneSelection();
    });
  }

  void _onEventIdFilter(String v) {
    setState(() {
      _query = _query.copyWith(eventIdEquals: v);
      _pruneSelection();
    });
  }

  void _onProcessFilter(String v) {
    setState(() {
      _query = _query.copyWith(processContains: v);
      _pruneSelection();
    });
  }

  void _clearFilters() {
    setState(() {
      _query = const TimelineQuery();
      _searchController.clear();
      _providerFilterController.clear();
      _eventIdFilterController.clear();
      _processFilterController.clear();
      _pruneSelection();
    });
  }

  List<TimelineEvent> _visible(List<TimelineEvent> events) {
    final library = context.read<TimelineLibraryController>();
    return pinnedFirst(
      events.where(
        (e) =>
            _matches(e) &&
            (_showHiddenTypes || !library.isHiddenType(e)),
      ),
      (e) => library.isPinned(e.eventId),
    );
  }

  /// Events the filters would show but whose type is hidden.
  int _hiddenMatchingCount(List<TimelineEvent> events) {
    final library = context.read<TimelineLibraryController>();
    if (library.hiddenEventTypes.isEmpty) return 0;
    return events
        .where((e) => library.isHiddenType(e) && _matches(e))
        .length;
  }

  /// The open event as the list has it.
  TimelineEvent? _openEventIn(List<TimelineEvent> events) {
    final id = _openEvent?.eventId;
    if (id == null) return null;
    return events.where((e) => e.eventId == id).firstOrNull;
  }

  String _emptyMessage({
    required List<TimelineEvent> sessionEvents,
    required bool mock,
  }) {
    return timelineEmptyMessage(
      hasSessionEvents: sessionEvents.isNotEmpty,
      filtersActive: _filtersActive,
      query: _query,
      sessionHasSecurityChannelEvents:
          sessionContainsSecurityChannelEvents(sessionEvents),
      mock: mock,
    );
  }

  Future<void> _saveCurrentSearch() async {
    final query = _queryToSave;
    if (!query.isActive) {
      PulseSnack.info(context, 'Set a search or filter before saving.');
      return;
    }
    final controller = TextEditingController(
      text: _query.searchQuery.trim().isNotEmpty
          ? _query.searchQuery.trim()
          : 'Saved search',
    );
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Save search'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Name',
              hintText: 'e.g. Kernel-Power 41',
            ),
            onSubmitted: (v) => Navigator.of(ctx).pop(v),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty || !mounted) return;
    await context.read<TimelineLibraryController>().saveSearch(
          name: name,
          query: query,
        );
    if (!mounted) return;
    PulseSnack.success(context, 'Saved search “${name.trim()}”.');
  }

  /// The filters with the time window as their date range.
  TimelineQuery get _queryToSave {
    if (_viewingFile) return _query;
    final window = context.read<TimelineWindowController>();
    if (window.customRange case final range?) {
      return _query.copyWith(
        dateRange: TimelineDateRangeFilter.custom,
        customFromUnixMs: range.fromUnixMs,
        customToUnixMs: range.toUnixMs,
      );
    }
    return switch (window.span) {
      TimelineSpan.oneHour =>
        _query.copyWith(dateRange: TimelineDateRangeFilter.lastHour),
      TimelineSpan.oneDay =>
        _query.copyWith(dateRange: TimelineDateRangeFilter.last24Hours),
      // A saved search has no name for these; it then keeps the window.
      TimelineSpan.twoHours || TimelineSpan.sixHours => _query,
    };
  }

  /// Shows the time a saved search is about.
  void _applyDateRange(TimelineQuery query) {
    final window = context.read<TimelineWindowController>();
    final now = DateTime.now();
    switch (query.dateRange) {
      case TimelineDateRangeFilter.all:
        break;
      case TimelineDateRangeFilter.last15Minutes:
      case TimelineDateRangeFilter.lastHour:
        window.setSpan(TimelineSpan.oneHour);
      case TimelineDateRangeFilter.last24Hours:
        window.setSpan(TimelineSpan.oneDay);
      case TimelineDateRangeFilter.last7Days:
        window.setCustomRange(now.subtract(const Duration(days: 7)), now);
      case TimelineDateRangeFilter.custom:
        final from = query.customFromUnixMs;
        final to = query.customToUnixMs;
        window.setCustomRange(
          from == null
              ? now.subtract(const Duration(days: 7))
              : DateTime.fromMillisecondsSinceEpoch(from),
          to == null ? now : DateTime.fromMillisecondsSinceEpoch(to),
        );
    }
  }

  void _applySavedSearch(SavedTimelineSearch saved) {
    final q = context.read<TimelineLibraryController>().queryFromSaved(saved);
    if (q == null) return;
    if (!_viewingFile) _applyDateRange(q);
    setState(() {
      _query = _viewingFile
          ? q
          : q.copyWith(dateRange: TimelineDateRangeFilter.all);
      _searchController.text = q.searchQuery;
      _searchOpen = q.searchQuery.isNotEmpty;
      _filtersOpen = _query.isActive;
      _providerFilterController.text = q.providerContains;
      _eventIdFilterController.text = q.eventIdEquals;
      _processFilterController.text = q.processContains;
      _pruneSelection();
    });
  }

  Map<String, TimelineIncidentMeta> _incidentMetaFor(List<TimelineEvent> visible) {
    final items = _incidentEngine.buildItems(visible);
    final map = <String, TimelineIncidentMeta>{};
    for (final item in items) {
      if (item is! TimelineIncidentItem) continue;
      final incident = item.incident;
      for (final e in incident.events) {
        map[e.eventId] = TimelineIncidentMeta(
          incidentId: incident.id,
          title: incident.title,
          ruleId: incident.ruleId,
        );
      }
    }
    return map;
  }

  Future<void> _exportVisible({required bool asCsv}) async {
    final visible = _visible(_shownEvents);
    final selected = _openEventIn(visible);
    final toExport = selected != null ? [selected] : visible;
    if (toExport.isEmpty) {
      PulseSnack.info(context, 'Nothing to export — adjust filters or wait for events.');
      return;
    }
    try {
      final note = selected != null
          ? 'selected_event'
          : (_filtersActive ? 'filtered_visible' : 'visible_all');
      final library = context.read<TimelineLibraryController>();
      final incidentMeta = _incidentMetaFor(visible);
      // Settings → Privacy: mask user / computer names, SIDs and addresses
      // (the clipboard copy is masked too).
      final settings = context.read<SettingsController>();
      final redactor = settings.maskPersonalDataInExports
          ? PersonalDataRedactor.forThisPc(events: toExport)
          : null;
      final body = asCsv
          ? TimelineExport.encodeCsv(
              toExport,
              appliedFilters: _query,
              bookmarkedEventIds: library.bookmarkedEventIds,
              pinnedEventIds: library.pinnedEventIds,
              incidentByEventId: incidentMeta,
              redactor: redactor,
            )
          : TimelineExport.encodeEvents(
              toExport,
              note: note,
              appliedFilters: _query,
              bookmarkedEventIds: library.bookmarkedEventIds,
              pinnedEventIds: library.pinnedEventIds,
              incidentByEventId: incidentMeta,
              redactor: redactor,
            );
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .replaceAll('.', '-');
      final ext = asCsv ? 'csv' : 'json';
      final saved = await ExportWriter().write(
        fileName: 'timeline_$stamp.$ext',
        bytes: utf8.encode(body),
        defaultSubfolder: const ['Pulse', 'exports'],
        customDirectory: settings.exportDirectory,
      );
      await Clipboard.setData(ClipboardData(text: body));
      if (!mounted) return;
      PulseSnack.success(
        context,
        selected != null
            ? 'Exported selected event as $ext (also copied). ${saved.summary}'
            : 'Exported ${toExport.length} events as $ext (also copied). '
                '${saved.summary}',
      );
    } catch (e) {
      if (!mounted) return;
      PulseSnack.error(context, PulseUserErrors.fromObject(e));
    }
  }

  static const _evtxTypeGroup = XTypeGroup(
    label: 'Event log files',
    extensions: ['evtx'],
  );

  Future<void> _openEventLogFile() async {
    final file = await openFile(acceptedTypeGroups: const [_evtxTypeGroup]);
    if (file == null || !mounted) return;
    await _importEventLog(file.path);
  }

  Future<void> _importEventLog(String path) async {
    try {
      final imported = await context.read<EvtxImportController>().open(path);
      if (!mounted) return;
      final count = imported.events.length;
      PulseSnack.success(
        context,
        count == 0
            ? '${imported.fileName} has no events.'
            : 'Opened ${imported.fileName}: $count events.',
      );
    } on EvtxImportException catch (e) {
      if (!mounted) return;
      PulseSnack.error(context, e.message);
    }
  }

  void _closeEventLogFile() {
    context.read<EvtxImportController>().close();
  }

  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen && _query.searchQuery.isNotEmpty) {
        _searchController.clear();
        _query = _query.copyWith(searchQuery: '');
      }
    });
    if (_searchOpen) _searchFocus.requestFocus();
  }

  void _toggleHiddenTypes() =>
      setState(() => _showHiddenTypes = !_showHiddenTypes);

  Future<void> _refresh() async {
    final imported = context.read<EvtxImportController>().current;
    if (imported != null) return _importEventLog(imported.filePath);
    await context.read<TimelineSessionController>().reloadSnapshot();
    if (mounted) await context.read<TimelineWindowController>().reload();
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final state = context.select<PulseIpcClient, IpcConnectionState>(
      (c) => c.status.state,
    );
    final offline = state == IpcConnectionState.disconnected ||
        state == IpcConnectionState.error;
    final session = context.watch<TimelineSessionController>();
    final imports = context.watch<EvtxImportController>();
    // An opened .evtx replaces this PC's events until it is closed. It is
    // read without the service, so it also works while PulseService is offline.
    final imported = imports.current;
    if (!identical(imported, _shownImport)) {
      _shownImport = imported;
      _openFileEvent = null;
    }
    final viewingFile = imported != null;
    if (!viewingFile) _handleEventsChanged(session);

    final busy = imports.loading ||
        (!viewingFile &&
            (state == IpcConnectionState.connecting ||
                session.loadingSnapshot));
    final loadError = viewingFile ? null : session.loadError;
    final offlineView = offline && !viewingFile;
    if (!offlineView && !busy && loadError == null) {
      return imported == null
          ? _buildTimeline(context, session)
          : _buildFile(context, imported);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PulseAppBar(
          title: widget.title,
          actions: [
            PulseButton(
              label: 'Open an event log file',
              icon: LucideIcons.folderOpen,
              variant: PulseButtonVariant.secondary,
              tooltip: 'Open an event log file (.evtx) from another PC',
              onPressed: imports.loading ? null : _openEventLogFile,
            ),
          ],
        ),
        Expanded(
          child: offlineView
              ? const ServiceOfflineRecovery(
                  titleFallback: 'Ready when Windows is',
                )
              : busy
                  ? const _TimelineSkeletonView()
                  : PulseEmptyState(
                      useBrandIllustration: true,
                      title: 'Could not load timeline',
                      message:
                          'Pulse connected, but the historical snapshot failed.\n\n'
                          '${PulseUserErrors.fromMessage(loadError!)}',
                      actionLabel: 'Retry',
                      onAction: session.reloadSnapshot,
                    ),
        ),
      ],
    );
  }

  /// This PC: the recorded values over the events and the apps.
  Widget _buildTimeline(
    BuildContext context,
    TimelineSessionController session,
  ) {
    final window = context.watch<TimelineWindowController>();
    final library = context.watch<TimelineLibraryController>();
    // Only a service that records the history can draw it.
    final hasHistory = !context.select<MetricRecordingController, bool>(
      (recording) => recording.serviceTooOld,
    );
    final inWindow = library.hiddenEventTypes.isEmpty
        ? window.events
        : window.events.where((e) => !library.isHiddenType(e));
    final list = _buildEvents(
      context,
      detail: 'between ${windowBounds(window)}',
      missedRanges: window.missedRanges,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TimelineHeadline(
          summary: TimelineActivitySummary.of(
            inWindow,
            when: windowInWords(window),
            hasMore: window.truncated,
          ),
          onCustomRange: _pickCustomDateRange,
        ),
        if (hasHistory) const TimelineChart(),
        if (kUseMockTimeline) const _PreviewBanner(),
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: PulseTokens.stroke)),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) => Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 52, child: list),
                  if (hasHistory && constraints.maxWidth >= _twoColumnsWidth)
                    Expanded(
                      flex: 48,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(color: PulseTokens.stroke),
                          ),
                        ),
                        child: const MomentApps(),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Narrower than this, for example beside the open Assistant, the events
  /// need the whole width.
  static const double _twoColumnsWidth = 900;

  /// An opened .evtx file: its events alone.
  Widget _buildFile(BuildContext context, EvtxImport imported) {
    context.watch<TimelineLibraryController>();
    final count = imported.events.length;
    final computers = imported.computerNames;
    final source = switch (computers.length) {
      0 => '',
      1 => ' from ${computers.first}',
      final n => ' from $n computers',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PulsePageHeadline(
          title: 'Viewing ${imported.fileName}',
          detail: '${imported.reachedLimit ? 'Newest ' : ''}$count events'
              '$source. Explained the same way as this PC\'s events; the file '
              'was not changed or uploaded.',
          actions: [
            PulseButton(
              label: 'Back to this PC',
              icon: LucideIcons.x,
              variant: PulseButtonVariant.secondary,
              onPressed: _closeEventLogFile,
            ),
          ],
        ),
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: PulseTokens.stroke)),
            ),
            child: _buildEvents(
              context,
              detail: '',
              missedRanges: const [],
            ),
          ),
        ),
      ],
    );
  }

  /// *What Windows reported*: the event list with its search and filters.
  Widget _buildEvents(
    BuildContext context, {
    required String detail,
    required List<TimelineMissedRange> missedRanges,
  }) {
    final library = context.read<TimelineLibraryController>();
    final session = context.read<TimelineSessionController>();
    final window = context.read<TimelineWindowController>();
    // The open event decides which row shows its details.
    context.select<MomentController, TimelineEvent?>((m) => m.openEvent);
    final viewingFile = _viewingFile;

    final events = _shownEvents;
    final visible = _visible(events);
    final hiddenCount = _hiddenMatchingCount(events);
    final items = _items = withMissedRanges(
      _incidentEngine.buildItems(visible),
      // A filter may rule out what is missing.
      [
        for (final range in missedRanges)
          if (_query.mayMatchBetween(
            range.fromUnixMs,
            range.toUnixMs,
            log: range.log,
          ))
            range,
      ],
      isPinned: _isPinned,
    );
    final open = _openEventIn(visible);
    final pendingNewCount =
        viewingFile || !window.endsNow ? 0 : session.pendingNewCount;
    final list = TimelineEventList(
      controller: _listScrollController,
      items: items,
      events: visible,
      openEvent: open,
      openHint:
          open == null ? null : _incidentEngine.hintFromItems(open, items),
      expandedIncidents: _expandedIncidents,
      isPinned: _isPinned,
      isBookmarked: (e) => library.isBookmarked(e.eventId),
      loadingMissedEvents: session.loadingMissedEvents,
      onLoadMissedEvents: _loadMissedEvents,
      onToggleIncident: (id) => setState(() {
        if (!_expandedIncidents.remove(id)) _expandedIncidents.add(id);
      }),
      onOpenEvent: _toggleEvent,
      empty: _buildEmpty(events, window, hiddenCount: hiddenCount),
      footer: [
        if (visible.isNotEmpty && hiddenCount > 0)
          TimelineListNote(
            text: _showHiddenTypes
                ? 'Showing ${hiddenCountLabel(hiddenCount)}.'
                : '${hiddenCountLabel(hiddenCount)} not shown because you '
                    'hid their type.',
            actionLabel: _showHiddenTypes ? 'Hide' : 'Show',
            onAction: _toggleHiddenTypes,
          ),
        if (!viewingFile && window.error != null)
          TimelineListNote(
            text: 'Older events could not be loaded. ${window.error}',
            actionLabel: 'Retry',
            onAction: window.reload,
          )
        else if (!viewingFile && window.truncated)
          const TimelineListNote(
            text: 'Windows logged more than Pulse loads at once. Pick a '
                'shorter time to see the older events.',
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MomentColumnHeader(
          title: viewingFile ? 'Events' : 'What Windows reported',
          detail: detail,
          actions: [
            _HeaderIcon(
              tooltip: _searchOpen ? 'Close search' : 'Search events',
              icon: LucideIcons.search,
              active: _searchOpen,
              onPressed: _toggleSearch,
            ),
            _HeaderIcon(
              tooltip: _filtersOpen ? 'Close filters' : 'Filters',
              icon: LucideIcons.listFilter,
              active: _filtersOpen || _filtersActive,
              onPressed: () => setState(() => _filtersOpen = !_filtersOpen),
            ),
            _TimelineMenu(
              savedSearches: library.savedSearches,
              exportsOpenEvent: open != null,
              onOpenFile: _openEventLogFile,
              onManageLogs: viewingFile ? null : _openManageChannels,
              onSaveSearch: _saveCurrentSearch,
              onApplySearch: _applySavedSearch,
              onDeleteSearch: (s) => library.deleteSavedSearch(s.id),
              onExportJson: () => _exportVisible(asCsv: false),
              onExportCsv: () => _exportVisible(asCsv: true),
              onRefresh: _refresh,
            ),
          ],
        ),
        if (_searchOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PulseTokens.pagePadX,
              0,
              PulseTokens.pagePadX,
              8,
            ),
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocus,
              onChanged: _onSearch,
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(LucideIcons.search, size: 15),
                hintText: 'Text, provider, Event ID, computer, process, PID…',
              ),
            ),
          ),
        if (_filtersOpen || _filtersActive)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PulseTokens.pagePadX,
              0,
              PulseTokens.pagePadX,
              8,
            ),
            child: TimelineToolbar(
              query: _query,
              showDateRange: viewingFile,
              advancedOpen: _advancedFiltersOpen,
              onToggleAdvanced: () => setState(
                () => _advancedFiltersOpen = !_advancedFiltersOpen,
              ),
              providerFilterController: _providerFilterController,
              eventIdFilterController: _eventIdFilterController,
              processFilterController: _processFilterController,
              filtersActive: _filtersActive,
              hiddenCount: hiddenCount,
              showHiddenTypes: _showHiddenTypes,
              onToggleShowHiddenTypes: _toggleHiddenTypes,
              onSeverity: _onSeverity,
              onSource: _onSource,
              channelFilter: ChannelFilterOptions(
                channels:
                    timelineChannelOptions(events, library.favoriteChannels),
                favorites: library.favoriteChannels,
                onChannel: _onChannel,
              ),
              onCategory: _onCategory,
              onDateRange: _onDateRange,
              onProviderFilter: _onProviderFilter,
              onEventIdFilter: _onEventIdFilter,
              onProcessFilter: _onProcessFilter,
              onClearFilters: _clearFilters,
              onSaveSearch: _saveCurrentSearch,
            ),
          ),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: list),
              if (pendingNewCount > 0)
                Positioned(
                  top: 6,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: _NewEventsButton(
                      count: pendingNewCount,
                      onPressed: _jumpToNewest,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmpty(
    List<TimelineEvent> events,
    TimelineWindowController window, {
    required int hiddenCount,
  }) {
    final String message;
    String? actionLabel;
    VoidCallback? onAction;
    if (hiddenCount > 0) {
      message = '${hiddenCountLabel(hiddenCount)} not shown because you hid '
          'their type.';
      actionLabel = 'Show hidden events';
      onAction = _toggleHiddenTypes;
    } else if (!_viewingFile && window.loading) {
      message = 'Loading what Windows logged…';
    } else if (_filtersActive) {
      message = _emptyMessage(sessionEvents: events, mock: kUseMockTimeline);
      actionLabel = 'Clear filters';
      onAction = _clearFilters;
    } else if (_viewingFile) {
      message = 'This file has no events.';
    } else {
      message = 'Windows reported nothing ${windowInWords(window)}.';
      if (window.customRange == null && window.span != TimelineSpan.oneDay) {
        actionLabel = 'Show 24 hours';
        onAction = () => window.setSpan(TimelineSpan.oneDay);
      }
    }
    return TimelineListNote(
      text: message,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }
}

class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon({
    required this.tooltip,
    required this.icon,
    required this.active,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        isSelected: active,
        onPressed: onPressed,
        constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
        icon: Icon(
          icon,
          size: 16,
          color: active ? PulseTokens.accent : PulseTokens.textSecondary,
        ),
      );
}

/// Everything about the event list that is not needed every day.
class _TimelineMenu extends StatelessWidget {
  const _TimelineMenu({
    required this.savedSearches,
    required this.exportsOpenEvent,
    required this.onOpenFile,
    required this.onManageLogs,
    required this.onSaveSearch,
    required this.onApplySearch,
    required this.onDeleteSearch,
    required this.onExportJson,
    required this.onExportCsv,
    required this.onRefresh,
  });

  final List<SavedTimelineSearch> savedSearches;
  final bool exportsOpenEvent;
  final VoidCallback onOpenFile;

  /// Null for an opened file, which has its own logs.
  final VoidCallback? onManageLogs;
  final VoidCallback onSaveSearch;
  final ValueChanged<SavedTimelineSearch> onApplySearch;
  final ValueChanged<SavedTimelineSearch> onDeleteSearch;
  final VoidCallback onExportJson;
  final VoidCallback onExportCsv;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    PopupMenuItem<VoidCallback> item(
      IconData icon,
      String label,
      VoidCallback action, {
      Color? color,
    }) =>
        PopupMenuItem(
          value: action,
          child: Row(
            children: [
              Icon(icon, size: 16, color: color ?? PulseTokens.textSecondary),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: color == null ? null : TextStyle(color: color),
                ),
              ),
            ],
          ),
        );
    final what = exportsOpenEvent ? 'open event' : 'listed events';
    return PopupMenuButton<VoidCallback>(
      tooltip: 'More about these events',
      onSelected: (action) => action(),
      constraints: const BoxConstraints(minWidth: 240, maxWidth: 340),
      itemBuilder: (context) => [
        item(LucideIcons.refreshCw, 'Refresh', onRefresh),
        if (onManageLogs case final manage?)
          item(LucideIcons.listPlus, 'Manage event logs', manage),
        const PopupMenuDivider(),
        item(LucideIcons.save, 'Save this search', onSaveSearch),
        for (final search in savedSearches) ...[
          item(
            LucideIcons.bookmark,
            search.name,
            () => onApplySearch(search),
          ),
          item(
            LucideIcons.trash2,
            'Delete “${search.name}”',
            () => onDeleteSearch(search),
            color: PulseTokens.error,
          ),
        ],
        const PopupMenuDivider(),
        item(LucideIcons.download, 'Export $what as JSON', onExportJson),
        item(LucideIcons.download, 'Export $what as CSV', onExportCsv),
        const PopupMenuDivider(),
        item(
          LucideIcons.folderOpen,
          'Open an event log file (.evtx)',
          onOpenFile,
        ),
      ],
      icon: const Icon(LucideIcons.ellipsis, size: 16),
    );
  }
}

class _TimelineSkeletonView extends StatelessWidget {
  const _TimelineSkeletonView();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            PulseTokens.pagePadX,
            PulseTokens.pagePadTop,
            PulseTokens.pagePadX,
            8,
          ),
          child: Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                PulseLoadingBlock(
                  width: 64 + (i * 8),
                  height: 30,
                  borderRadius: BorderRadius.circular(PulseTokens.radiusPill),
                ),
              ],
            ],
          ),
        ),
        const Expanded(child: TimelineSkeleton(rows: 5)),
      ],
    );
  }
}

class _NewEventsButton extends StatelessWidget {
  const _NewEventsButton({required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final label = count == 1 ? '1 new event' : '$count new events';
    return Semantics(
      button: true,
      label: '$label. Jump to newest',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(999),
          child: Ink(
            decoration: BoxDecoration(
              color: PulseTokens.accent,
              borderRadius: BorderRadius.circular(999),
              boxShadow: PulseTokens.elevationLift,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.arrowUp,
                    size: 14,
                    color: PulseTokens.onAccent,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: PulseTokens.onAccent,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewBanner extends StatelessWidget {
  const _PreviewBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: PulseTokens.accentSoft.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(PulseTokens.radiusMd),
        border: Border.all(
          color: PulseTokens.accent.withValues(alpha: 0.16),
        ),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.info, size: 15, color: PulseTokens.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Mock timeline enabled (PULSE_MOCK_TIMELINE). Real multi-channel Event Log snapshots are used when this flag is off.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: PulseTokens.textSecondary,
                    height: 1.45,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
