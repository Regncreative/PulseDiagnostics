import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../l10n/dates.dart';
import '../../../l10n/l10n.dart';
import '../../explanations/explanation_translations.dart';
import '../crash_display.dart';
import '../crash_history_summary.dart';

/// Which app crashed when, small and only to look at; the Crashes page has
/// the same lanes with everything behind them.
class CrashOverview extends StatelessWidget {
  const CrashOverview({super.key, required this.history, required this.until});

  static const int _maxLanes = 8;
  static const double _laneHeight = 38;
  static const double _countWidth = 26;
  static const double _gap = 12;

  /// Of the width, for the names.
  static const double _nameShare = 0.34;

  final CrashHistory history;

  /// When the history was read; the right edge.
  final DateTime until;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final explanations = context.explanations;
    // Two kinds of crash of one app share a lane here.
    final lanes = <String, List<CrashGroup>>{};
    for (final group in history.groups) {
      (lanes[CrashWords.of(texts, explanations, group).name] ??= []).add(group);
    }
    if (lanes.isEmpty) return const SizedBox.shrink();
    final days =
        history.days > 0 ? history.days : CrashHistorySummary.fallbackDays;
    final from = until.subtract(Duration(days: days));
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
          letterSpacing: 0,
          height: 1.3,
        );
    final small = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: PulseTokens.textTertiary,
          letterSpacing: 0,
        );
    return LayoutBuilder(
      builder: (context, constraints) {
        final nameWidth = constraints.maxWidth * _nameShare;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final MapEntry(key: name, value: groups)
                in lanes.entries.take(_maxLanes))
              _lane(texts, name, groups, from, nameWidth, style),
            const SizedBox(height: 7),
            Padding(
              padding: EdgeInsets.only(
                left: nameWidth + _gap,
                right: _countWidth + _gap,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(texts.dayAndMonth(from), style: small),
                  Text(texts.today, style: small),
                ],
              ),
            ),
            if (lanes.length > _maxLanes)
              Text(texts.andMore(lanes.length - _maxLanes), style: small),
          ],
        );
      },
    );
  }

  Widget _lane(
    PulseLocalizations texts,
    String name,
    List<CrashGroup> groups,
    DateTime from,
    double nameWidth,
    TextStyle? style,
  ) {
    final count = groups.fold<int>(0, (sum, group) => sum + group.count);
    return Semantics(
      label: '$name, ${texts.crashTimes(count)}',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _laneHeight),
        child: Row(
          children: [
            SizedBox(
              width: nameWidth,
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style?.copyWith(color: PulseTokens.textPrimary),
              ),
            ),
            const SizedBox(width: _gap),
            Expanded(
              child: SizedBox(
                height: _laneHeight,
                child: CustomPaint(
                  painter: _MarksPainter(
                    groups: groups,
                    fromUnixMs: from.millisecondsSinceEpoch,
                    toUnixMs: until.millisecondsSinceEpoch,
                    line: PulseTokens.stroke,
                  ),
                ),
              ),
            ),
            const SizedBox(width: _gap),
            SizedBox(
              width: _countWidth,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  '$count',
                  style: style?.copyWith(
                    color: PulseTokens.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MarksPainter extends CustomPainter {
  const _MarksPainter({
    required this.groups,
    required this.fromUnixMs,
    required this.toUnixMs,
    required this.line,
  });

  static const Size _mark = Size(8, 18);
  static const Radius _radius = Radius.circular(2);

  final List<CrashGroup> groups;
  final int fromUnixMs;
  final int toUnixMs;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(0, size.height - 1, size.width, 1),
      Paint()..color = line,
    );
    final room = math.max(0.0, size.width - _mark.width);
    for (final group in groups) {
      final paint = Paint()..color = CrashKindVisual.of(group.kind).color;
      for (final unixMs in group.occurrenceUnixMs) {
        if (unixMs < fromUnixMs) continue;
        final share = (unixMs - fromUnixMs) / (toUnixMs - fromUnixMs);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Offset(
                  room * share.clamp(0.0, 1.0),
                  (size.height - _mark.height) / 2,
                ) &
                _mark,
            _radius,
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MarksPainter old) =>
      old.groups != groups ||
      old.toUnixMs != toUnixMs ||
      old.line != line;
}
