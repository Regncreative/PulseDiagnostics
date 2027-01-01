// Explanations of events and crashes in the app's language (ADR-017): the
// files in assets/explanation_texts against the texts PulseService has, and
// what the app does with them.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/timeline_library_controller.dart';
import 'package:pulse/features/crashes/widgets/crash_explanation.dart';
import 'package:pulse/features/explanations/explanation_translations.dart';
import 'package:pulse/features/timeline/hidden_event_types.dart';
import 'package:pulse/features/timeline/timeline_incident_engine.dart';
import 'package:pulse/features/timeline/timeline_incident_texts.dart';
import 'package:pulse/features/timeline/timeline_query.dart';
import 'package:pulse/features/timeline/widgets/timeline_event_details.dart';
import 'package:pulse/features/timeline/widgets/timeline_event_row.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse_protocol/pulse_wire.dart';

const _folder = 'assets/explanation_texts';

/// Written by the service's own test, so it is what PulseService sends.
const _serviceTexts = '../../shared/explanation_texts/en.json';

/// Languages that must be complete. Another language may lag behind: its
/// missing texts are printed and shown in English.
const _completeLanguages = {'tr', 'fr'};

Map<String, dynamic> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

Set<String> _placeholders(String text) => {
  for (final match in RegExp(r'\{(\w+)\}').allMatches(text)) match.group(1)!,
};

final _turkish = ExplanationTranslations.fromJson(
  File('$_folder/tr.json').readAsStringSync(),
);
final _turkishApp = lookupPulseLocalizations(const Locale('tr'));

ExplanationText _text(String id, [Map<String, String>? values]) =>
    ExplanationText(id: id, values: values);

/// As the service sends it, with a Windows name that is in Turkish already.
TimelineEvent _serviceCrash() => TimelineEvent(
  eventId: 'System|1|7034',
  timestampUnixMs: 1700000000000,
  severity: Severity.error,
  channel: 'System',
  providerName: 'Service Control Manager',
  winEventId: 7034,
  title: 'Yazdırma Biriktiricisi Service Crashed',
  summary: 'The Yazdırma Biriktiricisi service stopped unexpectedly.',
  recommendation:
      'If it keeps happening, update or reinstall the program the service '
      'belongs to.',
  actionRequired: true,
  category: 'Service',
  titleTexts: [
    _text('service_crash.title', {'service': 'Yazdırma Biriktiricisi'}),
  ],
  summaryTexts: [
    _text('service_crash.summary', {'service': 'Yazdırma Biriktiricisi'}),
  ],
  recommendationTexts: [_text('service_crash.recommendation')],
);

CrashGroup _appCrash() => CrashGroup(
  kind: CrashKind.appCrash,
  key: 'app|game.exe|game.exe|0xC0000005',
  subject: 'Game.exe',
  title: 'Game Crashed',
  summary:
      'Game closed unexpectedly after a memory access error. The error '
      "happened in the app's own program file.",
  recommendation: 'Update the app.',
  count: 1,
  firstUnixMs: 1700000000000,
  lastUnixMs: 1700000000000,
  occurrenceUnixMs: [1700000000000],
  titleTexts: [
    _text('app_crash.title', {'app': 'Game'}),
  ],
  summaryTexts: [
    _text('app_crash.after.memory_access', {'app': 'Game'}),
    _text('app_crash.file.own_program'),
  ],
  recommendationTexts: [_text('app_crash.recommendation.program_error')],
);

class _DamagedFiles extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(utf8.encode('{damaged'));
}

Widget _app(Widget child, {required String language}) => ChangeNotifierProvider(
  create: (_) => TimelineLibraryController(logger: AppLogger()),
  child: MaterialApp(
    theme: PulseTheme.dark(),
    locale: Locale(language),
    supportedLocales: PulseLocalizations.supportedLocales,
    localizationsDelegates: const [
      ...PulseLocalizations.localizationsDelegates,
      ExplanationTranslationsDelegate(),
    ],
    home: Scaffold(body: child),
  ),
);

void main() {
  final english = _json(_serviceTexts);

  group('translation files', () {
    final files = {
      for (final file in Directory(_folder).listSync())
        file.uri.pathSegments.last.replaceAll('.json', ''): _json(file.path),
    };

    test('every file is a language the app knows', () {
      expect(files.keys.toSet(), ExplanationTranslations.languages);
      expect(
        PulseLocalizations.supportedLocales.map((l) => l.languageCode),
        containsAll(files.keys),
      );
    });

    test('no text is missing in a complete language', () {
      for (final MapEntry(key: language, value: texts) in files.entries) {
        final missing = english.keys.where((id) => !texts.containsKey(id));
        if (_completeLanguages.contains(language)) {
          expect(missing, isEmpty, reason: 'missing in $language.json');
        } else if (missing.isNotEmpty) {
          // ignore: avoid_print
          print('$language: ${missing.length} explanations not translated yet');
        }
      }
    });

    test('translations have no leftover or empty texts', () {
      for (final MapEntry(key: language, value: texts) in files.entries) {
        expect(
          texts.keys.where((id) => !english.containsKey(id)),
          isEmpty,
          reason: '$language.json has texts the service no longer sends',
        );
        expect(
          texts.entries.where((e) => (e.value as String).trim().isEmpty),
          isEmpty,
        );
      }
    });

    test('translations use the values the service sends', () {
      for (final MapEntry(key: language, value: texts) in files.entries) {
        for (final MapEntry(key: id, value: text) in texts.entries) {
          final values = ((english[id] as Map)['values'] as List)
              .cast<String>();
          expect(
            _placeholders(text as String),
            values.toSet(),
            reason: '$id in $language.json',
          );
        }
      }
    });

    test('no ending is attached to a value', () {
      // "{app}'in" would be wrong for most names.
      for (final MapEntry(key: language, value: texts) in files.entries) {
        for (final MapEntry(key: id, value: text) in texts.entries) {
          expect(
            text as String,
            isNot(matches(RegExp(r"\}['’\p{L}]", unicode: true))),
            reason: '$id in $language.json',
          );
        }
      }
    });
  });

  group('translate', () {
    const texts = ExplanationTranslations({
      'one': '{app} çöktü.',
      'two': 'Dosya: {file}.',
      'both': '{app}, {file}',
    });

    test('puts the parts and their values together', () {
      expect(
        texts.translate('Game crashed. File: a.dll.', [
          _text('one', {'app': 'Game'}),
          _text('two', {'file': 'a.dll'}),
        ]),
        'Game çöktü. Dosya: a.dll.',
      );
    });

    test('stays English as a whole when one part cannot be translated', () {
      const original = 'Game crashed. Something new.';
      final known = _text('one', {'app': 'Game'});
      for (final parts in [
        <ExplanationText>[], // written by Windows, or an older service
        [known, _text('from_a_newer_service')],
        [known, _text('two')], // the value is missing
      ]) {
        expect(texts.translate(original, parts), original);
      }
    });

    test('a value with braces is shown as it is', () {
      expect(
        texts.translate('', [
          _text('both', {'app': '{file}', 'file': r'C:\{app}\a.exe'}),
        ]),
        r'{file}, C:\{app}\a.exe',
      );
    });

    test('English shows what the service wrote', () {
      expect(
        ExplanationTranslations.english.eventTitle(_serviceCrash()),
        'Yazdırma Biriktiricisi Service Crashed',
      );
    });
  });

  group('files at run time', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    test('Turkish is read from the app, English needs no file', () async {
      const delegate = ExplanationTranslationsDelegate();
      final turkish = await delegate.load(const Locale('tr'));
      expect(
        turkish.eventTitle(_serviceCrash()),
        'Hizmet çöktü: Yazdırma Biriktiricisi',
      );
      expect(
        await delegate.load(const Locale('en')),
        same(ExplanationTranslations.english),
      );
    });

    test(
      'a damaged file leaves explanations in English and is logged',
      () async {
        final messages = <String>[];
        final texts = await ExplanationTranslationsDelegate(
          onError: messages.add,
          bundle: _DamagedFiles(),
        ).load(const Locale('tr'));
        expect(texts, same(ExplanationTranslations.english));
        expect(messages.single, contains('assets/explanation_texts/tr.json'));
      },
    );
  });

  group('search', () {
    bool finds(String query, {ExplanationTranslations? explanations}) =>
        TimelineQuery(
          searchQuery: query,
        ).matches(_serviceCrash(), explanations: explanations ?? _turkish);

    test('finds the translated and the English text', () {
      expect(finds('hizmet çöktü'), isTrue);
      expect(finds('beklenmedik şekilde'), isTrue);
      expect(finds('stopped unexpectedly'), isTrue);
      expect(finds('Service Control Manager'), isTrue);
      expect(finds('mavi ekran'), isFalse);
    });

    test('ignores letter case, also of the Turkish i', () {
      for (final query in ['YAZDIRMA', 'yazdirma', 'BİRİKTİRİCİSİ', 'HİZMET']) {
        expect(finds(query), isTrue, reason: query);
      }
    });

    test('in English, Turkish words are only found in names', () {
      const english = ExplanationTranslations.english;
      expect(finds('hizmet', explanations: english), isFalse);
      expect(finds('yazdırma', explanations: english), isTrue);
    });
  });

  group('hidden event types', () {
    HiddenEventType stored(Map<String, dynamic> json) =>
        HiddenEventType.fromJson(
          jsonDecode(jsonEncode(json)) as Map<String, dynamic>,
        )!;

    test('keep what their title was made from', () {
      final type = stored(
        HiddenEventType(
          provider: 'Acme',
          eventId: 5,
          title: 'Acme · Event 5',
          hiddenAtUnixMs: 1,
          titleTexts: [
            _text('unknown_event.title', {'provider': 'Acme', 'event_id': '5'}),
          ],
        ).toJson(),
      );
      expect(type.nameIn(_turkishApp, _turkish), 'Acme · Olay 5');
      expect(
        type.nameIn(englishTexts, ExplanationTranslations.english),
        'Acme · Event 5',
      );
    });

    test('crashes are named for the whole type', () {
      final type = HiddenEventType(
        provider: 'Application Error',
        eventId: 1000,
        title: 'App crashes',
        hiddenAtUnixMs: 1,
      );
      expect(type.nameIn(_turkishApp, _turkish), 'Uygulama çökmeleri');
      expect(
        type.nameIn(englishTexts, ExplanationTranslations.english),
        'App crashes',
      );
    });

    test('hidden by an older version, they keep their English title', () {
      final old = {'provider': 'disk', 'event_id': 7, 'title': 'Bad Block'};
      expect(stored(old).nameIn(_turkishApp, _turkish), 'Bad Block');
      expect(
        stored({...old, 'title': ''}).nameIn(_turkishApp, _turkish),
        'disk 7',
      );
      expect(stored({...old, 'title_texts': 'damaged'}).titleTexts, isEmpty);
    });
  });

  test('every rule for related events has its texts in the app', () {
    for (final rule in TimelineIncidentEngine.documentedRules) {
      expect(incidentTexts(englishTexts, rule.id), (
        title: rule.title,
        cause: rule.possibleCause,
        nextStep: rule.nextStep,
      ));
      expect(
        incidentTexts(_turkishApp, rule.id).title,
        isNot(rule.title),
        reason: rule.id,
      );
    }
  });

  group('on screen', () {
    testWidgets('Timeline explains an event in Turkish', (tester) async {
      await tester.pumpWidget(
        _app(
          TimelineEventRow(
            event: _serviceCrash(),
            onPressed: () {},
            details: TimelineEventDetails(event: _serviceCrash()),
          ),
          language: 'tr',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hizmet çöktü: Yazdırma Biriktiricisi'), findsOneWidget);
      expect(
        find.text(
          'Yazdırma Biriktiricisi adlı hizmet beklenmedik şekilde durdu.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Crashes explain a crash in the language on screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Widget page(String language) => _app(
        CrashExplanation(
          group: _appCrash(),
          pickedUnixMs: _appCrash().lastUnixMs,
          momentNote: '',
          onGoToMoment: null,
          onCopy: () {},
          onOpenEvent: null,
        ),
        language: language,
      );

      await tester.pumpWidget(page('tr'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Game uygulaması, bir bellek erişim hatasının ardından beklenmedik '
          'şekilde kapandı. Hata, uygulamanın kendi program dosyasında oluştu.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('geliştiricisine bildirin'), findsOneWidget);

      await tester.pumpWidget(page('en'));
      await tester.pumpAndSettle();
      expect(find.text('Update the app.'), findsOneWidget);
    });
  });
}
