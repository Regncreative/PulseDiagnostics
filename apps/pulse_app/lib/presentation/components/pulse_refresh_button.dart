import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Reads a page's data again; beside the other actions of its headline.
class PulseRefreshButton extends StatelessWidget {
  const PulseRefreshButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
  });

  /// As high as the buttons beside it.
  static const double _size = 38;

  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: _size, height: _size),
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: const Icon(LucideIcons.refreshCw, size: 16),
      );
}
