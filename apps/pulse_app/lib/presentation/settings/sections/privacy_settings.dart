import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/metric_recording_controller.dart';
import '../../../application/reports_controller.dart';
import '../../../application/settings_controller.dart';
import '../../../application/timeline_session_controller.dart';
import '../../../l10n/l10n.dart';
import '../../../logging/app_log_file.dart';
import '../../../platform/pulse_deployment.dart';
import '../../../platform/saved_files.dart';
import '../../../platform/shell_open.dart';
import '../../components/pulse_button.dart';
import '../../components/pulse_switch.dart';
import '../../components/pulse_two_columns.dart';
import '../../design_system/pulse_dialog.dart';
import '../../health/health_view_models.dart' show formatBytesBinary;
import '../../history/turn_off_recording.dart';
import '../../utils/pulse_snack.dart';
import '../reset_all_settings.dart';
import '../widgets/kept_data.dart';
import '../widgets/settings_frame.dart';
import 'update_settings.dart';

/// Everything Pulse keeps and for how long, and the few things that could
/// leave this PC.
class PrivacySettings extends StatefulWidget {
  const PrivacySettings({super.key, required this.choices});

  final Widget choices;

  @override
  State<PrivacySettings> createState() => _PrivacySettingsState();
}

class _PrivacySettingsState extends State<PrivacySettings> {
  /// Days of the chart until the service says how long it records.
  static const int _usualDays = 7;
  static const double _neverHoldsWidth = 404;

  bool _isVisible = false;
  String? _countedFolder;
  SavedFiles? _saved;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The page stays alive behind the others; a report may have been saved
    // in between.
    final wasVisible = _isVisible;
    _isVisible = TickerMode.valuesOf(context).enabled;
    final folder =
        Provider.of<SettingsController>(context).exportDirectory.trim();
    if (!_isVisible || (wasVisible && folder == _countedFolder)) return;
    _countedFolder = folder;
    unawaited(_countSaved(folder));
  }

  Future<void> _countSaved(String folder) async {
    final saved = await context.read<ReportsController>().findSaved();
    if (mounted && folder == _countedFolder) setState(() => _saved = saved);
  }

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final recording = context.watch<MetricRecordingController>();
    final days = recording.recording?.retentionDays ?? 0;
    return SettingsFrame(
      title: texts.privacyTitle,
      detail: texts.privacyDetail,
      choices: widget.choices,
      body: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: PulseTokens.stroke)),
        ),
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: KeptDataChart(
                nowUnixMs: DateTime.now().millisecondsSinceEpoch,
                days: days > 0 ? days : _usualDays,
                items: [
                  _history(recording),
                  _timeline(),
                  _reports(),
                  _log(),
                  _settings(),
                ],
              ),
            ),
            SliverFillRemaining(
              hasScrollBody: false,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: PulseTokens.stroke)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: _neverHoldsWidth, child: _neverHolds()),
                    VerticalDivider(width: 1, color: PulseTokens.stroke),
                    Expanded(child: _couldGoOut()),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  KeptData _history(MetricRecordingController controller) {
    final texts = context.l10n;
    final state = controller.recording;
    final isReady = state != null && !controller.changing;
    final hasHistory = state != null && state.oldestUnixMs != 0;
    return KeptData(
      name: texts.keptHistory,
      detail: _historyWords(texts, controller),
      amount: hasHistory
          ? formatBytesBinary(texts, state.fileBytes)
          : texts.keptNothing,
      fromUnixMs: hasHistory ? state.oldestUnixMs : null,
      isQuiet: !(state?.enabled ?? false),
      actions: [
        PulseSwitch(
          label: texts.keptHistorySwitch,
          value: state?.enabled ?? false,
          onChanged: isReady ? (on) => _setRecording(controller, on) : null,
        ),
        PulseButton(
          label: texts.actionDelete,
          icon: LucideIcons.trash2,
          variant: PulseButtonVariant.secondary,
          onPressed:
              isReady && hasHistory ? () => _deleteHistory(controller) : null,
        ),
      ],
    );
  }

  static String _historyWords(
    PulseLocalizations texts,
    MetricRecordingController controller,
  ) {
    if (controller.serviceTooOld) {
      return texts.keptServiceTooOld;
    }
    final state = controller.recording;
    if (state == null) return texts.keptNotConnected;
    final problem = recordingProblemText(texts, state);
    if (problem != null) return problem;
    if (!state.enabled) return texts.keptHistoryOff;
    return texts.keptHistoryNote(state.retentionDays);
  }

  Future<void> _setRecording(
    MetricRecordingController controller,
    bool on,
  ) async {
    if (!on) {
      await turnOffRecording(context, controller);
      return;
    }
    final error = await controller.change(enabled: true);
    if (error != null && mounted) {
      PulseSnack.error(context, error(context.l10n));
    }
  }

  Future<void> _deleteHistory(MetricRecordingController controller) async {
    final texts = context.l10n;
    final isSure = await showPulseConfirmDialog(
      context: context,
      title: texts.deleteHistoryTitle,
      message: texts.deleteHistoryBody,
      confirmLabel: texts.actionDelete,
    );
    if (!isSure) return;
    final error = await controller.change(
      enabled: controller.recording?.enabled ?? false,
      deleteHistory: true,
    );
    if (!mounted) return;
    if (error == null) {
      PulseSnack.success(context, texts.deleteHistoryDone);
    } else {
      PulseSnack.error(context, error(texts));
    }
  }

  KeptData _timeline() {
    final texts = context.l10n;
    // The newest event is the first.
    final oldest = context.select<TimelineSessionController, int?>(
      (timeline) => timeline.events.lastOrNull?.timestampUnixMs,
    );
    return KeptData(
      name: texts.pageTimeline,
      detail: texts.keptTimelineNote,
      amount: texts.keptInMemory,
      fromUnixMs: oldest,
      actions: [
        PulseButton(
          label: texts.actionClear,
          icon: LucideIcons.trash2,
          variant: PulseButtonVariant.secondary,
          onPressed: oldest == null ? null : _clearTimeline,
        ),
      ],
    );
  }

  Future<void> _clearTimeline() async {
    final texts = context.l10n;
    final timeline = context.read<TimelineSessionController>();
    final isSure = await showPulseConfirmDialog(
      context: context,
      title: texts.clearTimelineTitle,
      message: texts.clearTimelineBody,
      confirmLabel: texts.actionClear,
    );
    if (isSure) await timeline.clearTimeline();
  }

  KeptData _reports() {
    final texts = context.l10n;
    final saved = _saved;
    final count = saved?.count ?? 0;
    return KeptData(
      name: texts.keptReports,
      detail: _countedFolder?.isEmpty ?? true
          ? texts.keptReportsDownloads
          : texts.keptReportsFolder,
      amount: texts.keptFiles(count),
      fromUnixMs: saved?.oldest?.millisecondsSinceEpoch,
      isKeptOn: true,
      actions: [
        _folderButton(count > 0 ? saved?.folder.path : null),
      ],
    );
  }

  KeptData _log() {
    final texts = context.l10n;
    final folder = AppLogFile.defaultDirectory();
    return KeptData(
      name: texts.keptLog,
      // PulseService keeps its part for the same time (kServiceLogRetention).
      detail: texts.keptLogNote(kAppLogRetentionDays),
      amount: texts.keptLogFiles,
      fromUnixMs: 0,
      actions: [
        _folderButton(folder?.existsSync() ?? false ? folder?.path : null),
      ],
    );
  }

  KeptData _settings() => KeptData(
        name: context.l10n.pageSettings,
        detail: context.l10n.keptSettingsNote,
        amount: context.l10n.keptFiles(1),
        fromUnixMs: 0,
        isKeptOn: true,
        actions: [
          PulseButton(
            label: context.l10n.actionReset,
            icon: LucideIcons.rotateCcw,
            variant: PulseButtonVariant.secondary,
            onPressed: () => resetAllSettings(context),
          ),
        ],
      );

  Widget _folderButton(String? path) => PulseButton(
        label: context.l10n.openFolder,
        icon: LucideIcons.folder,
        variant: PulseButtonVariant.secondary,
        onPressed: path == null
            ? null
            : () {
                if (openFolder(path)) return;
                PulseSnack.error(context, context.l10n.openFolderFailed(path));
              },
      );

  Widget _neverHolds() {
    final texts = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PulseTokens.pagePadX,
        22,
        PulseTokens.pagePadX,
        16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PulseHeading(texts.neverGroup),
          const SizedBox(height: 8),
          for (final text in [
            texts.neverWindows,
            texts.neverFiles,
            texts.neverWebsites,
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      LucideIcons.x,
                      size: 16,
                      color: PulseTokens.textTertiary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      text,
                      style: textTheme.bodyMedium?.copyWith(
                        fontSize: 14.5,
                        letterSpacing: 0,
                        color: PulseTokens.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          Text(
            texts.neverNote,
            style: textTheme.bodySmall?.copyWith(
              fontSize: 13,
              height: 1.45,
              letterSpacing: 0,
              color: PulseTokens.textTertiary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _couldGoOut() {
    final texts = context.l10n;
    final settings = context.watch<SettingsController>();
    final small = Theme.of(context).textTheme.bodyMedium?.copyWith(
          letterSpacing: 0,
          color: PulseTokens.textSecondary,
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(36, 22, PulseTokens.pagePadX, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PulseHeading(texts.outGroup),
          const SizedBox(height: 12),
          // The Store edition is updated by the Store.
          if (!const WindowsPulseDeployment().isPackagedMsix)
            const AutomaticUpdateRow(),
          SettingRow(
            name: texts.maskTitle,
            detail: texts.maskNote,
            control: PulseSwitch(
              label: texts.maskTitle,
              value: settings.maskPersonalDataInExports,
              onChanged: settings.setMaskPersonalDataInExports,
            ),
          ),
          SettingRow(
            name: texts.pageAssistant,
            detail: texts.outAssistantNote,
            control: Row(
              children: [
                Icon(
                  LucideIcons.lock,
                  size: 15,
                  color: PulseTokens.textSecondary,
                ),
                const SizedBox(width: 9),
                Text(texts.outAlways, style: small),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
