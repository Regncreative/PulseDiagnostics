import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../application/assistant_controller.dart';
import '../../application/settings_controller.dart';
import '../../application/timeline_library_controller.dart';
import '../../application/timeline_session_controller.dart';
import '../design_system/pulse_dialog.dart';
import '../utils/pulse_snack.dart';
import '../utils/pulse_user_errors.dart';

/// Asks, then puts every setting back and removes the key for LM Studio.
Future<void> resetAllSettings(BuildContext context) async {
  final settings = context.read<SettingsController>();
  final timeline = context.read<TimelineSessionController>();
  final library = context.read<TimelineLibraryController>();
  final keys = context.read<AssistantController>().tokenStore;
  final isSure = await showPulseConfirmDialog(
    context: context,
    title: 'Reset all settings?',
    message: 'Every choice goes back to how it was at first. Marked and '
        'hidden events, saved searches and a saved key for LM Studio are '
        'forgotten. The recorded history and your reports stay.',
    confirmLabel: 'Reset',
  );
  if (!isSure) return;
  // First, while this page is still there to say so: the settings bring back
  // the welcome screen.
  if (!keys.delete() && context.mounted) {
    PulseSnack.error(
      context,
      'Windows could not remove the key for LM Studio. You find it in Windows '
      'Credential Manager.',
    );
  }
  try {
    await settings.resetAll();
    await library.load();
    await timeline.applyLiveMonitoringPreference();
  } catch (e) {
    if (context.mounted) {
      PulseSnack.error(context, PulseUserErrors.fromObject(e));
    }
  }
}
