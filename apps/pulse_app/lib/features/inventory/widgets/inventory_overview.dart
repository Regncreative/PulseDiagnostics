import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../l10n/l10n.dart';
import '../inventory_items.dart';
import '../inventory_summary.dart';

/// The whole PC on one page: what is built in, connected and installed, one
/// line each. A line opens its list.
class InventoryOverview extends StatelessWidget {
  const InventoryOverview({
    super.key,
    required this.summary,
    required this.onOpen,
  });

  static const double _wideWindow = 1320;
  static const double _sideWidth = 500;
  static const double _sideWidthNarrow = 420;
  static const double _titleHeight = 35;

  /// The rows share the height of the window within these bounds.
  static const double _builtInRow = 85;
  static const double _countRow = 69;
  static const double _lowestRow = 60;

  final InventorySummary summary;
  final ValueChanged<InventoryDomainId> onOpen;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final sideWidth = MediaQuery.sizeOf(context).width >= _wideWindow
        ? _sideWidth
        : _sideWidthNarrow;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 3.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        double rowHeight(double highest, int rows, int titles) =>
            ((constraints.maxHeight / scale - titles * _titleHeight) / rows)
                .clamp(_lowestRow, highest) *
            scale;
        final builtIn =
            rowHeight(_builtInRow, InventorySummary.builtIn.length, 1);
        final count = rowHeight(
          _countRow,
          InventorySummary.connected.length +
              InventorySummary.installed.length +
              1, // The space above the second title.
          2,
        );
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Title(
                          texts.inventoryBuiltIn,
                          left: PulseTokens.pagePadX,
                        ),
                        for (final domain in InventorySummary.builtIn)
                          _BuiltInRow(
                            label: domain.labelIn(texts),
                            line: summary.line(domain),
                            height: builtIn,
                            onPressed: () => onOpen(domain),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    width: sideWidth,
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(color: PulseTokens.stroke),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Title(
                          texts.inventoryAttached,
                          left: _CountRow.padLeft,
                        ),
                        for (final domain in InventorySummary.connected)
                          _CountRow(
                            label: domain.labelIn(texts),
                            line: summary.line(domain),
                            height: count,
                            onPressed: () => onOpen(domain),
                          ),
                        _Title(
                          texts.inventoryInstalled,
                          left: _CountRow.padLeft,
                          top: 20,
                        ),
                        for (final domain in InventorySummary.installed)
                          _CountRow(
                            label: domain.labelIn(texts),
                            line: summary.line(domain),
                            height: count,
                            onPressed: () => onOpen(domain),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text, {required this.left, this.top = 0});

  final String text;
  final double left;

  /// Space above it, with a line at its top.
  final double top;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.fromLTRB(left, top, left, 11),
        decoration: top == 0
            ? null
            : BoxDecoration(
                border: Border(top: BorderSide(color: PulseTokens.stroke)),
              ),
        child: Semantics(
          header: true,
          child: Text(
            text,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontSize: 16,
                  height: 1.45,
                ),
          ),
        ),
      );
}

/// Stands for a value that has not arrived yet.
const String _pending = '…';

class _LineButton extends StatelessWidget {
  const _LineButton({
    required this.semanticsLabel,
    required this.height,
    required this.padding,
    required this.onPressed,
    required this.child,
  });

  final String semanticsLabel;
  final double height;
  final EdgeInsets padding;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: semanticsLabel,
        onTap: onPressed,
        excludeSemantics: true,
        child: Material(
          color: Colors.transparent,
          shape: Border(top: BorderSide(color: PulseTokens.stroke)),
          child: InkWell(
            onTap: onPressed,
            hoverColor: PulseTokens.surface,
            focusColor: PulseTokens.surfaceHover,
            child: Container(
              height: height,
              padding: padding,
              child: Row(
                children: [
                  Expanded(child: child),
                  Icon(
                    LucideIcons.chevronRight,
                    size: 18,
                    color: PulseTokens.textTertiary,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _BuiltInRow extends StatelessWidget {
  const _BuiltInRow({
    required this.label,
    required this.line,
    required this.height,
    required this.onPressed,
  });

  static const double _labelWidth = 172;
  static const double _valueSize = 23;

  final String label;
  final InventoryLine? line;
  final double height;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final value = line?.value ?? _pending;
    final detail = line?.detail ?? '';
    return _LineButton(
      semanticsLabel: '$label: $value. $detail',
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: PulseTokens.pagePadX),
      onPressed: onPressed,
      child: Row(
        children: [
          SizedBox(
            width: _labelWidth,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(
                fontSize: 14.5,
                color: PulseTokens.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.headlineSmall?.copyWith(
                    fontSize: _valueSize,
                    fontWeight: FontWeight.w500,
                    height: 1.25,
                    letterSpacing: _valueSize * -0.025,
                  ),
                ),
                if (detail.isNotEmpty)
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _detailStyle(context),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }
}

TextStyle? _detailStyle(BuildContext context) =>
    Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontSize: 13.5,
          height: 1.4,
          color: PulseTokens.textTertiary,
        );

class _CountRow extends StatelessWidget {
  const _CountRow({
    required this.label,
    required this.line,
    required this.height,
    required this.onPressed,
  });

  static const double padLeft = 28;
  static const double _countWidth = 78;

  final String label;
  final InventoryLine? line;
  final double height;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final line = this.line;
    final count = switch (line?.count) {
      null => _pending,
      '' => '0',
      final count => count,
    };
    final detail = line?.detail ?? '';
    final isProblem = line?.isProblem ?? false;
    return _LineButton(
      semanticsLabel: '$label: $count. $detail',
      height: height,
      padding: const EdgeInsets.only(
        left: padLeft,
        right: PulseTokens.pagePadX,
      ),
      onPressed: onPressed,
      child: Row(
        children: [
          SizedBox(
            width: _countWidth,
            child: Text(
              count,
              maxLines: 1,
              style: textTheme.headlineSmall?.copyWith(
                fontSize: 27,
                fontWeight: FontWeight.w400,
                height: 1.2,
                letterSpacing: 27 * -0.04,
              ),
            ),
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                    height: 1.35,
                    letterSpacing: 0,
                  ),
                ),
                if (detail.isNotEmpty)
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _detailStyle(context)?.copyWith(
                      color: isProblem ? PulseTokens.warning : null,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }
}
