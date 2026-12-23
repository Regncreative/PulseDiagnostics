import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../app/theme/pulse_theme.dart';
import '../timeline_display.dart';
import 'timeline_event_details.dart';

/// One Windows event beside a page that has no event list of its own, such as
/// Crashes.
class EventSidePanel extends StatelessWidget {
  const EventSidePanel({super.key, required this.event, required this.onClose});

  final TimelineEvent event;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 4, PulseTokens.pagePadX, 12),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: PulseTokens.surface,
          borderRadius: BorderRadius.circular(PulseTokens.radiusCard),
          border: Border.all(color: PulseTokens.stroke),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 10, 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${event.severityVisual.label}, '
                      '${event.absoluteTimeLabel}',
                      style: textTheme.bodySmall
                          ?.copyWith(color: PulseTokens.textTertiary),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: onClose,
                    icon: const Icon(LucideIcons.x, size: 17),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                children: [
                  Text(event.displayTitle, style: textTheme.headlineSmall),
                  const SizedBox(height: 10),
                  TimelineEventDetails(event: event),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
