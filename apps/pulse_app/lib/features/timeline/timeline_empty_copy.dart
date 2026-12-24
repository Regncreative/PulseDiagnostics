import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/l10n.dart';
import 'timeline_display.dart';
import 'timeline_query.dart';

/// True when the retained session already contains at least one Security-channel event.
///
/// Used to distinguish "Security unavailable under LocalService" from an empty
/// filter result. Pulse does not invent Security availability.
bool sessionContainsSecurityChannelEvents(Iterable<TimelineEvent> events) {
  for (final e in events) {
    if (e.displayChannel.toLowerCase() == 'security') return true;
  }
  return false;
}

/// Timeline empty-state copy for list / filtered views.
String timelineEmptyMessage(
  PulseLocalizations texts, {
  required bool hasSessionEvents,
  required bool filtersActive,
  required TimelineQuery query,
  required bool sessionHasSecurityChannelEvents,
  required bool mock,
}) {
  final securitySource = query.source == TimelineSourceFilter.security;
  if (securitySource && !sessionHasSecurityChannelEvents) {
    return texts.timelineEmptySecurity;
  }

  if (!hasSessionEvents) {
    return mock
        // Not translated: only for development
        ? 'No sample events are loaded. Rebuild with PULSE_MOCK_TIMELINE or connect PulseService.'
        : texts.timelineEmptyListening;
  }
  if (filtersActive) {
    return texts.timelineEmptyFiltered;
  }
  return texts.timelineEmptyView;
}
