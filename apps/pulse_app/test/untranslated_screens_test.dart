// Opens the translated pages with sample data in English and in Turkish and
// finds texts that did not change, wherever they come from (ADR-017).
// untranslated_texts_test.dart checks the code itself.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:pulse/application/shell_navigation.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/presentation/components/pulse_top_bar.dart';
import 'package:pulse/presentation/settings/settings_category.dart';
import 'package:pulse_protocol/pulse_constants.dart';

import 'screenshots/sample_app.dart';
import 'support/app_fonts.dart';

/// Names, units, and words that Turkish writes like English.
final _names = RegExp(
  r'\b(?:Pulse Diagnostics|Windows|English|Türkçe|MiB|Disk|Normal)\b',
);

/// Texts of the pages below that come from parts of the app that are still
/// English. Whoever translates one takes it out of here.
const _notTranslatedYet = {
  'Ollama answers and has 1 model.',
  'Beklediğiniz olayları gizlemek için birini zaman çizelgesinde açıp “Hide '
      'events like this” seçeneğine tıklayın. Raporlarda kalırlar.',
};

/// Words that only an English text has.
final _englishWord = RegExp(
  r'\b(?:the|of|and|is|was|are|with|from|for|this|to|your|you)\b',
  caseSensitive: false,
);

bool _hasWords(String text) =>
    RegExp('[A-Za-z]{2}').hasMatch(text.replaceAll(_names, ''));

typedef _ShownText = ({String page, String text});

/// Fewer texts than this mean that the pages did not open.
const _leastTexts = 100;

/// Every text on screen or read aloud, with the page it is on.
Future<Set<_ShownText>> _textsOfPages(
  WidgetTester tester,
  String language,
) async {
  final ipc = SampleIpc(DateTime.now())
    ..debugSetStatusForTest(
      const IpcStatus(state: IpcConnectionState.connecting),
    );
  await tester.pumpWidget(
    await tester.runAsync(
          () => sampleApp(ipc, key: UniqueKey(), language: language),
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

  final navigation = Provider.of<ShellNavigation>(
    tester.element(find.byType(PulseTopBar)),
    listen: false,
  );
  for (final section in SettingsCategoryId.values) {
    navigation.openSettings(section);
    await settle(tester, seconds: 1);
    collect('Settings, ${section.name}');
  }

  // Tear the app down so its timers stop before the test ends.
  await tester.pumpWidget(const SizedBox.shrink());
  await settle(tester, seconds: 1);
  await tester.runAsync(ipc.close);
  return found;
}

void main() {
  testWidgets('every text of the translated pages changes', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    mockPlatformChannels();
    await tester.runAsync(loadAppFonts);

    final english = await _textsOfPages(tester, 'en');
    final turkish = await _textsOfPages(tester, 'tr');
    expect(english, hasLength(greaterThan(_leastTexts)));

    final untranslated = [
      for (final shown in turkish)
        if (english.contains(shown) || _englishWord.hasMatch(shown.text)) shown,
    ];
    expect(
      _notTranslatedYet.difference({for (final s in untranslated) s.text}),
      isEmpty,
      reason: 'These are translated now: take them out of _notTranslatedYet.',
    );
    final forgotten = [
      for (final (:page, :text) in untranslated)
        if (!_notTranslatedYet.contains(text)) '$page: $text',
    ];
    if (forgotten.isEmpty) return;
    fail(
      'English in the Turkish app. If it is a name, add it to _names above.\n'
      '${forgotten.join('\n')}',
    );
  });
}
