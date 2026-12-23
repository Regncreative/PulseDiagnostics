import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/diagnostics_controller.dart';
import '../../../application/settings_controller.dart';
import '../../../application/timeline_session_controller.dart';
import '../../../platform/export_writer.dart';
import '../../components/pulse_button.dart';
import '../../components/pulse_link.dart';
import '../../components/pulse_switch.dart';
import '../../components/pulse_two_columns.dart';
import '../../design_system/pulse_dialog.dart';
import '../../utils/pulse_snack.dart';
import '../../utils/pulse_user_errors.dart';
import '../reset_all_settings.dart';
import '../widgets/settings_frame.dart';

/// Where files go, and what helps when Pulse itself has a fault.
class AdvancedSettings extends StatelessWidget {
  const AdvancedSettings({super.key, required this.choices});

  static const _settingsFile = XTypeGroup(
    label: 'Settings of Pulse',
    extensions: ['json'],
  );

  final Widget choices;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final folder = settings.exportDirectory.trim();
    return SettingsFrame(
      title: folder.isEmpty
          ? 'Files you save go to Downloads.'
          : 'Files you save go to your own folder.',
      detail: folder.isEmpty
          ? 'Into a folder named Pulse. You can choose another one.'
          : folder,
      choices: choices,
      body: PulseTwoColumns(
        main: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PulseHeading('Files'),
            const SizedBox(height: 14),
            SettingRow(
              name: 'Folder for reports and other files',
              detail: folder.isEmpty ? 'Downloads, Pulse' : folder,
              control: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (folder.isNotEmpty) ...[
                    PulseLink(
                      label: 'Use Downloads',
                      onPressed: () => settings.setExportDirectory(''),
                    ),
                    const SizedBox(width: 16),
                  ],
                  _button('Change', () => _chooseFolder(settings)),
                ],
              ),
            ),
            SettingRow(
              name: 'Save your settings to a file',
              detail: 'To have them on another PC, or to come back to them.',
              control: _button(
                'Save',
                () => _saveFile(context, settings.exportSettingsJson),
              ),
            ),
            SettingRow(
              name: 'Load settings from a file',
              detail: 'Replaces what is set now.',
              control: _button('Choose file', () => _load(context, settings)),
            ),
            SettingRow(
              name: 'Start over',
              detail: 'Every setting goes back to how it was at first.',
              control: _button(
                'Reset all settings',
                () => resetAllSettings(context),
              ),
            ),
            Divider(height: 1, color: PulseTokens.stroke),
          ],
        ),
        side: [
          const PulseHeading('When Pulse itself has a fault'),
          const SizedBox(height: 14),
          SettingRow(
            name: 'Write more into its log',
            detail: 'Helps to find a fault. Stays on this PC.',
            control: PulseSwitch(
              label: 'Write more into its log',
              value: settings.debugLogging,
              onChanged: settings.setDebugLogging,
            ),
          ),
          SettingRow(
            name: 'Every detail in Diagnostics',
            detail: 'Shows the technical part without a click.',
            control: PulseSwitch(
              label: 'Every detail in Diagnostics',
              value: settings.showAdvancedDiagnostics,
              onChanged: settings.setShowAdvancedDiagnostics,
            ),
          ),
          SettingRow(
            name: 'Save the log to a file',
            detail: 'What Pulse did since it started.',
            control: _button(
              'Save',
              () => _saveFile(
                context,
                context.read<DiagnosticsController>().exportLogsOnly,
              ),
            ),
          ),
          SettingRow(
            name: 'Counters in Diagnostics',
            detail: 'Counts messages from now on again.',
            control: _button('Set to zero', () {
              context.read<DiagnosticsController>().resetClientCounters();
              PulseSnack.success(context, 'The counters are at zero.');
            }),
          ),
          Divider(height: 1, color: PulseTokens.stroke),
        ],
      ),
    );
  }

  Widget _button(String label, VoidCallback onPressed) => PulseButton(
        label: label,
        variant: PulseButtonVariant.secondary,
        onPressed: onPressed,
      );

  Future<void> _chooseFolder(SettingsController settings) async {
    final current = settings.exportDirectory.trim();
    final folder = await getDirectoryPath(
      initialDirectory: current.isEmpty ? null : current,
      confirmButtonText: 'Save files here',
    );
    if (folder != null) await settings.setExportDirectory(folder);
  }

  Future<void> _saveFile(
    BuildContext context,
    Future<ExportResult> Function() save,
  ) async {
    try {
      final saved = await save();
      if (context.mounted) PulseSnack.success(context, saved.summary);
    } catch (e) {
      if (context.mounted) {
        PulseSnack.error(context, PulseUserErrors.fromObject(e));
      }
    }
  }

  Future<void> _load(BuildContext context, SettingsController settings) async {
    final timeline = context.read<TimelineSessionController>();
    final file = await openFile(acceptedTypeGroups: const [_settingsFile]);
    if (file == null || !context.mounted) return;
    final isSure = await showPulseConfirmDialog(
      context: context,
      title: 'Load these settings?',
      message: '${file.name} replaces what is set now.',
      confirmLabel: 'Load',
    );
    if (!isSure) return;
    try {
      await settings.importSettingsJson(file.path);
      await timeline.applyLiveMonitoringPreference();
      if (context.mounted) PulseSnack.success(context, 'Settings loaded.');
    } on FormatException {
      if (context.mounted) {
        PulseSnack.error(
          context,
          '${file.name} is not a settings file of Pulse. Nothing changed.',
        );
      }
    } catch (e) {
      if (context.mounted) {
        PulseSnack.error(context, PulseUserErrors.fromObject(e));
      }
    }
  }
}
