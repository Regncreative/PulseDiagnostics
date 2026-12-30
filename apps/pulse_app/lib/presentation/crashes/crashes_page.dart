import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../app/theme/pulse_theme.dart';
import '../../application/crash_dump_controller.dart';
import '../../application/crash_history_controller.dart';
import '../../application/metric_recording_controller.dart';
import '../../application/moment_controller.dart';
import '../../application/shell_navigation.dart';
import '../../features/crashes/crash_display.dart';
import '../../features/crashes/crash_dump_display.dart';
import '../../features/crashes/crash_dump_files.dart';
import '../../features/crashes/crash_history_summary.dart';
import '../../features/crashes/widgets/crash_dump_view.dart';
import '../../features/crashes/widgets/crash_explanation.dart';
import '../../features/crashes/widgets/crash_lanes.dart';
import '../../features/explanations/explanation_translations.dart';
import '../../features/timeline/widgets/event_side_panel.dart';
import '../../ipc/pulse_ipc_client.dart';
import '../../l10n/l10n.dart';
import '../components/pulse_app_bar.dart';
import '../components/pulse_empty_state.dart';
import '../components/pulse_loading.dart';
import '../components/pulse_page_headline.dart';
import '../components/pulse_refresh_button.dart';
import '../components/pulse_segmented_control.dart';
import '../components/service_lifecycle_controls.dart';
import '../utils/pulse_snack.dart';
import '../utils/pulse_user_errors.dart';

/// Crash history (doc 43): blue screens, app crashes and hangs, unexpected
/// restarts and other failures of the last days. One lane per cause with a
/// mark for each time, opened in place to explain it. Read from the Event Log
/// by PulseService on demand. Opened dump files of blue screens take its place
/// until they are closed (ADR-019).
class CrashesPage extends StatefulWidget {
  const CrashesPage({super.key, required this.title});

  final String title;

  @override
  State<CrashesPage> createState() => _CrashesPageState();
}

class _CrashesPageState extends State<CrashesPage> {
  /// Key of the open lane; null for none.
  String? _openKey;

  /// Until the user opens or closes a lane, the most frequent one is open.
  bool _choseLane = false;

  /// The picked crash of the open lane; null for its newest.
  int? _pickedUnixMs;

  /// The Windows event of a crash, opened beside the lanes.
  TimelineEvent? _openedEvent;
  int? _openingRecordId;

  void _open(String? key, {int? pickedUnixMs}) => setState(() {
        _choseLane = true;
        _openKey = key;
        _pickedUnixMs = pickedUnixMs;
        _openedEvent = null;
      });

  void _setDays(CrashHistoryController controller, int days) {
    setState(() {
      _choseLane = false;
      _pickedUnixMs = null;
      _openedEvent = null;
    });
    controller.setDays(days);
  }

  Future<void> _openEvent(CrashOccurrence occurrence) async {
    if (_openingRecordId != null) return;
    setState(() => _openingRecordId = occurrence.recordId);
    try {
      final detail = await context.read<PulseIpcClient>().getTimelineEventDetail(
            channel: occurrence.channel,
            recordId: occurrence.recordId,
          );
      if (!mounted) return;
      if (!detail.found) {
        PulseSnack.info(
          context,
          context.l10n.crashEventGone,
        );
        return;
      }
      setState(() => _openedEvent = detail.event);
    } catch (e) {
      if (!mounted) return;
      PulseSnack.error(context, PulseUserErrors.fromObject(e)(context.l10n));
    } finally {
      if (mounted) setState(() => _openingRecordId = null);
    }
  }

  Future<void> _copy(CrashGroup group) async {
    final texts = context.l10n;
    await Clipboard.setData(
      ClipboardData(text: crashAsText(texts, context.explanations, group)),
    );
    if (mounted) PulseSnack.success(context, texts.messageCopied);
  }

  Future<void> _openDumpFiles() async {
    final files = await openFiles(
      acceptedTypeGroups: [
        XTypeGroup(
          label: context.l10n.dumpFileType,
          extensions: const ['dmp'],
        ),
      ],
    );
    if (files.isEmpty || !mounted) return;
    final failures = await context
        .read<CrashDumpController>()
        .open([for (final file in files) file.path]);
    if (failures.isEmpty || !mounted) return;
    final texts = context.l10n;
    final reason = failures.first(texts);
    PulseSnack.error(
      context,
      files.length == 1
          ? reason
          : texts.dumpSomeUnreadable(failures.length, reason),
    );
  }

  Future<void> _copyDump(CrashDumpFile file) async {
    final texts = context.l10n;
    await Clipboard.setData(
      ClipboardData(text: dumpAsText(texts, context.explanations, file)),
    );
    if (mounted) PulseSnack.success(context, texts.messageCopied);
  }

  /// Whether PulseService recorded what ran at [unixMs].
  bool _wasRecorded(int unixMs) {
    final oldest =
        context.read<MetricRecordingController>().recording?.oldestUnixMs ?? 0;
    return oldest != 0 && unixMs >= oldest;
  }

  void _goTo(int unixMs) {
    context.read<MomentController>().pick(unixMs);
    context.read<ShellNavigation>().open(
          _wasRecorded(unixMs)
              ? PulseNavTarget.systemHealth
              : PulseNavTarget.eventLogs,
        );
  }

  @override
  Widget build(BuildContext context) {
    final dumps = context.watch<CrashDumpController>();
    if (dumps.loading) return _ReadingDumps(progress: dumps.progress);
    if (dumps.findings case final findings?) {
      return CrashDumpView(
        findings: findings,
        onBack: dumps.close,
        onOpenFiles: _openDumpFiles,
        onCopy: _copyDump,
      );
    }
    final controller = context.watch<CrashHistoryController>();
    final state = context.select<PulseIpcClient, IpcConnectionState>(
      (c) => c.status.state,
    );
    final offline = state == IpcConnectionState.disconnected ||
        state == IpcConnectionState.error;
    final texts = context.l10n;
    final history = controller.history;
    if (!offline && history != null) return _lanes(controller, history);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PulseAppBar(title: widget.title),
        Expanded(
          child: offline
              ? ServiceOfflineRecovery(titleFallback: texts.pulseWaiting)
              : controller.error != null
                  ? PulseEmptyState(
                      useBrandIllustration: true,
                      title: texts.crashLoadFailed,
                      message: controller.error!(texts),
                      actionLabel: texts.actionRetry,
                      onAction: controller.load,
                    )
                  : const _CrashesLoading(),
        ),
      ],
    );
  }

  Widget _lanes(CrashHistoryController controller, CrashHistory history) {
    final texts = context.l10n;
    final summary =
        CrashHistorySummary.from(texts, context.explanations, history);
    final now = history.collectedUnixMs > 0
        ? history.collectedUnixMs
        : DateTime.now().millisecondsSinceEpoch;
    final days =
        history.days > 0 ? history.days : CrashHistorySummary.fallbackDays;
    final period = (
      fromUnixMs: now - Duration(days: days).inMilliseconds,
      toUnixMs: now,
    );
    final groups = history.groups;
    final openKey = _choseLane ? _openKey : mostFrequentCrash(groups)?.key;
    final note = Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontSize: 13.5,
          color: PulseTokens.textTertiary,
        );
    final event = _openedEvent;
    return Stack(
      children: [
        CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _headline(controller, summary),
                  for (final (icon, text) in _notices(controller, history))
                    _Notice(icon: icon, text: text),
                  if (controller.loading) const LinearProgressIndicator(),
                  if (groups.isNotEmpty) CrashDateAxis(period: period),
                ],
              ),
            ),
            SliverList.builder(
              itemCount: groups.length,
              itemBuilder: (context, i) => _lane(
                groups[i],
                period: period,
                isOpen: groups[i].key == openKey,
              ),
            ),
            SliverFillRemaining(
              hasScrollBody: false,
              child: groups.isEmpty
                  ? PulseEmptyState(
                      useBrandIllustration: true,
                      title: texts.crashEmptyTitle,
                      message: texts.crashEmptyNote,
                    )
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: PulseTokens.stroke),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          PulseTokens.pagePadX,
                          PulseTokens.spaceMd,
                          PulseTokens.pagePadX,
                          PulseTokens.spaceMd,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Text(
                                texts.crashLegend,
                                style: note,
                              ),
                            ),
                            Text(texts.crashSource, style: note),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
        if (event != null)
          Positioned(
            top: 0,
            right: 0,
            bottom: 0,
            width: _eventPanelWidth,
            child: EventSidePanel(
              key: ValueKey(event.eventId),
              event: event,
              onClose: () => setState(() => _openedEvent = null),
            ),
          ),
      ],
    );
  }

  static const double _eventPanelWidth = 440;

  Widget _headline(
    CrashHistoryController controller,
    CrashHistorySummary summary,
  ) =>
      PulsePageHeadline(
        title: summary.headline,
        detail: summary.detail,
        actions: [
          PulseSegmentedControl<int>(
            segments: [
              for (final days in CrashHistoryController.periods)
                PulseSegment(value: days, label: context.l10n.dateDays(days)),
            ],
            selected: controller.days,
            onChanged: (days) => _setDays(controller, days),
          ),
          CrashDumpOpenButton(onPressed: _openDumpFiles),
          PulseRefreshButton(
            tooltip: context.l10n.crashRefresh,
            onPressed: controller.loading ? null : controller.load,
          ),
        ],
      );

  Widget _lane(
    CrashGroup group, {
    required CrashPeriod period,
    required bool isOpen,
  }) {
    final picked = isOpen ? _pickedUnixMs ?? group.lastUnixMs : group.lastUnixMs;
    final lane = CrashLane(
      group: group,
      period: period,
      isOpen: isOpen,
      pickedUnixMs: picked,
      onToggle: () => _open(isOpen ? null : group.key),
      onPick: (unixMs) => _open(group.key, pickedUnixMs: unixMs),
    );
    if (!isOpen) return KeyedSubtree(key: ValueKey(group.key), child: lane);
    final occurrence =
        group.recent.where((o) => o.timestampUnixMs == picked).firstOrNull;
    return Column(
      key: ValueKey(group.key),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        lane,
        CrashExplanation(
          group: group,
          pickedUnixMs: picked,
          momentNote: _wasRecorded(picked)
              ? context.l10n.crashMomentRecorded
              : context.l10n.crashMomentEvents,
          onGoToMoment: context.watch<MomentController>().isAvailable
              ? () => _goTo(picked)
              : null,
          onCopy: () => _copy(group),
          onOpenEvent: occurrence == null ? null : () => _openEvent(occurrence),
          openingEvent: occurrence != null &&
              occurrence.recordId == _openingRecordId,
        ),
      ],
    );
  }

  List<(IconData, String)> _notices(
    CrashHistoryController controller,
    CrashHistory history,
  ) {
    final texts = context.l10n;
    final unreadable = history.unreadableChannels;
    return [
      if (controller.error case final error?)
        (LucideIcons.triangleAlert, texts.crashRefreshFailed(error(texts))),
      if (history.truncated) (LucideIcons.info, texts.crashTooMany),
      if (unreadable.isNotEmpty)
        (
          LucideIcons.triangleAlert,
          unreadable.length == 1
              ? texts.crashLogUnreadable(unreadable.single)
              : texts.crashLogsUnreadable(
                  unreadable.take(unreadable.length - 1).join(', '),
                  unreadable.last,
                ),
        ),
    ];
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(
          PulseTokens.pagePadX,
          0,
          PulseTokens.pagePadX,
          12,
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: PulseTokens.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: PulseTokens.textSecondary,
                    ),
              ),
            ),
          ],
        ),
      );
}

class _CrashesLoading extends StatelessWidget {
  const _CrashesLoading();

  @override
  Widget build(BuildContext context) => _Waiting(
        title: context.l10n.crashLoading,
        note: context.l10n.crashLoadingNote,
      );
}

class _ReadingDumps extends StatelessWidget {
  const _ReadingDumps({required this.progress});

  final ({int number, int total}) progress;

  @override
  Widget build(BuildContext context) => _Waiting(
        title: context.l10n.dumpReading(progress.number, progress.total),
        note: context.l10n.dumpReadHere(progress.total),
      );
}

class _Waiting extends StatelessWidget {
  const _Waiting({required this.title, required this.note});

  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(PulseTokens.space2xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const PulseInlineSpinner(size: 28),
            const SizedBox(height: PulseTokens.spaceLg),
            Text(
              title,
              textAlign: TextAlign.center,
              style: textTheme.headlineSmall?.copyWith(
                fontSize: 22,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              note,
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: PulseTokens.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
