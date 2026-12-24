import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../app/theme/pulse_theme.dart';
import '../../application/metric_recording_controller.dart';
import '../../application/settings_controller.dart';
import '../components/pulse_button.dart';
import 'turn_off_recording.dart';

/// Tells every user once that Pulse records, what, for how long and that it
/// stays on this PC (ADR-018 A4).
class HistoryNotice extends StatelessWidget {
  const HistoryNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final recording = context.watch<MetricRecordingController>();
    final state = recording.recording;
    if (settings.historyNoticeSeen || state == null || !state.enabled) {
      return const SizedBox.shrink();
    }
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.fromLTRB(
          PulseTokens.pagePadX,
          4,
          PulseTokens.pagePadX,
          12,
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        decoration: BoxDecoration(
          color: PulseTokens.surfaceElevated,
          borderRadius: BorderRadius.circular(PulseTokens.radiusLg),
          border: Border.all(color: PulseTokens.strokeStrong),
        ),
        child: Row(
          children: [
            Icon(LucideIcons.history, size: 20, color: PulseTokens.accent),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pulse now remembers the last ${state.retentionDays} days.',
                    style: text.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Once a minute it notes how busy this PC is and which '
                    'apps use the most, so you can see what was going on when '
                    'something went wrong. No window titles, files or '
                    'websites. It never leaves this PC.',
                    style: text.bodySmall?.copyWith(
                      color: PulseTokens.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            PulseButton(
              label: 'Turn off',
              variant: PulseButtonVariant.secondary,
              onPressed: recording.changing
                  ? null
                  : () async {
                      if (await turnOffRecording(context, recording)) {
                        await settings.markHistoryNoticeSeen();
                      }
                    },
            ),
            const SizedBox(width: 8),
            PulseButton(
              label: 'OK',
              onPressed: settings.markHistoryNoticeSeen,
            ),
          ],
        ),
      ),
    );
  }
}
