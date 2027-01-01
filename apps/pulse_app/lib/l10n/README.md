# App texts

Every text of the app that is translated lives here ([ADR-017](../../../../docs/architecture/decisions/ADR-017-language-support.md)).

| File | Content |
|------|---------|
| `pulse_en.arb` | English texts, each with a note for translators |
| `pulse_tr.arb`, `pulse_fr.arb` | Turkish and French texts |
| `l10n.dart` | `context.l10n`, small and capital letters by language, folding for search |
| `dates.dart` | dates by language, such as `Wed 16 Dec` and `16 Ara Çar` |
| `hardware_words.dart` | words PulseService sends about hardware, such as `Virtual` |
| `numbers.dart` | numbers, percentages and data units by language, such as `82.5%` and `%82,5`, `MB` and `Mo` |
| `pulse_localizations*.dart` | Written by `flutter pub get`, not committed |

Code without a `BuildContext` gets the texts from its caller, as `MomentSentence` does. `textsFor` gives them where there is no window, as for notifications, and `LocalText` keeps a message whose language is chosen when it is shown. What is for programs and developers passes `englishTexts`: CSV and JSON files, logs, and what the AI model gets.

**Add a text:** add it to `pulse_en.arb` with an `@` entry that says where it appears, and to every translation. Run `flutter gen-l10n` and read it with `context.l10n.<key>`.

**Add a language:** copy the texts of `pulse_en.arb` without the `@` entries to `pulse_<code>.arb`, set `@@locale` and translate. The language then appears in *Settings > Look*. Texts it lacks are shown in English, unless it is one of `_completeLanguages` in the tests. Add the words its accounts and computers are often called to `ordinary_words.dart`.

**Write texts** that explain things simply instead of translating word for word. Keep product names and identifiers, and name Windows features as Windows does in that language. Do not attach endings to a placeholder: `{page} sayfasını aç`, not `{page}'i aç`. In French, avoid *de* and *le* before one, which some names would change: `Port pour {program}`.

French has a no-break space before `: ; ? ! %` and inside `« »`, and writes 0 and 1 in the singular: use `one{{count} fichier}`, never a written `1`.

## Checks

CI runs them with every change, so a text cannot be forgotten in one language:

| Test | Finds |
|------|-------|
| `localization_test.dart` | missing, unused, leftover and empty texts, wrong placeholders |
| `untranslated_texts_test.dart` | English written into the code instead of here, with file and line |
| `untranslated_screens_test.dart` | texts that do not change when the pages are opened in another language, wherever they come from |
| `turkish_sentences_test.dart`, `french_sentences_test.dart` | dates, numbers and whole sentences that are wrong in that language |
| `language_setting_test.dart` | texts that do not fit in the smallest window |

A text nobody reads in the app, such as one for the log, gets a comment behind it or on the line above: `// Not translated: for the log`. Files with only such texts are listed in `untranslated_texts_test.dart`, each with the reason. A new page is opened in `untranslated_screens_test.dart` too.

The explanations of events and crashes come from PulseService. Their translations are in [`assets/explanation_texts`](../../assets/explanation_texts), and [`shared/explanation_texts`](../../../../shared/explanation_texts/README.md) says how to change them.

Outside the app: [Setup](../../../../tools/installer/README.md), [README.tr.md](../../../../README.tr.md) and the Store page in [Turkish](../../../../docs/store/listing.tr.md) and [French](../../../../docs/store/listing.fr.md). A new language also goes into `languages` of `msix_config` in `pubspec.yaml`. `installer_texts_test.dart` and `translated_documents_test.dart` check them.
