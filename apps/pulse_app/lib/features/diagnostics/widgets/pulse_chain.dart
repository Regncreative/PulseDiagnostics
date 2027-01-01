import 'package:material_ui/material_ui.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../l10n/l10n.dart';
import '../../../presentation/components/pulse_facts.dart';
import '../../../presentation/components/pulse_link.dart';
import '../pulse_condition.dart';

/// The four steps from Windows to this window as columns below one line. The
/// line loses its colour behind the step that does not work.
class PulseChain extends StatefulWidget {
  const PulseChain({
    super.key,
    required this.steps,
    required this.actions,
    required this.showsAllDetails,
  });

  final List<PulseStep> steps;

  /// What can be done about a step.
  final Map<PulseStepId, Widget> actions;

  /// Shows the details of every step without a click.
  final bool showsAllDetails;

  @override
  State<PulseChain> createState() => _PulseChainState();
}

class _PulseChainState extends State<PulseChain> {
  final Set<PulseStepId> _open = {};

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: CustomPaint(
          painter: _ChainPainter(
            states: [for (final step in widget.steps) step.state],
            lineColor: PulseTokens.accent,
            deadLineColor: PulseTokens.stroke,
            dividerColor: PulseTokens.stroke,
            dotColor: _dotColor,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final step in widget.steps)
                  Expanded(
                    child: _StepColumn(
                      step: step,
                      action: widget.actions[step.id],
                      isOpen:
                          widget.showsAllDetails || _open.contains(step.id),
                      onToggle: widget.showsAllDetails
                          ? null
                          : () => setState(
                                () => _open.remove(step.id) ||
                                    _open.add(step.id),
                              ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Color _dotColor(PulseStepState state) => switch (state) {
        PulseStepState.works => PulseTokens.accent,
        PulseStepState.impaired => PulseTokens.warning,
        PulseStepState.broken => PulseTokens.error,
        PulseStepState.unknown => PulseTokens.textTertiary,
      };
}

/// Draws the line with a dot for each step, and the lines between the columns.
class _ChainPainter extends CustomPainter {
  _ChainPainter({
    required this.states,
    required this.lineColor,
    required this.deadLineColor,
    required this.dividerColor,
    required this.dotColor,
  });

  static const double lineY = 21;
  static const double _lineWidth = 2;
  static const double _dotRadius = 8;
  static const double _dotGap = 5;

  final List<PulseStepState> states;
  final Color lineColor;
  final Color deadLineColor;
  final Color dividerColor;
  final Color Function(PulseStepState state) dotColor;

  @override
  void paint(Canvas canvas, Size size) {
    final columnWidth = size.width / states.length;
    final divider = Paint()..color = dividerColor;
    for (var i = 1; i < states.length; i++) {
      canvas.drawRect(
        Rect.fromLTWH((columnWidth * i).roundToDouble(), 0, 1, size.height),
        divider,
      );
    }
    double dotX(int i) => columnWidth * i + PulseTokens.pagePadX + _dotRadius;
    const clear = _dotRadius + _dotGap;
    var isAlive = true;
    for (var i = 0; i <= states.length; i++) {
      // Nothing comes through a broken step, nor to one behind it.
      isAlive = isAlive &&
          (i == 0 || states[i - 1].index < PulseStepState.broken.index) &&
          (i == states.length || states[i].index < PulseStepState.broken.index);
      canvas.drawLine(
        Offset(i == 0 ? 0 : dotX(i - 1) + clear, lineY),
        Offset(i == states.length ? size.width : dotX(i) - clear, lineY),
        Paint()
          ..strokeWidth = _lineWidth
          ..color = isAlive ? lineColor : deadLineColor,
      );
    }
    for (final (i, state) in states.indexed) {
      canvas.drawCircle(
        Offset(dotX(i), lineY),
        _dotRadius,
        Paint()..color = dotColor(state),
      );
    }
  }

  @override
  bool shouldRepaint(_ChainPainter oldDelegate) => true;
}

class _StepColumn extends StatelessWidget {
  const _StepColumn({
    required this.step,
    required this.action,
    required this.isOpen,
    required this.onToggle,
  });

  static const double _padRight = 26;
  static const double _numberSize = 72;
  static const double _numberLetterSpacing = _numberSize * -0.05;
  static const double _unitSize = 19;
  static const double _roleSize = 15;
  static const double _roleHeight = 1.4;

  final PulseStep step;
  final Widget? action;
  final bool isOpen;

  /// Null when the details cannot be closed.
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final details = [
      for (final (name, value) in step.details)
        if (value.trim().isNotEmpty) (name, value),
    ];
    final action = this.action;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PulseTokens.pagePadX,
        _ChainPainter.lineY + 25,
        _padRight,
        PulseTokens.spaceLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _headline(context),
          const SizedBox(height: 20),
          for (final (name, value) in step.facts) PulseFactRow(name, value),
          if (details.isNotEmpty) ...[
            Divider(height: 1, color: PulseTokens.stroke),
            if (onToggle != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: PulseLink(
                  label: isOpen
                      ? context.l10n.chainFewerDetails
                      : context.l10n.appsAllDetails,
                  onPressed: onToggle,
                ),
              ),
            ],
          ],
          if (isOpen)
            for (final (name, value) in details)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: textTheme.bodySmall?.copyWith(
                        color: PulseTokens.textTertiary,
                        letterSpacing: 0,
                      ),
                    ),
                    SelectableText(
                      value,
                      style: textTheme.bodyMedium?.copyWith(
                        color: PulseTokens.textPrimary,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
          if (action != null) ...[const SizedBox(height: 16), action],
        ],
      ),
    );
  }

  Widget _headline(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final roleHeight = MediaQuery.textScalerOf(context).scale(_roleSize) *
        _roleHeight *
        2;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            step.name,
            semanticsLabel:
                '${step.name}: ${_stateWord(context.l10n, step.state)}',
            style: textTheme.titleLarge?.copyWith(
              fontSize: 19,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 4),
          // Two lines in every column, so that the numbers stand in one row.
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: roleHeight),
            child: Text(
              step.role,
              style: textTheme.bodyMedium?.copyWith(
                fontSize: _roleSize,
                height: _roleHeight,
                letterSpacing: 0,
                color: PulseTokens.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: step.number),
                  if (step.unit.isNotEmpty) ...[
                    // Gives back what the tight digits take from the gap.
                    const TextSpan(
                      text: ' ',
                      style: TextStyle(
                        fontSize: _unitSize,
                        letterSpacing: -_numberLetterSpacing,
                      ),
                    ),
                    TextSpan(
                      text: step.unit,
                      style: textTheme.bodyLarge?.copyWith(
                        fontSize: _unitSize,
                        letterSpacing: 0,
                        color: PulseTokens.textTertiary,
                      ),
                    ),
                  ],
                ],
              ),
              maxLines: 1,
              style: textTheme.headlineMedium?.copyWith(
                fontSize: _numberSize,
                height: 1.05,
                letterSpacing: _numberLetterSpacing,
                fontWeight: FontWeight.w400,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            step.caption,
            style: textTheme.bodyMedium?.copyWith(
              color: PulseTokens.textTertiary,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }

  static String _stateWord(PulseLocalizations texts, PulseStepState state) =>
      switch (state) {
        PulseStepState.works => texts.chainWorks,
        PulseStepState.impaired => texts.chainImpaired,
        PulseStepState.broken => texts.chainBroken,
        PulseStepState.unknown => texts.chainUnknown,
      };
}
