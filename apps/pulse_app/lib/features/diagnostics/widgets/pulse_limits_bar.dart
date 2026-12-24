import 'package:material_ui/material_ui.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../presentation/components/pulse_bottom_bar.dart';
import '../pulse_condition.dart';

/// How much of its own limits Pulse uses, along the bottom of the page.
class PulseLimitsBar extends StatelessWidget {
  const PulseLimitsBar({
    super.key,
    required this.sentence,
    required this.limits,
  });

  static const double _sentenceWidth = 104;
  static const double _gap = 36;

  final String sentence;
  final List<PulseLimit> limits;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return PulseBottomBar(
      child: Row(
        children: [
          SizedBox(
            width: _sentenceWidth,
            child: Text(
              sentence,
              style: textTheme.bodyMedium?.copyWith(
                color: PulseTokens.textPrimary,
                fontWeight: FontWeight.w600,
                height: 1.3,
                letterSpacing: 0,
              ),
            ),
          ),
          for (final limit in limits) ...[
            const SizedBox(width: _gap),
            Expanded(child: _Limit(limit)),
          ],
        ],
      ),
    );
  }
}

class _Limit extends StatelessWidget {
  const _Limit(this.limit);

  static const double _barHeight = 7;
  static const double _barRadius = 2;

  /// So that a value near zero is still seen as measured.
  static const double _leastFraction = 0.01;

  final PulseLimit limit;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: PulseTokens.textPrimary,
      letterSpacing: 0,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final fraction = limit.fraction?.clamp(_leastFraction, 1.0) ?? 0.0;
    return MergeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  limit.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                limit.value,
                style: style?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(_barRadius),
            child: Container(
              height: _barHeight,
              color: PulseTokens.surfaceHover,
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: fraction,
                heightFactor: 1,
                child: ColoredBox(
                  color: limit.isExceeded
                      ? PulseTokens.warning
                      : PulseTokens.accent,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            limit.limit,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style?.copyWith(
              fontSize: 13,
              color: limit.isExceeded
                  ? PulseTokens.warning
                  : PulseTokens.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}
