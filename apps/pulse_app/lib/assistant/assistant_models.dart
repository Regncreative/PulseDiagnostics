import 'assistant_evidence.dart';

enum AssistantMessageRole { user, assistant, system }

/// In-session chat message (not persisted across app restarts).
class AssistantMessage {
  const AssistantMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.createdAt,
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
  final DateTime createdAt;
  final bool isStreaming;
  final bool isError;
  final bool canRetry;
  final String? toolActivity;

  /// What Pulse read for this answer.
  final List<AssistantEvidence> evidence;
  final DateTime? finishedAt;
  final String? errorCode;

  AssistantMessage copyWith({
    String? text,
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

/// Suggested starter prompts when chat is ready.
abstract final class AssistantSuggestedPrompts {
  static const values = <String>[
    'Why is my PC slow?',
    'What is using the most memory?',
    'What crashed on this PC this month?',
    'Is there anything I should look at?',
    'How full are my drives?',
  ];
}
