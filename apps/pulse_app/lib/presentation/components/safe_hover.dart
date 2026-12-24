import 'package:flutter/widgets.dart';

/// Runs [change] once the next frame is drawn, and asks for that frame: on a
/// still page none would come, and what the pointer left would stay drawn.
///
/// For [MouseRegion.onExit], which can arrive while Flutter updates the mouse
/// state, where nothing may ask to be built or painted again.
void afterNextFrame(VoidCallback change) {
  WidgetsBinding.instance
    ..addPostFrameCallback((_) => change())
    ..ensureVisualUpdate();
}

/// Hover helpers that never call [State.setState] during MouseTracker updates.
///
/// Calling setState from MouseRegion onEnter/onExit while Flutter is inside
/// `_deviceUpdatePhase` triggers:
/// `!_debugDuringDeviceUpdate': is not true`
/// and can recurse into an infinite exception loop — especially when hover
/// also changes hit-test geometry (e.g. transforms).
mixin SafeHoverState<T extends StatefulWidget> on State<T> {
  bool hover = false;
  bool _hoverFrameScheduled = false;

  void setHovered(bool value) {
    if (hover == value) return;
    hover = value;
    if (_hoverFrameScheduled) return;
    _hoverFrameScheduled = true;
    afterNextFrame(() {
      _hoverFrameScheduled = false;
      if (!mounted) return;
      setState(() {});
    });
  }
}
