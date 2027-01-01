// Opens the pages with sample data in every language and finds texts that did
// not change from the English ones, wherever they come from (ADR-017).
// untranslated_texts_test.dart checks the code itself.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/assistant_controller.dart';
import 'package:pulse/application/crash_dump_controller.dart';
import 'package:pulse/application/health_navigation.dart';
import 'package:pulse/application/moment_controller.dart';
import 'package:pulse/application/service_lifecycle_controller.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/application/shell_navigation.dart';
import 'package:pulse/features/inventory/inventory_items.dart';
import 'package:pulse/features/inventory/inventory_summary.dart';
import 'package:pulse/features/inventory/widgets/inventory_table.dart';
import 'package:pulse/features/reports/report_models.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/platform/pulse_service_scm.dart';
import 'package:pulse/presentation/components/pulse_switch.dart';
import 'package:pulse/presentation/components/pulse_top_bar.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse/presentation/history/history_day_row.dart';
import 'package:pulse/presentation/reports/widgets/report_list.dart';
import 'package:pulse/presentation/settings/settings_category.dart';
import 'package:pulse_protocol/pulse_constants.dart';

import 'screenshots/sample_app.dart';
import 'screenshots/sample_data.dart';
import 'screenshots/sample_dumps.dart';
import 'support/app_fonts.dart';

/// Names and units, and the words that Turkish writes like English. The first
/// match counts, so longer names come first.
final _names = RegExp(
  r'(?<!\w)(?:'
  r'Microsoft-Windows-[\w/-]+|'
  // The sample PC
  r'\w+\.exe|\w+\.sys|\w+\.dll|disk\d|PCI bus \d+, device \d+|'
  r'AMD Ryzen 7 7700X(?: 8-Core Processor)?|'
  r'Intel\(R\) Ethernet Controller I225-V|'
  '${_inventoryNames.map(RegExp.escape).join('|')}|'
  '${_eventSources.map(RegExp.escape).join('|')}|'
  'Games|MsMpEng|Notepad|OneDrive|Photoshop|SearchIndexer|Spotify|blender|'
  // Windows has no Turkish name for this one
  'steam|Local Security Authority Process|'
  // The maker of a made-up driver
  'Contoso|'
  // Turkish shortens the month Mayıs like this
  r'\d+ May(?: \d+)?|'
  // Programs that run an AI, and their models
  r'Ollama|LM Studio|qwen3(?::\d+b)?|'
  // Hardware and networks
  'BIOS|CPU|DHCP|DNS|DirectX|Disk|GPU|IPv4|IPv6|MAC|MTU|Model|PCI|'
  'Resizable BAR|SHA-256|SMART|SMT|SSD|TRIM|UEFI|USB|VRAM|WDDM|Wi-Fi|'
  // Errors of Windows
  r'0x[0-9A-F]+|[A-Z]+(?:_[A-Z]+)+|'
  // Files and pipes
  r'pulse-[a-z-]+\.(?:pdf|html|csv|json)|PDF|HTML|CSV|JSON|'
  r'[A-Z]:\\[\w \\.]+|\\\\\.\\pipe\\\w+|'
  // Units
  'MiB|GiB|TiB|MB|GB|TB|MHz|GHz|MT/s|ms|'
  // The same in French
  'Mio|Gio|Tio|Mo|Go|To|'
  r'PulseService|Windows|English|Türkçe|Français|Normal|PID)(?!\w)',
);

/// Words that the French texts write like the English ones, such as "Service",
/// the longest first. Whoever translated them looked at each one.
final _sameInFrench = () {
  Map<String, dynamic> texts(String language) =>
      jsonDecode(File('lib/l10n/pulse_$language.arb').readAsStringSync())
          as Map<String, dynamic>;
  final english = texts('en');
  final french = texts('fr');
  final same = [
    // In texts with a number
    'threads',
    'Versions',
    for (final MapEntry(:key, :value) in french.entries)
      if (value == english[key]) RegExp.escape(value as String),
  ]..sort((a, b) => b.length.compareTo(a.length));
  return RegExp('(?<!\\w)(?:${same.join('|')})(?!\\w)');
}();

/// The parts of Windows that wrote the events of the sample PC.
final _eventSources = {
  for (final event in sampleTimelineEvents(DateTime.now()))
    event.providerName.replaceFirst('Microsoft-Windows-', ''),
}.toList()
  ..sort((a, b) => b.length.compareTo(a.length));

/// What Windows calls the devices, apps and services of the sample PC, the
/// longest first. A word that the app has a text for is not among them.
final _inventoryNames = () {
  final sample = File('test/screenshots/sample_data.dart').readAsStringSync();
  final inventory = sample.substring(
    sample.indexOf('InventoryDomainSnapshot sampleInventory('),
    sample.indexOf('DiagnosticsSnapshot sampleDiagnostics('),
  );
  final texts = jsonDecode(File('lib/l10n/pulse_en.arb').readAsStringSync())
      as Map<String, dynamic>;
  return {
    for (final match in RegExp("'([^']*)'").allMatches(inventory))
      if (_twoLetters.hasMatch(match[1]!)) match[1]!,
  }.difference(texts.values.toSet()).toList()
    ..sort((a, b) => b.length.compareTo(a.length));
}();

/// The list of event logs shows the names that programs use.
const _eventLogs = {'Application', 'System'};

/// Words that only an English text has, not a part of another one: "and" is in
/// "olağandır".
final _englishWord = RegExp(
  r'(?<![\p{L}\d_])(?:the|of|and|is|was|are|with|from|for|this|to|your|you)'
  r'(?![\p{L}\d_])',
  caseSensitive: false,
  unicode: true,
);

final _twoLetters = RegExp('[A-Za-z]{2}');

/// What stands in a report instead of a personal detail.
final _masked = RegExp(r'\[\w+\]');

bool _hasWords(String text) => _twoLetters.hasMatch(_withoutNames(text));

String _withoutNames(String text) =>
    text.replaceAll(_masked, '').replaceAll(_names, '');

typedef _ShownText = ({String page, String text});

/// Fewer texts than this mean that the pages did not open.
const _leastTexts = 400;

/// Seconds of live values System Health gets.
const _healthSeconds = 5;
const double _tallWindow = 4000;

/// Every text on screen or read aloud, with the page it is on. Texts drawn
/// on a chart are not among them.
Future<Set<_ShownText>> _textsOfPages(
  WidgetTester tester,
  String language,
) async {
  final ipc = SampleIpc(DateTime.now())
    ..debugSetStatusForTest(
      const IpcStatus(state: IpcConnectionState.connecting),
    );
  final scm = SampleScm();
  await tester.pumpWidget(
    await tester.runAsync(
          () =>
              sampleApp(ipc, key: UniqueKey(), language: language, scm: scm),
        )
        as Widget,
  );
  await tester.pump();
  // The connecting → connected edge loads every page, as in the app.
  ipc.debugSetStatusForTest(
    const IpcStatus(
      state: IpcConnectionState.connected,
      serviceVersion: kAppVersion,
    ),
  );
  await settle(tester, seconds: 3);

  final found = <_ShownText>{};
  void collect(String page) {
    // Without the pages that are open behind this one.
    for (final element in find.byWidgetPredicate((_) => true).evaluate()) {
      final texts = switch (element.widget) {
        RichText(:final text) => [text.toPlainText(includePlaceholders: false)],
        Tooltip(:final message) => [message],
        Semantics(:final properties) => [
          properties.label,
          properties.value,
          properties.hint,
        ],
        _ => const <String?>[],
      };
      found.addAll([
        for (final text in texts)
          if (text != null && _hasWords(text)) (page: page, text: text),
      ]);
    }
  }

  final texts = lookupPulseLocalizations(Locale(language));
  T controller<T>() =>
      Provider.of<T>(tester.element(find.byType(PulseTopBar)), listen: false);
  Future<void> press(Finder button, String page) async {
    await tester.ensureVisible(button);
    await settle(tester);
    await tester.tap(button);
    await settle(tester, seconds: 1);
    collect(page);
  }

  collect('Timeline, now');
  await press(find.byTooltip(texts.searchEvents), 'Timeline, search');
  await press(find.byTooltip(texts.searchClose), 'Timeline, now');
  await press(find.byTooltip(texts.filters), 'Timeline, filters');
  await press(find.text(texts.filtersAdvanced), 'Timeline, more filters');
  await press(find.text(texts.severityAll), 'Timeline, severities');
  await press(find.text(texts.severityErrors), 'Timeline, errors only');
  await press(find.byTooltip(texts.filtersClear), 'Timeline, all again');
  await press(find.byTooltip(texts.timelineMore), 'Timeline, menu');
  await press(find.text(texts.timelineManageLogs), 'Event logs');
  await press(find.text(texts.logsTurnOnShow), 'Event logs, turned off');
  await press(find.text(texts.logsFavorites), 'Event logs, no favorites');
  await tester.tap(find.byTooltip(texts.windowClose).last);
  await settle(tester);
  controller<MomentController>().goToPreviousProblem();
  await settle(tester, seconds: 1);
  collect('Timeline, a problem');
  await press(find.text(texts.eventTechnical), 'Timeline, technical');
  await press(find.text(texts.eventRaw), 'Timeline, raw');
  controller<MomentController>().backToNow();

  await openPage(tester, texts.pageHistory);
  collect('History');
  await press(find.byType(HistoryDayRow).first, 'History, a day');

  await openPage(tester, texts.pageHealth);
  for (var second = 0; second < _healthSeconds; second++) {
    ipc.emitHealth(second);
    await tester.pump();
  }
  await settle(tester, seconds: 1);
  collect('System Health');
  controller<MomentController>().goToPreviousProblem();
  await settle(tester, seconds: 1);
  collect('System Health, a past moment');
  controller<MomentController>().backToNow();
  await settle(tester);
  // The details are long lists; a tall window builds all of them.
  final size = tester.view.physicalSize;
  tester.view.physicalSize = Size(size.width, _tallWindow);
  for (final kind in HealthPanelKind.values) {
    controller<HealthNavigation>().openPanel(kind);
    await settle(tester, seconds: 1);
    collect('System Health, details of ${kind.name}');
  }
  controller<HealthNavigation>().clearPanel();
  await press(find.text(texts.healthAllApps), 'System Health, all apps');
  await press(find.text('OneDrive.exe').first, 'System Health, a process');
  tester.view.physicalSize = size;
  await settle(tester);

  await openPage(tester, texts.pageInventory);
  collect('Inventory');
  for (final domain in [
    ...InventorySummary.builtIn,
    ...InventorySummary.connected,
    ...InventorySummary.installed,
  ]) {
    await tester.tap(find.text(domain.labelIn(texts)).first);
    await settle(tester);
    collect('Inventory, ${domain.name}');
    final list = find.byType(InventoryTable);
    // A list with one thing has it open already.
    final isOpen = find.text(texts.inventoryCopy).evaluate().isNotEmpty;
    if (list.evaluate().isNotEmpty && !isOpen) {
      final first = tester.widget<InventoryTable>(list).items.first;
      await press(
        find.textContaining(first.name).first,
        'Inventory, details of ${domain.name}',
      );
    }
    await tester.tap(find.text(texts.inventoryBack).first);
    await settle(tester);
  }

  await openPage(tester, texts.pageDiagnostics);
  while (find.text(texts.appsAllDetails).evaluate().isNotEmpty) {
    await press(find.text(texts.appsAllDetails).first, 'Diagnostics');
  }
  await press(find.text(texts.chainDeveloperTools), 'Diagnostics, tools');
  await tester.tapAt(Offset.zero);
  await settle(tester);

  await openPage(tester, texts.pageReports);
  for (final template in ReportTemplate.values) {
    final row = find.descendant(
      of: find.byType(ReportList),
      matching: find.text(template.titleIn(texts)),
    );
    await press(row, 'Reports, ${template.name}');
  }
  await press(find.byType(PulseSwitch).first, 'Reports, with names');

  await openPage(tester, texts.pageAssistant);
  collect('Assistant, no answer');
  await tester.runAsync(controller<AssistantController>().refreshConnection);
  await settle(tester, seconds: 1);
  collect('Assistant, questions');
  await press(find.byTooltip(texts.assistantStepChoose), 'Assistant, models');
  await tester.tapAt(Offset.zero);
  await settle(tester);
  await press(find.text(texts.assistantAskCrashes), 'Assistant, reading');
  await settle(tester, seconds: 2);
  collect('Assistant, an answer');

  await openPage(tester, texts.pageCrashes);
  collect('Crashes');
  await press(find.text(texts.crashShowEvent), 'Crashes, the event');

  final dumps = controller<CrashDumpController>();
  for (final names in [
    for (final name in sampleDumpFiles.keys) [name],
    ['memory.dmp', 'no-suspect.dmp'],
    ['no-suspect.dmp', 'no-stack.dmp'],
    sampleDumpFiles.keys.toList(),
  ]) {
    await dumps.open(names);
    await settle(tester, seconds: 1);
    collect('Crashes, dump files ${names.join(', ')}');
  }
  await press(find.text(texts.dumpShowDrivers), 'Crashes, all drivers');
  dumps.close();

  for (final section in SettingsCategoryId.values) {
    controller<ShellNavigation>().openSettings(section);
    await settle(tester, seconds: 1);
    collect('Settings, ${section.name}');
  }

  ipc.debugSetStatusForTest(
    const IpcStatus(state: IpcConnectionState.disconnected),
  );
  await openPage(tester, texts.pageHistory);
  for (final state in PulseServiceScmState.values) {
    scm.state = state;
    controller<ServiceLifecycleController>().refresh();
    await settle(tester, seconds: 1);
    collect('PulseService is ${state.name}');
  }

  controller<SettingsController>().resetOnboarding();
  await settle(tester, seconds: 1);
  collect('First start');
  while (find.text(texts.actionNext).evaluate().isNotEmpty) {
    await press(find.text(texts.actionNext), 'First start');
  }

  // Tear the app down so its timers stop before the test ends.
  await tester.pumpWidget(const SizedBox.shrink());
  await settle(tester, seconds: 1);
  await tester.runAsync(ipc.close);
  return found;
}

void main() {
  // The smallest window: a longer text that does not fit there ends the test.
  Future<Set<_ShownText>> open(WidgetTester tester, String language) async {
    tester.view.physicalSize = const Size(
      PulseTokens.windowMinWidth,
      PulseTokens.windowMinHeight,
    );
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    mockPlatformChannels();
    await tester.runAsync(loadAppFonts);
    return _textsOfPages(tester, language);
  }

  late final Set<_ShownText> english;

  // The texts come from the widgets, so nothing here needs the tree for screen
  // readers.
  testWidgets('every page opens in English', semanticsEnabled: false, (
    tester,
  ) async {
    english = await open(tester, 'en');
    expect(english, hasLength(greaterThan(_leastTexts)));
  });

  for (final (language, sameWords) in [('tr', null), ('fr', _sameInFrench)]) {
    testWidgets('every text of the pages changes in $language',
        semanticsEnabled: false, (tester) async {
      final forgotten = <String>[];
      for (final shown in await open(tester, language)) {
        final (:page, :text) = shown;
        if (page.startsWith('Event logs') && _eventLogs.contains(text)) continue;
        final words = sameWords == null
            ? _withoutNames(text)
            : _withoutNames(text).replaceAll(sameWords, '');
        final isEnglish = english.contains(shown) && _twoLetters.hasMatch(words);
        if (isEnglish || _englishWord.hasMatch(words)) {
          forgotten.add('$page: $text');
        }
      }
      if (forgotten.isEmpty) return;
      fail(
        'English in the app in another language ($language). If it is a name, '
        'add it to _names above.\n${forgotten.join('\n')}',
      );
    });
  }
}
