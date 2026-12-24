import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../application/service_lifecycle_controller.dart';
import '../../app/theme/pulse_theme.dart';
import '../../l10n/l10n.dart';
import '../../platform/pulse_service_scm.dart';
import 'pulse_button.dart';
import '../utils/pulse_snack.dart';
import '../utils/pulse_user_errors.dart';

/// What can be done about PulseService now: restart and stop it, start it, or
/// install it again.
class ServiceLifecycleControls extends StatelessWidget {
  const ServiceLifecycleControls({super.key});

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action, {
    bool confirmStop = false,
    bool confirmRestart = false,
  }) async {
    final life = context.read<ServiceLifecycleController>();
    final texts = context.l10n;
    if (confirmStop) {
      final ok = await _confirm(
        context,
        title: texts.serviceStopAsk,
        body: texts.serviceStopAskNote,
        confirmLabel: texts.serviceStopConfirm,
        danger: true,
      );
      if (!ok || !context.mounted) return;
    }
    if (confirmRestart) {
      final ok = await _confirm(
        context,
        title: texts.serviceRestartAsk,
        body: texts.serviceRestartAskNote,
        confirmLabel: texts.serviceRestartConfirm,
      );
      if (!ok || !context.mounted) return;
    }

    try {
      await action();
      if (!context.mounted) return;
      if (life.lastSuccess case final done?) {
        PulseSnack.success(context, done(texts));
      }
    } catch (e) {
      if (!context.mounted) return;
      PulseSnack.error(context, PulseUserErrors.fromObject(e)(texts));
    }
  }

  static Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String body,
    required String confirmLabel,
    bool danger = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: PulseTokens.surfaceElevated,
          title: Text(title),
          content: Text(
            body,
            style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                  color: PulseTokens.textSecondary,
                  height: 1.5,
                ),
          ),
          actions: [
            PulseButton(
              label: ctx.l10n.actionCancel,
              variant: PulseButtonVariant.ghost,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
            PulseButton(
              label: confirmLabel,
              variant: danger
                  ? PulseButtonVariant.danger
                  : PulseButtonVariant.primary,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        );
      },
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final life = context.watch<ServiceLifecycleController>();
    final busy = life.actionBusy || life.isTransitioning;

    final buttons = <Widget>[
      if (life.canRepair)
        PulseButton(
          label: texts.actionRepairInstall,
          icon: LucideIcons.wrench,
          loading: busy && life.state == PulseServiceScmState.notInstalled,
          onPressed: busy
              ? null
              : () => _run(
                    context,
                    life.repairInstall,
                  ),
        ),
      if (life.canStart ||
          life.state == PulseServiceScmState.stopped ||
          life.state == PulseServiceScmState.unknown)
        PulseButton(
          label: texts.actionStart,
          icon: LucideIcons.play,
          loading: busy &&
              (life.state == PulseServiceScmState.stopped ||
                  life.state == PulseServiceScmState.unknown ||
                  life.state == PulseServiceScmState.startPending),
          onPressed: life.canStart
              ? () => _run(
                    context,
                    life.startService,
                  )
              : null,
        ),
      if (life.canRestart || life.state == PulseServiceScmState.running)
        PulseButton(
          label: texts.actionRestart,
          icon: LucideIcons.refreshCw,
          variant: PulseButtonVariant.secondary,
          loading: busy && life.state == PulseServiceScmState.startPending,
          onPressed: life.canRestart
              ? () => _run(
                    context,
                    life.restartService,
                    confirmRestart: true,
                  )
              : null,
        ),
      if (life.canStop || life.state == PulseServiceScmState.running)
        PulseButton(
          label: texts.actionStop,
          icon: LucideIcons.square,
          variant: PulseButtonVariant.secondary,
          loading: busy && life.state == PulseServiceScmState.stopPending,
          onPressed: life.canStop
              ? () => _run(
                    context,
                    life.stopService,
                    confirmStop: true,
                  )
              : null,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (life.state == PulseServiceScmState.notInstalled && !life.canRepair)
          Text(
            life.recoveryMessage(texts),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: PulseTokens.textTertiary,
                  height: 1.45,
                ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: buttons,
        ),
        if (life.lastError case final error?) ...[
          const SizedBox(height: 10),
          Text(
            error(texts),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: PulseTokens.error,
                  height: 1.4,
                ),
          ),
        ],
      ],
    );
  }
}

/// Offline empty / recovery surface with a primary Start/Repair CTA.
class ServiceOfflineRecovery extends StatelessWidget {
  const ServiceOfflineRecovery({
    super.key,
    required this.titleFallback,
  });

  final String titleFallback;

  @override
  Widget build(BuildContext context) {
    final life = context.watch<ServiceLifecycleController>();
    final busy = life.actionBusy || life.isTransitioning;
    final texts = context.l10n;
    final actionLabel = life.primaryActionLabel(texts);

    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: PulseTokens.spaceXl,
              vertical: PulseTokens.space2xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  life.state == PulseServiceScmState.running
                      ? titleFallback
                      : life.recoveryTitle(texts),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontSize: 22,
                        letterSpacing: -0.3,
                        height: 1.25,
                      ),
                ),
                const SizedBox(height: 12),
                Text(
                  life.recoveryMessage(texts),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: PulseTokens.textSecondary,
                        height: 1.6,
                        fontSize: 14,
                      ),
                ),
                const SizedBox(height: PulseTokens.spaceLg),
                if (actionLabel != null)
                  PulseButton(
                    label: actionLabel,
                    icon: life.state == PulseServiceScmState.notInstalled
                        ? LucideIcons.wrench
                        : LucideIcons.play,
                    loading: busy,
                    onPressed: busy
                        ? null
                        : () async {
                            try {
                              await life.runPrimaryRecoveryAction();
                              if (!context.mounted) return;
                              if (life.lastSuccess case final done?) {
                                PulseSnack.success(context, done(texts));
                              }
                            } catch (e) {
                              if (!context.mounted) return;
                              PulseSnack.error(
                                context,
                                PulseUserErrors.fromObject(e)(texts),
                              );
                            }
                          },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
