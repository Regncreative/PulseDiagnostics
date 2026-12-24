import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse_protocol/pulse_constants.dart';
import 'package:window_manager/window_manager.dart';

import '../../app/theme/pulse_theme.dart';
import '../../l10n/l10n.dart';
import 'safe_hover.dart';

/// One page in the top bar.
class PulseNavItem {
  const PulseNavItem({
    required this.label,
    required this.pageIndex,
    this.shortcut,
  });

  /// Name of the page. Always written out: an icon alone does not tell what a
  /// page is (ADR-018 B2).
  final String label;

  /// Shell page index this item opens.
  final int pageIndex;

  /// Keyboard shortcut shown in the tooltip, for example `Ctrl+1`.
  final String? shortcut;

  String get tooltip => shortcut == null ? label : '$label ($shortcut)';
}

/// The one row above every page (ADR-018 B2): the Pulse mark, the pages by
/// name, the connection state, search, theme, settings and the window buttons.
/// Page names that do not fit move into a *More* menu. The rest of the row
/// drags the window.
class PulseTopBar extends StatefulWidget {
  const PulseTopBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.pages,
    required this.settingsPage,
    required this.status,
    required this.onOpenSearch,
    required this.onCycleTheme,
    required this.themeLabel,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<PulseNavItem> pages;

  /// Shown as a gear beside search and theme instead of among [pages].
  final PulseNavItem settingsPage;

  /// Connection state of PulseService.
  final Widget status;

  /// Opens the command palette.
  final VoidCallback onOpenSearch;
  final VoidCallback onCycleTheme;

  /// The active theme choice, for example `Dark`.
  final String themeLabel;

  @override
  State<PulseTopBar> createState() => _PulseTopBarState();
}

class _PulseTopBarState extends State<PulseTopBar> with WindowListener {
  static const double _markTileSize = 32;
  static const double _markSize = 20;

  bool _maximized = false;
  bool _focused = true;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _refresh();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  Future<void> _refresh() async {
    final maximized = await windowManager.isMaximized();
    final focused = await windowManager.isFocused();
    if (!mounted) return;
    if (_maximized == maximized && _focused == focused) return;
    setState(() {
      _maximized = maximized;
      _focused = focused;
    });
  }

  @override
  void onWindowMaximize() => _refresh();

  @override
  void onWindowUnmaximize() => _refresh();

  @override
  void onWindowRestore() => _refresh();

  @override
  void onWindowFocus() => _refresh();

  @override
  void onWindowBlur() => _refresh();

  Future<void> _toggleMaximized() async {
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final texts = context.l10n;
    final captionColor =
        _focused ? PulseTokens.textPrimary : PulseTokens.textTertiary;

    return SizedBox(
      height: PulseTokens.topBarHeight,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Behind the buttons, not around them: its double-click would make
          // every click on a page wait until a second one can no longer follow.
          DragToMoveArea(child: ColoredBox(color: PulseTokens.canvas)),
          Row(
            children: [
              const SizedBox(width: 22),
              IgnorePointer(child: _mark()),
              const SizedBox(width: 16),
              Expanded(
                child: _PageNames(
                  pages: widget.pages,
                  selectedIndex: widget.selectedIndex,
                  onSelected: widget.onSelected,
                ),
              ),
              const SizedBox(width: 12),
              widget.status,
              const SizedBox(width: 10),
              _IconAction(
                icon: LucideIcons.search,
                tooltip: texts.topSearchTooltip,
                onPressed: widget.onOpenSearch,
              ),
              _IconAction(
                icon: LucideIcons.contrast,
                tooltip: texts.topThemeTooltip(widget.themeLabel),
                onPressed: widget.onCycleTheme,
              ),
              _IconAction(
                icon: LucideIcons.settings,
                tooltip: widget.settingsPage.tooltip,
                selected:
                    widget.settingsPage.pageIndex == widget.selectedIndex,
                onPressed: () =>
                    widget.onSelected(widget.settingsPage.pageIndex),
              ),
              const SizedBox(width: 8),
              _CaptionButton(
                tooltip: texts.windowMinimize,
                onPressed: windowManager.minimize,
                icon: Icons.remove,
                color: captionColor,
              ),
              _CaptionButton(
                tooltip: _maximized ? texts.windowRestore : texts.windowMaximize,
                onPressed: _toggleMaximized,
                icon: _maximized ? Icons.filter_none : Icons.crop_square,
                iconSize: _maximized ? 13 : 14,
                color: captionColor,
              ),
              _CaptionButton(
                tooltip: texts.windowClose,
                isClose: true,
                onPressed: windowManager.close,
                icon: Icons.close,
                color: captionColor,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _mark() => Semantics(
        label: kProductName,
        image: true,
        child: Container(
          width: _markTileSize,
          height: _markTileSize,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: PulseTokens.accent,
            borderRadius: BorderRadius.circular(PulseTokens.radiusSm),
          ),
          child: SvgPicture.asset(
            'assets/branding/mark.svg',
            width: _markSize,
            height: _markSize,
            colorFilter:
                ColorFilter.mode(PulseTokens.onAccent, BlendMode.srcIn),
          ),
        ),
      );
}

/// The page names, as many as fit, then *More*.
class _PageNames extends StatelessWidget {
  const _PageNames({
    required this.pages,
    required this.selectedIndex,
    required this.onSelected,
  });

  static const double _gap = 2;

  final List<PulseNavItem> pages;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static TextStyle _style(BuildContext context) =>
      Theme.of(context).textTheme.labelLarge!.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.1,
          );

  static double _buttonWidth(BuildContext context, String label) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: _style(context)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width.ceilToDouble() + 2 * _TextAction.padX;
    painter.dispose();
    return width;
  }

  /// How many of [pages] fit into [available], keeping room for *More* when
  /// not all of them do.
  static int _visibleCount(
    BuildContext context,
    List<PulseNavItem> pages,
    double available,
  ) {
    final widths = [
      for (final page in pages) _buttonWidth(context, page.label) + _gap,
    ];
    if (widths.fold(0.0, (sum, w) => sum + w) <= available) return pages.length;
    var left = available -
        _buttonWidth(context, context.l10n.topMore) -
        _TextAction.menuIconWidth;
    var count = 0;
    for (final width in widths) {
      left -= width;
      if (left < 0) break;
      count++;
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = _visibleCount(context, pages, constraints.maxWidth);
        final hidden = pages.sublist(count);
        return Row(
          children: [
            for (final page in pages.take(count))
              Padding(
                padding: const EdgeInsets.only(right: _gap),
                child: _TextAction(
                  label: page.label,
                  tooltip: page.tooltip,
                  style: _style(context),
                  selected: page.pageIndex == selectedIndex,
                  onPressed: () => onSelected(page.pageIndex),
                ),
              ),
            if (hidden.isNotEmpty)
              Flexible(
                child: _MorePages(
                  label: context.l10n.topMore,
                  style: _style(context),
                  pages: hidden,
                  selectedIndex: selectedIndex,
                  onSelected: onSelected,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _MorePages extends StatelessWidget {
  const _MorePages({
    required this.label,
    required this.style,
    required this.pages,
    required this.selectedIndex,
    required this.onSelected,
  });

  final String label;
  final TextStyle style;
  final List<PulseNavItem> pages;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(PulseTokens.surfaceElevated),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(PulseTokens.radiusMd),
            side: BorderSide(color: PulseTokens.stroke),
          ),
        ),
      ),
      alignmentOffset: const Offset(0, 4),
      menuChildren: [
        for (final page in pages)
          MenuItemButton(
            onPressed: () => onSelected(page.pageIndex),
            trailingIcon: page.shortcut == null
                ? null
                : Text(
                    page.shortcut!,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: PulseTokens.textTertiary,
                        ),
                  ),
            child: Text(
              page.label,
              style: style.copyWith(
                color: page.pageIndex == selectedIndex
                    ? PulseTokens.accent
                    : PulseTokens.textPrimary,
              ),
            ),
          ),
      ],
      builder: (context, menu, _) => _TextAction(
        label: label,
        tooltip: context.l10n.topMoreTooltip,
        style: style,
        opensMenu: true,
        selected: pages.any((page) => page.pageIndex == selectedIndex),
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

/// A text button of the top bar.
class _TextAction extends StatefulWidget {
  const _TextAction({
    required this.label,
    required this.tooltip,
    required this.style,
    required this.selected,
    required this.onPressed,
    this.opensMenu = false,
  });

  static const double padX = 11;
  static const double menuIconWidth = 18;

  final String label;
  final String tooltip;
  final TextStyle style;
  final bool selected;
  final bool opensMenu;
  final VoidCallback onPressed;

  @override
  State<_TextAction> createState() => _TextActionState();
}

class _TextActionState extends State<_TextAction> with SafeHoverState {
  @override
  Widget build(BuildContext context) {
    final foreground = widget.selected || hover
        ? PulseTokens.textPrimary
        : PulseTokens.textSecondary;
    return _TopBarButton(
      tooltip: widget.tooltip,
      semanticsLabel: widget.label,
      selected: widget.selected,
      hovered: hover,
      onHover: setHovered,
      onPressed: widget.onPressed,
      padding: const EdgeInsets.symmetric(horizontal: _TextAction.padX),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              widget.label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.fade,
              style: widget.style.copyWith(color: foreground),
            ),
          ),
          if (widget.opensMenu)
            SizedBox(
              width: _TextAction.menuIconWidth,
              child: Icon(
                LucideIcons.chevronDown,
                size: PulseTokens.iconSm,
                color: foreground,
              ),
            ),
        ],
      ),
    );
  }
}

/// An icon button of the top bar.
class _IconAction extends StatefulWidget {
  const _IconAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool selected;

  @override
  State<_IconAction> createState() => _IconActionState();
}

class _IconActionState extends State<_IconAction> with SafeHoverState {
  static const double _width = 38;

  @override
  Widget build(BuildContext context) {
    return _TopBarButton(
      tooltip: widget.tooltip,
      semanticsLabel: widget.tooltip,
      selected: widget.selected,
      hovered: hover,
      onHover: setHovered,
      onPressed: widget.onPressed,
      child: SizedBox(
        width: _width,
        child: Icon(
          widget.icon,
          size: PulseTokens.iconLg,
          color: widget.selected || hover
              ? PulseTokens.textPrimary
              : PulseTokens.textSecondary,
        ),
      ),
    );
  }
}

/// Shape, colors, keyboard and screen reader behavior of a top bar button.
class _TopBarButton extends StatelessWidget {
  const _TopBarButton({
    required this.tooltip,
    required this.semanticsLabel,
    required this.selected,
    required this.hovered,
    required this.onHover,
    required this.onPressed,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  static const double _height = 36;

  final String tooltip;
  final String semanticsLabel;
  final bool selected;
  final bool hovered;
  final ValueChanged<bool> onHover;
  final VoidCallback onPressed;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(PulseTokens.radiusSm);
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 600),
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: selected,
        label: semanticsLabel,
        // The InkWell's own tap action is excluded with its subtree.
        onTap: onPressed,
        excludeSemantics: true,
        child: Material(
          color: selected
              ? PulseTokens.surfacePressed
              : hovered
                  ? PulseTokens.surfaceElevated
                  : Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            onTap: onPressed,
            onHover: onHover,
            borderRadius: radius,
            focusColor: PulseTokens.accent.withValues(alpha: 0.22),
            mouseCursor: SystemMouseCursors.click,
            child: Container(
              height: _height,
              padding: padding,
              // Center within the fixed height, hug the content's width.
              child: Center(widthFactor: 1, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class _CaptionButton extends StatefulWidget {
  const _CaptionButton({
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    required this.color,
    this.iconSize = 16,
    this.isClose = false,
  });

  final IconData icon;
  final Future<void> Function() onPressed;
  final String tooltip;
  final Color color;
  final double iconSize;
  final bool isClose;

  @override
  State<_CaptionButton> createState() => _CaptionButtonState();
}

class _CaptionButtonState extends State<_CaptionButton> with SafeHoverState {
  static const double _width = 46;

  /// Windows' own hover color for the close button.
  static const Color _closeHover = Color(0xFFE81123);

  @override
  Widget build(BuildContext context) {
    final background = !hover
        ? Colors.transparent
        : widget.isClose
            ? _closeHover
            : PulseTokens.surfaceHover.withValues(alpha: 0.7);
    final iconColor = widget.isClose && hover ? Colors.white : widget.color;

    // Avoid Tooltip + MouseRegion nesting — Tooltip already tracks the pointer.
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onPressed(),
        child: MouseRegion(
          onEnter: (_) => setHovered(true),
          onExit: (_) => setHovered(false),
          child: AnimatedContainer(
            duration: PulseTokens.motionFast,
            width: _width,
            height: PulseTokens.topBarHeight,
            color: background,
            alignment: Alignment.center,
            child: Icon(widget.icon, size: widget.iconSize, color: iconColor),
          ),
        ),
      ),
    );
  }
}
