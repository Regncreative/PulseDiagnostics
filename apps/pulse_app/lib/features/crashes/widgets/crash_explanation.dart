import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../l10n/dates.dart';
import '../../../l10n/l10n.dart';
import '../../../presentation/components/pulse_button.dart';
import '../../../presentation/components/pulse_facts.dart';
import '../../../presentation/components/pulse_link.dart';
import '../../../presentation/utils/pulse_formatters.dart';
import '../../explanations/explanation_translations.dart';
import '../crash_display.dart';
import 'crash_lanes.dart';

/// Below an opened [CrashLane]: the way to the picked moment, what happened,
/// what helps, and the details.
class CrashExplanation extends StatelessWidget {
  const CrashExplanation({
    super.key,
    required this.group,
    required this.pickedUnixMs,
    required this.momentNote,
    required this.onGoToMoment,
    required this.onCopy,
    required this.onOpenEvent,
    this.openingEvent = false,
  });

  static const double _detailsWidth = 368;
  static const double _iconColumn = 36;

  final CrashGroup group;
  final int pickedUnixMs;

  /// What there is to see at the picked moment.
  final String momentNote;

  /// Null when PulseService cannot show the past.
  final VoidCallback? onGoToMoment;
  final VoidCallback onCopy;

  /// Null when the list has no event for the picked crash.
  final VoidCallback? onOpenEvent;
  final bool openingEvent;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final time = DateTime.fromMillisecondsSinceEpoch(pickedUnixMs);
    final when = DateUtils.isSameDay(time, DateTime.now())
        ? PulseFormatters.clockTime(time)
        : texts.dateAndTime(time);
    final explanations = context.explanations;
    final recommendation = explanations.crashRecommendation(group);
    final textTheme = Theme.of(context).textTheme;
    final body = textTheme.bodyMedium?.copyWith(
      fontSize: 14.5,
      height: 1.55,
      letterSpacing: 0,
    );
    Widget title(String text, {Color? color}) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            text,
            style: textTheme.titleSmall?.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: color ?? PulseTokens.textPrimary,
            ),
          ),
        );
    return ColoredBox(
      color: PulseTokens.surface,
      child: Padding(
        padding: const EdgeInsets.only(
          right: PulseTokens.pagePadX,
          bottom: PulseTokens.spaceLg,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: CrashLaneLayout.nameWidth(context),
              child: onGoToMoment == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(
                        left: PulseTokens.pagePadX + _iconColumn,
                        right: 24,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: PulseButton(
                              label: texts.crashGoTo(when),
                              icon: LucideIcons.play,
                              variant: PulseButtonVariant.secondary,
                              onPressed: onGoToMoment,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            momentNote,
                            style: body?.copyWith(
                              fontSize: 13.5,
                              color: PulseTokens.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title(texts.crashWhatHappened),
                    SelectableText(
                      explanations.crashSummary(group),
                      style: body?.copyWith(color: PulseTokens.textSecondary),
                    ),
                    if (recommendation.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      title(texts.adviceTitle, color: PulseTokens.warning),
                      SelectableText(
                        recommendation,
                        style: body?.copyWith(color: PulseTokens.textPrimary),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            SizedBox(
              width: _detailsWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title(texts.crashDetails),
                  PulseFacts(crashFacts(texts, group)),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 20,
                    children: [
                      PulseLink(label: texts.crashCopy, onPressed: onCopy),
                      if (onOpenEvent != null || openingEvent)
                        PulseLink(
                          label: openingEvent
                              ? texts.crashOpening
                              : texts.crashShowEvent,
                          onPressed: openingEvent ? null : onOpenEvent,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
