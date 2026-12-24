import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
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
import '../../features/explanations/explanation_translations.dart';
import '../../ipc/pulse_ipc_client.dart';
import '../../l10n/l10n.dart';
import '../../platform/export_writer.dart';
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

  /// Runs [action] and says how it went: [done], or what [action] returns.
  Future<void> _run(
    BuildContext context,
    Future<Object?> Function() action, {
    String done = '',
  }) async {
    try {
      final result = await action();
      if (context.mounted) {
        PulseSnack.success(
          context,
          result is ExportResult
              ? context.l10n.messageSavedTo(result.path)
              : done,
        );
      }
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
    final texts = context.l10n;
    final condition = PulseCondition(
      texts,
      diagnostics.measure(
        serviceState: lifecycle.state,
        recording: recording.recording,
        recordingNeedsUpdate: recording.serviceTooOld,
      ),
      lastEventTitle: switch (diagnostics.lastLiveEvent) {
        final event? => context.explanations.eventTitle(event),
        null => null,
      },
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
                  name: texts.toolTestEvent,
                  effect: texts.toolTestEventNote,
                  run: !canAsk
                      ? null
                      : () => _run(
                            context,
                            diagnostics.injectTestEvent,
                            done: texts.toolTestEventDone,
                          ),
                ),
                (
                  icon: LucideIcons.radio,
                  name: texts.toolListenAgain,
                  effect: texts.toolListenAgainNote,
                  run: !canAsk
                      ? null
                      : () => _run(
                            context,
                            timeline.restartLiveMonitoring,
                            done: texts.toolListenAgainDone,
                          ),
                ),
                (
                  icon: LucideIcons.eraser,
                  name: texts.toolClear,
                  effect: texts.toolClearNote,
                  run: isBusy
                      ? null
                      : () => _run(
                            context,
                            timeline.clearTimeline,
                            done: texts.toolClearDone,
                          ),
                ),
                (
                  icon: LucideIcons.fileArchive,
                  name: texts.toolSaveAll,
                  effect: texts.toolSaveAllNote,
                  run: isBusy
                      ? null
                      : () => _run(
                            context,
                            diagnostics.exportReport,
                          ),
                ),
              ],
            ),
            PulseButton(
              label: texts.chainCopy,
              icon: LucideIcons.copy,
              variant: PulseButtonVariant.secondary,
              onPressed: isBusy
                  ? null
                  : () => _run(
                        context,
                        diagnostics.copyDiagnosticsText,
                        done: texts.messageCopied,
                      ),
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
                  label: texts.chainConnectAgain,
                  icon: LucideIcons.refreshCw,
                  variant: PulseButtonVariant.secondary,
                  onPressed: isBusy
                      ? null
                      : () => _run(
                            context,
                            diagnostics.restartIpc,
                            done: texts.chainConnectAgainDone,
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
