import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../l10n/l10n.dart';
import '../../../presentation/components/pulse_button.dart';

/// One entry of the developer tools; without [run] it cannot be used now.
typedef DeveloperTool = ({
  IconData icon,
  String name,
  String effect,
  VoidCallback? run,
});

/// Opens the tools that help to test Pulse. None of them changes Windows.
class DeveloperToolsButton extends StatelessWidget {
  const DeveloperToolsButton({super.key, required this.tools});

  static const double _menuWidth = 340;

  /// Lets the menu end where the buttons of the page end.
  static const Offset _menuOffset = Offset(-66, 6);

  final List<DeveloperTool> tools;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return MenuAnchor(
      alignmentOffset: _menuOffset,
      menuChildren: [
        for (final tool in tools)
          MenuItemButton(
            onPressed: tool.run,
            leadingIcon: Icon(tool.icon, size: PulseTokens.iconMd),
            child: SizedBox(
              width: _menuWidth,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tool.name,
                      style: textTheme.bodyMedium?.copyWith(
                        color: tool.run == null
                            ? PulseTokens.textDisabled
                            : PulseTokens.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      tool.effect,
                      style: textTheme.bodySmall?.copyWith(
                        color: PulseTokens.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
      builder: (context, menu, _) => PulseButton(
        label: context.l10n.chainDeveloperTools,
        icon: LucideIcons.codeXml,
        variant: PulseButtonVariant.secondary,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}
