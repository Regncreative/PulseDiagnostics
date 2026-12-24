import 'package:material_ui/material_ui.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../l10n/l10n.dart';
import '../../../presentation/components/pulse_side_panel.dart';
import '../../explanations/explanation_translations.dart';
import '../timeline_display.dart';
import 'timeline_event_details.dart';

/// One Windows event beside a page that has no event list of its own, such as
/// Crashes.
class EventSidePanel extends StatelessWidget {
  const EventSidePanel({super.key, required this.event, required this.onClose});

  final TimelineEvent event;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => PulseSidePanel(
        label: '${severityName(context.l10n, event.severity)}, '
            '${event.absoluteTime(context.l10n)}',
        onClose: onClose,
        topLine: true,
        children: [
          Text(
            context.explanations.eventTitle(event),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 10),
          TimelineEventDetails(event: event),
        ],
      );
}
