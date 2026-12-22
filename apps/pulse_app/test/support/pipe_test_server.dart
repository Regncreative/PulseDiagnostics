import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:win32/win32.dart';

/// The service end of a real named pipe, for tests of PulseIpcClient.
class PipeTestServer {
  PipeTestServer._(this._pipe);

  /// Opens the pipe [name] with the buffer sizes PulseService uses.
  factory PipeTestServer.open(String name) {
    final namePtr = name.toNativeUtf16();
    try {
      final pipe = CreateNamedPipe(
        namePtr,
        PIPE_ACCESS_DUPLEX,
        PIPE_TYPE_BYTE | PIPE_READMODE_BYTE | PIPE_WAIT,
        1,
        _bufferBytes,
        _bufferBytes,
        0,
        nullptr,
      );
      if (pipe == INVALID_HANDLE_VALUE) {
        fail('CreateNamedPipe failed: ${GetLastError()}');
      }
      return PipeTestServer._(pipe);
    } finally {
      calloc.free(namePtr);
    }
  }

  static const _bufferBytes = 64 * 1024;

  /// A pipe name no other test or PulseService uses.
  static String uniqueName(String test) =>
      '\\\\.\\pipe\\Pulse$test-$pid-${DateTime.now().microsecondsSinceEpoch}';

  final int _pipe;
  var _received = Uint8List(0);
  var _closed = false;

  void close() {
    if (_closed) return;
    _closed = true;
    CloseHandle(_pipe);
  }

  /// Bytes the client has sent (drained so a later hang-up is visible), or -1
  /// once the client end is closed. Windows reports ERROR_BROKEN_PIPE only
  /// after unread data has been consumed.
  int takeAvailable() {
    final avail = calloc<DWORD>();
    final read = calloc<DWORD>();
    try {
      final ok = PeekNamedPipe(_pipe, nullptr, 0, nullptr, avail, nullptr);
      if (ok == FALSE) {
        return GetLastError() == ERROR_BROKEN_PIPE ? -1 : 0;
      }
      final count = avail.value;
      if (count == 0) return 0;
      final buffer = calloc<Uint8>(count);
      try {
        ReadFile(_pipe, buffer, count, read, nullptr);
        _received = Uint8List.fromList(
          [..._received, ...buffer.asTypedList(read.value)],
        );
      } finally {
        calloc.free(buffer);
      }
      return count;
    } finally {
      calloc.free(avail);
      calloc.free(read);
    }
  }

  /// The next message from the client with a body of type [T]; others are
  /// skipped.
  Future<Envelope> receive<T>() async {
    Envelope? found;
    await waitFor(() {
      takeAvailable();
      while (found == null) {
        final frame = tryDecodeFrame(_received);
        if (frame == null) return false;
        _received = _received.sublist(frame.consumed);
        final envelope = decodeEnvelope(frame.payload);
        if (envelope.body is T) found = envelope;
      }
      return true;
    });
    return found!;
  }

  Future<void> send(Envelope envelope) =>
      sendBytes(encodeFrame(encodeEnvelope(envelope)));

  /// Writes on another isolate: Windows holds the write until the client has
  /// read all but the last buffer of it.
  Future<void> sendBytes(Uint8List bytes) {
    final pipe = _pipe;
    return Isolate.run(() {
      final data = calloc<Uint8>(bytes.length);
      final written = calloc<DWORD>();
      try {
        data.asTypedList(bytes.length).setAll(0, bytes);
        if (WriteFile(pipe, data, bytes.length, written, nullptr) == FALSE) {
          throw StateError('WriteFile failed: ${GetLastError()}');
        }
      } finally {
        calloc.free(data);
        calloc.free(written);
      }
    });
  }
}

Future<void> waitFor(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for pipe state');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}
