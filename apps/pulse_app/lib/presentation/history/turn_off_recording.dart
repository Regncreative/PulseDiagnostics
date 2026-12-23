import 'package:flutter/material.dart';

import '../../app/theme/pulse_theme.dart';
import '../../application/metric_recording_controller.dart';
import '../utils/pulse_snack.dart';

/// Asks what to do with the recorded week, then turns recording off.
/// Returns whether it is off.
Future<bool> turnOffRecording(
  BuildContext context,
  MetricRecordingController recording,
) async {
  final delete = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      backgroundColor: PulseTokens.surfaceElevated,
      title: const Text('Turn off the history?'),
      content: const Text(
        'Pulse stops recording how busy this PC is, for everyone who uses '
        'it. Live values and events stay as they are.\n\n'
        'What should happen to what is recorded already?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('Turn off, keep it for now'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text('Turn off and delete'),
        ),
      ],
    ),
  );
  if (delete == null || !context.mounted) return false;
  final error = await recording.change(enabled: false, deleteHistory: delete);
  if (!context.mounted) return error == null;
  if (error != null) {
    PulseSnack.error(context, error);
    return false;
  }
  PulseSnack.success(
    context,
    delete ? 'History is off and deleted.' : 'History is off.',
  );
  return true;
}
