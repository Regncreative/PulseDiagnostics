import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/pulse_theme.dart';
import '../../l10n/l10n.dart';

/// A search field for the right side of a page's headline.
class PulseSearchField extends StatefulWidget {
  const PulseSearchField({
    super.key,
    required this.hint,
    required this.query,
    required this.onChanged,
  });

  static const double width = 300;
  static const double _minHeight = 38;

  final String hint;
  final String query;
  final ValueChanged<String> onChanged;

  @override
  State<PulseSearchField> createState() => _PulseSearchFieldState();
}

class _PulseSearchFieldState extends State<PulseSearchField> {
  late final _controller = TextEditingController(text: widget.query);

  @override
  void didUpdateWidget(covariant PulseSearchField old) {
    super.didUpdateWidget(old);
    if (widget.query != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.query,
        selection: TextSelection.collapsed(offset: widget.query.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: PulseTokens.textPrimary,
          height: 1.2,
        );
    OutlineInputBorder border(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(PulseTokens.radiusMd),
          borderSide: BorderSide(color: color),
        );
    return SizedBox(
      width: PulseSearchField.width,
      child: TextField(
        controller: _controller,
        onChanged: widget.onChanged,
        style: style,
        cursorColor: PulseTokens.accent,
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: PulseTokens.surfaceElevated,
          hoverColor: PulseTokens.surfaceHover,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          constraints: const BoxConstraints(
            minHeight: PulseSearchField._minHeight,
          ),
          hintText: widget.hint,
          hintStyle: style?.copyWith(color: PulseTokens.textTertiary),
          border: border(PulseTokens.strokeStrong),
          enabledBorder: border(PulseTokens.strokeStrong),
          focusedBorder: border(PulseTokens.accent),
          prefixIconConstraints: const BoxConstraints(minWidth: 40),
          prefixIcon: Icon(
            LucideIcons.search,
            size: 16,
            color: PulseTokens.textTertiary,
          ),
          suffixIconConstraints: const BoxConstraints(minWidth: 34),
          suffixIcon: widget.query.isEmpty
              ? null
              : IconButton(
                  tooltip: context.l10n.headerClearSearch,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 28,
                  ),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => widget.onChanged(''),
                  icon: Icon(
                    LucideIcons.x,
                    size: 15,
                    color: PulseTokens.textTertiary,
                  ),
                ),
        ),
      ),
    );
  }
}
