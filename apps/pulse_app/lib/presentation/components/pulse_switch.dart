import 'package:material_ui/material_ui.dart';

/// The Windows-sized switch of Pulse. [label] names it for screen readers,
/// since the words beside it are not part of it.
class PulseSwitch extends StatelessWidget {
  const PulseSwitch({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  static const Size _size = Size(40, 25);

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Semantics(
          label: label,
          child: SizedBox.fromSize(
            size: _size,
            child: FittedBox(
              child: Switch(
                value: value,
                onChanged: onChanged,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
        ),
      );
}
