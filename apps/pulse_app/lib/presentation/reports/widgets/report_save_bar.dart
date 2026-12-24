import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/reports_controller.dart';
import '../../../application/settings_controller.dart';
import '../../../features/reports/report_exporter.dart';
import '../../../features/reports/report_models.dart';
import '../../../l10n/l10n.dart';
import '../../../platform/shell_open.dart';
import '../../components/pulse_bottom_bar.dart';
import '../../components/pulse_button.dart';
import '../../components/pulse_link.dart';
import '../../components/pulse_segmented_control.dart';
import '../../components/pulse_switch.dart';
import '../../utils/pulse_snack.dart';
import '../../utils/pulse_user_errors.dart';

/// What the file becomes, where it goes, and the button that saves it.
class ReportSaveBar extends StatelessWidget {
  const ReportSaveBar({super.key});

  static const double _gap = 24;
  static const double _maskWidth = 250;

  @override
  Widget build(BuildContext context) {
    final reports = context.watch<ReportsController>();
    final settings = context.watch<SettingsController>();
    final textTheme = Theme.of(context).textTheme;
    final small = textTheme.bodySmall?.copyWith(
      color: PulseTokens.textTertiary,
      letterSpacing: 0,
    );
    return PulseBottomBar(
      child: Row(
        children: [
          PulseSegmentedControl<ReportFormat>(
            selected: reports.format,
            onChanged: reports.chooseFormat,
            segments: [
              for (final format in ReportFormat.values)
                PulseSegment(
                  value: format,
                  label: format.label,
                  enabled: format != ReportFormat.csv ||
                      reports.template.supportsCsv,
                ),
            ],
          ),
          const SizedBox(width: _gap),
          Expanded(child: _Destination(reports: reports, settings: settings)),
          const SizedBox(width: _gap),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maskWidth),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'Hide personal details',
                  textAlign: TextAlign.right,
                  style: textTheme.bodyMedium?.copyWith(
                    color: PulseTokens.textPrimary,
                    letterSpacing: 0,
                  ),
                ),
                Text(
                  settings.maskPersonalDataInExports
                      ? 'Look through the file before you share it'
                      : 'The file names people and this PC',
                  textAlign: TextAlign.right,
                  style: small,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          PulseSwitch(
            label: 'Hide personal details',
            value: settings.maskPersonalDataInExports,
            onChanged: settings.setMaskPersonalDataInExports,
          ),
          const SizedBox(width: _gap),
          PulseButton(
            label: 'Save report',
            icon: LucideIcons.download,
            loading: reports.saving,
            onPressed: reports.draft == null ? null : () => _save(context),
          ),
        ],
      ),
    );
  }

  Future<void> _save(BuildContext context) async {
    try {
      final saved = await context.read<ReportsController>().save();
      if (saved != null && context.mounted) {
        PulseSnack.success(context, saved.summary);
      }
    } catch (e) {
      if (context.mounted) {
        PulseSnack.error(context, PulseUserErrors.fromObject(e)(context.l10n));
      }
    }
  }
}

/// The name of the file and its folder.
class _Destination extends StatelessWidget {
  const _Destination({required this.reports, required this.settings});

  final ReportsController reports;
  final SettingsController settings;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final small = textTheme.bodySmall?.copyWith(
      color: PulseTokens.textTertiary,
      letterSpacing: 0,
    );
    final saved = reports.saved;
    final folder = settings.exportDirectory.trim();
    final name = saved == null
        ? '${reports.template.fileStem}.${reports.format.fileExtension}'
        : saved.path.split(Platform.pathSeparator).last;
    final place = folder.isEmpty
        ? ['Downloads', ...reportsSubfolder].join(', ')
        : folder;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.bodyMedium?.copyWith(
            color: PulseTokens.textPrimary,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
        ),
        Row(
          children: [
            Flexible(
              child: Tooltip(
                message: saved?.path ?? folder,
                child: Text(
                  saved == null ? 'Goes to $place.' : 'Saved in $place.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: small,
                ),
              ),
            ),
            const SizedBox(width: 6),
            if (saved == null)
              PulseLink(label: 'Change', onPressed: () => _change(context))
            else
              PulseLink(
                label: 'Open folder',
                onPressed: () => _open(context, File(saved.path).parent.path),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _change(BuildContext context) async {
    final folder = await getDirectoryPath(
      initialDirectory: settings.exportDirectory.trim().isEmpty
          ? null
          : settings.exportDirectory.trim(),
      confirmButtonText: 'Save reports here',
    );
    if (folder != null) await settings.setExportDirectory(folder);
  }

  void _open(BuildContext context, String folder) {
    if (openFolder(folder)) return;
    PulseSnack.error(context, 'Windows could not open $folder.');
  }
}
