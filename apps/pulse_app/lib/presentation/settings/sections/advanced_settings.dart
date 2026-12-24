import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/diagnostics_controller.dart';
import '../../../application/settings_controller.dart';
import '../../../application/timeline_session_controller.dart';
import '../../../l10n/l10n.dart';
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

  final Widget choices;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final settings = context.watch<SettingsController>();
    final folder = settings.exportDirectory.trim();
    return SettingsFrame(
      title: folder.isEmpty
          ? texts.advancedTitle
          : texts.advancedTitleOwn,
      detail: folder.isEmpty
          ? texts.advancedDetail
          : folder,
      choices: choices,
      body: PulseTwoColumns(
        main: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PulseHeading(texts.filesGroup),
            const SizedBox(height: 14),
            SettingRow(
              name: texts.folderTitle,
              detail: folder.isEmpty ? texts.folderDefault : folder,
              control: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (folder.isNotEmpty) ...[
                    PulseLink(
                      label: texts.folderUseDownloads,
                      onPressed: () => settings.setExportDirectory(''),
                    ),
                    const SizedBox(width: 16),
                  ],
                  _button(
                    texts.actionChange,
                    () => _chooseFolder(context, settings),
                  ),
                ],
              ),
            ),
            SettingRow(
              name: texts.saveSettingsTitle,
              detail: texts.saveSettingsNote,
              control: _button(
                texts.actionSave,
                () => _saveFile(context, settings.exportSettingsJson),
              ),
            ),
            SettingRow(
              name: texts.loadSettingsTitle,
              detail: texts.loadSettingsNote,
              control: _button(
                texts.loadSettingsAction,
                () => _load(context, settings),
              ),
            ),
            SettingRow(
              name: texts.startOverTitle,
              detail: texts.startOverNote,
              control: _button(
                texts.resetAllAction,
                () => resetAllSettings(context),
              ),
            ),
            Divider(height: 1, color: PulseTokens.stroke),
          ],
        ),
        side: [
          PulseHeading(texts.faultGroup),
          const SizedBox(height: 14),
          SettingRow(
            name: texts.logMoreTitle,
            detail: texts.logMoreNote,
            control: PulseSwitch(
              label: texts.logMoreTitle,
              value: settings.debugLogging,
              onChanged: settings.setDebugLogging,
            ),
          ),
          SettingRow(
            name: texts.everyDetailTitle,
            detail: texts.everyDetailNote,
            control: PulseSwitch(
              label: texts.everyDetailTitle,
              value: settings.showAdvancedDiagnostics,
              onChanged: settings.setShowAdvancedDiagnostics,
            ),
          ),
          SettingRow(
            name: texts.saveLogTitle,
            detail: texts.saveLogNote,
            control: _button(
              texts.actionSave,
              () => _saveFile(
                context,
                context.read<DiagnosticsController>().exportLogsOnly,
              ),
            ),
          ),
          SettingRow(
            name: texts.countersTitle,
            detail: texts.countersNote,
            control: _button(texts.countersAction, () {
              context.read<DiagnosticsController>().resetClientCounters();
              PulseSnack.success(context, texts.countersDone);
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

  Future<void> _chooseFolder(
    BuildContext context,
    SettingsController settings,
  ) async {
    final current = settings.exportDirectory.trim();
    final folder = await getDirectoryPath(
      initialDirectory: current.isEmpty ? null : current,
      confirmButtonText: context.l10n.folderChoose,
    );
    if (folder != null) await settings.setExportDirectory(folder);
  }

  Future<void> _saveFile(
    BuildContext context,
    Future<ExportResult> Function() save,
  ) async {
    final texts = context.l10n;
    try {
      final saved = await save();
      if (context.mounted) {
        PulseSnack.success(context, texts.messageSavedTo(saved.path));
      }
    } catch (e) {
      if (context.mounted) {
        PulseSnack.error(context, PulseUserErrors.fromObject(e)(context.l10n));
      }
    }
  }

  Future<void> _load(BuildContext context, SettingsController settings) async {
    final texts = context.l10n;
    final timeline = context.read<TimelineSessionController>();
    final file = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(
          label: texts.loadSettingsFileType,
          extensions: const ['json'],
        ),
      ],
    );
    if (file == null || !context.mounted) return;
    final isSure = await showPulseConfirmDialog(
      context: context,
      title: texts.loadSettingsAskTitle,
      message: texts.loadSettingsAskBody(file.name),
      confirmLabel: texts.actionLoad,
    );
    if (!isSure) return;
    try {
      await settings.importSettingsJson(file.path);
      await timeline.applyLiveMonitoringPreference();
      if (context.mounted) PulseSnack.success(context, texts.loadSettingsDone);
    } on FormatException {
      if (context.mounted) {
        PulseSnack.error(
          context,
          texts.loadSettingsWrongFile(file.name),
        );
      }
    } catch (e) {
      if (context.mounted) {
        PulseSnack.error(context, PulseUserErrors.fromObject(e)(context.l10n));
      }
    }
  }
}
