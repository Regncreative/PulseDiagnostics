import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../application/assistant_controller.dart';
import '../../application/settings_controller.dart';
import '../../application/timeline_library_controller.dart';
import '../../application/timeline_session_controller.dart';
import '../../l10n/l10n.dart';
import '../design_system/pulse_dialog.dart';
import '../utils/pulse_snack.dart';
import '../utils/pulse_user_errors.dart';

/// Asks, then puts every setting back and removes the key for LM Studio.
Future<void> resetAllSettings(BuildContext context) async {
  final texts = context.l10n;
  final settings = context.read<SettingsController>();
  final timeline = context.read<TimelineSessionController>();
  final library = context.read<TimelineLibraryController>();
  final keys = context.read<AssistantController>().tokenStore;
  final isSure = await showPulseConfirmDialog(
    context: context,
    title: texts.resetAllTitle,
    message: texts.resetAllBody,
    confirmLabel: texts.actionReset,
  );
  if (!isSure) return;
  // First, while this page is still there to say so: the settings bring back
  // the welcome screen.
  if (!keys.delete() && context.mounted) {
    PulseSnack.error(
      context,
      texts.resetAllKeyFailed,
    );
  }
  try {
    await settings.resetAll();
    await library.load();
    await timeline.applyLiveMonitoringPreference();
  } catch (e) {
    if (context.mounted) {
      PulseSnack.error(context, PulseUserErrors.fromObject(e)(context.l10n));
    }
  }
}
