import 'package:flutter/foundation.dart';

import '../assistant/assistant_models.dart';
import '../assistant/assistant_orchestrator.dart';
import '../assistant/assistant_tools.dart';
import '../assistant/ipc_assistant_tool_layer.dart';
import '../assistant/local_ai_chat.dart';
import '../assistant/local_ai_provider.dart';
import '../assistant/local_ai_types.dart';
import '../assistant/providers/lm_studio_provider.dart';
import '../assistant/providers/ollama_provider.dart';
import '../ipc/pulse_ipc_client.dart';
import '../l10n/l10n.dart';
import '../platform/local_ai_token_store.dart';
import 'process_details_loader.dart';
import 'settings_controller.dart';

/// Session-scoped Pulse Assistant state (local LLM chat + read-only tools).
class AssistantController extends ChangeNotifier {
  AssistantController({
    LocalAiProviderRegistry? registry,
    AssistantToolLayer? tools,
    SettingsController? settings,
    PulseIpcClient? ipc,
    ProcessDetailsLoader? processDetails,
    AssistantOrchestrator? orchestrator,
    LocalAiTokenStore? tokenStore,
  })  : _settings = settings,
        tokenStore = tokenStore ?? MemoryLocalAiTokenStore(),
        _registry = registry ??
            LocalAiProviderRegistry(
              providers: [
                OllamaProvider(),
                LmStudioProvider(),
              ],
              preferredProviderId: settings?.assistantLocalAiProviderId,
              preferredModelId: settings?.assistantLocalAiModelId,
            ),
        _tools = tools ??
            (ipc != null
                ? IpcAssistantToolLayer(
                    ipc: ipc,
                    processDetails: processDetails,
                  )
                : _RejectingToolLayer()) {
    _orchestrator = orchestrator ?? AssistantOrchestrator(tools: _tools);
  }

  final SettingsController? _settings;
  final LocalAiProviderRegistry _registry;

  /// Optional LM Studio API token (Windows Credential Manager in the app).
  final LocalAiTokenStore tokenStore;
  final AssistantToolLayer _tools;
  late final AssistantOrchestrator _orchestrator;

  bool _busy = false;
  bool _awaitingReply = false;
  LocalAiCancelToken? _activeCancel;
  String? _lastFailedUserText;
  LocalAiDiscoverySnapshot _snapshot = const LocalAiDiscoverySnapshot(
    state: LocalAiConnectionState.checking,
    providerStatuses: {},
  );
  final List<AssistantMessage> _messages = [];
  String _draft = '';
  int _idSeq = 0;

  bool get busy => _busy;
  bool get awaitingReply => _awaitingReply;

  LocalAiDiscoverySnapshot get snapshot => _snapshot;
  LocalAiConnectionState get connectionState => _snapshot.state;
  LocalAiProviderRegistry get registry => _registry;
  AssistantToolLayer get tools => _tools;
  List<AssistantMessage> get messages => List.unmodifiable(_messages);
  String get draft => _draft;

  bool get showNotFoundState => switch (connectionState) {
        LocalAiConnectionState.notFound ||
        LocalAiConnectionState.unavailable ||
        LocalAiConnectionState.error =>
          true,
        _ => false,
      };

  bool get showNoModelsState =>
      connectionState == LocalAiConnectionState.noModels;

  bool get showReadyState => connectionState == LocalAiConnectionState.ready;

  bool get showCheckingState =>
      connectionState == LocalAiConnectionState.checking;

  /// Chat composer when a provider+model are ready.
  bool get showChatUi => showReadyState && hasModelSelection;

  bool get canSend => canAsk && _draft.trim().isNotEmpty;

  bool get canCancel => _awaitingReply && _activeCancel != null;

  /// The conversation, oldest question first.
  List<AssistantTurn> get turns {
    final turns = <AssistantTurn>[];
    AssistantMessage? question;
    for (final message in _messages) {
      if (message.role == AssistantMessageRole.user) {
        question = message;
      } else if (question != null) {
        turns.add((question: question, answer: message));
        question = null;
      }
    }
    return turns;
  }

  /// Whether a question can be asked now.
  bool get canAsk => showChatUi && !_awaitingReply;

  LocalAiProvider? get selectedProvider {
    final id = _snapshot.selectedProviderId;
    if (id == null) return null;
    return _registry.providerById(id);
  }

  /// Every model that could answer, with the program it runs in.
  List<({LocalAiProvider provider, LocalAiModel model})> get answeringModels =>
      [
        for (final provider in _registry.providers)
          if (_snapshot.statusFor(provider.id) case final status?
              when status.state == LocalAiConnectionState.ready)
            for (final model in status.models)
              (provider: provider, model: model),
      ];

  /// A program that runs but has no model.
  LocalAiProvider? get providerWithoutModels => _registry.providers
      .where(
        (provider) =>
            _snapshot.statusFor(provider.id)?.state ==
            LocalAiConnectionState.noModels,
      )
      .firstOrNull;

  List<LocalAiModel> get availableModels {
    final id = _snapshot.selectedProviderId;
    if (id == null) return const [];
    return _snapshot.modelsFor(id);
  }

  LocalAiModel? get selectedModel {
    final modelId = _snapshot.selectedModelId;
    if (modelId == null) return null;
    for (final m in availableModels) {
      if (m.id == modelId) return m;
    }
    return null;
  }

  bool get hasModelSelection => selectedModel != null;

  /// What each runtime reported, e.g. "Ollama is not running on
  /// 127.0.0.1:11434", so the user sees where Pulse looked.
  List<String> providerStatusLines(PulseLocalizations texts) => [
        for (final p in _registry.providers)
          if (_snapshot.statusFor(p.id) case final status?)
            ?switch (status) {
              LocalAiProviderStatus(
                state: LocalAiConnectionState.ready,
                :final models,
              ) =>
                texts.assistantRuns(p.displayName(texts), models.length),
              _ => status.detail?.call(texts),
            },
      ];

  Future<void> load() async {
    _snapshot = const LocalAiDiscoverySnapshot(
      state: LocalAiConnectionState.checking,
      providerStatuses: {},
    );
    notifyListeners();
    _applyConnectionSettings();
    _registry.preferredProviderId = _settings?.assistantLocalAiProviderId;
    _registry.preferredModelId = _settings?.assistantLocalAiModelId;
    _snapshot = await _registry.refresh();
    await _persistResolvedSelection();
    notifyListeners();
  }

  void unawaitedRefresh() {
    // ignore: discarded_futures
    refreshConnection();
  }

  Future<void> refreshConnection() async {
    if (_busy || _awaitingReply) return;
    _busy = true;
    _snapshot = const LocalAiDiscoverySnapshot(
      state: LocalAiConnectionState.checking,
      providerStatuses: {},
    );
    notifyListeners();
    try {
      _applyConnectionSettings();
      final statuses = <String, LocalAiProviderStatus>{};
      for (final p in _registry.providers) {
        try {
          statuses[p.id] = await p.probe();
        } catch (e) {
          statuses[p.id] = LocalAiProviderStatus.error(
            detail: (texts) => texts.assistantAskFailed(p.displayName(texts)),
          );
        }
      }
      _registry.preferredProviderId = _settings?.assistantLocalAiProviderId;
      _registry.preferredModelId = _settings?.assistantLocalAiModelId;
      _snapshot = LocalAiProviderRegistry.resolveSelection(
        providers: _registry.providers,
        statuses: statuses,
        preferredProviderId: _registry.preferredProviderId,
        preferredModelId: _registry.preferredModelId,
      );
      await _persistResolvedSelection();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Lets [modelId] of [providerId] answer from now on. Pulse never chooses
  /// one by itself.
  Future<void> chooseModel(String providerId, String modelId) async {
    final status = _snapshot.statusFor(providerId);
    if (status == null ||
        status.state != LocalAiConnectionState.ready ||
        !status.models.any((model) => model.id == modelId)) {
      return;
    }
    _registry.preferredProviderId = providerId;
    _registry.preferredModelId = modelId;
    _snapshot = LocalAiDiscoverySnapshot(
      state: LocalAiConnectionState.ready,
      providerStatuses: _snapshot.providerStatuses,
      selectedProviderId: providerId,
      selectedModelId: modelId,
    );
    await _settings?.setAssistantLocalAiSelection(
      providerId: providerId,
      modelId: modelId,
    );
    notifyListeners();
  }

  void setDraft(String value) {
    if (_draft == value) return;
    _draft = value;
    notifyListeners();
  }

  Future<void> sendDraft() async {
    if (!canSend) return;
    final question = _draft;
    _draft = '';
    ask(question);
  }

  /// Asks [question] and leaves the draft alone. The answer grows in [turns].
  void ask(String question) {
    final text = question.trim();
    if (text.isEmpty || !canAsk) return;
    // ignore: discarded_futures
    _sendUserText(text);
  }

  Future<void> retryLast() async {
    final text = _lastFailedUserText;
    if (text == null || text.isEmpty || _awaitingReply) return;
    // The question is asked again, so its failed answer goes with it.
    if (_messages.isNotEmpty && _messages.last.isError) {
      _messages.removeLast();
      if (_messages.isNotEmpty &&
          _messages.last.role == AssistantMessageRole.user) {
        _messages.removeLast();
      }
    }
    await _sendUserText(text);
  }

  void cancelGeneration() {
    _activeCancel?.cancel();
  }

  void clearConversation() {
    cancelGeneration();
    _activeCancel = null;
    _messages.clear();
    _awaitingReply = false;
    _lastFailedUserText = null;
    notifyListeners();
  }

  Future<void> _sendUserText(String text) async {
    final provider = selectedProvider;
    final model = selectedModel;
    if (provider == null || model == null) return;
    if (!showChatUi) return;

    _messages.add(
      AssistantMessage(
        id: _nextId(),
        role: AssistantMessageRole.user,
        text: text,
        createdAt: DateTime.now(),
      ),
    );

    final assistantId = _nextId();
    _messages.add(
      AssistantMessage(
        id: assistantId,
        role: AssistantMessageRole.assistant,
        text: '',
        createdAt: DateTime.now(),
        isStreaming: true,
      ),
    );

    final history = _historyForProvider(excludeTrailingAssistantId: assistantId);
    final cancel = LocalAiCancelToken();
    _activeCancel = cancel;
    _awaitingReply = true;
    _lastFailedUserText = text;
    notifyListeners();

    void patchAssistant(AssistantMessage Function(AssistantMessage) fn) {
      final i = _messages.indexWhere((m) => m.id == assistantId);
      if (i < 0) return;
      _messages[i] = fn(_messages[i]);
      notifyListeners();
    }

    var runtimeLost = false;
    try {
      final result = await _orchestrator.runTurn(
        provider: provider,
        modelId: model.id,
        history: history,
        userMessage: text,
        cancelToken: cancel,
        stream: true,
        onTextDelta: (delta) {
          patchAssistant(
            (m) => m.copyWith(
              text: m.text + delta,
              clearToolActivity: true,
            ),
          );
        },
        onToolActivity: (toolName) {
          patchAssistant((m) => m.copyWith(toolActivity: toolName));
        },
        onEvidence: (evidence) => patchAssistant(
          (m) => m.copyWith(evidence: [...m.evidence, evidence]),
        ),
      );

      if (result.cancelled) {
        patchAssistant(
          (m) => m.copyWith(
            notice: m.text.trim().isEmpty
                ? (texts) => texts.assistantStopped
                : null,
            isStreaming: false,
            clearToolActivity: true,
            evidence: result.evidence,
            finishedAt: DateTime.now(),
          ),
        );
        return;
      }

      if (!result.ok) {
        patchAssistant(
          (m) => m.copyWith(
            notice:
                result.errorMessage ?? (texts) => texts.assistantFailed,
            isStreaming: false,
            isError: true,
            canRetry: true,
            clearToolActivity: true,
            evidence: result.evidence,
            finishedAt: DateTime.now(),
            errorCode: result.errorCode,
          ),
        );
        runtimeLost = result.errorCode == _runtimeUnavailableCode;
        return;
      }

      _lastFailedUserText = null;
      patchAssistant(
        (m) => m.copyWith(
          text: result.text,
          isStreaming: false,
          clearToolActivity: true,
          evidence: result.evidence,
            finishedAt: DateTime.now(),
        ),
      );
    } finally {
      // A new conversation may already wait for its own reply.
      if (identical(_activeCancel, cancel)) {
        _awaitingReply = false;
            _activeCancel = null;
      }
      notifyListeners();
      // The runtime was closed while the panel showed it as connected:
      // re-check so the panel says so instead of staying "Connected".
      if (runtimeLost) unawaitedRefresh();
    }
  }

  List<LocalAiChatMessage> _historyForProvider({
    required String excludeTrailingAssistantId,
  }) {
    final out = <LocalAiChatMessage>[];
    for (final m in _messages) {
      if (m.id == excludeTrailingAssistantId) continue;
      if (m.isError) continue;
      if (m.role == AssistantMessageRole.user) {
        out.add(LocalAiChatMessage.user(m.text));
      } else if (m.role == AssistantMessageRole.assistant) {
        final answer = m.textIn(englishTexts);
        if (answer.trim().isNotEmpty) {
          out.add(LocalAiChatMessage.assistant(answer));
        }
      }
    }
    // Drop the user message we just appended — orchestrator adds it.
    if (out.isNotEmpty && out.last.role == LocalAiMessageRole.user) {
      out.removeLast();
    }
    return out;
  }

  String _nextId() => 'm${++_idSeq}';

  /// Error code providers use when the runtime stopped answering.
  static const _runtimeUnavailableCode = 'PROVIDER_UNAVAILABLE';

  /// Points each runtime at the port saved in Settings (always on 127.0.0.1)
  /// and hands LM Studio the saved token, if any.
  void _applyConnectionSettings() {
    final settings = _settings;
    for (final provider in _registry.providers) {
      if (provider is OllamaProvider && settings != null) {
        provider.useLoopbackPort(settings.assistantOllamaPort);
      } else if (provider is LmStudioProvider) {
        if (settings != null) {
          provider.useLoopbackPort(settings.assistantLmStudioPort);
        }
        provider.apiToken = tokenStore.read();
      }
    }
  }

  Future<void> _persistResolvedSelection() async {
    final settings = _settings;
    if (settings == null) return;
    final providerId = _snapshot.selectedProviderId;
    final modelId = _snapshot.selectedModelId;
    if (providerId == settings.assistantLocalAiProviderId &&
        modelId == settings.assistantLocalAiModelId) {
      return;
    }
    // Persist restores and clears (e.g. preferred model no longer available).
    // Never invent a new selection here — resolveSelection is manual-only.
    final hadPersisted = settings.assistantLocalAiProviderId != null ||
        settings.assistantLocalAiModelId != null;
    if (providerId == null && modelId == null && !hadPersisted) return;
    await settings.setAssistantLocalAiSelection(
      providerId: providerId,
      modelId: modelId,
    );
  }
}

class _RejectingToolLayer implements AssistantToolLayer {
  @override
  List<AssistantToolDescriptor> listTools() =>
      List.unmodifiable(const []);

  @override
  Future<AssistantToolResult> invoke(
    String toolName, {
    Map<String, Object?> arguments = const {},
  }) async {
    return const AssistantToolResult(
      ok: false,
      errorCode: 'PULSE_SERVICE_UNAVAILABLE',
      // Not translated: for the AI model
      errorMessage: 'PulseService is unavailable.',
    );
  }
}
