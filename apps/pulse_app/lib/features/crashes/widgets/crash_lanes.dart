import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../l10n/dates.dart';
import '../../../l10n/l10n.dart';
import '../../../presentation/components/safe_hover.dart';
import '../../../presentation/health/widgets/process_app_icon.dart';
import '../../explanations/explanation_translations.dart';
import '../../history/time_axis.dart';
import '../crash_display.dart';

/// Widths shared by the date axis and the lanes below it.
abstract final class CrashLaneLayout {
  static const double countWidth = 118;
  static const double _nameWidth = 372;
  static const double _nameWidthNarrow = 300;
  static const double _wideWindow = 1320;

  static double nameWidth(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= _wideWindow
          ? _nameWidth
          : _nameWidthNarrow;
}

/// The time every lane shows.
typedef CrashPeriod = ({int fromUnixMs, int toUnixMs});

/// Dates above the lanes; the right edge is today.
class CrashDateAxis extends StatelessWidget {
  const CrashDateAxis({super.key, required this.period});

  static const double _height = 40;

  final CrashPeriod period;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: _height,
        child: Padding(
          padding: EdgeInsets.only(
            left: CrashLaneLayout.nameWidth(context),
            right: CrashLaneLayout.countWidth,
          ),
          child: CustomPaint(
            painter: _AxisPainter(
              texts: context.l10n,
              period: period,
              grid: PulseTokens.strokeSubtle,
              text: PulseTokens.textTertiary,
              strongText: PulseTokens.textPrimary,
              textStyle: Theme.of(context).textTheme.bodySmall!,
              textScaler: MediaQuery.textScalerOf(context),
            ),
          ),
        ),
      );
}

/// Dates at least this far apart, in logical pixels.
const double _tickSpacing = 110;

List<TimeTick> _ticks(
  PulseLocalizations texts,
  CrashPeriod period,
  double width,
) =>
    timeTicks(
      texts,
      fromUnixMs: period.fromUnixMs,
      toUnixMs: period.toUnixMs,
      width: width,
      minSpacing: _tickSpacing,
      wholeDays: true,
    );

double _xOf(int unixMs, CrashPeriod period, double width) =>
    (unixMs - period.fromUnixMs) /
    (period.toUnixMs - period.fromUnixMs) *
    width;

TextPainter _layout(String text, TextStyle style, TextScaler scaler) =>
    TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(
          fontSize: 13,
          height: 1.2,
          letterSpacing: 0,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();

void _paintGrid(
  Canvas canvas,
  Size size,
  PulseLocalizations texts,
  CrashPeriod period,
  Color color,
) {
  final paint = Paint()..color = color;
  for (final tick in _ticks(texts, period, size.width)) {
    final x = _xOf(tick.unixMs, period, size.width);
    canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height), paint);
  }
}

class _AxisPainter extends CustomPainter {
  const _AxisPainter({
    required this.texts,
    required this.period,
    required this.grid,
    required this.text,
    required this.strongText,
    required this.textStyle,
    required this.textScaler,
  });

  static const double _tickHeight = 6;
  static const double _labelGap = 10;

  final PulseLocalizations texts;
  final CrashPeriod period;
  final Color grid;
  final Color text;
  final Color strongText;
  final TextStyle textStyle;
  final TextScaler textScaler;

  @override
  void paint(Canvas canvas, Size size) {
    final today = _layout(
      texts.today,
      textStyle.copyWith(color: strongText, fontWeight: FontWeight.w600),
      textScaler,
    );
    final top = (size.height - _tickHeight - today.height) / 2;
    final todayLeft = size.width - today.width;
    today
      ..paint(canvas, Offset(todayLeft, top))
      ..dispose();

    final line = Paint()..color = grid;
    for (final tick in _ticks(texts, period, size.width)) {
      final x = _xOf(tick.unixMs, period, size.width);
      canvas.drawRect(
        Rect.fromLTWH(x, size.height - _tickHeight, 1, _tickHeight),
        line,
      );
      final label =
          _layout(tick.label, textStyle.copyWith(color: text), textScaler);
      final left = x - label.width / 2;
      if (left >= 0 && left + label.width + _labelGap <= todayLeft) {
        label.paint(canvas, Offset(left, top));
      }
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant _AxisPainter old) =>
      old.texts != texts ||
      old.period != period ||
      old.grid != grid ||
      old.strongText != strongText ||
      old.textScaler != textScaler;
}

/// One kind of crash of one app: a mark for each time it happened. Opened,
/// it names the dates, and one of the marks is picked.
///
/// Keyboard: Enter opens and closes; the arrows pick another crash while it is
/// open.
class CrashLane extends StatefulWidget {
  const CrashLane({
    super.key,
    required this.group,
    required this.period,
    required this.isOpen,
    required this.pickedUnixMs,
    required this.onToggle,
    required this.onPick,
  });

  final CrashGroup group;
  final CrashPeriod period;
  final bool isOpen;

  /// The crash whose moment the opened lane offers.
  final int pickedUnixMs;
  final VoidCallback onToggle;

  /// Also opens a closed lane.
  final ValueChanged<int> onPick;

  @override
  State<CrashLane> createState() => _CrashLaneState();
}

class _CrashLaneState extends State<CrashLane> {
  static const double _height = 76;
  static const double _openHeight = 98;
  static const double _iconSize = 22;

  /// A mark this near to the pointer is meant.
  static const double _reach = 9;

  final ValueNotifier<double?> _pointerX = ValueNotifier(null);

  /// Where the last press began; null for one from the keyboard.
  double? _pressedX;

  @override
  void dispose() {
    _pointerX.dispose();
    super.dispose();
  }

  void _press(double chartWidth) {
    final x = _pressedX;
    _pressedX = null;
    final crash = x == null
        ? null
        : _nearest(widget.group, widget.period, chartWidth, x);
    if (crash != null && !(widget.isOpen && crash == widget.pickedUnixMs)) {
      widget.onPick(crash);
    } else {
      widget.onToggle();
    }
  }

  /// The crash after the picked one, or with a negative [step] the one before.
  int? _beside(int step) {
    if (!widget.isOpen) return null;
    final times = [...widget.group.occurrenceUnixMs]..sort();
    final index = times.indexOf(widget.pickedUnixMs) + step;
    return index >= 0 && index < times.length ? times[index] : null;
  }

  static int? _nearest(
    CrashGroup group,
    CrashPeriod period,
    double width,
    double x,
  ) {
    int? nearest;
    var distance = _reach;
    for (final unixMs in group.occurrenceUnixMs) {
      final d = (_xOf(unixMs, period, width) - x).abs();
      if (d <= distance) {
        nearest = unixMs;
        distance = d;
      }
    }
    return nearest;
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    final isOpen = widget.isOpen;
    final texts = context.l10n;
    final words = CrashWords.of(texts, context.explanations, group);
    String when(int unixMs) =>
        texts.todayOrDate(DateTime.fromMillisecondsSinceEpoch(unixMs));
    final nameWidth = CrashLaneLayout.nameWidth(context);
    final before = _beside(-1);
    final after = _beside(1);
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 3.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final chartWidth =
            constraints.maxWidth - nameWidth - CrashLaneLayout.countWidth;
        return CallbackShortcuts(
          bindings: {
            if (before != null)
              const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                  widget.onPick(before),
            if (after != null)
              const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                  widget.onPick(after),
          },
          child: Semantics(
            button: true,
            expanded: isOpen,
            label: texts.crashLane(
              group.count,
              words.name,
              words.what,
              when(group.lastUnixMs),
            ),
            value: isOpen ? when(widget.pickedUnixMs) : null,
            increasedValue: after == null ? null : when(after),
            decreasedValue: before == null ? null : when(before),
            onTap: widget.onToggle,
            onIncrease: after == null ? null : () => widget.onPick(after),
            onDecrease: before == null ? null : () => widget.onPick(before),
            excludeSemantics: true,
            child: Material(
              color: isOpen ? PulseTokens.surface : Colors.transparent,
              shape: Border(top: BorderSide(color: PulseTokens.stroke)),
              child: InkWell(
                onTapDown: (details) =>
                    _pressedX = details.localPosition.dx - nameWidth,
                onTap: () => _press(chartWidth),
                hoverColor: isOpen
                    ? Colors.transparent
                    : PulseTokens.surface.withValues(alpha: 0.6),
                focusColor: PulseTokens.surfaceHover,
                child: SizedBox(
                  height: (isOpen ? _openHeight : _height) * scale,
                  child: Row(
                    children: [
                      SizedBox(width: nameWidth, child: _name(context, words)),
                      Expanded(child: _marks(context)),
                      SizedBox(
                        width: CrashLaneLayout.countWidth,
                        child: _count(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _name(BuildContext context, CrashWords words) {
    final group = widget.group;
    final textTheme = Theme.of(context).textTheme;
    final visual = CrashKindVisual.of(group.kind);
    final isApp =
        group.kind == CrashKind.appCrash || group.kind == CrashKind.appHang;
    return Padding(
      padding: const EdgeInsets.only(left: PulseTokens.pagePadX, right: 16),
      child: Row(
        children: [
          if (isApp && group.subject.isNotEmpty)
            ProcessAppIcon(path: '', name: group.subject, size: _iconSize)
          else
            Icon(visual.icon, size: _iconSize, color: visual.color),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  words.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyLarge?.copyWith(
                    fontSize: 16,
                    height: 1.3,
                    letterSpacing: 0,
                    fontWeight:
                        widget.isOpen ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
                Text(
                  words.what,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    fontSize: 13.5,
                    height: 1.4,
                    color: PulseTokens.textTertiary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _marks(BuildContext context) => MouseRegion(
        opaque: false,
        onHover: (event) => _pointerX.value = event.localPosition.dx,
        onExit: (_) => afterNextFrame(() {
          if (mounted) _pointerX.value = null;
        }),
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _MarksPainter(
              texts: context.l10n,
              group: widget.group,
              period: widget.period,
              pointerX: _pointerX,
              pickedUnixMs: widget.isOpen ? widget.pickedUnixMs : null,
              color: CrashKindVisual.of(widget.group.kind).color,
              grid: PulseTokens.strokeSubtle,
              text: PulseTokens.textTertiary,
              strongText: PulseTokens.textPrimary,
              label: PulseTokens.surfaceElevated,
              textStyle: Theme.of(context).textTheme.bodySmall!,
              textScaler: MediaQuery.textScalerOf(context),
            ),
          ),
        ),
      );

  Widget _count(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final count = widget.group.count;
    return Padding(
      padding: const EdgeInsets.only(right: PulseTokens.pagePadX),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$count',
                style: textTheme.headlineSmall?.copyWith(
                  fontSize: 25,
                  fontWeight: FontWeight.w500,
                  color: PulseTokens.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              TextSpan(text: context.l10n.crashTimesUnit(count)),
            ],
          ),
          maxLines: 1,
          style: textTheme.bodyMedium?.copyWith(
            fontSize: 13.5,
            color: PulseTokens.textTertiary,
          ),
        ),
      ),
    );
  }
}

class _MarksPainter extends CustomPainter {
  _MarksPainter({
    required this.texts,
    required this.group,
    required this.period,
    required this.pointerX,
    required this.pickedUnixMs,
    required this.color,
    required this.grid,
    required this.text,
    required this.strongText,
    required this.label,
    required this.textStyle,
    required this.textScaler,
  }) : super(repaint: pointerX);

  static const Size _mark = Size(11, 30);
  static const Radius _radius = Radius.circular(3);
  static const double _othersOpacity = 0.6;
  static const double _labelGap = 8;

  final PulseLocalizations texts;
  final CrashGroup group;
  final CrashPeriod period;
  final ValueNotifier<double?> pointerX;

  /// Null in a closed lane.
  final int? pickedUnixMs;
  final Color color;
  final Color grid;
  final Color text;
  final Color strongText;
  final Color label;
  final TextStyle textStyle;
  final TextScaler textScaler;

  @override
  void paint(Canvas canvas, Size size) {
    _paintGrid(canvas, size, texts, period, grid);
    final picked = pickedUnixMs;
    final middle = size.height / 2;
    final paint = Paint();
    for (final unixMs in group.occurrenceUnixMs) {
      if (unixMs < period.fromUnixMs) continue;
      final faded = picked != null && unixMs != picked;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(_xOf(unixMs, period, size.width), middle),
            width: _mark.width,
            height: _mark.height,
          ),
          _radius,
        ),
        paint..color = faded ? color.withValues(alpha: _othersOpacity) : color,
      );
    }
    if (picked != null) _paintDates(canvas, size, picked);
    _paintPointed(canvas, size);
  }

  /// Dates below the marks, as many as have room; the picked one always.
  void _paintDates(Canvas canvas, Size size, int picked) {
    final top = size.height / 2 + _mark.height / 2 + 5;
    final taken = <Rect>[];
    for (final unixMs in {picked, ...group.occurrenceUnixMs}) {
      if (unixMs < period.fromUnixMs) continue;
      final isPicked = unixMs == picked;
      final time = DateTime.fromMillisecondsSinceEpoch(unixMs);
      final date = _layout(
        isPicked ? texts.todayOrDate(time) : texts.dayAndMonth(time),
        textStyle.copyWith(color: isPicked ? strongText : text),
        textScaler,
      );
      final x = _xOf(unixMs, period, size.width) - date.width / 2;
      final left = x.clamp(0.0, size.width - date.width);
      final box = Rect.fromLTWH(left, top, date.width, date.height);
      if (!taken.any((other) => other.inflate(_labelGap).overlaps(box))) {
        // Over the lines of the grid.
        date.paint(canvas, box.topLeft);
        taken.add(box);
      }
      date.dispose();
    }
  }

  /// When the crash under the pointer happened.
  void _paintPointed(Canvas canvas, Size size) {
    final x = pointerX.value;
    if (x == null) return;
    final unixMs = _CrashLaneState._nearest(group, period, size.width, x);
    if (unixMs == null || unixMs == pickedUnixMs) return;
    final time = _layout(
      texts.todayOrDate(DateTime.fromMillisecondsSinceEpoch(unixMs)),
      textStyle.copyWith(color: strongText),
      textScaler,
    );
    const padding = Offset(7, 3);
    final width = time.width + 2 * padding.dx;
    final box = Rect.fromLTWH(
      (_xOf(unixMs, period, size.width) - width / 2)
          .clamp(0.0, size.width - width),
      (size.height - _mark.height) / 2 - time.height - 2 * padding.dy - 1,
      width,
      time.height + 2 * padding.dy,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(4)),
      Paint()..color = label,
    );
    time
      ..paint(canvas, box.topLeft + padding)
      ..dispose();
  }

  @override
  bool shouldRepaint(covariant _MarksPainter old) =>
      old.texts != texts ||
      old.group != group ||
      old.period != period ||
      old.pickedUnixMs != pickedUnixMs ||
      old.color != color ||
      old.grid != grid ||
      old.textScaler != textScaler;
}
