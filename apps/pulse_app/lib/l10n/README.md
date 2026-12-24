# App texts

Every text of the app that is translated lives here ([ADR-017](../../../../docs/architecture/decisions/ADR-017-language-support.md)).

| File | Content |
|------|---------|
| `pulse_en.arb` | English texts, each with a note for translators |
| `pulse_tr.arb` | Turkish texts |
| `l10n.dart` | `context.l10n`, small letters by language, folding for search |
| `pulse_localizations*.dart` | Written by `flutter pub get`, not committed |

**Add a text:** add it to `pulse_en.arb` with an `@` entry that says where it appears, and to `pulse_tr.arb`. Run `flutter gen-l10n` and read it with `context.l10n.<key>`.

**Add a language:** copy the texts of `pulse_en.arb` without the `@` entries to `pulse_<code>.arb`, set `@@locale` and translate. The language then appears in *Settings > Look*. Texts it lacks are shown in English.

**Write texts** that explain things simply instead of translating word for word. Keep product names and identifiers, and name Windows features as Windows does in that language. Do not attach endings to a placeholder: `{page} sayfasını aç`, not `{page}'i aç`.

`test/localization_test.dart` finds missing, unused, leftover and empty texts and wrong placeholders. `test/language_setting_test.dart` finds texts that do not fit in the smallest window.

The explanations of events and crashes come from PulseService. Their translations are in [`assets/explanation_texts`](../../assets/explanation_texts), and [`shared/explanation_texts`](../../../../shared/explanation_texts/README.md) says how to change them.

Not here yet: the pages other than Settings, and messages written outside widgets (for example why the history is not recorded, or what an AI program answered).
