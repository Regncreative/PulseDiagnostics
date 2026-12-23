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
import '../../../platform/browser.dart';
import '../../../platform/pulse_deployment.dart';
import '../../components/pulse_button.dart';
import '../../components/pulse_facts.dart';
import '../../components/pulse_link.dart';
import '../../components/pulse_switch.dart';
import '../../components/pulse_two_columns.dart';
import '../../utils/pulse_formatters.dart';
import '../../utils/pulse_snack.dart';
import '../widgets/settings_frame.dart';

/// Which Pulse this is, and whether there is a newer one. The Store edition
/// never asks; the Store keeps it up to date.
class UpdateSettings extends StatelessWidget {
  const UpdateSettings({super.key, required this.choices});

  final Widget choices;

  @override
  Widget build(BuildContext context) {
    final isFromStore = const WindowsPulseDeployment().isPackagedMsix;
    final updates = context.watch<UpdateCheckController>();
    final (title, detail) = isFromStore
        ? (
            'You have Pulse $kAppVersion.',
            'The Microsoft Store keeps it up to date.',
          )
        : switch (updates.status) {
            UpdateCheckStatus.idle => (
                'You have Pulse $kAppVersion.',
                'Pulse does not know yet whether there is a newer one.',
              ),
            UpdateCheckStatus.checking => (
                'Looking for a newer Pulse.',
                'You have $kAppVersion.',
              ),
            UpdateCheckStatus.upToDate => (
                'Pulse $kAppVersion is the newest.',
                'There is nothing to update.',
              ),
            UpdateCheckStatus.available => (
                'Pulse ${updates.latest?.version} is out.',
                'You have $kAppVersion. Its page says what is new and has the '
                    'download.',
              ),
            UpdateCheckStatus.failed => (
                'You have Pulse $kAppVersion.',
                updates.error ?? 'Pulse could not ask for the newest version.',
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
                  const PulseHeading('Newer versions'),
                  const SizedBox(height: 14),
                  const AutomaticUpdateRow(),
                  const SettingNote(
                    name: 'What is asked',
                    detail: 'GitHub, where Pulse is published, for the number '
                        'of the newest version. Nothing about this PC is '
                        'sent, and nothing is downloaded or installed.',
                  ),
                  if (updates.lastCheckedAt case final checked?)
                    PulseFactRow(
                      'Asked last',
                      PulseFormatters.dateAndTime(checked.toLocal()),
                    ),
                  Divider(height: 1, color: PulseTokens.stroke),
                ],
              ),
        side: _about(context),
      ),
    );
  }

  Widget _action(BuildContext context, UpdateCheckController updates) {
    final latest = updates.latest;
    if (updates.status == UpdateCheckStatus.available && latest != null) {
      return PulseButton(
        label: 'Open its page',
        icon: LucideIcons.externalLink,
        onPressed: () {
          if (openPulseGitHubPage(latest.pageUrl)) return;
          PulseSnack.error(
            context,
            'Windows could not open the browser. The page is '
            '${latest.pageUrl}',
          );
        },
      );
    }
    return PulseButton(
      label: 'Look now',
      icon: LucideIcons.refreshCw,
      variant: PulseButtonVariant.secondary,
      loading: updates.status == UpdateCheckStatus.checking,
      onPressed: updates.check,
    );
  }

  List<Widget> _about(BuildContext context) {
    final service = context.select<PulseIpcClient, String>(
      (ipc) => ipc.status.serviceVersion,
    );
    final snapshot = context.watch<DiagnosticsController>().snapshot;
    final windows = [
      snapshot?.windowsEdition ?? '',
      snapshot?.windowsVersion ?? '',
    ].where((part) => part.trim().isNotEmpty).join(' ');
    return [
      const PulseHeading('This Pulse'),
      const SizedBox(height: 14),
      const PulseFactRow('Version', kAppVersion),
      const PulseFactRow('Built on', SettingsController.buildDate),
      PulseFactRow(
        'Its service',
        service.isEmpty ? 'Not connected' : service,
      ),
      const PulseFactRow('Protocol between them', '$kProtocolVersion'),
      PulseFactRow(
        'Windows',
        windows.isEmpty ? 'Known when the service answers' : windows,
      ),
      Divider(height: 1, color: PulseTokens.stroke),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerLeft,
        child: PulseLink(
          label: 'Copy the address of all versions',
          onPressed: () async {
            await Clipboard.setData(
              const ClipboardData(text: SettingsController.releasesUrl),
            );
            if (context.mounted) {
              PulseSnack.success(context, 'Address copied.');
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
        name: 'Look for updates',
        detail: 'Once a week, asks GitHub for the newest version. Off by '
            'default.',
        control: PulseSwitch(
          label: 'Look for updates',
          value: context.select<SettingsController, bool>(
            (settings) => settings.checkUpdatesAutomatically,
          ),
          onChanged: context.read<UpdateCheckController>().setAutomatic,
        ),
      );
}
