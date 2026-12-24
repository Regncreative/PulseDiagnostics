import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../app/theme/pulse_theme.dart';
import '../../application/client_frame_metrics.dart';
import '../../application/diagnostics_controller.dart';
import '../../application/metric_recording_controller.dart';
import '../../application/service_lifecycle_controller.dart';
import '../../application/settings_controller.dart';
import '../../application/timeline_session_controller.dart';
import '../../features/diagnostics/pulse_condition.dart';
import '../../features/diagnostics/widgets/developer_tools_button.dart';
import '../../features/diagnostics/widgets/pulse_chain.dart';
import '../../features/diagnostics/widgets/pulse_limits_bar.dart';
import '../../ipc/pulse_ipc_client.dart';
import '../../l10n/l10n.dart';
import '../components/pulse_button.dart';
import '../components/pulse_page_headline.dart';
import '../components/service_lifecycle_controls.dart';
import '../utils/pulse_snack.dart';
import '../utils/pulse_user_errors.dart';

/// Whether Pulse itself works: the way of an event from Windows to this
/// window, and how much of the PC Pulse uses for it (ADR-018).
class DiagnosticsPage extends StatelessWidget {
  const DiagnosticsPage({super.key, required this.title});

  final String title;

  /// Runs [action] and says how it went; [done] unless it has its own words.
  Future<void> _run(
    BuildContext context,
    Future<String?> Function() action, {
    String done = '',
  }) async {
    try {
      final result = await action();
      if (context.mounted) PulseSnack.success(context, result ?? done);
    } catch (e) {
      if (context.mounted) {
        PulseSnack.error(context, PulseUserErrors.fromObject(e)(context.l10n));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final diagnostics = context.watch<DiagnosticsController>();
    final recording = context.watch<MetricRecordingController>();
    final lifecycle = context.watch<ServiceLifecycleController>();
    final timeline = context.watch<TimelineSessionController>();
    final showsAllDetails = context.select<SettingsController, bool>(
      (settings) => settings.showAdvancedDiagnostics,
    );
    context
      ..watch<PulseIpcClient>()
      ..watch<ClientFrameMetrics>();
    final condition = PulseCondition(
      diagnostics.measure(
        serviceState: lifecycle.state,
        recording: recording.recording,
        recordingNeedsUpdate: recording.serviceTooOld,
      ),
    );
    final (:state, :title, :detail) = condition.summary;
    final isBusy = diagnostics.actionBusy;
    final canAsk = diagnostics.connected && !isBusy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PulsePageHeadline(
          title: title,
          detail: detail,
          icon: switch (state) {
            PulseStepState.impaired => LucideIcons.triangleAlert,
            PulseStepState.broken => LucideIcons.circleX,
            _ => null,
          },
          iconColor: state == PulseStepState.broken
              ? PulseTokens.error
              : PulseTokens.warning,
          actions: [
            DeveloperToolsButton(
              tools: [
                (
                  icon: LucideIcons.beaker,
                  name: 'Send a test event',
                  effect: 'It shows in the Timeline, not in the logs of '
                      'Windows.',
                  run: !canAsk
                      ? null
                      : () => _run(
                            context,
                            () async {
                              await diagnostics.injectTestEvent();
                              return null;
                            },
                            done: 'The test event is in the Timeline.',
                          ),
                ),
                (
                  icon: LucideIcons.radio,
                  name: 'Start live updates again',
                  effect: 'The service stops listening and starts again.',
                  run: !canAsk
                      ? null
                      : () => _run(
                            context,
                            () async {
                              await timeline.restartLiveMonitoring();
                              return null;
                            },
                            done: 'Live updates started again.',
                          ),
                ),
                (
                  icon: LucideIcons.eraser,
                  name: 'Clear the Timeline',
                  effect: 'Only here. Windows keeps its events.',
                  run: isBusy
                      ? null
                      : () => _run(
                            context,
                            () async {
                              await timeline.clearTimeline();
                              return null;
                            },
                            done: 'The Timeline is empty.',
                          ),
                ),
                (
                  icon: LucideIcons.fileArchive,
                  name: 'Save everything as a ZIP file',
                  effect: 'These values and the notes of Pulse, for a bug '
                      'report.',
                  run: isBusy
                      ? null
                      : () => _run(
                            context,
                            () async =>
                                (await diagnostics.exportReport()).summary,
                          ),
                ),
              ],
            ),
            PulseButton(
              label: 'Copy everything',
              icon: LucideIcons.copy,
              variant: PulseButtonVariant.secondary,
              onPressed: isBusy
                  ? null
                  : () => _run(context, diagnostics.copyDiagnosticsText),
            ),
          ],
        ),
        Expanded(
          child: PulseChain(
            steps: condition.steps,
            showsAllDetails: showsAllDetails,
            actions: {
              PulseStepId.service: const ServiceLifecycleControls(),
              PulseStepId.connection: Align(
                alignment: Alignment.centerLeft,
                child: PulseButton(
                  label: 'Connect again',
                  icon: LucideIcons.refreshCw,
                  variant: PulseButtonVariant.secondary,
                  onPressed: isBusy
                      ? null
                      : () => _run(
                            context,
                            () async {
                              await diagnostics.restartIpc();
                              return null;
                            },
                            done: 'Pulse connects to its service again.',
                          ),
                ),
              ),
            },
          ),
        ),
        PulseLimitsBar(
          sentence: condition.limitsSentence,
          limits: condition.limits,
        ),
      ],
    );
  }
}
