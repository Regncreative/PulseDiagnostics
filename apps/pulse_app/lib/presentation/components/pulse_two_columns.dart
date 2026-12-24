import 'package:material_ui/material_ui.dart';

import '../../app/theme/pulse_theme.dart';

/// Two columns below a headline, each with its own scrolling: what the page is
/// about on the left, what it rests on or changes at the right.
class PulseTwoColumns extends StatelessWidget {
  const PulseTwoColumns({
    super.key,
    required this.main,
    required this.side,
    this.sideShare = 0.35,
    this.sideMin = 380,
    this.sideMax = 500,
    this.sidePadX = PulseTokens.pagePadX,
  });

  static const double _mainPadRight = 64;
  static const double _padTop = 26;
  static const double _padBottom = 16;

  /// Fills at least the height of the page; [Column] with space between keeps
  /// its last child at the bottom.
  final Widget main;
  final List<Widget> side;

  /// Of the width, for [side], between [sideMin] and [sideMax].
  final double sideShare;
  final double sideMin;
  final double sideMax;

  /// Zero when something in [side] reaches from edge to edge.
  final double sidePadX;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: PulseTokens.stroke)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    PulseTokens.pagePadX,
                    _padTop,
                    _mainPadRight,
                    _padBottom,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (constraints.maxHeight -
                              _padTop -
                              _padBottom -
                              1)
                          .clamp(0.0, double.infinity),
                    ),
                    child: main,
                  ),
                ),
              ),
              Container(
                width: (constraints.maxWidth * sideShare)
                    .clamp(sideMin, sideMax),
                decoration: BoxDecoration(
                  border: Border(left: BorderSide(color: PulseTokens.stroke)),
                ),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    sidePadX,
                    _padTop,
                    sidePadX,
                    _padBottom,
                  ),
                  children: side,
                ),
              ),
            ],
          ),
        ),
      );
}

/// Name of a part of the page.
class PulseHeading extends StatelessWidget {
  const PulseHeading(this.text, {super.key, this.isQuiet = false});

  final String text;

  /// For a list that is only offered, such as further questions.
  final bool isQuiet;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                fontSize: isQuiet ? 14 : 16,
                height: 1.35,
                letterSpacing: 0,
                fontWeight: isQuiet ? FontWeight.w500 : FontWeight.w600,
                color: isQuiet
                    ? PulseTokens.textTertiary
                    : PulseTokens.textPrimary,
              ),
        ),
      );
}
