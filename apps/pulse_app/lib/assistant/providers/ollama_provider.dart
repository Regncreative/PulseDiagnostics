import 'dart:convert';

import '../local_ai_chat.dart';
import '../local_ai_http.dart';
import '../local_ai_provider.dart';
import '../local_ai_types.dart';

/// Ollama localhost API — tags + `/api/chat` with tools.
///
/// Default base: `http://127.0.0.1:11434`; only the port can be changed.
/// Does not start Ollama, pull models, or run installers.
class OllamaProvider implements LocalAiProvider {
  static const String _name = 'Ollama'; // Not translated: a name

  OllamaProvider({
    LocalAiHttpClient? http,
    Uri? baseUri,
    this.timeout = const Duration(seconds: 2),
    this.chatTimeout = const Duration(seconds: 120),
  })  : _http = http ?? const DartLocalAiHttpClient(),
        _baseUri = baseUri ??
            LocalAiLoopback.uri(LocalAiLoopback.ollamaDefaultPort) {
    DartLocalAiHttpClient.assertLocalhost(_baseUri);
  }

  final LocalAiHttpClient _http;
  final Duration timeout;
  final Duration chatTimeout;

  Uri _baseUri;

  @override
  Uri get baseUri => _baseUri;

  /// Reaches Ollama on another port of this PC (Settings → Privacy).
  void useLoopbackPort(int port) => _baseUri = LocalAiLoopback.uri(port);

  @override
  String get id => 'ollama';

  @override
  String get displayName => _name;

  @override
  bool get isLocal => true;

  @override
  Future<LocalAiProviderStatus> probe() async {
    final uri = baseUri.replace(path: '/api/tags');
    try {
      final response = await _http.get(uri, timeout: timeout);
      if (response.statusCode == 404) {
        return LocalAiProviderStatus.unavailable(
          detail: (texts) => texts.assistantOtherAnswer(
            LocalAiLoopback.label(baseUri),
            displayName,
          ),
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return LocalAiProviderStatus.error(
          detail: (texts) =>
              texts.assistantStatus(displayName, response.statusCode),
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        return LocalAiProviderStatus.error(
          detail: (texts) => texts.assistantUnreadable(_name),
        );
      }
      final rawModels = decoded['models'];
      if (rawModels == null) {
        return LocalAiProviderStatus.error(
          detail: (texts) => texts.assistantUnreadable(_name),
        );
      }
      if (rawModels is! List) {
        return LocalAiProviderStatus.error(
          detail: (texts) => texts.assistantUnreadable(_name),
        );
      }

      final models = <LocalAiModel>[];
      for (final item in rawModels) {
        if (item is! Map) continue;
        final name = (item['name'] ?? item['model'])?.toString().trim();
        if (name == null || name.isEmpty) continue;
        final details = item['details'];
        final meta = <String, Object?>{
          if (item['size'] != null) 'size': item['size'],
          if (item['digest'] != null) 'digest': item['digest'],
          if (item['modified_at'] != null) 'modified_at': item['modified_at'],
          if (details is Map) ...{
            if (details['family'] != null) 'family': details['family'],
            if (details['parameter_size'] != null)
              'parameter_size': details['parameter_size'],
            if (details['quantization_level'] != null)
              'quantization_level': details['quantization_level'],
            if (details['format'] != null) 'format': details['format'],
          },
        };
        models.add(
          LocalAiModel(id: name, displayName: name, metadata: meta),
        );
      }

      if (models.isEmpty) {
        return LocalAiProviderStatus.noModels(
          detail: (texts) => texts.assistantRunsEmpty(_name),
        );
      }
      return LocalAiProviderStatus.ready(
        models: models,
      );
    } catch (e) {
      if (isLocalAiConnectionFailure(e)) {
        return LocalAiProviderStatus.notFound(
          detail: (texts) => texts.assistantNotRunning(
            displayName,
            LocalAiLoopback.label(baseUri),
          ),
        );
      }
      return LocalAiProviderStatus.error(
        detail: (texts) => texts.assistantAskFailed(displayName),
      );
    }
  }

  @override
  Future<LocalAiChatTurn> chat(LocalAiChatRequest request) async {
    request.cancelToken?.throwIfCancelled();
    final uri = baseUri.replace(path: '/api/chat');
    final body = <String, Object?>{
      'model': request.modelId,
      'stream': request.stream,
      'messages': [
        for (final m in request.messages) _encodeMessage(m),
      ],
      if (request.tools.isNotEmpty)
        'tools': [
          for (final t in request.tools)
            {
              'type': 'function',
              'function': {
                'name': t.name,
                'description': t.description,
                'parameters': t.parameters,
              },
            },
        ],
    };

    try {
      if (request.stream) {
        return await _chatStreaming(uri, body, request);
      }
      final response = await _http.post(
        uri,
        body: jsonEncode(body),
        timeout: request.timeout,
      );
      request.cancelToken?.throwIfCancelled();
      return _parseNonStream(response);
    } on LocalAiCancelledException {
      rethrow;
    } on LocalAiChatException {
      rethrow;
    } catch (e) {
      if (isLocalAiConnectionFailure(e)) {
        throw LocalAiChatException(
          (texts) => texts.assistantNotRunning(
            displayName,
            LocalAiLoopback.label(baseUri),
          ),
          code: 'PROVIDER_UNAVAILABLE',
        );
      }
      throw LocalAiChatException(
        (texts) => texts.assistantUnfinished(displayName),
        code: 'PROVIDER_ERROR',
      );
    }
  }

  Future<LocalAiChatTurn> _chatStreaming(
    Uri uri,
    Map<String, Object?> body,
    LocalAiChatRequest request,
  ) async {
    final lines = StreamedLines();
    String? content;
    List<LocalAiToolCall> toolCalls = const [];
    String? finishReason;

    // One NDJSON object per line; each line is handled exactly once.
    void handleLine(String line) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) return;
      Map<String, dynamic>? obj;
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map<String, dynamic>) {
          obj = decoded;
        } else if (decoded is Map) {
          obj = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        return;
      }
      if (obj == null) return;
      final message = obj['message'];
      if (message is Map) {
        final delta = message['content']?.toString();
        if (delta != null && delta.isNotEmpty) {
          content = (content ?? '') + delta;
          request.onTextDelta?.call(delta);
        }
        final calls = message['tool_calls'];
        if (calls is List && calls.isNotEmpty) {
          toolCalls = _parseToolCalls(calls);
        }
      }
      if (obj['done'] == true) {
        finishReason = obj['done_reason']?.toString();
      }
    }

    final response = await _http.post(
      uri,
      body: jsonEncode(body),
      timeout: request.timeout,
      onStreamChunk: (chunk) {
        request.cancelToken?.throwIfCancelled();
        lines.add(chunk).forEach(handleLine);
      },
    );
    lines.close().forEach(handleLine);

    request.cancelToken?.throwIfCancelled();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw LocalAiChatException(
        (texts) =>
            texts.assistantStatus(displayName, response.statusCode),
        code: 'HTTP_ERROR',
      );
    }

    // Prefer last complete object if streaming parse missed tool calls.
    if (toolCalls.isEmpty || (content == null || content!.isEmpty)) {
      try {
        final lastLine = response.body
            .trim()
            .split('\n')
            .where((l) => l.trim().isNotEmpty)
            .lastOrNull;
        if (lastLine != null) {
          final decoded = jsonDecode(lastLine);
          if (decoded is Map) {
            final message = decoded['message'];
            if (message is Map) {
              content ??= message['content']?.toString();
              final calls = message['tool_calls'];
              if (calls is List && calls.isNotEmpty) {
                toolCalls = _parseToolCalls(calls);
              }
            }
            finishReason ??= decoded['done_reason']?.toString();
          }
        }
      } catch (_) {
        // keep streamed content
      }
    }

    return LocalAiChatTurn(
      content: content,
      toolCalls: toolCalls,
      finishReason: finishReason,
    );
  }

  LocalAiChatTurn _parseNonStream(LocalAiHttpResponse response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw LocalAiChatException(
        (texts) =>
            texts.assistantStatus(displayName, response.statusCode),
        code: 'HTTP_ERROR',
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      throw LocalAiChatException(
        (texts) => texts.assistantUnreadable(displayName),
        code: 'MALFORMED_RESPONSE',
      );
    }
    final message = decoded['message'];
    if (message is! Map) {
      throw LocalAiChatException(
        (texts) => texts.assistantUnreadable(displayName),
        code: 'MALFORMED_RESPONSE',
      );
    }
    final content = message['content']?.toString();
    final calls = message['tool_calls'];
    return LocalAiChatTurn(
      content: content,
      toolCalls: calls is List ? _parseToolCalls(calls) : const [],
      finishReason: decoded['done_reason']?.toString(),
    );
  }

  Map<String, Object?> _encodeMessage(LocalAiChatMessage m) {
    switch (m.role) {
      case LocalAiMessageRole.system:
        return {'role': 'system', 'content': m.content ?? ''};
      case LocalAiMessageRole.user:
        return {'role': 'user', 'content': m.content ?? ''};
      case LocalAiMessageRole.assistant:
        return {
          'role': 'assistant',
          'content': m.content ?? '',
          if (m.toolCalls.isNotEmpty)
            'tool_calls': [
              for (final c in m.toolCalls)
                {
                  'id': c.id,
                  'type': 'function',
                  'function': {
                    'name': c.name,
                    'arguments': c.arguments,
                  },
                },
            ],
        };
      case LocalAiMessageRole.tool:
        return {
          'role': 'tool',
          'content': m.content ?? '',
          if (m.toolName != null) 'tool_name': m.toolName,
          if (m.toolCallId != null) 'tool_call_id': m.toolCallId,
        };
    }
  }

  List<LocalAiToolCall> _parseToolCalls(List<dynamic> raw) {
    final out = <LocalAiToolCall>[];
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is! Map) continue;
      final id = item['id']?.toString() ?? 'call_$i';
      final fn = item['function'];
      String? name;
      Map<String, Object?> args = const {};
      if (fn is Map) {
        name = fn['name']?.toString();
        args = _parseArgs(fn['arguments']);
      } else {
        name = item['name']?.toString();
        args = _parseArgs(item['arguments']);
      }
      if (name == null || name.isEmpty) continue;
      out.add(LocalAiToolCall(id: id, name: name, arguments: args));
    }
    return out;
  }

  Map<String, Object?> _parseArgs(Object? raw) {
    if (raw == null) return const {};
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v));
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return const {};
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map) {
          return decoded.map((k, v) => MapEntry(k.toString(), v));
        }
      } catch (_) {
        return const {};
      }
    }
    return const {};
  }
}

extension<T> on Iterable<T> {
  T? get lastOrNull {
    if (isEmpty) return null;
    return last;
  }
}
