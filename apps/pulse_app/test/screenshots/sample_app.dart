// The Pulse app with sample data instead of PulseService, for the screenshots
// and for tests that look at whole pages.

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/pulse_app.dart';
import 'package:pulse/application/assistant_controller.dart';
import 'package:pulse/application/background_mode_controller.dart';
import 'package:pulse/application/channels_controller.dart';
import 'package:pulse/application/client_frame_metrics.dart';
import 'package:pulse/application/connection_controller.dart';
import 'package:pulse/application/crash_dump_controller.dart';
import 'package:pulse/application/crash_history_controller.dart';
import 'package:pulse/application/diagnostics_controller.dart';
import 'package:pulse/application/evtx_import_controller.dart';
import 'package:pulse/application/health_navigation.dart';
import 'package:pulse/application/inventory_controller.dart';
import 'package:pulse/application/service_lifecycle_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/shell_navigation.dart';
import 'package:pulse/application/timeline_library_controller.dart';
import 'package:pulse/application/timeline_session_controller.dart';
import 'package:pulse/application/update_check_controller.dart';
import 'package:pulse/assistant/local_ai_chat.dart';
import 'package:pulse/assistant/local_ai_provider.dart';
import 'package:pulse/assistant/local_ai_types.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/platform/pulse_service_scm.dart';
import 'package:pulse/presentation/components/pulse_top_bar.dart';
import 'package:pulse_protocol/pulse_constants.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/explanation_ids.dart';
import '../support/history_providers.dart';
import '../support/report_providers.dart';
import 'sample_data.dart';
import 'sample_dumps.dart';
import 'sample_history.dart';

/// Health history the charts show (one sample per second).
const sampleHealthSeconds = 60;

/// Adds what a current PulseService sends for translations.
List<TimelineEvent> _withTextIds(List<TimelineEvent> events) =>
    events..forEach((event) {
      event
        ..titleTexts = explanationIdsOf(event.title)
        ..summaryTexts = explanationIdsOf(event.summary)
        ..recommendationTexts = explanationIdsOf(event.recommendation);
    });

CrashHistory _crashesWithTextIds(CrashHistory history) =>
    history
      ..groups.forEach((group) {
        group
          ..titleTexts = explanationIdsOf(group.title)
          ..summaryTexts = explanationIdsOf(group.summary)
          ..recommendationTexts = explanationIdsOf(group.recommendation);
      });

/// IPC client that answers from sample data instead of PulseService.
class SampleIpc extends PulseIpcClient {
  SampleIpc(this.now);

  final DateTime now;
  final _health = StreamController<HealthUpdate>.broadcast();
  final _live = StreamController<TimelineEvent>.broadcast();

  @override
  Stream<HealthUpdate> get healthUpdates => _health.stream;

  @override
  Stream<TimelineEvent> get liveEvents => _live.stream;

  void emitHealth(int second) {
    final sample = sampleHealthSample(now, second, total: sampleHealthSeconds);
    _health.add(
      HealthUpdate(
        sample: sample,
        processInventory: sampleProcesses(sample, second),
      ),
    );
  }

  @override
  Future<void> start() async {}

  @override
  Future<Pong> ping() async => Pong(
    nonce: 1,
    unixMs: DateTime.now().millisecondsSinceEpoch,
    serviceVersion: kAppVersion,
  );

  @override
  Future<TimelineSnapshot> getTimelineSnapshot({
    int limit = 100,
    String channel = 'System',
    bool singleChannel = false,
  }) async => TimelineSnapshot(
    events: _withTextIds(sampleTimelineEvents(now)),
    channel: channel,
    requestedLimit: limit,
    collectedUnixMs: now.millisecondsSinceEpoch,
  );

  @override
  Future<TimelineSnapshot> getTimelineRange({
    required DateTime from,
    required DateTime to,
    int limit = 500,
    bool problemsOnly = false,
  }) async => TimelineSnapshot(
    events: [
      for (final event in [
        ..._withTextIds(sampleTimelineEvents(now)),
        ..._withTextIds(sampleEarlierEvents(now)),
      ])
        if (event.timestampUnixMs >= from.millisecondsSinceEpoch &&
            event.timestampUnixMs < to.millisecondsSinceEpoch &&
            (!problemsOnly || event.severity >= Severity.warning))
          event,
    ],
  );

  @override
  Future<MetricRecording> getMetricRecording() async => MetricRecording(
    enabled: true,
    oldestUnixMs: now.subtract(const Duration(days: 7)).millisecondsSinceEpoch,
    fileBytes: 6 * 1024 * 1024,
    retentionDays: 7,
  );

  @override
  Future<MetricHistory> getMetricHistory({
    required DateTime from,
    required DateTime to,
    required int maxPoints,
    bool includePowerPeriods = false,
  }) async => sampleHistory(now, from, to);

  @override
  Future<MinuteApps> getMinuteApps(DateTime minute) async =>
      sampleMinuteApps(now, minute.millisecondsSinceEpoch);

  @override
  Future<TimelineEventDetail> getTimelineEventDetail({
    required String channel,
    required int recordId,
  }) async {
    final match = _withTextIds(
      sampleTimelineEvents(now),
    ).where((e) => e.channel == channel && e.recordId == recordId);
    return TimelineEventDetail(
      found: match.isNotEmpty,
      event: match.isEmpty ? null : match.first,
    );
  }

  @override
  Future<InventoryDomainSnapshot> getInventoryDomain({
    required InventoryDomainId domain,
    bool forceRefresh = false,
    int sinceGeneration = 0,
    int limit = 0,
  }) async => sampleInventory(now, domain);

  @override
  Future<CrashHistory> getCrashHistory({int days = 30}) async =>
      _crashesWithTextIds(sampleCrashHistory(now, days));

  @override
  Future<EventLogChannelList> listEventLogChannels() async =>
      EventLogChannelList(maxTracked: 16, channels: sampleEventLogs());

  @override
  Future<void> startLiveMonitoring({String channel = 'System'}) async {}

  @override
  Future<void> stopLiveMonitoring() async {}

  @override
  Future<HealthSnapshot> getHealthSnapshot() async => HealthSnapshot(
    info: sampleHealthInfo(),
    sample: sampleHealthSample(now, 0, total: sampleHealthSeconds),
  );

  @override
  Future<void> startHealthMonitoring() async {}

  @override
  Future<void> stopHealthMonitoring() async {}

  @override
  Future<DiagnosticsSnapshot> getDiagnosticsSnapshot() async =>
      sampleDiagnostics(now, kAppVersion);

  Future<void> close() async {
    await _health.close();
    await _live.close();
  }
}

/// A local model that asks for the crash history, then answers from it. The
/// tool call runs for real against the sample IPC; only the model is scripted.
class _SampleLocalAi implements LocalAiProvider {
  _SampleLocalAi(this.language);

  /// The one its question is asked in.
  final String language;
  int _turn = 0;

  @override
  String get id => 'ollama';

  @override
  LocalText get displayName => (_) => 'Ollama';

  @override
  bool get isLocal => true;

  @override
  Uri get baseUri => Uri.parse('http://127.0.0.1:11434');

  @override
  Future<LocalAiProviderStatus> probe() async => LocalAiProviderStatus.ready(
    models: const [LocalAiModel(id: 'qwen3:8b', displayName: 'qwen3:8b')],
  );

  @override
  Future<LocalAiChatTurn> chat(LocalAiChatRequest request) async {
    if (_turn++ == 0) {
      return const LocalAiChatTurn(
        toolCalls: [
          LocalAiToolCall(
            id: 'call_1',
            name: 'crash_history',
            arguments: {'days': 30},
          ),
        ],
      );
    }
    return LocalAiChatTurn(content: sampleAssistantAnswers[language]);
  }
}

/// What Windows says about PulseService.
class SampleScm implements PulseServiceScm {
  PulseServiceScmState state = PulseServiceScmState.running;

  @override
  PulseServiceScmSnapshot query() => PulseServiceScmSnapshot(state: state);
}

/// What the window of a release build measures, not that of a test.
class _SampleFrameMetrics extends ClientFrameMetrics {
  _SampleFrameMetrics() {
    avgBuildMs = 1.3;
    avgRasterMs = 2.1;
    avgTotalFrameMs = 4.1;
    fps = 1000 / avgTotalFrameMs!;
    rssBytes = 118 * 1024 * 1024;
  }

  @override
  void refreshMemory() {}
}

/// Window and backdrop plugins have no host in tests; answer them quietly.
void mockPlatformChannels() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final channel in const ['window_manager', 'flutter_acrylic']) {
    messenger.setMockMethodCallHandler(MethodChannel(channel), (call) async {
      return switch (call.method) {
        'isMaximized' || 'isFullScreen' || 'isMinimized' => false,
        'isFocused' || 'isVisible' => true,
        _ => null,
      };
    });
  }
}

/// The whole app with the sample data, as after a normal start.
Future<Widget> sampleApp(
  SampleIpc ipc, {
  required Key key,
  String? language,
  SampleScm? scm,
}) async {
  SharedPreferences.setMockInitialValues({});
  final logger = AppLogger();
  final settings = SettingsController(logger: logger);
  await settings.load();
  if (language != null) await settings.setLanguage(language);
  await settings.completeWelcome();
  await settings.markHistoryNoticeSeen();
  await settings.setAssistantLocalAiSelection(
    providerId: 'ollama',
    modelId: 'qwen3:8b',
  );
  final timelineLibrary = TimelineLibraryController(logger: logger);
  await timelineLibrary.load();
  final timeline = TimelineSessionController(
    ipc: ipc,
    settings: settings,
    logger: logger,
  );
  final ClientFrameMetrics frameMetrics = _SampleFrameMetrics();
  final shellNavigation = ShellNavigation();
  final lifecycle = ServiceLifecycleController(
    logger: logger,
    scm: scm ?? SampleScm(),
  )..refresh();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<PulseIpcClient>.value(value: ipc),
      Provider.value(value: logger),
      ChangeNotifierProvider(
        create: (_) => ConnectionController(ipc: ipc, logger: logger),
      ),
      ChangeNotifierProvider.value(value: settings),
      ChangeNotifierProvider.value(value: timeline),
      ChangeNotifierProvider.value(value: timelineLibrary),
      ChangeNotifierProvider(
        create: (_) => ChannelsController(ipc: ipc, logger: logger),
      ),
      ChangeNotifierProvider(
        create: (_) => EvtxImportController(logger: logger),
      ),
      ChangeNotifierProvider(
        create: (_) =>
            UpdateCheckController(settings: settings, logger: logger),
      ),
      ChangeNotifierProvider(
        create: (_) => DiagnosticsController(
          ipc: ipc,
          timeline: timeline,
          settings: settings,
          logger: logger,
          frameMetrics: frameMetrics,
        ),
      ),
      ChangeNotifierProvider.value(value: lifecycle),
      ChangeNotifierProvider.value(value: frameMetrics),
      ChangeNotifierProvider(create: (_) => HealthNavigation()),
      liveHealthProvider(ipc),
      ChangeNotifierProvider.value(value: shellNavigation),
      ChangeNotifierProvider(
        create: (_) => BackgroundModeController(
          settings: settings,
          ipc: ipc,
          shellNavigation: shellNavigation,
          timelineLibrary: timelineLibrary,
          logger: logger,
        ),
      ),
      ChangeNotifierProvider(
        create: (_) => AssistantController(
          settings: settings,
          ipc: ipc,
          registry: LocalAiProviderRegistry(
            providers: [_SampleLocalAi(language ?? 'en')],
            preferredProviderId: 'ollama',
            preferredModelId: 'qwen3:8b',
          ),
        ),
      ),
      ChangeNotifierProvider(
        create: (_) => CrashHistoryController(ipc: ipc, logger: logger),
      ),
      ChangeNotifierProvider(
        create: (_) => CrashDumpController(
          logger: logger,
          reader: SampleDumpReader(),
        ),
      ),
      ChangeNotifierProvider(
        create: (_) => InventoryController(
          ipc: ipc,
          logger: logger,
          windowsVersion: '"Windows 11 Pro" 10.0 (Build 26100)',
        ),
      ),
      reportsProvider(ipc: ipc, logger: logger),
      ...historyProviders(
        ipc: ipc,
        session: timeline,
        library: timelineLibrary,
      ),
    ],
    child: RepaintBoundary(key: key, child: const PulseApp()),
  );
}

/// Lets futures, streams and animations finish (no pumpAndSettle: some
/// widgets animate forever).
Future<void> settle(WidgetTester tester, {int seconds = 2}) async {
  for (var i = 0; i < seconds * 10; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> openPage(WidgetTester tester, String pageName) async {
  final item = find.descendant(
    of: find.byType(PulseTopBar),
    matching: find.text(pageName),
  );
  await tester.tap(item.first);
  await settle(tester);
}
