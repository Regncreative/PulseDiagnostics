import 'package:flutter/foundation.dart';

import '../ipc/pulse_ipc_client.dart';
import '../logging/app_logger.dart';

class ConnectionController extends ChangeNotifier {
  ConnectionController({required this.ipc, required this.logger}) {
    _lastState = ipc.status.state;
    ipc.addListener(_onIpc);
  }

  final PulseIpcClient ipc;
  final AppLogger logger;

  IpcConnectionState? _lastState;

  Future<String> ping() async {
    try {
      final pong = await ipc.ping();
      // Not translated: for the log
      final msg =
          'Pong nonce=${pong.nonce} service=${pong.serviceVersion} unixMs=${pong.unixMs}';
      logger.info('ConnectionController', msg);
      notifyListeners();
      return msg;
    } catch (e) {
      logger.error('ConnectionController', 'Ping failed: $e');
      notifyListeners();
      rethrow;
    }
  }

  void _onIpc() {
    final state = ipc.status.state;
    if (state == _lastState) return;
    _lastState = state;
    notifyListeners();
  }

  @override
  void dispose() {
    ipc.removeListener(_onIpc);
    super.dispose();
  }
}
