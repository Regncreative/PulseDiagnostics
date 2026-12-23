import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/application/shell_navigation.dart';
import 'package:pulse/assistant/assistant_evidence.dart';
import 'package:pulse/assistant/assistant_models.dart';
import 'package:pulse/assistant/diagnostic_tool_allowlist.dart';
import 'package:pulse/assistant/ipc_assistant_tool_layer.dart';
import 'package:pulse/assistant/assistant_tools.dart';
import 'package:pulse/features/assistant/evidence_facts.dart';
import 'package:pulse/features/assistant/follow_up_questions.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/presentation/utils/pulse_formatters.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import 'screenshots/sample_data.dart';

final _now = DateTime(2026, 12, 23, 22, 5);

/// Answers with the invented data of the pictures.
class _SampleIpc extends PulseIpcClient {
  final _sample = sampleHealthSample(_now, 59);
  late final _processes = sampleProcesses(_sample, 0);

  @override
  Future<HealthSnapshot> getHealthSnapshot() async => HealthSnapshot(
        info: sampleHealthInfo(),
        sample: _sample..topMemory.addAll(_processes.upserts),
      );

  @override
  Future<CrashHistory> getCrashHistory({int days = 30}) async =>
      sampleCrashHistory(_now, days);

  @override
  Future<DiagnosticsSnapshot> getDiagnosticsSnapshot() async =>
      sampleDiagnostics(_now, '1.7.0');

  @override
  Future<void> startHealthMonitoring() async {}

  @override
  Stream<HealthUpdate> get healthUpdates => const Stream.empty();
}

AssistantEvidence _evidence(
  String tool,
  AssistantToolResult result, [
  Map<String, Object?> arguments = const {},
]) =>
    AssistantEvidence(
      toolName: tool,
      arguments: arguments,
      result: result,
      readAt: _now,
    );

AssistantTurn _turn(List<AssistantEvidence> evidence) => (
      question: AssistantMessage(
        id: 'q',
        role: AssistantMessageRole.user,
        text: 'Why?',
        createdAt: _now,
      ),
      answer: AssistantMessage(
        id: 'a',
        role: AssistantMessageRole.assistant,
        text: 'So.',
        createdAt: _now,
        evidence: evidence,
      ),
    );

void main() {
  setUp(() => PulseFormatters.clock24h = true);

  Future<AssistantEvidence> read(
    String tool, [
    Map<String, Object?> arguments = const {},
  ]) async =>
      _evidence(
        tool,
        await IpcAssistantToolLayer(ipc: _SampleIpc())
            .invoke(tool, arguments: arguments),
        arguments,
      );

  test('every reading of the service becomes facts with a page', () async {
    for (final (tool, sentence, page) in [
      (
        'system_health',
        'How busy this PC was at 22:05',
        PulseNavTarget.systemHealth,
      ),
      ('system_cpu', 'Processor at 22:05', PulseNavTarget.systemHealth),
      ('system_memory', 'Memory at 22:05', PulseNavTarget.systemHealth),
      ('system_gpu', 'Graphics card at 22:05', PulseNavTarget.systemHealth),
      ('system_storage', 'Drives at 22:05', PulseNavTarget.storage),
      ('system_network', 'Network at 22:05', PulseNavTarget.network),
      (
        'process_list',
        'Running apps at 22:05, most memory first',
        PulseNavTarget.processes,
      ),
      (
        'diagnostics_snapshot',
        'How Pulse itself was doing at 22:05',
        PulseNavTarget.diagnostics,
      ),
      (
        'service_status',
        'How Pulse itself was doing at 22:05',
        PulseNavTarget.diagnostics,
      ),
    ]) {
      final facts = EvidenceFacts.of(await read(tool));
      expect(facts.sentence, sentence);
      expect(facts.page?.$2, page);
      expect(facts.rows, isNotEmpty, reason: tool);
      expect(
        facts.rows.where((row) => row.$1.isEmpty || row.$2.isEmpty),
        isEmpty,
        reason: tool,
      );
      expect(facts.problem, isNull);
    }
  });

  test('the crash history is shown with every time it happened', () async {
    final facts = EvidenceFacts.of(await read('crash_history'));
    expect(facts.sentence, 'Crash history, 30 days, 12 crashes');
    expect(facts.crashes?.groups, isNotEmpty);
    expect(facts.page, ('Crashes', PulseNavTarget.crashes));
  });

  test('long lists are cut and counted', () {
    final facts = EvidenceFacts.of(
      _evidence(
        'process_search',
        AssistantToolResult(
          ok: true,
          data: {
            'query': 'app',
            'count': 11,
            'processes': [
              for (var i = 0; i < 11; i++)
                <String, Object?>{'name': 'app$i.exe', 'memoryBytes': 5 << 20},
            ],
          },
        ),
      ),
    );
    expect(facts.sentence, 'Running apps with “app” in their name, 11 found');
    expect(facts.rows, hasLength(EvidenceFacts.maxRows));
    expect(facts.more, 'and 3 more');
  });

  test('events and services keep their words', () {
    final events = EvidenceFacts.of(
      _evidence(
        'timeline_search',
        AssistantToolResult(
          ok: true,
          data: {
            'query': 'discord',
            'count': 1,
            'events': [
              <String, Object?>{
                'title': 'Discord crashed',
                'timestampIso': '2024-05-02T10:00:00Z',
              },
            ],
          },
        ),
      ),
    );
    expect(events.sentence, 'Timeline events with “discord”, 1 found');
    expect(events.rows.single.$1, 'Discord crashed');
    expect(events.rows.single.$2, contains('May'));

    final services = EvidenceFacts.of(
      _evidence(
        'windows_services',
        const AssistantToolResult(
          ok: true,
          data: {
            'state': 'running',
            'count': 1,
            'services': [
              <String, Object?>{'name': 'WSearch', 'state': 'Running'},
            ],
          },
        ),
      ),
    );
    expect(services.sentence, 'Windows services, 1 running');
    expect(services.rows, [('WSearch', 'Running')]);
  });

  test('what could not be read says why, in words', () {
    final facts = EvidenceFacts.of(
      _evidence(
        'crash_history',
        const AssistantToolResult(ok: false, errorCode: 'TIMEOUT'),
      ),
    );
    expect(facts.sentence, 'The crash history could not be read');
    expect(facts.problem, 'It took too long.');
    expect(facts.page, isNull);
  });

  test('every tool has a name and words while it reads', () {
    for (final tool in AssistantToolAllowlist.tools) {
      expect(evidenceName(tool.name), isNot(contains('_')));
      expect(assistantToolActivityLabel(tool.name), endsWith('…'));
    }
  });

  test('the next questions follow from what was read', () async {
    final crashes = _turn([await read('crash_history')]);
    expect(followUpQuestions(crashes, asked: const []), [
      'What can I do about the crashes of Discord?',
      'Why is my PC slow?',
      'What is using the most memory?',
    ]);
    expect(
      followUpQuestions(crashes, asked: ['why is my pc slow? ']),
      isNot(contains('Why is my PC slow?')),
    );
    final memory = _turn([await read('system_memory')]);
    expect(
      followUpQuestions(memory, asked: const []).first,
      matches(r'^What is .+ doing\?$'),
    );
    expect(
      followUpQuestions(_turn(const []), asked: const []),
      hasLength(maxFollowUpQuestions),
    );
  });
}
