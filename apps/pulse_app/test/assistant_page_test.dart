import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/assistant_controller.dart';
import 'package:pulse/application/connection_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/shell_navigation.dart';
import 'package:pulse/assistant/assistant_tools.dart';
import 'package:pulse/assistant/diagnostic_tool_allowlist.dart';
import 'package:pulse/assistant/local_ai_chat.dart';
import 'package:pulse/assistant/local_ai_provider.dart';
import 'package:pulse/assistant/local_ai_types.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/presentation/assistant/assistant_host.dart';
import 'package:pulse/presentation/assistant/assistant_page.dart';
import 'package:pulse/presentation/settings/settings_category.dart';
import 'package:pulse/presentation/shell/app_shell.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/app_fonts.dart';

class _FakeProvider implements LocalAiProvider {
  _FakeProvider({
    required this.id,
    required String displayName,
    required this.status,
  }) : displayName = ((_) => displayName);

  @override
  final String id;
  @override
  final LocalText displayName;
  LocalAiProviderStatus status;

  @override
  bool get isLocal => true;

  @override
  Uri get baseUri => Uri.parse('http://127.0.0.1:9');

  @override
  Future<LocalAiProviderStatus> probe() async => status;

  @override
  Future<LocalAiChatTurn> chat(LocalAiChatRequest request) async {
    return const LocalAiChatTurn(content: 'ok');
  }
}

class _BlockingChatProvider implements LocalAiProvider {
  _BlockingChatProvider({
    required this.status,
    required this.nextTurn,
  });

  LocalAiProviderStatus status;
  final Future<LocalAiChatTurn> nextTurn;

  @override
  String get id => 'ollama';

  @override
  LocalText get displayName => (_) => 'Ollama';

  @override
  bool get isLocal => true;

  @override
  Uri get baseUri => Uri.parse('http://127.0.0.1:9');

  @override
  Future<LocalAiProviderStatus> probe() async => status;

  @override
  Future<LocalAiChatTurn> chat(LocalAiChatRequest request) => nextTurn;
}

const _models = [
  LocalAiModel(id: 'a', displayName: 'Model A'),
  LocalAiModel(id: 'b', displayName: 'Model B'),
];

/// Gives its turns one after the other.
class _ScriptedProvider extends _FakeProvider {
  _ScriptedProvider(this._turns)
      : super(
          id: 'ollama',
          displayName: 'Ollama',
          status: LocalAiProviderStatus.ready(models: _models),
        );

  final List<LocalAiChatTurn> _turns;
  int _next = 0;

  @override
  Future<LocalAiChatTurn> chat(LocalAiChatRequest request) async =>
      _turns[_next++];
}

class _Tools implements AssistantToolLayer {
  @override
  List<AssistantToolDescriptor> listTools() => AssistantToolAllowlist.tools;

  @override
  Future<AssistantToolResult> invoke(
    String toolName, {
    Map<String, Object?> arguments = const {},
  }) async {
    if (toolName != 'crash_history') {
      return const AssistantToolResult(
        ok: true,
        data: {
          'memory': {
            'memoryUsedBytes': 8 << 30,
            'memoryTotalBytes': 16 << 30,
          },
        },
      );
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    CrashGroup group(String subject, int count) => CrashGroup(
          key: 'app|$subject',
          kind: CrashKind.appCrash,
          subject: subject,
          count: count,
          lastUnixMs: now,
          occurrenceUnixMs: [for (var i = 0; i < count; i++) now - i * 9999999],
        );
    return AssistantToolResult(
      ok: true,
      data: const {'days': 30},
      crashHistory: CrashHistory(
        days: 30,
        groups: [group('Discord.exe', 2), group('Photoshop.exe', 1)],
      ),
    );
  }
}

Future<AssistantController> _controller({
  required List<LocalAiProvider> providers,
  AssistantToolLayer? tools,
  String? preferredProviderId,
  String? preferredModelId,
}) async {
  SharedPreferences.setMockInitialValues({});
  final settings = SettingsController(logger: AppLogger());
  await settings.load();
  if (preferredProviderId != null || preferredModelId != null) {
    await settings.setAssistantLocalAiSelection(
      providerId: preferredProviderId,
      modelId: preferredModelId,
    );
  }
  return AssistantController(
    settings: settings,
    tools: tools,
    registry: LocalAiProviderRegistry(
      providers: providers,
      preferredProviderId: settings.assistantLocalAiProviderId,
      preferredModelId: settings.assistantLocalAiModelId,
    ),
  );
}

Widget _wrapAssistantPage({
  required AssistantController assistant,
  required ShellNavigation shellNav,
  double textScale = 1,
  Locale? locale,
}) {
  final ipc = PulseIpcClient();
  final connection = ConnectionController(ipc: ipc, logger: AppLogger());
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: assistant),
      ChangeNotifierProvider.value(value: shellNav),
      ChangeNotifierProvider.value(value: ipc),
      ChangeNotifierProvider.value(value: connection),
    ],
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: PulseLocalizations.localizationsDelegates,
      supportedLocales: PulseLocalizations.supportedLocales,
      theme: PulseTheme.dark(),
      builder: (context, child) {
        PulseThemeScope.current =
            Theme.of(context).extension<PulseThemeData>()!;
        return MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: Scaffold(
        body: AssistantHost(
          child: const AssistantPage(title: 'Assistant'),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(loadAppFonts);

  Future<AssistantController> open(
    WidgetTester tester, {
    required List<LocalAiProvider> providers,
    bool chosen = true,
    AssistantToolLayer? tools,
    Size size = const Size(1440, 900),
    double textScale = 1,
    ShellNavigation? navigation,
    Locale? locale,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final assistant = await _controller(
      providers: providers,
      tools: tools,
      preferredProviderId: chosen ? 'ollama' : null,
      preferredModelId: chosen ? 'a' : null,
    );
    await assistant.load();
    await tester.pumpWidget(
      _wrapAssistantPage(
        assistant: assistant,
        shellNav: navigation ?? ShellNavigation(),
        textScale: textScale,
        locale: locale,
      ),
    );
    await tester.pumpAndSettle();
    return assistant;
  }

  _FakeProvider ollama([LocalAiProviderStatus? status]) => _FakeProvider(
        id: 'ollama',
        displayName: 'Ollama',
        status: status ?? LocalAiProviderStatus.ready(models: _models),
      );

  group('without an answering model', () {
    testWidgets('says what to install and where Pulse looked', (tester) async {
      final navigation = ShellNavigation();
      final provider = ollama(
        LocalAiProviderStatus.notFound(
          detail: (texts) =>
              texts.assistantNotRunning('Ollama', '127.0.0.1:11434'),
        ),
      );
      await open(
        tester,
        providers: [provider],
        chosen: false,
        navigation: navigation,
      );
      expect(find.text('No AI was found on this PC.'), findsOneWidget);
      expect(find.text('Install Ollama or LM Studio'), findsOneWidget);
      expect(
        find.text('Ollama is not running on 127.0.0.1:11434.'),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('Change the ports or the key'));
      expect(navigation.pendingSettingsCategory, SettingsCategoryId.assistant);

      provider.status = LocalAiProviderStatus.noModels();
      await tester.tap(find.text('Look again'));
      await tester.pumpAndSettle();
      expect(find.text('Ollama has no model yet.'), findsOneWidget);
    });

    testWidgets('lists the models and never chooses one by itself',
        (tester) async {
      final assistant =
          await open(tester, providers: [ollama()], chosen: false);
      expect(find.text('Which model should answer?'), findsOneWidget);
      expect(assistant.selectedModel, isNull);
      await tester.tap(find.text('Model B'));
      await tester.pumpAndSettle();
      expect(assistant.selectedModel?.id, 'b');
      expect(
        find.text('What do you want to know about this PC?'),
        findsOneWidget,
      );
      expect(find.text('Model B, Ollama'), findsOneWidget);
    });
  });

  group('conversation', () {
    testWidgets('the question is the headline, its facts are beside it',
        (tester) async {
      final navigation = ShellNavigation();
      final assistant = await open(
        tester,
        providers: [
          _ScriptedProvider([
            const LocalAiChatTurn(
              toolCalls: [
                LocalAiToolCall(id: '1', name: 'crash_history', arguments: {}),
                LocalAiToolCall(id: '2', name: 'system_memory', arguments: {}),
                LocalAiToolCall(id: '3', name: 'crash_history', arguments: {}),
              ],
            ),
            const LocalAiChatTurn(content: 'Discord crashed **twice**.'),
            const LocalAiChatTurn(content: 'Update the driver.'),
          ]),
        ],
        tools: _Tools(),
        navigation: navigation,
      );
      await tester.tap(find.text('What crashed on this PC this month?'));
      await tester.pumpAndSettle();
      expect(
        find.text('What crashed on this PC this month?'),
        findsOneWidget,
      );
      expect(find.textContaining('Answered on this PC at'), findsOneWidget);
      expect(
        find.text('Crash history, 30 days, 3 crashes'),
        findsOneWidget,
        reason: 'asked for twice, shown once',
      );
      expect(find.text('Memory in use'), findsOneWidget);
      await tester.tap(find.text('Open in Crashes'));
      expect(navigation.pendingShellPage, PulseShellPages.crashes);

      await tester.tap(
        find.text('What can I do about the crashes of Discord?'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Update the driver.'), findsOneWidget);
      expect(find.textContaining('Nothing. The answer comes'), findsOneWidget);

      // The earlier question comes back with its own facts.
      await tester.tap(find.text('What crashed on this PC this month?'));
      await tester.pumpAndSettle();
      expect(find.text('Open in Crashes'), findsOneWidget);
      expect(find.text('Update the driver.'), findsNothing);

      await tester.tap(find.text('New conversation'));
      await tester.pumpAndSettle();
      expect(assistant.turns, isEmpty);
      expect(find.text('Start with one of these'), findsOneWidget);
    });

    testWidgets('a failed question is asked again, not twice', (tester) async {
      final provider = _ScriptedProvider([
        const LocalAiChatTurn(content: ''),
        const LocalAiChatTurn(content: 'Now it works.'),
      ]);
      final assistant = await open(tester, providers: [provider]);
      assistant.ask('Why?');
      await tester.pumpAndSettle();
      expect(find.text('This could not be answered.'), findsOneWidget);
      await tester.tap(find.text('Ask again'));
      await tester.pumpAndSettle();
      expect(find.text('Now it works.'), findsOneWidget);
      expect(assistant.turns, hasLength(1));
      expect(find.text('Also asked'), findsNothing);
    });

    testWidgets('what Pulse says follows the language, answers stay',
        (tester) async {
      final assistant = await open(
        tester,
        locale: const Locale('tr'),
        providers: [
          _ScriptedProvider([
            const LocalAiChatTurn(content: ''),
            const LocalAiChatTurn(
              toolCalls: [
                LocalAiToolCall(id: '1', name: 'crash_history', arguments: {}),
              ],
            ),
            const LocalAiChatTurn(content: 'Discord iki kez çöktü.'),
          ]),
        ],
        tools: _Tools(),
      );
      await tester.tap(find.text('Bu ay bu bilgisayarda ne çöktü?'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Yerel model boş yanıt verdi.'), findsOneWidget);
      expect(
        assistant.turns.single.answer.textIn(englishTexts),
        startsWith('The local model returned an empty reply.'),
      );
      await tester.tap(find.text('Yeniden sor'));
      await tester.pumpAndSettle();
      expect(find.text('Discord iki kez çöktü.'), findsOneWidget);
      expect(find.text('Çökme geçmişi, 30 gün, 3 çökme'), findsOneWidget);
      expect(find.text('Çökmeler sayfasında aç'), findsOneWidget);
    });

    testWidgets('an old answer does not end the wait of a new conversation',
        (tester) async {
      final gate = Completer<LocalAiChatTurn>();
      final assistant = await open(
        tester,
        providers: [
          _BlockingChatProvider(
            status: LocalAiProviderStatus.ready(models: _models),
            nextTurn: gate.future,
          ),
        ],
      );
      assistant.ask('One?');
      assistant.clearConversation();
      assistant.ask('Two?');
      gate.complete(const LocalAiChatTurn(content: 'Yes.'));
      await tester.pump();
      expect(assistant.turns.single.question.text, 'Two?');
      await tester.pumpAndSettle();
      expect(assistant.turns.single.answer.text, 'Yes.');
      expect(assistant.awaitingReply, isFalse);
    });

    testWidgets('a typed question clears the field and can be stopped',
        (tester) async {
      final gate = Completer<LocalAiChatTurn>();
      final assistant = await open(
        tester,
        providers: [
          _BlockingChatProvider(
            status: LocalAiProviderStatus.ready(models: _models),
            nextTurn: gate.future,
          ),
        ],
      );
      await tester.enterText(find.byType(TextField), 'hello');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      expect(find.text('hello'), findsOneWidget, reason: 'only the headline');
      expect(find.text('Thinking…'), findsOneWidget);
      expect(assistant.awaitingReply, isTrue);

      await tester.tap(find.byTooltip('Stop'));
      gate.complete(const LocalAiChatTurn(content: 'world'));
      await tester.pumpAndSettle();
      expect(find.text('You stopped this answer.'), findsOneWidget);
      expect(find.byTooltip('Send'), findsOneWidget);
    });

    testWidgets('stays when the AI is closed', (tester) async {
      final provider = _ScriptedProvider(
        [const LocalAiChatTurn(content: 'Fine.')],
      );
      final assistant = await open(tester, providers: [provider]);
      assistant.ask('How is it?');
      await tester.pumpAndSettle();
      provider.status = LocalAiProviderStatus.notFound();
      await tester.runAsync(assistant.refreshConnection);
      await tester.pumpAndSettle();
      expect(find.text('Fine.'), findsOneWidget);
      expect(find.text('The AI does not answer'), findsOneWidget);
    });

    testWidgets('fits the smallest window and large text', (tester) async {
      for (final scale in [1.0, 1.3]) {
        final assistant = await open(
          tester,
          providers: [
            _ScriptedProvider([
              const LocalAiChatTurn(
                toolCalls: [
                  LocalAiToolCall(id: '1', name: 'crash_history', arguments: {}),
                ],
              ),
              LocalAiChatTurn(content: 'A long answer. ' * 200),
            ]),
          ],
          tools: _Tools(),
          size: const Size(1200, 800),
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        assistant.ask('What crashed? ' * 12);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  testWidgets('Enter sends; Shift+Enter adds a line', (tester) async {
    final gate = Completer<LocalAiChatTurn>();
    final provider = _BlockingChatProvider(
      status: LocalAiProviderStatus.ready(
        models: const [LocalAiModel(id: 'm', displayName: 'Model')],
      ),
      nextTurn: gate.future,
    );
    final assistant = await _controller(
      providers: [provider],
      preferredProviderId: 'ollama',
      preferredModelId: 'm',
    );
    await assistant.load();
    await tester.pumpWidget(
      _wrapAssistantPage(assistant: assistant, shellNav: ShellNavigation()),
    );
    await tester.pump();

    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'first line');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    // The new line itself comes from the platform text input, which widget
    // tests do not simulate; what matters here is that nothing was sent.
    expect(assistant.awaitingReply, isFalse, reason: 'Shift+Enter must not send');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'first line',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump();
    expect(assistant.awaitingReply, isTrue, reason: 'Enter sends');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      isEmpty,
    );

    gate.complete(const LocalAiChatTurn(content: 'ok'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('another model can be chosen at any time', (tester) async {
    final assistant = await open(tester, providers: [ollama()]);
    expect(assistant.selectedModel?.id, 'a');
    await tester.tap(find.text('Model A, Ollama'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Model B'));
    await tester.pumpAndSettle();
    expect(assistant.selectedModel?.id, 'b');
    expect(find.text('Model B, Ollama'), findsOneWidget);
  });
}
