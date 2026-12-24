# App texts

Every text of the app that is translated lives here ([ADR-017](../../../../docs/architecture/decisions/ADR-017-language-support.md)).

| File | Content |
|------|---------|
| `pulse_en.arb` | English texts, each with a note for translators |
| `pulse_tr.arb` | Turkish texts |
| `l10n.dart` | `context.l10n`, small and capital letters by language, folding for search |
| `dates.dart` | dates by language, such as `Wed 16 Dec` and `16 Ara Çar` |
| `hardware_words.dart` | words PulseService sends about hardware, such as `Virtual` |
| `numbers.dart` | numbers and percentages by language, such as `82.5%` and `%82,5` |
| `pulse_localizations*.dart` | Written by `flutter pub get`, not committed |

Code without a `BuildContext` gets the texts from its caller, as `MomentSentence` does. `textsFor` gives them where there is no window, as for notifications, and `LocalText` keeps a message whose language is chosen when it is shown. Where a page is still English it passes `englishTexts`, and so do exports and logs.

**Add a text:** add it to `pulse_en.arb` with an `@` entry that says where it appears, and to `pulse_tr.arb`. Run `flutter gen-l10n` and read it with `context.l10n.<key>`.

**Add a language:** copy the texts of `pulse_en.arb` without the `@` entries to `pulse_<code>.arb`, set `@@locale` and translate. The language then appears in *Settings > Look*. Texts it lacks are shown in English.

**Write texts** that explain things simply instead of translating word for word. Keep product names and identifiers, and name Windows features as Windows does in that language. Do not attach endings to a placeholder: `{page} sayfasını aç`, not `{page}'i aç`.

## Checks

CI runs them with every change, so a text cannot be forgotten in one language:

| Test | Finds |
|------|-------|
| `localization_test.dart` | missing, unused, leftover and empty texts, wrong placeholders |
| `untranslated_texts_test.dart` | English written into the code instead of here, with file and line |
| `untranslated_screens_test.dart` | texts that do not change when the translated pages are opened in Turkish, wherever they come from |
| `language_setting_test.dart` | texts that do not fit in the smallest window |

A text nobody reads in the app, such as one for the log, gets a comment behind it or on the line above: `// Not translated: for the log`. Pages that are still English are listed in `untranslated_texts_test.dart`. The list only gets shorter: whoever translates a page takes it out and adds the page to `untranslated_screens_test.dart`.

The explanations of events and crashes come from PulseService. Their translations are in [`assets/explanation_texts`](../../assets/explanation_texts), and [`shared/explanation_texts`](../../../../shared/explanation_texts/README.md) says how to change them.

Not here yet: the pages other than Settings, and messages written outside widgets (for example why the history is not recorded, or what an AI program answered).
