import 'package:material_ui/material_ui.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../components/pulse_page_headline.dart';

/// Every part of the settings: what is set, in one sentence, then the choice
/// of the part, then its settings.
class SettingsFrame extends StatelessWidget {
  const SettingsFrame({
    super.key,
    required this.title,
    required this.detail,
    required this.choices,
    required this.body,
    this.actions = const [],
  });

  final String title;
  final String detail;
  final List<Widget> actions;

  /// The names of all parts.
  final Widget choices;
  final Widget body;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PulsePageHeadline(title: title, detail: detail, actions: actions),
          choices,
          const SizedBox(height: 16),
          Expanded(child: body),
        ],
      );
}

/// One setting: its name, what it does, and how to change it.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.name,
    required this.detail,
    required this.control,
  });

  static const double _minHeight = 63;

  final String name;
  final String detail;

  /// Null when there is nothing to change.
  final Widget? control;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      constraints: const BoxConstraints(minHeight: _minHeight),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: PulseTokens.stroke)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: textTheme.bodyMedium?.copyWith(
                    fontSize: 14.5,
                    height: 1.4,
                    letterSpacing: 0,
                    fontWeight: FontWeight.w500,
                    color: PulseTokens.textPrimary,
                  ),
                ),
                Text(
                  detail,
                  style: textTheme.bodySmall?.copyWith(
                    fontSize: 13,
                    height: 1.45,
                    letterSpacing: 0,
                    color: PulseTokens.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          if (control case final control?) ...[
            const SizedBox(width: 20),
            control,
          ],
        ],
      ),
    );
  }
}

/// A slider that changes the setting when it is let go, so that the page does
/// not move under the pointer.
class SettingSlider extends StatefulWidget {
  const SettingSlider({
    super.key,
    required this.name,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.words,
    required this.onChanged,
  });

  static const double _width = 250;
  static const double _trackHeight = 3;
  static const double _thumbRadius = 9;

  /// Read by screen readers.
  final String name;
  final double value;
  final double min;
  final double max;
  final int divisions;

  /// Says what a value means.
  final String Function(double value) words;
  final ValueChanged<double> onChanged;

  @override
  State<SettingSlider> createState() => _SettingSliderState();
}

class _SettingSliderState extends State<SettingSlider> {
  late double _value = widget.value;

  @override
  void didUpdateWidget(covariant SettingSlider old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _value = widget.value;
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: SettingSlider._width,
        child: SliderTheme(
          data: SliderThemeData(
            trackHeight: SettingSlider._trackHeight,
            activeTrackColor: PulseTokens.accent,
            inactiveTrackColor: PulseTokens.strokeStrong,
            thumbColor: PulseTokens.accent,
            overlayColor: PulseTokens.accentSoft,
            activeTickMarkColor: Colors.transparent,
            inactiveTickMarkColor: Colors.transparent,
            valueIndicatorColor: PulseTokens.surfaceElevated,
            valueIndicatorTextStyle: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: PulseTokens.textPrimary),
            thumbShape: const RoundSliderThumbShape(
              enabledThumbRadius: SettingSlider._thumbRadius,
              elevation: 0,
              pressedElevation: 0,
            ),
          ),
          child: MergeSemantics(
            child: Semantics(
              label: widget.name,
              child: Slider(
                value: _value.clamp(widget.min, widget.max),
                min: widget.min,
                max: widget.max,
                divisions: widget.divisions,
                // Its ends are in line with the other controls.
                padding: const EdgeInsets.symmetric(
                  horizontal: SettingSlider._thumbRadius,
                ),
                label: widget.words(_value),
                semanticFormatterCallback: widget.words,
                onChanged: (value) => setState(() => _value = value),
                onChangeEnd: widget.onChanged,
              ),
            ),
          ),
        ),
      );
}

/// The one of [choices] that is closest to [value], which an older version or
/// a settings file may have set to something else.
int nearestChoice(int value, List<int> choices) => choices.reduce(
      (best, choice) =>
          (choice - value).abs() < (best - value).abs() ? choice : best,
    );

/// Something to know beside the settings; nothing to change.
class SettingNote extends StatelessWidget {
  const SettingNote({super.key, required this.name, required this.detail});

  final String name;
  final String detail;

  @override
  Widget build(BuildContext context) => SettingRow(
        name: name,
        detail: detail,
        control: null,
      );
}
