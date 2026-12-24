import 'package:material_ui/material_ui.dart';

import '../../app/theme/pulse_theme.dart';
import '../../application/metric_recording_controller.dart';
import '../../l10n/l10n.dart';
import '../utils/pulse_snack.dart';

/// Asks what to do with the recorded week, then turns recording off.
/// Returns whether it is off.
Future<bool> turnOffRecording(
  BuildContext context,
  MetricRecordingController recording,
) async {
  final texts = context.l10n;
  final delete = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      backgroundColor: PulseTokens.surfaceElevated,
      title: Text(texts.recordingOffTitle),
      content: Text(
        texts.recordingOffBody,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text(texts.actionCancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: Text(texts.recordingOffKeep),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: Text(texts.recordingOffDelete),
        ),
      ],
    ),
  );
  if (delete == null || !context.mounted) return false;
  final error = await recording.change(enabled: false, deleteHistory: delete);
  if (!context.mounted) return error == null;
  if (error != null) {
    PulseSnack.error(context, error(texts));
    return false;
  }
  PulseSnack.success(
    context,
    delete ? texts.recordingOffDeleted : texts.recordingOffDone,
  );
  return true;
}
