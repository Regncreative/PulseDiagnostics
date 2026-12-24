import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/pulse_theme.dart';

/// Keyboard-friendly focus ring matching Windows 11 focus visuals.
///
/// The one focus stop and the one screen reader button of its control. A tap
/// widget inside must give up both (`canRequestFocus: false` and
/// `excludeFromSemantics: true`): otherwise Windows gets two nodes, a button
/// that does nothing and a plain text that has the action. For the same reason
/// do not wrap this in another `Semantics(button: true)`; pass
/// [semanticsLabel] to describe the control.
class PulseFocus extends StatefulWidget {
  const PulseFocus({
    super.key,
    required this.child,
    this.onPressed,
    this.borderRadius,
    this.enabled = true,
    this.semanticsLabel,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final BorderRadius? borderRadius;
  final bool enabled;

  /// What assistive tools read instead of the texts inside [child].
  final String? semanticsLabel;

  @override
  State<PulseFocus> createState() => _PulseFocusState();
}

class _PulseFocusState extends State<PulseFocus> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final radius =
        widget.borderRadius ?? BorderRadius.circular(PulseTokens.radiusCard);

    final active = widget.enabled && widget.onPressed != null;

    return Semantics(
      button: active,
      label: widget.semanticsLabel,
      onTap: active ? widget.onPressed : null,
      child: FocusableActionDetector(
        enabled: active,
        onShowFocusHighlight: (v) {
          if (_focused == v) return;
          _focused = v;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            setState(() {});
          });
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed?.call();
              return null;
            },
          ),
        },
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        child: AnimatedContainer(
          duration: PulseTokens.motionFast,
          curve: PulseTokens.motionCurve,
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: _focused
                  ? PulseTokens.focusRing.withValues(alpha: 0.85)
                  : Colors.transparent,
              width: 1.5,
            ),
            boxShadow: _focused
                ? [
                    BoxShadow(
                      color: PulseTokens.focusRing.withValues(alpha: 0.22),
                      blurRadius: 0,
                      spreadRadius: 2,
                    ),
                  ]
                : null,
          ),
          child: ExcludeSemantics(
            excluding: widget.semanticsLabel != null,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
