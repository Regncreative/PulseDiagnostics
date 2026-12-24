import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/moment_controller.dart';
import '../../../application/timeline_window_controller.dart';
import '../../../l10n/dates.dart';
import '../../../l10n/l10n.dart';
import '../../../presentation/components/pulse_bottom_bar.dart';
import '../../../presentation/components/pulse_button.dart';
import '../../../presentation/utils/pulse_formatters.dart';
import '../../explanations/explanation_translations.dart';
import '../metric_history_view.dart';
import 'history_chart.dart';

/// The time bar at the bottom of Timeline and System Health (ADR-018 B2): the
/// last 24 hours, the picked moment, and the way back to now.
///
/// Keyboard: arrows move a minute, Ctrl and an arrow goes to the previous or
/// next problem, Escape goes back to now.
class MomentBar extends StatelessWidget {
  const MomentBar({super.key, required this.showsWindow});

  /// Frames the time the big chart of the page shows.
  final bool showsWindow;

  static const double height = PulseBottomBar.height;
  static const double _clockWidth = 104;
  static const double _buttonMinWidth = 118;

  @override
  Widget build(BuildContext context) {
    final moment = context.watch<MomentController>();
    final time = DateTime.fromMillisecondsSinceEpoch(
      moment.pickedUnixMs ?? moment.clock().millisecondsSinceEpoch,
    );
    final textTheme = Theme.of(context).textTheme;
    final texts = context.l10n;
    return PulseBottomBar(
      growsWithText: false,
      padding: const EdgeInsets.only(left: 18, right: 20),
      child: Row(
        children: [
          IconButton(
            tooltip: texts.momentPreviousProblem,
            onPressed: moment.problemBefore() == null
                ? null
                : moment.goToPreviousProblem,
            icon: const Icon(LucideIcons.chevronLeft, size: 18),
          ),
          SizedBox(
            width: _clockWidth,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FittedBox(
                  child: Text(
                    PulseFormatters.clockTime(time),
                    style: textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w400,
                      height: 1.15,
                      letterSpacing: -1,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Text(
                  texts.shortDate(time),
                  style: textTheme.bodySmall
                      ?.copyWith(color: PulseTokens.textTertiary),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: texts.momentNextProblem,
            onPressed: moment.isNow ? null : moment.goToNextProblem,
            icon: const Icon(LucideIcons.chevronRight, size: 18),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: _MomentSlider(moment: moment, showsWindow: showsWindow),
          ),
          const SizedBox(width: 20),
          // The same width for both texts, or the strip would move.
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: _buttonMinWidth),
            child: PulseButton(
              label: moment.isNow
                  ? texts.momentThisIsNow
                  : texts.momentBackToNow,
              variant: moment.isNow
                  ? PulseButtonVariant.secondary
                  : PulseButtonVariant.primary,
              onPressed: moment.isNow ? null : moment.backToNow,
            ),
          ),
        ],
      ),
    );
  }
}

class _MomentSlider extends StatefulWidget {
  const _MomentSlider({required this.moment, required this.showsWindow});

  final MomentController moment;
  final bool showsWindow;

  @override
  State<_MomentSlider> createState() => _MomentSliderState();
}

class _MomentSliderState extends State<_MomentSlider> {
  bool _focused = false;

  MomentController get _moment => widget.moment;

  String _described(PulseLocalizations texts, int? unixMs) {
    if (unixMs == null) return texts.momentNow;
    final time = DateTime.fromMillisecondsSinceEpoch(unixMs);
    return '${PulseFormatters.clockTime(time)}, ${texts.shortDate(time)}';
  }

  @override
  Widget build(BuildContext context) {
    final moment = _moment;
    final window = widget.showsWindow
        ? context.watch<TimelineWindowController>()
        : null;
    final picked = moment.pickedUnixMs;
    final texts = context.l10n;
    final sentence = moment.sentence(texts, context.explanations);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            moment.step(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            moment.step(1),
        const SingleActivator(LogicalKeyboardKey.arrowLeft, control: true):
            moment.goToPreviousProblem,
        const SingleActivator(LogicalKeyboardKey.arrowRight, control: true):
            moment.goToNextProblem,
        const SingleActivator(LogicalKeyboardKey.escape): moment.backToNow,
      },
      child: Focus(
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: Semantics(
          slider: true,
          label: texts.momentSlider,
          value: sentence == null
              ? _described(texts, picked)
              : '${_described(texts, picked)}. ${sentence.title}',
          increasedValue: _described(
            texts,
            picked == null ? null : picked + kMsPerMinute,
          ),
          decreasedValue: _described(
            texts,
            (picked ?? moment.toUnixMs) - kMsPerMinute,
          ),
          onIncrease: () => moment.step(1),
          onDecrease: () => moment.step(-1),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(PulseTokens.radiusSm),
              border: Border.all(
                color: _focused ? PulseTokens.focusRing : Colors.transparent,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: HistoryChart(
                history: moment.history,
                fromUnixMs: moment.fromUnixMs,
                toUnixMs: moment.toUnixMs,
                resource: moment.resource,
                events: moment.problems,
                style: HistoryChartStyle.strip,
                background: PulseTokens.surface,
                pickedUnixMs: picked,
                window: window == null
                    ? null
                    : (
                        fromUnixMs: window.fromUnixMs,
                        toUnixMs: window.toUnixMs,
                      ),
                onPick: moment.pick,
                onOpenEvent: moment.openEventAt,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
