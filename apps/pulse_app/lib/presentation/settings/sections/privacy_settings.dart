import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/metric_recording_controller.dart';
import '../../../application/reports_controller.dart';
import '../../../application/settings_controller.dart';
import '../../../application/timeline_session_controller.dart';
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
    final recording = context.watch<MetricRecordingController>();
    final days = recording.recording?.retentionDays ?? 0;
    return SettingsFrame(
      title: 'Nothing leaves this PC.',
      detail: 'No account, no tracking. This is everything Pulse keeps, and '
          'for how long.',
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
    final state = controller.recording;
    final isReady = state != null && !controller.changing;
    final hasHistory = state != null && state.oldestUnixMs != 0;
    return KeptData(
      name: 'Recorded history',
      detail: _historyWords(controller),
      amount: hasHistory ? formatBytesBinary(state.fileBytes) : 'Nothing yet',
      fromUnixMs: hasHistory ? state.oldestUnixMs : null,
      isQuiet: !(state?.enabled ?? false),
      actions: [
        PulseSwitch(
          label: 'Record how busy this PC is',
          value: state?.enabled ?? false,
          onChanged: isReady ? (on) => _setRecording(controller, on) : null,
        ),
        PulseButton(
          label: 'Delete',
          icon: LucideIcons.trash2,
          variant: PulseButtonVariant.secondary,
          onPressed:
              isReady && hasHistory ? () => _deleteHistory(controller) : null,
        ),
      ],
    );
  }

  static String _historyWords(MetricRecordingController controller) {
    if (controller.serviceTooOld) {
      return 'PulseService is older than this version of Pulse. Update or '
          'reinstall Pulse so both match.';
    }
    final state = controller.recording;
    if (state == null) return 'PulseService is not connected.';
    final problem = recordingProblemText(state);
    if (problem != null) return problem;
    if (!state.enabled) return 'Off for everyone who uses this PC.';
    return 'How busy this PC is and which apps use the most, once a minute '
        'for ${state.retentionDays} days';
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
    if (error != null && mounted) PulseSnack.error(context, error);
  }

  Future<void> _deleteHistory(MetricRecordingController controller) async {
    final isSure = await showPulseConfirmDialog(
      context: context,
      title: 'Delete the history?',
      message: 'The recorded values and apps of the last days are deleted for '
          'everyone who uses this PC. This cannot be undone. Windows keeps '
          'its own Event Logs.',
      confirmLabel: 'Delete',
    );
    if (!isSure) return;
    final error = await controller.change(
      enabled: controller.recording?.enabled ?? false,
      deleteHistory: true,
    );
    if (!mounted) return;
    if (error == null) {
      PulseSnack.success(context, 'History deleted.');
    } else {
      PulseSnack.error(context, error);
    }
  }

  KeptData _timeline() {
    // The newest event is the first.
    final oldest = context.select<TimelineSessionController, int?>(
      (timeline) => timeline.events.lastOrNull?.timestampUnixMs,
    );
    return KeptData(
      name: 'Timeline',
      detail: 'Copies of Windows events, until you close Pulse',
      amount: 'In memory',
      fromUnixMs: oldest,
      actions: [
        PulseButton(
          label: 'Clear',
          icon: LucideIcons.trash2,
          variant: PulseButtonVariant.secondary,
          onPressed: oldest == null ? null : _clearTimeline,
        ),
      ],
    );
  }

  Future<void> _clearTimeline() async {
    final timeline = context.read<TimelineSessionController>();
    final isSure = await showPulseConfirmDialog(
      context: context,
      title: 'Clear the Timeline?',
      message: 'Pulse forgets the events it has loaded. Windows keeps its own '
          'Event Logs.',
      confirmLabel: 'Clear',
    );
    if (isSure) await timeline.clearTimeline();
  }

  KeptData _reports() {
    final saved = _saved;
    final count = saved?.count ?? 0;
    return KeptData(
      name: 'Reports you saved',
      detail: _countedFolder?.isEmpty ?? true
          ? 'In your Downloads folder, until you delete them'
          : 'In the folder you chose, until you delete them',
      amount: switch (count) {
        0 => 'None yet',
        1 => '1 file',
        _ => '$count files',
      },
      fromUnixMs: saved?.oldest?.millisecondsSinceEpoch,
      isKeptOn: true,
      actions: [
        _folderButton(count > 0 ? saved?.folder.path : null),
      ],
    );
  }

  KeptData _log() {
    final folder = AppLogFile.defaultDirectory();
    return KeptData(
      name: 'The log of Pulse',
      // PulseService keeps its part for the same time (kServiceLogRetention).
      detail: 'What Pulse did, to find faults. Deleted after '
          '$kAppLogRetentionDays days',
      amount: 'Log files',
      fromUnixMs: 0,
      actions: [
        _folderButton(folder?.existsSync() ?? false ? folder?.path : null),
      ],
    );
  }

  KeptData _settings() => KeptData(
        name: 'Settings',
        detail: 'Your choices on these pages, and what you marked or hid in '
            'the Timeline',
        amount: '1 file',
        fromUnixMs: 0,
        isKeptOn: true,
        actions: [
          PulseButton(
            label: 'Reset',
            icon: LucideIcons.rotateCcw,
            variant: PulseButtonVariant.secondary,
            onPressed: () => resetAllSettings(context),
          ),
        ],
      );

  Widget _folderButton(String? path) => PulseButton(
        label: 'Open folder',
        icon: LucideIcons.folder,
        variant: PulseButtonVariant.secondary,
        onPressed: path == null
            ? null
            : () {
                if (openFolder(path)) return;
                PulseSnack.error(context, 'Windows could not open $path.');
              },
      );

  Widget _neverHolds() {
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
          const PulseHeading('The history never holds'),
          const SizedBox(height: 8),
          for (final text in const [
            'Titles of your windows',
            'Names of your files',
            'Websites you visit',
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
            'It is one for everyone who uses this PC. Others see only the sum '
            'of your apps, not their names. An administrator can read every '
            'file on a PC.',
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
          const PulseHeading('What could go out, and only if you want it'),
          const SizedBox(height: 12),
          // The Store edition is updated by the Store.
          if (!const WindowsPulseDeployment().isPackagedMsix)
            const AutomaticUpdateRow(),
          SettingRow(
            name: 'Hide personal details in reports',
            detail: 'Names of people and PCs, addresses and serial numbers. '
                'Some can remain, so look through a file before you share it.',
            control: PulseSwitch(
              label: 'Hide personal details in reports',
              value: settings.maskPersonalDataInExports,
              onChanged: settings.setMaskPersonalDataInExports,
            ),
          ),
          SettingRow(
            name: 'Assistant',
            detail: 'Talks only to an AI on this PC, at 127.0.0.1.',
            control: Row(
              children: [
                Icon(
                  LucideIcons.lock,
                  size: 15,
                  color: PulseTokens.textSecondary,
                ),
                const SizedBox(width: 9),
                Text('Always', style: small),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
