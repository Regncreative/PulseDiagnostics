import 'package:material_ui/material_ui.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../features/history/time_axis.dart';
import '../../../l10n/dates.dart';
import '../../../l10n/l10n.dart';

/// Something Pulse keeps, and from when until when.
class KeptData {
  const KeptData({
    required this.name,
    required this.detail,
    required this.amount,
    required this.actions,
    this.fromUnixMs,
    this.isKeptOn = false,
    this.isQuiet = false,
  });

  final String name;
  final String detail;

  /// How much it is, or where; short.
  final String amount;
  final List<Widget> actions;

  /// Start of its bar; null when there is nothing.
  final int? fromUnixMs;

  /// Stays until the user deletes it, so the bar goes on after now.
  final bool isKeptOn;

  /// Nothing is added to it at the moment.
  final bool isQuiet;
}

/// What Pulse keeps, as bars below one line of days that ends a little after
/// now.
class KeptDataChart extends StatelessWidget {
  const KeptDataChart({
    super.key,
    required this.nowUnixMs,
    required this.days,
    required this.items,
  });

  static const double _headHeight = 40;
  static const double _rowMinHeight = 66;
  static const double _nameShare = 0.28;
  static const double _amountWidth = 104;
  static const double _actionsWidth = 200;
  static const double _gap = 24;
  static const double _barHeight = 12;
  static const double _tickSpacing = 64;
  static const double _nowTagHeight = 22;
  static const double _nowTagPad = 9;
  static const double _labelTop = 10;

  /// Between the mark for now and the word after it.
  static const double _laterGap = 15;

  /// Half of a date below the line of days, such as `31 Dec`.
  static const double _halfDayLabel = 24;

  /// Of the days, for what is kept after now.
  static const double _laterShare = 0.21;
  static const int _msPerDay = Duration.millisecondsPerDay;

  final int nowUnixMs;
  final int days;
  final List<KeptData> items;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          const padX = PulseTokens.pagePadX;
          final width = constraints.maxWidth;
          final axisLeft = padX + (width - 2 * padX) * _nameShare;
          final axisWidth = width -
              axisLeft -
              padX -
              _actionsWidth -
              _amountWidth -
              2 * _gap;
          final fromUnixMs = nowUnixMs - days * _msPerDay;
          final nowX = axisWidth / (1 + _laterShare);
          double xOf(int unixMs) =>
              ((unixMs - fromUnixMs) / (nowUnixMs - fromUnixMs) * nowX)
                  .clamp(0, nowX);
          final small = Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 13,
                height: 1.2,
                letterSpacing: 0,
                color: PulseTokens.textTertiary,
              );
          final nowStyle = small?.copyWith(
            color: PulseTokens.onAccent,
            fontWeight: FontWeight.w600,
          );
          final texts = context.l10n;
          final halfNowTag =
              _widthOf(context, texts.keptNow, nowStyle) / 2 + _nowTagPad;
          final ticks = timeTicks(
            texts,
            fromUnixMs: fromUnixMs,
            toUnixMs: nowUnixMs,
            width: nowX,
            minSpacing:
                MediaQuery.textScalerOf(context).scale(_tickSpacing),
            wholeDays: true,
          );
          return Stack(
            children: [
              ExcludeSemantics(
                child: SizedBox(
                  height: _headHeight,
                  child: Stack(
                    children: [
                      for (final tick in ticks)
                        // Not below the mark for now.
                        if (nowX - xOf(tick.unixMs) >=
                            halfNowTag + _halfDayLabel)
                          _dayLabel(
                            texts,
                            axisLeft + xOf(tick.unixMs),
                            tick.unixMs,
                            small,
                          ),
                      Positioned(
                        left: axisLeft + nowX + halfNowTag + _laterGap,
                        top: _labelTop,
                        child: Text(texts.keptLater, style: small),
                      ),
                    ],
                  ),
                ),
              ),
              for (final tick in ticks)
                Positioned(
                  left: axisLeft + xOf(tick.unixMs),
                  top: _headHeight - 6,
                  bottom: 0,
                  width: 1,
                  child: ColoredBox(color: PulseTokens.stroke),
                ),
              Padding(
                padding: const EdgeInsets.only(top: _headHeight),
                child: Column(
                  children: [
                    for (final item in items)
                      _row(context, item, axisLeft, axisWidth, nowX, xOf),
                  ],
                ),
              ),
              Positioned(
                left: axisLeft + nowX - 1,
                top: 8,
                bottom: 0,
                width: 2,
                child: ColoredBox(color: PulseTokens.accent),
              ),
              Positioned(
                left: axisLeft + nowX,
                top: 7,
                child: FractionalTranslation(
                  translation: const Offset(-0.5, 0),
                  child: Container(
                    height: MediaQuery.textScalerOf(context)
                        .scale(_nowTagHeight),
                    alignment: Alignment.center,
                    padding:
                        const EdgeInsets.symmetric(horizontal: _nowTagPad),
                    decoration: BoxDecoration(
                      color: PulseTokens.accent,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      texts.keptNow,
                      style: nowStyle,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );

  static double _widthOf(BuildContext context, String text, TextStyle? style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  Widget _dayLabel(
    PulseLocalizations texts,
    double x,
    int unixMs,
    TextStyle? style,
  ) =>
      Positioned(
        left: x,
        top: _labelTop,
        child: FractionalTranslation(
          translation: const Offset(-0.5, 0),
          child: Text(
            texts.dayAndMonth(DateTime.fromMillisecondsSinceEpoch(unixMs)),
            style: style,
          ),
        ),
      );

  Widget _row(
    BuildContext context,
    KeptData item,
    double axisLeft,
    double axisWidth,
    double nowX,
    double Function(int unixMs) xOf,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final color = item.isQuiet ? PulseTokens.textTertiary : PulseTokens.accent;
    final from = item.fromUnixMs;
    final end = item.isKeptOn ? axisWidth : nowX;
    return Container(
      constraints: const BoxConstraints(minHeight: _rowMinHeight),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: PulseTokens.stroke)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: axisLeft,
            child: Padding(
              padding: const EdgeInsets.only(
                left: PulseTokens.pagePadX,
                right: _gap,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: textTheme.bodyLarge?.copyWith(
                      fontSize: 15.5,
                      height: 1.35,
                      letterSpacing: 0,
                      fontWeight: FontWeight.w500,
                      color: PulseTokens.textPrimary,
                    ),
                  ),
                  Text(
                    item.detail,
                    style: textTheme.bodySmall?.copyWith(
                      fontSize: 13,
                      height: 1.4,
                      letterSpacing: 0,
                      color: PulseTokens.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: axisWidth,
            height: _barHeight,
            child: from == null
                ? null
                : Stack(
                    children: [
                      Positioned(
                        left: xOf(from).clamp(0, nowX - _barHeight / 2),
                        width: end - xOf(from).clamp(0, nowX - _barHeight / 2),
                        height: _barHeight,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3),
                            gradient: LinearGradient(
                              colors: [
                                color,
                                color,
                                item.isKeptOn
                                    ? color.withValues(alpha: 0)
                                    : color,
                              ],
                              stops: [
                                0,
                                (nowX - xOf(from)) / (end - xOf(from) + 1),
                                1,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(width: _gap),
          SizedBox(
            width: _amountWidth,
            child: Text(
              item.amount,
              textAlign: TextAlign.right,
              style: textTheme.bodyMedium?.copyWith(
                height: 1.35,
                letterSpacing: 0,
                color: PulseTokens.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: _gap),
          SizedBox(
            width: _actionsWidth,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                for (final (index, action) in item.actions.indexed) ...[
                  if (index > 0) const SizedBox(width: 14),
                  Flexible(flex: index == 0 ? 0 : 1, child: action),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
