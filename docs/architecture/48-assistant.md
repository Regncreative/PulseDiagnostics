# 48 — Assistant

| Field | Value |
|-------|-------|
| Status | In development (branch `feat/time-bar-interface`) |
| Decision | [ADR-018](decisions/ADR-018-time-bar-and-metric-history.md) |
| Code | `lib/assistant/`, `lib/features/assistant/`, `lib/application/assistant_controller.dart`, `lib/presentation/assistant/` |

Questions about this PC, answered by a model that the user runs in Ollama, LM Studio or another OpenAI-compatible server on the same PC. The newest question is the headline of the page, and beside the answer stands what Pulse read for it.

## Architecture

```text
AssistantPage → AssistantController → AssistantOrchestrator → LocalAiProvider   127.0.0.1 only
                                              ↓ allowed tools
                                     IpcAssistantToolLayer → PulseService
                                              ↓
                                     AssistantEvidence → EvidenceFacts          shown beside the answer
```

## Responsibilities

- `AssistantOrchestrator` runs the tools the model asks for, only those of `AssistantToolAllowlist`, and keeps what each returned as `AssistantEvidence`.
- `EvidenceFacts` puts that into words. Nothing in it is written by the model, so the answer can be checked against it.
- `followUpQuestions` offers questions Pulse has a tool for, first those that follow from the evidence.
- `AssistantController` holds the conversation in memory. It ends with the app.

## Rules

- Diagnostic data never leaves the PC. The address is fixed to 127.0.0.1 and there is no field for another one.
- Every tool only reads. Text from Windows is marked as untrusted data for the model.
- Pulse never installs an AI or a model and never chooses one by itself.
- Links in an answer are not clickable.
- What the model gets is English, whatever the language of the app. It is told to answer in the language of the question. What Pulse says itself, such as why there is no answer, follows the app.

## Public API

| Name | Use |
|------|-----|
| `AssistantController.ask(question)` | Asks; the answer grows in `turns` |
| `AssistantController.chooseModel(provider, model)` | Lets another model answer |
| `EvidenceFacts.of(texts, explanations, evidence)` | Sentence, rows, and the page with the same facts, in the app's language |

## Example

To add a tool: describe it in `AssistantToolAllowlist`, read it in `IpcAssistantToolLayer`, then give it words (`assistantReading` and its neighbours in the ARB files) and its facts in `EvidenceFacts`. A test fails while a tool has no words.

## Limitations

- A local model can be wrong or ignore what it was given. The page says so.
- How well a model answers in another language than English depends on the model.
- The recorded history of the last week is not a tool yet.

## Future improvements

- A tool for the recorded history, so that "what was using the graphics card at 21:24" can be answered.
