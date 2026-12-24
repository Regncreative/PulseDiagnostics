import 'assistant_tools.dart';

/// One thing Pulse read for an answer: which tool was asked, with what, and
/// what it returned.
class AssistantEvidence {
  const AssistantEvidence({
    required this.toolName,
    required this.result,
    required this.readAt,
    this.arguments = const {},
  });

  final String toolName;
  final Map<String, Object?> arguments;
  final AssistantToolResult result;
  final DateTime readAt;
}
