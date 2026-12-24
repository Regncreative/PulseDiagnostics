import '../l10n/l10n.dart';
import 'assistant_evidence.dart';

enum AssistantMessageRole { user, assistant, system }

/// In-session chat message (not persisted across app restarts).
class AssistantMessage {
  const AssistantMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.createdAt,
    this.notice,
    this.isStreaming = false,
    this.isError = false,
    this.canRetry = false,
    this.toolActivity,
    this.evidence = const [],
    this.finishedAt,
    this.errorCode,
  });

  final String id;
  final AssistantMessageRole role;
  final String text;

  /// What Pulse says in place of an answer, such as why there is none.
  final LocalText? notice;
  final DateTime createdAt;
  final bool isStreaming;
  final bool isError;
  final bool canRetry;

  /// The tool that reads for this answer right now.
  final String? toolActivity;

  /// What Pulse read for this answer.
  final List<AssistantEvidence> evidence;
  final DateTime? finishedAt;
  final String? errorCode;

  String textIn(PulseLocalizations texts) => notice?.call(texts) ?? text;

  AssistantMessage copyWith({
    String? text,
    LocalText? notice,
    bool? isStreaming,
    bool? isError,
    bool? canRetry,
    String? toolActivity,
    List<AssistantEvidence>? evidence,
    DateTime? finishedAt,
    String? errorCode,
    bool clearToolActivity = false,
  }) {
    return AssistantMessage(
      id: id,
      role: role,
      text: text ?? this.text,
      notice: notice ?? this.notice,
      createdAt: createdAt,
      isStreaming: isStreaming ?? this.isStreaming,
      isError: isError ?? this.isError,
      canRetry: canRetry ?? this.canRetry,
      toolActivity:
          clearToolActivity ? null : (toolActivity ?? this.toolActivity),
      evidence: evidence ?? this.evidence,
      finishedAt: finishedAt ?? this.finishedAt,
      errorCode: errorCode ?? this.errorCode,
    );
  }
}

/// A question with its answer, which grows while the model writes it.
typedef AssistantTurn = ({AssistantMessage question, AssistantMessage answer});
