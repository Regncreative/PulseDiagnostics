import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/timeline_library_controller.dart';
import '../../../ipc/pulse_ipc_client.dart';
import '../../../l10n/l10n.dart';
import '../../../presentation/components/pulse_badge.dart';
import '../../../presentation/components/pulse_segmented_control.dart';
import '../../../presentation/utils/pulse_snack.dart';
import '../../explanations/explanation_translations.dart';
import '../evtx_import.dart';
import '../hidden_event_types.dart';
import '../timeline_display.dart';
import '../timeline_incident_engine.dart';
import '../timeline_incident_texts.dart';
import 'detail_section.dart';
import 'metadata_table.dart';

/// The opened event of the Timeline: Explained / Technical / Raw XML
/// (AGENTS.md information hierarchy), below its title.
/// Compact Wevtapi fields come from the list [TimelineEvent]; raw XML is lazy-loaded.
class TimelineEventDetails extends StatefulWidget {
  const TimelineEventDetails({
    super.key,
    required this.event,
    this.rcaHint,
    this.relatedEvents = const [],
    this.onSelectRelated,
  });

  final TimelineEvent event;
  final TimelineRcaHint? rcaHint;
  final List<TimelineEvent> relatedEvents;
  final ValueChanged<TimelineEvent>? onSelectRelated;

  @override
  State<TimelineEventDetails> createState() => _TimelineEventDetailsState();
}

class _TimelineEventDetailsState extends State<TimelineEventDetails> {
  String? _rawXml;
  bool _loadingXml = false;
  String? _xmlError;
  bool _xmlRequested = false;
  _DetailLevel _level = _DetailLevel.explained;

  TimelineEvent get event => widget.event;

  @override
  void didUpdateWidget(covariant TimelineEventDetails oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.event.eventId != widget.event.eventId) {
      _rawXml = widget.event.rawXml.isNotEmpty ? widget.event.rawXml : null;
      _loadingXml = false;
      _xmlError = null;
      _xmlRequested = false;
    }
  }

  @override
  void initState() {
    super.initState();
    if (event.rawXml.isNotEmpty) {
      _rawXml = event.rawXml;
      _xmlRequested = true;
    }
  }

  Future<void> _loadRawXml() async {
    if (_xmlRequested || _loadingXml) return;
    // Imported events came with their XML; looking up their record id here
    // would return an unrelated event from this PC's log.
    if (isImportedEvent(event)) {
      setState(() {
        _xmlRequested = true;
        _xmlError = context.l10n.xmlNotInFile;
      });
      return;
    }
    if (event.channel.isEmpty || event.recordId == 0) {
      setState(() {
        _xmlRequested = true;
        _xmlError = context.l10n.xmlNoRecord;
      });
      return;
    }
    setState(() {
      _loadingXml = true;
      _xmlError = null;
      _xmlRequested = true;
    });
    try {
      final ipc = context.read<PulseIpcClient>();
      final detail = await ipc.getTimelineEventDetail(
        channel: event.displayChannel,
        recordId: event.recordId,
      );
      if (!mounted) return;
      if (!detail.found) {
        setState(() {
          _loadingXml = false;
          _xmlError = context.l10n.xmlEventGone;
        });
        return;
      }
      setState(() {
        _loadingXml = false;
        _rawXml = detail.event.rawXml;
        if (_rawXml == null || _rawXml!.isEmpty) {
          _xmlError = context.l10n.xmlNotReturned;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingXml = false;
        _xmlError = e.toString();
      });
    }
  }

  List<MetadataEntry> _technicalEntries({required bool dense}) {
    String dash(String v) => dense ? (v.isEmpty ? '—' : v) : v;
    String hexKeywords() {
      if (!event.hasKeywords) return '';
      return '0x${event.keywords.toUnsigned(64).toRadixString(16)}';
    }

    // Structured Wevtapi system props mirrored on TimelineEvent.
    // Version / Qualifiers / Provider Guid appear in Raw Event XML when present
    // (not duplicated as structured columns in R2 — see validation report).
    final texts = context.l10n;
    return [
      MetadataEntry(texts.fieldLoggedUtc, dash(event.timestampIso)),
      MetadataEntry(
        texts.fieldLoggedUnix,
        event.timestampUnixMs == 0
            ? dash('')
            : event.timestampUnixMs.toString(),
      ),
      MetadataEntry(texts.fieldProvider, dash(event.providerName)),
      MetadataEntry(
        texts.fieldEventId,
        event.winEventId == 0 ? dash('') : event.winEventId.toString(),
      ),
      MetadataEntry(texts.fieldChannel, dash(event.displayChannel)),
      MetadataEntry(texts.fieldComputer, dash(event.computerName)),
      MetadataEntry(
        texts.fieldLevel,
        dash(event.levelName.isNotEmpty
            ? event.levelName
            : severityName(texts, event.severity)),
      ),
      MetadataEntry(
        texts.fieldTask,
        event.hasTask ? event.task.toString() : dash(''),
      ),
      MetadataEntry(
        texts.fieldOpcode,
        event.hasOpcode ? event.opcode.toString() : dash(''),
      ),
      MetadataEntry(texts.fieldKeywords, dash(hexKeywords())),
      MetadataEntry(
        texts.fieldProcessName,
        dash(event.processName),
      ),
      MetadataEntry(
        'PID',
        event.hasProcessId ? event.processId.toString() : dash(''),
      ),
      MetadataEntry(
        texts.fieldThreadId,
        event.hasThreadId ? event.threadId.toString() : dash(''),
      ),
      MetadataEntry(texts.fieldUser, dash(event.userSid)),
      MetadataEntry(
        texts.fieldRecordId,
        event.recordId == 0 ? dash('') : event.recordId.toString(),
      ),
      MetadataEntry(texts.fieldActivityId, dash(event.activityId)),
      MetadataEntry(
        texts.fieldRelatedActivityId,
        dash(event.relatedActivityId),
      ),
      MetadataEntry(
        texts.fieldCategory,
        dash(categoryName(texts, event.category)),
      ),
      MetadataEntry(
        texts.fieldImportance,
        dash(importanceName(texts, event.importance)),
      ),
      MetadataEntry(
        texts.fieldPulseId,
        dense
            ? (event.eventId.isEmpty ? '—' : event.eventId)
            : dash(event.eventId),
      ),
    ];
  }

  /// Hides or shows again every event with this provider and Event ID
  /// (issue #25). Only Pulse's view changes; Windows' logs stay as they are.
  Future<void> _toggleHiddenType(TimelineLibraryController library) async {
    final key = hiddenEventTypeKeyOf(event);
    if (key == null) return;
    if (library.isHiddenType(event)) {
      await library.showEventType(key);
      if (!mounted) return;
      PulseSnack.info(context, context.l10n.eventUnhidden);
      return;
    }
    await library.hideEventType(
      event,
      title: hiddenEventTypeTitleOf(event, event.displayTitle),
    );
    if (!mounted) return;
    PulseSnack.info(
      context,
      context.l10n.eventHidden(event.providerName, '${event.winEventId}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<TimelineLibraryController>();
    final texts = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...switch (_level) {
          _DetailLevel.explained => _explained(context, library),
          _DetailLevel.technical => _technical(context),
          _DetailLevel.raw => _raw(context),
        },
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: PulseSegmentedControl<_DetailLevel>(
                segments: [
                  PulseSegment(
                    value: _DetailLevel.explained,
                    label: texts.eventExplained,
                  ),
                  PulseSegment(
                    value: _DetailLevel.technical,
                    label: texts.eventTechnical,
                  ),
                  PulseSegment(
                    value: _DetailLevel.raw,
                    label: texts.eventRaw,
                  ),
                ],
                selected: _level,
                onChanged: (level) {
                  setState(() => _level = level);
                  if (level == _DetailLevel.raw) _loadRawXml();
                },
              ),
            ),
            _EventActions(
              bookmarked: library.isBookmarked(event.eventId),
              pinned: library.isPinned(event.eventId),
              onToggleBookmark: () => library.toggleBookmark(event.eventId),
              onTogglePin: () => library.togglePin(event.eventId),
              hiddenType: library.isHiddenType(event),
              onToggleHiddenType: hiddenEventTypeKeyOf(event) == null
                  ? null
                  : () => _toggleHiddenType(library),
            ),
          ],
        ),
      ],
    );
  }

  /// Level 1 — what it means and whether the user needs to act.
  List<Widget> _explained(
    BuildContext context,
    TimelineLibraryController library,
  ) {
    final style = Theme.of(context).textTheme.bodyMedium;
    final hint = widget.rcaHint;
    final onSelectRelated = widget.onSelectRelated;
    final explanations = context.explanations;
    final texts = context.l10n;
    return [
      Text(
        explanations.eventSummary(event),
        style: style?.copyWith(color: PulseTokens.textSecondary),
      ),
      const SizedBox(height: 8),
      if (event.actionRequired)
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${texts.adviceTitle}. ',
                style: TextStyle(
                  color: PulseTokens.warning,
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextSpan(
                text: event.showRecommendationSection
                    ? explanations.eventRecommendation(event)
                    : texts.adviceMaybe,
              ),
            ],
          ),
          style: style?.copyWith(color: PulseTokens.textPrimary),
        )
      else
        Text(
          texts.adviceNone,
          style: style?.copyWith(color: PulseTokens.textTertiary),
        ),
      if (hint != null) ...[
        const SizedBox(height: 10),
        DetailSection(
          title: texts.possibleCause,
          child: _RcaHintBox(hint: hint),
        ),
      ],
      if (onSelectRelated != null)
        _EventLinks(
          event: event,
          relatedIds: hint?.relatedEventIds ?? const [],
          pool: widget.relatedEvents,
          onSelect: onSelectRelated,
        ),
    ];
  }

  /// Level 2 — technical summary, structured fields, original message.
  List<Widget> _technical(BuildContext context) {
    return [
      Text(
        technicalSummaryIn(context.l10n, event),
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: PulseTokens.textPrimary,
            ),
      ),
      const SizedBox(height: 8),
      DetailSection(
        title: context.l10n.technicalTitle,
        child: MetadataTable(entries: _technicalEntries(dense: false)),
      ),
      DetailSection(
        title: context.l10n.originalMessage,
        child: _OriginalMessageBox(
          message: event.message.isNotEmpty
              ? event.message
              : context.l10n.originalMessageNone,
        ),
      ),
    ];
  }

  /// Level 3 — the complete Event XML, loaded on demand.
  List<Widget> _raw(BuildContext context) {
    return [
      _RawXmlSection(
        loading: _loadingXml,
        error: _xmlError,
        xml: _rawXml,
        onLoad: _loadRawXml,
        loaded: _xmlRequested && !_loadingXml,
      ),
      DetailSection(
        title: context.l10n.rawTitle,
        child: MetadataTable(
          dense: true,
          entries: _technicalEntries(dense: true),
        ),
      ),
    ];
  }
}

/// Information hierarchy from AGENTS.md: human → technical → raw.
enum _DetailLevel { explained, technical, raw }

class _RcaHintBox extends StatelessWidget {
  const _RcaHintBox({required this.hint});

  final TimelineRcaHint hint;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final incident = incidentTexts(texts, hint.ruleId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          incident.cause,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: PulseTokens.textSecondary,
                height: 1.45,
              ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PulseBadge(
              label: texts.causeConfidence(hint.confidence.name),
              compact: true,
            ),
            PulseBadge(
              label: texts.causeRule(hint.ruleId),
              compact: true,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          texts.causeNextStep,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 4),
        Text(
          incident.nextStep,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: PulseTokens.textSecondary,
                height: 1.45,
              ),
        ),
      ],
    );
  }
}

class _EventLinks extends StatelessWidget {
  const _EventLinks({
    required this.event,
    required this.relatedIds,
    required this.pool,
    required this.onSelect,
  });

  final TimelineEvent event;
  final List<String> relatedIds;
  final List<TimelineEvent> pool;
  final ValueChanged<TimelineEvent> onSelect;

  @override
  Widget build(BuildContext context) {
    TimelineEvent? byId(String id) {
      for (final e in pool) {
        if (e.eventId == id) return e;
      }
      return null;
    }

    final related = [
      for (final id in relatedIds)
        if (id != event.eventId) byId(id),
    ].whereType<TimelineEvent>().toList();

    final sameProvider = pool
        .where(
          (e) =>
              e.eventId != event.eventId &&
              e.providerName.isNotEmpty &&
              e.providerName == event.providerName,
        )
        .take(3)
        .toList();

    final sameProcess = event.hasProcessId
        ? pool
            .where(
              (e) =>
                  e.eventId != event.eventId &&
                  e.hasProcessId &&
                  e.processId == event.processId,
            )
            .take(3)
            .toList()
        : const <TimelineEvent>[];

    final texts = context.l10n;
    Widget link(String label, TimelineEvent target) {
      return TextButton(
        onPressed: () => onSelect(target),
        child: Text(
          '$label · ${context.explanations.eventTitle(target)}',
          overflow: TextOverflow.ellipsis,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < related.length; i++)
          link(
            i == 0 ? texts.relatedPrevious : texts.relatedNext,
            related[i],
          ),
        for (final e in sameProvider) link(texts.relatedSameProvider, e),
        for (final e in sameProcess) link(texts.relatedSameProcess, e),
        if (relatedIds.length > 1)
          Text(
            texts.relatedSameIncident(relatedIds.length),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: PulseTokens.textTertiary,
                ),
          ),
      ],
    );
  }
}

class _RawXmlSection extends StatelessWidget {
  const _RawXmlSection({
    required this.loading,
    required this.error,
    required this.xml,
    required this.onLoad,
    required this.loaded,
  });

  final bool loading;
  final String? error;
  final String? xml;
  final VoidCallback onLoad;
  final bool loaded;

  @override
  Widget build(BuildContext context) {
    if (!loaded && !loading) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: onLoad,
          icon: const Icon(LucideIcons.fileCode, size: 16),
          label: Text(context.l10n.xmlLoad),
        ),
      );
    }
    if (loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
            Text(context.l10n.xmlLoading),
          ],
        ),
      );
    }
    if (error != null && (xml == null || xml!.isEmpty)) {
      return Text(
        error!,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: PulseTokens.severityWarning,
              height: 1.4,
            ),
      );
    }
    final text = xml ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: IconButton(
            tooltip: context.l10n.xmlCopy,
            onPressed: text.isEmpty
                ? null
                : () => Clipboard.setData(ClipboardData(text: text)),
            icon: const Icon(LucideIcons.copy, size: 16),
          ),
        ),
        _OriginalMessageBox(message: text.isEmpty ? context.l10n.xmlEmpty : text),
      ],
    );
  }
}

class _EventActions extends StatelessWidget {
  const _EventActions({
    required this.bookmarked,
    required this.pinned,
    required this.onToggleBookmark,
    required this.onTogglePin,
    required this.hiddenType,
    required this.onToggleHiddenType,
  });

  static const double _iconSize = 17;

  final bool bookmarked;
  final bool pinned;
  final VoidCallback onToggleBookmark;
  final VoidCallback onTogglePin;
  final bool hiddenType;

  /// Null when the event has no provider to match a type on.
  final VoidCallback? onToggleHiddenType;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: bookmarked ? texts.eventBookmarkRemove : texts.eventBookmark,
          onPressed: onToggleBookmark,
          icon: Icon(
            bookmarked ? LucideIcons.bookmarkCheck : LucideIcons.bookmark,
            size: _iconSize,
          ),
        ),
        IconButton(
          tooltip: pinned ? texts.eventUnpin : texts.eventPin,
          onPressed: onTogglePin,
          icon: Icon(
            pinned ? LucideIcons.pinOff : LucideIcons.pin,
            size: _iconSize,
          ),
        ),
        if (onToggleHiddenType != null)
          IconButton(
            tooltip: hiddenType
                ? texts.eventShowType
                : texts.eventHideType,
            onPressed: onToggleHiddenType,
            icon: Icon(
              hiddenType ? LucideIcons.eye : LucideIcons.eyeOff,
              size: _iconSize,
            ),
          ),
      ],
    );
  }
}

class _OriginalMessageBox extends StatelessWidget {
  const _OriginalMessageBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PulseTokens.surface.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(PulseTokens.radiusMd),
        border: Border.all(color: PulseTokens.strokeSubtle),
      ),
      child: SelectableText(
        message,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: PulseTokens.textSecondary,
              height: 1.45,
              fontFamily: PulseTheme.monoFont,
              fontFamilyFallback: PulseTheme.monoFallback,
            ),
      ),
    );
  }
}
