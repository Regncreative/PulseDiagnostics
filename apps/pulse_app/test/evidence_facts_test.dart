import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pulse/application/shell_navigation.dart';
import 'package:pulse/assistant/assistant_evidence.dart';
import 'package:pulse/assistant/assistant_models.dart';
import 'package:pulse/assistant/diagnostic_tool_allowlist.dart';
import 'package:pulse/assistant/ipc_assistant_tool_layer.dart';
import 'package:pulse/assistant/assistant_tools.dart';
import 'package:pulse/features/assistant/evidence_facts.dart';
import 'package:pulse/features/assistant/follow_up_questions.dart';
import 'package:pulse/features/explanations/explanation_translations.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/presentation/utils/pulse_formatters.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import 'screenshots/sample_data.dart';
import 'support/explanation_ids.dart';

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

EvidenceFacts _factsOf(AssistantEvidence evidence) => EvidenceFacts.of(
      englishTexts,
      ExplanationTranslations.english,
      evidence,
    );

List<String> _nextQuestions(
  AssistantTurn turn, {
  required Iterable<String> asked,
}) =>
    followUpQuestions(
      englishTexts,
      ExplanationTranslations.english,
      turn,
      asked: asked,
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
      final facts = _factsOf(await read(tool));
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
    final facts = _factsOf(await read('crash_history'));
    expect(facts.sentence, 'Crash history, 30 days, 12 crashes');
    expect(facts.crashes?.groups, isNotEmpty);
    expect(facts.page, ('Open in Crashes', PulseNavTarget.crashes));
  });

  test('long lists are cut and counted', () {
    final facts = _factsOf(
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
    final events = _factsOf(
      _evidence(
        'timeline_search',
        AssistantToolResult(
          ok: true,
          data: const {'query': 'discord', 'count': 1},
          events: [
            TimelineEvent(
              title: 'Discord Crashed',
              timestampIso: '2024-05-02T10:00:00Z',
            ),
          ],
        ),
      ),
    );
    expect(events.sentence, 'Timeline events with “discord”, 1 found');
    expect(events.rows.single.$1, 'Discord Crashed');
    expect(events.rows.single.$2, contains('May'));

    final services = _factsOf(
      _evidence(
        'windows_services',
        const AssistantToolResult(
          ok: true,
          data: {
            'state': 'running',
            'count': 1,
            'services': [
              <String, Object?>{'name': 'WSearch', 'state': 'running'},
            ],
          },
        ),
      ),
    );
    expect(services.sentence, 'Windows services, 1 running');
    expect(services.rows, [('WSearch', 'Running')]);
  });

  test('what could not be read says why, in words', () {
    final facts = _factsOf(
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
      final reading = readingWords(englishTexts, tool.name);
      expect(reading, isNot(contains('_')));
      expect(reading, endsWith('…'));
    }
    // A tool without words of its own gets those for Pulse.
    expect(
      [
        for (final tool in AssistantToolAllowlist.tools)
          if (readingWords(englishTexts, tool.name) ==
              englishTexts.assistantReading('other'))
            tool.name,
      ],
      unorderedEquals(
        ['pulse_status', 'service_status', 'diagnostics_snapshot'],
      ),
    );
  });

  group('in Turkish', () {
    late PulseLocalizations texts;
    late ExplanationTranslations explanations;

    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      await initializeDateFormatting();
      const locale = Locale('tr');
      texts = lookupPulseLocalizations(locale);
      explanations = await const ExplanationTranslationsDelegate().load(locale);
    });

    test('what was read is told in Turkish', () async {
      for (final (tool, sentence) in [
        ('system_health', 'Bu bilgisayarın yoğunluğu, 22:05'),
        ('system_memory', 'Bellek, 22:05'),
        (
          'process_list',
          'Çalışan uygulamalar, 22:05, en çok bellek kullanan başta',
        ),
        ('crash_history', 'Çökme geçmişi, 30 gün, 12 çökme'),
        ('diagnostics_snapshot', "Pulse'ın durumu, 22:05"),
      ]) {
        final facts =
            EvidenceFacts.of(texts, explanations, await read(tool));
        expect(facts.sentence, sentence);
      }
    });

    test('events have their translated titles', () {
      final facts = EvidenceFacts.of(
        texts,
        explanations,
        _evidence(
          'timeline_list',
          AssistantToolResult(
            ok: true,
            data: const {'count': 1},
            events: [
              TimelineEvent(
                title: 'Discord Crashed',
                titleTexts: explanationIdsOf('Discord Crashed'),
                timestampIso: '2024-05-02T10:00:00Z',
              ),
            ],
          ),
        ),
      );
      expect(facts.sentence, 'Zaman çizelgesi, en yeni 1 olay');
      expect(facts.rows.single.$1, 'Discord çöktü');
      expect(facts.page?.$1, 'Zaman çizelgesinde aç');
    });

    test('the next questions are Turkish', () async {
      final crashes = _turn([await read('crash_history')]);
      expect(
        followUpQuestions(texts, explanations, crashes, asked: const []).first,
        'Discord çökmeleri için ne yapabilirim?',
      );
    });
  });

  test('the next questions follow from what was read', () async {
    final crashes = _turn([await read('crash_history')]);
    expect(_nextQuestions(crashes, asked: const []), [
      'What can I do about the crashes of Discord?',
      'Why is my PC slow?',
      'What is using the most memory?',
    ]);
    expect(
      _nextQuestions(crashes, asked: ['why is my pc slow? ']),
      isNot(contains('Why is my PC slow?')),
    );
    final memory = _turn([await read('system_memory')]);
    expect(
      _nextQuestions(memory, asked: const []).first,
      matches(r'^What is .+ doing\?$'),
    );
    expect(
      _nextQuestions(_turn(const []), asked: const []),
      hasLength(maxFollowUpQuestions),
    );
  });
}
