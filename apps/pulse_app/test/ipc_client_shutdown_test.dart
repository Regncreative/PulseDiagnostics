import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';

import 'support/pipe_test_server.dart';

/// Regression: disposing the client must close its pipe handle.
///
/// The old disposeClient killed the worker isolate before it handled
/// "shutdown", so the pipe stayed open (handles belong to the process) and
/// PulseService kept one pipe instance per restart until all were in use.
void main() {
  test(
    'disposeClient closes the pipe so the server sees the hang-up',
    () async {
      final pipeName = PipeTestServer.uniqueName('IpcShutdownTest');
      final server = PipeTestServer.open(pipeName);
      addTearDown(server.close);

      final client = PulseIpcClient(pipeName: pipeName);
      await client.start();

      // Wait until the client is connected and has sent ClientHello.
      await waitFor(() => server.takeAvailable() > 0);

      await client.disposeClient();

      // A closed client end makes PeekNamedPipe fail with ERROR_BROKEN_PIPE.
      await waitFor(() => server.takeAvailable() < 0);
    },
    skip: Platform.isWindows ? false : 'Named pipes are Windows-only',
  );
}
