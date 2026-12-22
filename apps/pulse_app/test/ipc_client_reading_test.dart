import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import 'support/pipe_test_server.dart';

/// PulseIpcClient reading from a real pipe.
void main() {
  Future<void> greet(PipeTestServer server) async {
    final hello = await server.receive<ClientHello>();
    await server.send(Envelope(
      requestId: hello.requestId,
      body: ServerHello(serviceVersion: '1.0.0'),
    ));
  }

  bool connected(PulseIpcClient client) =>
      client.status.state == IpcConnectionState.connected;

  TimelineSnapshot snapshotOf(int events, {required int messageBytes}) =>
      TimelineSnapshot(events: [
        for (var i = 0; i < events; i++)
          TimelineEvent(eventId: 'event-$i', message: '$i'.padRight(messageBytes)),
      ]);

  group('PulseIpcClient', () {
    test('gets a reply of 1 MB without waiting between small reads', () async {
      final pipeName = PipeTestServer.uniqueName('IpcReadingTest');
      final server = PipeTestServer.open(pipeName);
      addTearDown(server.close);
      final client = PulseIpcClient(pipeName: pipeName);
      addTearDown(client.disposeClient);
      await client.start();
      await greet(server);
      await waitFor(() => connected(client));

      final reply = client.getTimelineSnapshot(limit: 500);
      final request = await server.receive<GetTimelineSnapshot>();
      final sent = snapshotOf(500, messageBytes: 2048);
      final watch = Stopwatch()..start();
      await server.send(Envelope(requestId: request.requestId, body: sent));
      final got = await reply;
      watch.stop();

      expect(
        [for (final e in got.events) (e.eventId, e.message)],
        [for (final e in sent.events) (e.eventId, e.message)],
      );
      // 4 KB for each 16 ms poll, as it was, takes at least 4 s.
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('connects again after the service stopped in the middle of a reply',
        () async {
      final pipeName = PipeTestServer.uniqueName('IpcReconnectTest');
      final first = PipeTestServer.open(pipeName);
      addTearDown(first.close);
      final client = PulseIpcClient(pipeName: pipeName);
      addTearDown(client.disposeClient);
      await client.start();
      await greet(first);
      await waitFor(() => connected(client));

      final whole = encodeFrame(encodeEnvelope(
        Envelope(requestId: 1000, body: snapshotOf(4, messageBytes: 1024)),
      ));
      await first.sendBytes(Uint8List.sublistView(whole, 0, whole.length ~/ 2));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      first.close();
      await waitFor(() => !connected(client));

      final second = PipeTestServer.open(pipeName);
      addTearDown(second.close);
      await greet(second);
      await waitFor(() => connected(client));
    });
  }, skip: Platform.isWindows ? false : 'Named pipes are Windows-only');
}
