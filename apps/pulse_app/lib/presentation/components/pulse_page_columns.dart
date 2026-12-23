import 'package:flutter/material.dart';

import '../../app/theme/pulse_theme.dart';

/// Columns that fill a page below its title, up to the edges of the window. A
/// line separates them from the title; each column draws the one beside it.
class PulsePageColumns extends StatelessWidget {
  const PulsePageColumns({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: PulseTokens.stroke)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}
