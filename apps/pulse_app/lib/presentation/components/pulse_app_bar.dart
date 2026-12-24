import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/pulse_theme.dart';
import '../../l10n/l10n.dart';
import 'pulse_button.dart';
import 'pulse_header_action.dart';
import 'pulse_page_headline.dart';

export 'pulse_header_action.dart';

class PulseAppBar extends StatelessWidget {
  const PulseAppBar({
    super.key,
    required this.title,
    this.actions,
    this.headerActions,
  });

  final String title;

  /// Legacy widget actions (not auto-responsive). Prefer [headerActions].
  final List<Widget>? actions;

  /// Overflow-safe actions laid out by density (full → partial → icons → ⋯).
  final List<PulseHeaderAction>? headerActions;

  @override
  Widget build(BuildContext context) {
    // Rebuild with Material theme animation frames.
    Theme.of(context);
    // The title is where [PulsePageHeadline] has its sentence.
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PulseTokens.pagePadX,
        8,
        PulseTokens.pagePadX,
        18,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final actionSlot = _resolveActions(
            context: context,
            windowWidth: MediaQuery.sizeOf(context).width,
            barWidth: constraints.maxWidth,
          );
          return ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Row(
              children: [
                // The title shrinks first; actions keep intrinsic width.
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PulsePageHeadline.titleStyle(context),
                    ),
                  ),
                ),
                if (actionSlot != null) ...[
                  const SizedBox(width: 8),
                  actionSlot,
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget? _resolveActions({
    required BuildContext context,
    required double windowWidth,
    required double barWidth,
  }) {
    final declarative = headerActions;
    if (declarative != null && declarative.isNotEmpty) {
      final density = _ActionDensity.resolve(
        windowWidth: windowWidth,
        barWidth: barWidth,
        actionCount: declarative.length,
      );
      return _HeaderActionStrip(actions: declarative, density: density);
    }
    if (actions == null || actions!.isEmpty) return null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < actions!.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          actions![i],
        ],
      ],
    );
  }
}

enum _ActionDensity {
  /// ≥1400 — all labels.
  full,

  /// 1200–1400 — collapseFirst → icon; others labeled.
  partial,

  /// 1000–1200 — all icons + tooltips.
  icons,

  /// <1000 — overflow menu.
  overflow;

  static _ActionDensity resolve({
    required double windowWidth,
    required double barWidth,
    required int actionCount,
  }) {
    var density = switch (windowWidth) {
      >= 1400 => _ActionDensity.full,
      >= 1200 => _ActionDensity.partial,
      >= 1000 => _ActionDensity.icons,
      _ => _ActionDensity.overflow,
    };

    // Available bar width can be tighter than the window (sidebar + padding).
    // Escalate collapse so actions never clip the title row.
    final budget = barWidth * 0.42;
    final fullNeed = actionCount * 108.0;
    final partialNeed = actionCount * 78.0;
    final iconsNeed = actionCount * 44.0;

    if (density == _ActionDensity.full && budget < fullNeed) {
      density = _ActionDensity.partial;
    }
    if (density == _ActionDensity.partial && budget < partialNeed) {
      density = _ActionDensity.icons;
    }
    if ((density == _ActionDensity.icons ||
            density == _ActionDensity.partial ||
            density == _ActionDensity.full) &&
        budget < iconsNeed) {
      density = _ActionDensity.overflow;
    }
    return density;
  }
}

class _HeaderActionStrip extends StatelessWidget {
  const _HeaderActionStrip({
    required this.actions,
    required this.density,
  });

  final List<PulseHeaderAction> actions;
  final _ActionDensity density;

  @override
  Widget build(BuildContext context) {
    if (density == _ActionDensity.overflow) {
      return _OverflowActionsButton(actions: actions);
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          _buildButton(actions[i]),
        ],
      ],
    );
  }

  Widget _buildButton(PulseHeaderAction action) {
    final iconOnly = switch (density) {
      _ActionDensity.full => false,
      _ActionDensity.partial => action.collapseFirst,
      _ActionDensity.icons => true,
      _ActionDensity.overflow => true,
    };
    return PulseButton(
      label: action.label,
      icon: action.icon,
      variant: PulseButtonVariant.secondary,
      dense: true,
      iconOnly: iconOnly,
      tooltip: action.tooltip ?? action.label,
      onPressed: action.onPressed,
    );
  }
}

class _OverflowActionsButton extends StatelessWidget {
  const _OverflowActionsButton({required this.actions});

  final List<PulseHeaderAction> actions;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: PopupMenuButton<int>(
        tooltip: context.l10n.headerMoreActions,
        padding: EdgeInsets.zero,
        offset: const Offset(0, 40),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PulseTokens.radiusMd),
          side: BorderSide(color: PulseTokens.stroke),
        ),
        color: PulseTokens.surfaceElevated,
        onSelected: (index) => actions[index].onPressed?.call(),
        itemBuilder: (context) {
          return [
            for (var i = 0; i < actions.length; i++)
              PopupMenuItem<int>(
                value: i,
                enabled: actions[i].onPressed != null,
                child: Row(
                  children: [
                    Icon(
                      actions[i].icon,
                      size: 16,
                      color: actions[i].onPressed == null
                          ? PulseTokens.textDisabled
                          : PulseTokens.textSecondary,
                    ),
                    const SizedBox(width: 10),
                    Text(actions[i].label),
                  ],
                ),
              ),
          ];
        },
        child: Tooltip(
          message: context.l10n.headerMoreActions,
          child: Material(
            color: PulseTokens.surfaceElevated,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(PulseTokens.radiusMd),
              side: BorderSide(color: PulseTokens.stroke),
            ),
            child: SizedBox(
              width: 36,
              height: 36,
              child: Icon(
                LucideIcons.ellipsis,
                size: 16,
                color: PulseTokens.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
