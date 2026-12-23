import 'package:flutter/material.dart';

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
