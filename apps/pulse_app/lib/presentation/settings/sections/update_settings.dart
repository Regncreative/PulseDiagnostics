import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:pulse_protocol/pulse_constants.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/diagnostics_controller.dart';
import '../../../application/settings_controller.dart';
import '../../../application/update_check_controller.dart';
import '../../../ipc/pulse_ipc_client.dart';
import '../../../l10n/dates.dart';
import '../../../l10n/l10n.dart';
import '../../../platform/browser.dart';
import '../../../platform/pulse_deployment.dart';
import '../../components/pulse_button.dart';
import '../../components/pulse_facts.dart';
import '../../components/pulse_link.dart';
import '../../components/pulse_switch.dart';
import '../../components/pulse_two_columns.dart';
import '../../utils/pulse_snack.dart';
import '../widgets/settings_frame.dart';

/// Which Pulse this is, and whether there is a newer one. The Store edition
/// never asks; the Store keeps it up to date.
class UpdateSettings extends StatelessWidget {
  const UpdateSettings({super.key, required this.choices});

  final Widget choices;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final isFromStore = const WindowsPulseDeployment().isPackagedMsix;
    final updates = context.watch<UpdateCheckController>();
    final (title, detail) = isFromStore
        ? (
            texts.updateYouHaveTitle(kAppVersion),
            texts.updateStoreDetail,
          )
        : switch (updates.status) {
            UpdateCheckStatus.idle => (
                texts.updateYouHaveTitle(kAppVersion),
                texts.updateUnknownDetail,
              ),
            UpdateCheckStatus.checking => (
                texts.updateCheckingTitle,
                texts.updateCheckingDetail(kAppVersion),
              ),
            UpdateCheckStatus.upToDate => (
                texts.updateNewestTitle(kAppVersion),
                texts.updateNewestDetail,
              ),
            UpdateCheckStatus.available => (
                texts.updateAvailableTitle(updates.latest?.version ?? ''),
                texts.updateAvailableDetail(kAppVersion),
              ),
            UpdateCheckStatus.failed => (
                texts.updateYouHaveTitle(kAppVersion),
                updates.error?.call(texts) ?? texts.updateFailedDetail,
              ),
          };
    return SettingsFrame(
      title: title,
      detail: detail,
      choices: choices,
      actions: [if (!isFromStore) _action(context, updates)],
      body: PulseTwoColumns(
        main: isFromStore
            ? const SizedBox.shrink()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PulseHeading(texts.updateGroup),
                  const SizedBox(height: 14),
                  const AutomaticUpdateRow(),
                  SettingNote(
                    name: texts.updateAskedTitle,
                    detail: texts.updateAskedNote,
                  ),
                  if (updates.lastCheckedAt case final checked?)
                    PulseFactRow(
                      texts.updateAskedLast,
                      texts.dateAndTime(checked.toLocal()),
                    ),
                  Divider(height: 1, color: PulseTokens.stroke),
                ],
              ),
        side: _about(context),
      ),
    );
  }

  Widget _action(BuildContext context, UpdateCheckController updates) {
    final texts = context.l10n;
    final latest = updates.latest;
    if (updates.status == UpdateCheckStatus.available && latest != null) {
      return PulseButton(
        label: texts.updateOpenPage,
        icon: LucideIcons.externalLink,
        onPressed: () {
          if (openPulseGitHubPage(latest.pageUrl)) return;
          PulseSnack.error(
            context,
            texts.updateBrowserFailed('${latest.pageUrl}'),
          );
        },
      );
    }
    return PulseButton(
      label: texts.updateLookNow,
      icon: LucideIcons.refreshCw,
      variant: PulseButtonVariant.secondary,
      loading: updates.status == UpdateCheckStatus.checking,
      onPressed: updates.check,
    );
  }

  /// PulseService writes `24H2 (Build 26100.4351)`.
  static String _windowsVersion(PulseLocalizations texts, String version) {
    final match = RegExp(r'^(.+) \(Build ([\d.]+)\)$').firstMatch(version);
    return match == null
        ? version
        : texts.windowsVersionAndBuild(match[1]!, match[2]!);
  }

  List<Widget> _about(BuildContext context) {
    final texts = context.l10n;
    final service = context.select<PulseIpcClient, String>(
      (ipc) => ipc.status.serviceVersion,
    );
    final snapshot = context.watch<DiagnosticsController>().snapshot;
    final windows = [
      snapshot?.windowsEdition ?? '',
      _windowsVersion(texts, snapshot?.windowsVersion ?? ''),
    ].where((part) => part.trim().isNotEmpty).join(' ');
    return [
      PulseHeading(texts.aboutGroup),
      const SizedBox(height: 14),
      PulseFactRow(texts.aboutVersion, kAppVersion),
      PulseFactRow(texts.aboutBuilt, SettingsController.buildDate),
      PulseFactRow(
        texts.aboutService,
        service.isEmpty ? texts.aboutServiceOffline : service,
      ),
      PulseFactRow(texts.aboutProtocol, '$kProtocolVersion'),
      PulseFactRow(
        'Windows',
        windows.isEmpty ? texts.aboutWindowsUnknown : windows,
      ),
      Divider(height: 1, color: PulseTokens.stroke),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerLeft,
        child: PulseLink(
          label: texts.aboutCopyAddress,
          onPressed: () async {
            await Clipboard.setData(
              const ClipboardData(text: SettingsController.releasesUrl),
            );
            if (context.mounted) {
              PulseSnack.success(context, texts.aboutAddressCopied);
            }
          },
        ),
      ),
    ];
  }
}

/// Asks once a week, from Updates and from Privacy.
class AutomaticUpdateRow extends StatelessWidget {
  const AutomaticUpdateRow({super.key});

  @override
  Widget build(BuildContext context) => SettingRow(
        name: context.l10n.updateAutomaticTitle,
        detail: context.l10n.updateAutomaticNote,
        control: PulseSwitch(
          label: context.l10n.updateAutomaticTitle,
          value: context.select<SettingsController, bool>(
            (settings) => settings.checkUpdatesAutomatically,
          ),
          onChanged: context.read<UpdateCheckController>().setAutomatic,
        ),
      );
}
