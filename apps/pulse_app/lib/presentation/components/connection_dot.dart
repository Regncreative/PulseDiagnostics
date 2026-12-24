import 'package:material_ui/material_ui.dart';

import '../../app/theme/pulse_theme.dart';
import '../../ipc/pulse_ipc_client.dart';

class ConnectionDot extends StatefulWidget {
  const ConnectionDot({super.key, required this.state, this.size = 8});

  final IpcConnectionState state;
  final double size;

  @override
  State<ConnectionDot> createState() => _ConnectionDotState();
}

class _ConnectionDotState extends State<ConnectionDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void initState() {
    super.initState();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant ConnectionDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) _syncAnimation();
  }

  void _syncAnimation() {
    // Pulse only while connecting — connected is a calm steady dot.
    if (widget.state == IpcConnectionState.connecting) {
      _controller.repeat(reverse: true);
    } else {
      _controller.stop();
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = switch (widget.state) {
      IpcConnectionState.connected => PulseTokens.success,
      IpcConnectionState.connecting => PulseTokens.severityWarning,
      IpcConnectionState.error => PulseTokens.error,
      IpcConnectionState.disconnected => PulseTokens.textDisabled,
    };

    final pulse = widget.state == IpcConnectionState.connecting;

    return SizedBox(
      width: widget.size + 10,
      height: widget.size + 10,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = pulse ? _controller.value : 0.0;
          return Stack(
            alignment: Alignment.center,
            children: [
              if (pulse)
                Container(
                  width: widget.size + (t * 10),
                  height: widget.size + (t * 10),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: color.withValues(alpha: 0.35 * (1 - t)),
                      width: 1.2,
                    ),
                  ),
                ),
              Container(
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.3 + (t * 0.25)),
                      blurRadius: 5 + (t * 6),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
