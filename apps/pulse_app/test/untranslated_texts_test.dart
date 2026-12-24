// Finds texts that are written into the code instead of lib/l10n, so that no
// page is forgotten in a language (ADR-017). untranslated_screens_test.dart
// looks at the pages themselves.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/written_texts.dart';

/// Names that are the same in every language.
const _names = {
  'Cascadia Mono',
  'Consolas',
  'Ctrl+${WrittenText.insertedValue}',
  'Esc',
  'Geist',
  'LM Studio',
  'Ollama',
  'Pulse',
  'Pulse Diagnostics',
  'Segoe UI',
  'Segoe UI Variable Text',
  'Windows',
};

/// Files and folders whose texts nobody reads in the app, and why.
const _notShown = {
  'assistant/assistant_system_prompt.dart': 'for the AI model',
  'assistant/assistant_tools.dart': 'for the AI model',
  'assistant/diagnostic_tool_allowlist.dart': 'for the AI model',
  'assistant/ipc_assistant_tool_layer.dart': 'for the AI model',
  'features/privacy/event_account_names.dart': 'names Windows writes',
  'features/privacy/personal_data_redactor.dart': 'names Windows writes',
  'features/timeline/mock_timeline_events.dart': 'only for development',
  'features/timeline/timeline_export.dart': 'exports are English',
  'features/timeline/timeline_incident_engine.dart':
      'for exports; pages use timeline_incident_texts.dart',
  'logging/': 'the log stays English',
};

/// Files and folders that are still in English. Whoever translates one takes
/// it out of here; a new page never goes in.
const _notTranslatedYet = {
  // Timeline, Crashes and History
  'application/timeline_window_controller.dart',
  'features/crashes/crash_display.dart',
  'features/crashes/crash_history_summary.dart',
  'features/crashes/widgets/crash_explanation.dart',
  'features/crashes/widgets/crash_lanes.dart',
  'features/crashes/widgets/crash_overview.dart',
  'features/history/history_week.dart',
  'features/history/moment_sentence.dart',
  'features/history/recorded_apps.dart',
  'features/history/widgets/history_chart.dart',
  'features/history/widgets/moment_apps.dart',
  'features/history/widgets/moment_bar.dart',
  'features/history/widgets/moment_rows.dart',
  'features/history/widgets/resource_chips.dart',
  'features/timeline/timeline_activity.dart',
  'features/timeline/timeline_display.dart',
  'features/timeline/timeline_empty_copy.dart',
  'features/timeline/widgets/metadata_table.dart',
  'features/timeline/widgets/timeline_event_details.dart',
  'features/timeline/widgets/timeline_event_row.dart',
  'features/timeline/widgets/timeline_missed_range_row.dart',
  'presentation/crashes/crashes_page.dart',
  'presentation/history/history_day_row.dart',
  'presentation/history/history_notice.dart',
  'presentation/history/history_page.dart',
  'presentation/timeline/timeline_date_range_dialog.dart',
  'presentation/timeline/timeline_event_list.dart',
  'presentation/timeline/timeline_moment_header.dart',
  'presentation/timeline/timeline_page.dart',
  'presentation/timeline/timeline_toolbar.dart',
  // Tray, notifications, welcome screen and error messages
  'application/alert_state_engine.dart',
  'application/background_mode_controller.dart',
  'application/channels_controller.dart',
  'application/crash_history_controller.dart',
  'application/metric_recording_controller.dart',
  'application/service_lifecycle_controller.dart',
  'application/settings_controller.dart',
  'ipc/pulse_ipc_client.dart',
  'platform/evtx_file_reader.dart',
  'platform/export_writer.dart',
  'platform/github_release_client.dart',
  'platform/process_details_reader.dart',
  'platform/pulse_service_launcher.dart',
  'platform/pulse_service_scm.dart',
  'presentation/components/pulse_side_panel.dart',
  'presentation/components/service_lifecycle_controls.dart',
  'presentation/onboarding/welcome_page.dart',
  'presentation/utils/pulse_user_errors.dart',
  // System Health, Inventory, Diagnostics and the list of event logs
  'application/diagnostics_controller.dart',
  'application/inventory_controller.dart',
  'features/channels/channel_display.dart',
  'features/diagnostics/pulse_condition.dart',
  'features/diagnostics/widgets/developer_tools_button.dart',
  'features/diagnostics/widgets/pulse_chain.dart',
  'features/inventory/device_words.dart',
  'features/inventory/inventory_facts.dart',
  'features/inventory/inventory_items.dart',
  'features/inventory/inventory_summary.dart',
  'features/inventory/inventory_words.dart',
  'features/inventory/widgets/inventory_overview.dart',
  'features/inventory/widgets/inventory_table.dart',
  'presentation/diagnostics/diagnostics_page.dart',
  'presentation/health/health_sentence.dart',
  'presentation/health/health_view_models.dart',
  'presentation/health/resource_usage.dart',
  'presentation/health/system_health_page.dart',
  'presentation/health/widgets/all_apps_table.dart',
  'presentation/health/widgets/health_details_panel.dart',
  'presentation/health/widgets/live_rows.dart',
  'presentation/health/widgets/process_inventory/memory_app_detail_panel.dart',
  'presentation/health/widgets/process_inventory/process_detail_panel.dart',
  'presentation/health/widgets/process_inventory/process_display_name.dart',
  'presentation/health/widgets/process_inventory/process_inventory_list.dart',
  'presentation/health/widgets/process_inventory/process_inventory_store.dart',
  'presentation/health/widgets/process_inventory/selected_process_details.dart',
  'presentation/health/widgets/resource_chart.dart',
  'presentation/health/widgets/resource_rows.dart',
  'presentation/inventory/inventory_page.dart',
  'presentation/shell/app_shell.dart',
  'presentation/timeline/manage_channels_dialog.dart',
  'presentation/utils/pulse_formatters.dart',
  // Reports and Assistant
  'application/assistant_controller.dart',
  'application/reports_controller.dart',
  'assistant/assistant_models.dart',
  'assistant/assistant_orchestrator.dart',
  'assistant/local_ai_provider.dart',
  'assistant/local_ai_types.dart',
  'assistant/providers/lm_studio_provider.dart',
  'assistant/providers/ollama_provider.dart',
  'features/assistant/evidence_facts.dart',
  'features/assistant/follow_up_questions.dart',
  'features/reports/report_contents.dart',
  'features/reports/report_data.dart',
  'features/reports/report_html.dart',
  'features/reports/report_models.dart',
  'features/reports/report_pdf.dart',
  'presentation/assistant/assistant_page.dart',
  'presentation/assistant/widgets/assistant_conversation.dart',
  'presentation/assistant/widgets/assistant_question_bar.dart',
  'presentation/assistant/widgets/assistant_setup.dart',
  'presentation/assistant/widgets/assistant_start.dart',
  'presentation/reports/reports_page.dart',
  'presentation/reports/widgets/report_list.dart',
  'presentation/reports/widgets/report_paper.dart',
  'presentation/reports/widgets/report_save_bar.dart',
};

String _pathOf(File file) =>
    file.path.replaceAll(r'\', '/').replaceFirst('lib/', '');

bool _isIn(Iterable<String> places, String path) => places.any(
  (place) =>
      path == place ||
      path.startsWith('$place/') ||
      (place.endsWith('/') && path.startsWith(place)),
);

void main() {
  final texts = {
    for (final file in Directory('lib').listSync(recursive: true))
      if (file is File &&
          file.path.endsWith('.dart') &&
          !_pathOf(file).startsWith('l10n/pulse_localizations'))
        _pathOf(file): [
          for (final text in writtenTexts(file.readAsStringSync()))
            if (!_names.contains(text.text)) text,
        ],
  };

  test('translated files have no texts in the code', () {
    final found = [
      for (final MapEntry(key: path, value: texts) in texts.entries)
        if (!_isIn(_notShown.keys, path) && !_isIn(_notTranslatedYet, path))
          for (final text in texts) 'lib/$path:$text',
    ];
    if (found.isEmpty) return;
    fail(
      'Put a text people read into lib/l10n/pulse_en.arb and pulse_tr.arb and '
      'use context.l10n (lib/l10n/README.md). Behind any other text write: '
      '// Not translated: and why.\n${found.join('\n')}',
    );
  });

  test('the lists only name files with texts', () {
    final finished = [
      for (final place in [..._notTranslatedYet, ..._notShown.keys])
        if (!texts.entries.any(
          (e) => _isIn([place], e.key) && e.value.isNotEmpty,
        ))
          place,
    ];
    expect(finished, isEmpty, reason: 'Take them out of the list above.');
  });

  group('writtenTexts', () {
    List<String> found(String code) => [
      for (final text in writtenTexts(code)) text.text,
    ];

    test('finds texts, also with values and over several lines', () {
      expect(found("Text('Refresh')"), ['Refresh']);
      expect(found("Text('no crashes')"), ['no crashes']);
      expect(found('Text("It\'s \$count of \${a.b(\'x\')} days")'), [
        "It's … of … days",
      ]);
      expect(found("f('One sentence '\n  'in two lines.')"), [
        'One sentence in two lines.',
      ]);
      expect(found(r"'${n == 1 ? 'One day' : 'Many days'}'"), [
        'One day',
        'Many days',
      ]);
      expect(found("TextSpan(text: ' times')"), [' times']);
    });

    test('tells the line', () {
      expect(writtenTexts("a;\n\nText('Refresh')").single.line, 3);
    });

    test('leaves out names, keys and paths', () {
      expect(found("import 'a b.dart';"), isEmpty);
      expect(found("f('id', 'app/log.txt', '0x%', 'GET')"), isEmpty);
      expect(found("{'Title': 1}"), isEmpty);
      expect(found("ValueKey('Some key')"), isEmpty);
      expect(found("RegExp(r'^Bad state')"), isEmpty);
    });

    test('leaves out what is logged, thrown for developers or compared', () {
      expect(found("logger.info('Shell', 'Page \$name opened')"), isEmpty);
      expect(found("throw StateError('No page')"), isEmpty);
      expect(found("if (name == 'Some name') {}"), isEmpty);
      expect(found("message.contains('Access denied')"), isEmpty);
      expect(found("// It's a 'Nice comment'\n/* 'And one more' */"), isEmpty);
    });

    test('leaves out what a comment exempts, and nothing after it', () {
      expect(found("a('One text'); // Not translated: a name"), isEmpty);
      expect(found("a('One text'); // Not translated:"), ['One text']);
      expect(
        found("""
[
  // Not translated: names
  f('One text', g('Two texts'), ['Three texts']),
  'Four texts',
]"""),
        ['Four texts'],
      );
      expect(
        found("""
class A {
  // Not translated: for the log
  String a() { return 'One text'; }
  String b() { return 'Two texts'; }
}"""),
        ['Two texts'],
      );
    });
  });
}
