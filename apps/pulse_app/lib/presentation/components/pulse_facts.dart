import 'package:material_ui/material_ui.dart';

import '../../app/theme/pulse_theme.dart';

/// Names with their values, one below the other. Values can be selected; facts
/// without one are left out.
class PulseFacts extends StatelessWidget {
  const PulseFacts(this.facts, {super.key});

  static const double _columnGap = 18;
  static const double _rowGap = 5;

  final List<(String name, String value)> facts;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      height: 1.45,
      letterSpacing: 0,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Table(
      columnWidths: const {
        0: IntrinsicColumnWidth(),
        1: FlexColumnWidth(),
      },
      children: [
        for (final (name, value) in facts)
          if (value.trim().isNotEmpty)
            TableRow(
              children: [
                Padding(
                  padding: const EdgeInsets.only(
                    right: _columnGap,
                    bottom: _rowGap,
                  ),
                  child: Text(
                    name,
                    style: style?.copyWith(color: PulseTokens.textTertiary),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: _rowGap),
                  child: SelectableText(
                    value,
                    style: style?.copyWith(color: PulseTokens.textPrimary),
                  ),
                ),
              ],
            ),
      ],
    );
  }
}

/// One name with its value at the other end of the line, under a line of its
/// own; for a few facts that are compared by eye.
class PulseFactRow extends StatelessWidget {
  const PulseFactRow(this.name, this.value, {super.key});

  static const double _minHeight = 43;
  static const double _gap = 12;

  /// Of the width, for a value that does not fit beside its name.
  static const double _valueShare = 0.62;

  final String name;
  final String value;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
          letterSpacing: 0,
          height: 1.35,
        );
    return MergeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: _minHeight),
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: PulseTokens.stroke)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: style?.copyWith(color: PulseTokens.textSecondary),
                ),
              ),
              const SizedBox(width: _gap),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * _valueShare,
                ),
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  style: style?.copyWith(
                    color: PulseTokens.textPrimary,
                    fontWeight: FontWeight.w500,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
