# ADR-017: Language support

**Status:** **Proposed** (2026-12-23)

**Date:** 2026-12-23

---

## Context

Pulse explains Windows in human language, but only in English. The maintainer asked for language support. English stays the source text. Turkish is the first translation: this is an assumption, made because the maintainer speaks Turkish and can review it.

Users read three kinds of text:

| Source | Examples | Size today |
|--------|----------|------------|
| App | navigation, settings, Health, reports, tray, notifications | roughly 700 texts or more, literals in the widgets |
| PulseService | titles, explanations and advice in the Timeline and on Crashes | 87 catalog rules with 216 different texts, plus sentences put together in `crash_explainer`, `app_crash_explainer` and `wake_explainer` |
| Windows | original event messages, service and device names | in the language of Windows, not ours |

Constraints:

- Read-only, local, offline, no telemetry (AGENTS.md). No translation service, no language download.
- PulseService runs as LocalService and serves every signed-in user. It has no user language, and two connected users may want different ones.
- App and service can differ in version for a while, so protocol changes stay additive, as in ADR-016.

## Decision

### 1. App texts: Flutter's `gen_l10n`

Texts live in ARB files, `apps/pulse_app/lib/l10n/pulse_en.arb` (the template) and `pulse_tr.arb`. `flutter pub get` and every build generate the class `PulseLocalizations` from them. The translations are compiled into `Pulse.exe`; nothing is loaded at run time and nothing uses the network.

- New dependencies: `flutter_localizations` (Flutter SDK; dates, numbers and the texts of Flutter's own widgets) and `intl` (the version the SDK pins).
- `l10n.yaml` sets `required-resource-attributes: true` (every text has a note for translators) and `preferred-supported-locales: [en]`. Without the last one Flutter falls back to the alphabetically first language, so adding German would show German to a French user.
- Widgets read texts with `context.l10n`. Where no language was set up, as in a test of a single widget, it returns the English texts.
- Generated Dart files are not committed. They would conflict in every pull request, and CI, the packaging scripts and developers all run `flutter pub get` first.
- Code without a `BuildContext` (tray, notifications, reports) uses `lookupPulseLocalizations(locale)`. Controllers keep states and values, not finished sentences, so a text follows the language when it changes.

### 2. Texts written by the service: a text ID with values, next to the English text

The service keeps writing English and adds which text it is:

```proto
message ExplanationText {
  string id = 1;                       // "service_crash.summary"
  repeated ExplanationValue values = 2;
}
message ExplanationValue {
  string name = 1;                     // "service"
  string value = 2;                    // "Windows Update"
}

// TimelineEvent and CrashGroup, additive:
repeated ExplanationText title_texts = ...;
repeated ExplanationText summary_texts = ...;        // one entry per part
repeated ExplanationText recommendation_texts = ...;
```

The app looks each ID up in its language and puts the values in. English shows the service's own text, unchanged.

Rules:

- **An ID names a whole sentence,** or sentences that always stand together. A sentence that only some events have, such as the path of a crash dump, has its own. Values are only data: names, paths, codes. Today "*App* closed unexpectedly after *a memory access error*" is put together from two phrases. Turkish needs another word order and endings, so every such phrase becomes a sentence with its own ID.
- **An ID never changes its meaning.** A text that says something else gets a new ID. An old translation can then never sit on a new statement.
- **A field that Windows wrote has no ID.** The summary of an event without a rule is the first line of its message; it stays as it is.
- **All or nothing per field.** If one part of a title, summary or recommendation has no translation or lacks a value, the whole field stays English. No half-translated paragraphs.
- The service's texts are exported to `shared/explanation_texts/en.json` (ID, English text, names of the values). A service test fails when the file and the catalog differ. An app test checks the translation file, `apps/pulse_app/assets/explanation_texts/tr.json`, against it. The two CI jobs share only that file.
- These texts are looked up by ID at run time, which generated ARB methods cannot do without a hand-written table of several hundred lines. They are therefore a bundled JSON asset, not ARB.

| Pairing | Result |
|---------|--------|
| New app, old service | no IDs: explanations are English, everything else is translated |
| Old app, new service | unknown fields are skipped: English as today |
| New app, newer service | unknown IDs: those fields are English |

Opened `.evtx` files (ADR-014) use the same messages and are translated the same way.

#### Alternatives

| | Service holds every language | App explains events by itself | **ID and values (chosen)** |
|---|---|---|---|
| How | the app names its language in each request | the rules move to Dart | the service names the text, the app words it |
| Changing the language | reload every event and crash | instant | instant |
| Two users, two languages | live events and the crash history cache per language | fine | fine |
| New language | rebuild the service | app only | app only |
| Older service | no translation | works | no translation |
| Cost | translated texts in C++, a language on every connection | the rules exist twice, in C++ and Dart | additive fields, by estimate about 100 bytes per event |

Matching on the English sentence was rejected too: any correction of the English text would silently remove a translation.

### 3. What this means for the Timeline and Crashes

- **Search** looks in the translated and in the English text. A search saved in one language, or an English term from a forum, still finds the event.
- **Filters** compare wire values (`category`, `severity`), which stay English. Only their labels are translated.
- **Hidden event types** are keyed by provider and Event ID, so they work in every language. Their stored title gets its text ID; entries stored before that keep their English title.
- **Bookmarks, pins and saved searches** hold IDs, enum names and what the user typed. Nothing to migrate.

### 4. What is not translated

| Stays | Why |
|-------|-----|
| Original messages, raw XML, provider and channel names | Windows wrote them. Changing them would falsify the evidence |
| Service, device and app names inside an explanation | Windows gives them in its own language |
| Stop codes, exception names, paths, commands | identifiers to look up |
| JSON and CSV exports: field names **and** Pulse's own texts | files for programs and support must not depend on who exported them |
| Settings export | keys and values are data |
| Logs of the app and the service, `technical_summary` | for developers, and searched for in issues |
| Tool results and the system prompt of the Assistant | input for the model, which is told to answer in the language of the question |

**HTML and PDF reports follow the app's language.** People read them, usually the person who made them. Original messages inside stay as Windows wrote them. A language choice in the report dialog can follow if someone needs a report for an English-speaking helper.

Windows features are called what Windows calls them in that language (*Olay Görüntüleyicisi*, *Gestionnaire de périphériques*). `Pulse Diagnostics`, `PulseService`, `Ollama` and similar names stay.

### 5. The setting

*Settings > Look > App language*: *Same as Windows*, then every language by its own name. It is the first setting of the first category, because someone who cannot read the app must find it. It applies at once, is part of the settings export, and is stored as `interface.language` (`system` or a code such as `tr`). An unknown value, for example from a newer version, counts as unset.

**People who never chose get *Same as Windows*.** English was the default until the Timeline and Crashes were translated (step 3), because Turkish menus around English pages must not come without asking. The setting said that some pages were still English until the last one was translated (step 6).

### 6. Dates, numbers, plurals and Turkish letters

- Numbers, percentages and dates that people read are formatted by `intl` in the app's language (`1.234`, `%45`, `1,25`). The 24-hour clock and the unit settings stay in charge. Exports keep ISO dates and a decimal point.
- Plurals use ICU `plural` in ARB, never "add an s" in code.
- Data units are names of the language too: `MB` is `Mo` in French, in every page and report. `numbers.dart` writes them.
- **Letter case.** Dart's `toUpperCase()` and `toLowerCase()` ignore the language: `Işık` would become `işık`. The design has no headings in capitals (ADR-018), and names that move into a sentence use one helper that knows the language and writes `ışık`.
- **Search.** In Turkish `I/ı` and `İ/i` are two letters; in Dart `ı` never matches `i`. Search fields fold `I`, `İ`, `ı` and `i` to one letter on both sides, in every language, so `ISI`, `ısı` and `isi` find the same text.
- **Identifiers** (channel, provider, process and file names) keep `toLowerCase()`. It does not depend on the language, as Windows needs.
- Translations never attach an ending to a value. `{app} uygulaması kapandı` works for every name; `{app}'in` does not.

### 7. Missing and unused texts

A missing translation falls back to English at build time: `gen_l10n` copies the template text into the class (checked with Flutter 3.50.4). It only warns about missing texts, and says nothing about a leftover one. A test in `apps/pulse_app/test` therefore reads the ARB files and fails on:

- a text in a translation that English does not have;
- different placeholders or plural arguments than in English, or an empty text;
- a text that no Dart file uses;
- a text missing in **Turkish** or **French**, which the project maintains itself. A French speaker asked for French and corrects it ([#108](https://github.com/Regncreative/PulseDiagnostics/issues/108)).

For contributed languages a missing text is printed, not failed. A contributor can start with one page, and an English change by someone who does not speak that language does not break the build.

### 8. Privacy

Masking (`features/privacy`) reads names from the raw event fields and masks the finished file, so it works on translated text. One part depends on the language: `ordinary_words.dart` lists words that must not be masked everywhere when an account happens to be called that. The words of every translation are on that list, and letters such as *ş* count as part of a word, both with tests.

### 9. Outside the app

| What | How |
|------|-----|
| Setup | Speaks the language of Windows, English when it does not have that one, and asks nothing. An upgrade does not keep the language of the install before: until 1.6 every install was recorded as English. Texts Inno Setup lacks are in `[CustomMessages]` of `Pulse.iss` |
| Store package | Declares every language of the app, so the Store lists them on Pulse's page |
| Store page | `docs/store/listing.tr.md` and `listing.fr.md`, pasted into Partner Center by hand |
| README | `README.tr.md` with its own pictures, which `test/screenshots` renders in both languages |

`installer_texts_test.dart` and `translated_documents_test.dart` compare the languages, so a new text of Setup or a new section of the README cannot be forgotten in one. Guides, release notes, the changelog and the documents for developers stay English.

## Order of work

Each step is its own small pull request. All of them are done.

1. Infrastructure, the setting, navigation and Settings.
2. Service: IDs and values in the protocol, `en.json`, its test. No visible change.
3. Timeline, Crashes and History in Turkish, with search in both languages. Then *Same as Windows* becomes the default.
4. Tray, notifications, welcome screen and the shared error messages.
5. System Health, Inventory, Diagnostics, event log list.
6. HTML and PDF reports with the word list for masking; answers of the Assistant.
7. Installer (Inno Setup ships `Turkish.isl`), Store package language and listing, README.

French followed for 1.8 (31 December 2026): app, explanations, Setup and the languages of the Store package. The README and the Store page are not in French yet.

## Consequences

- Every new text needs an ARB entry, a Turkish and a French one. Two tests find a text that has none: one reads the code, the other opens every page in all languages.
- Rewording an English explanation of the service touches the catalog and `en.json`, and a new meaning needs a new ID.
- Translated text is often longer. Layouts are checked in every language at the default and the minimum window size.
- Tests that look for English text keep working, because English is the default.

## Limitations and open points

- Right-to-left languages are not covered; layouts use left and right.
- *Same as Windows* works in the Store edition as well. The documentation says that a packaged app gets only the languages its manifest declares. That is not so for the function Flutter asks, `GetThreadPreferredUILanguages`: on a Turkish Windows 11 it answered `tr-TR, tr, en-US` both in a probe package that declared only `en-us` and in one that declared `tr-tr` too (24 December 2026). Not checked with the real Store package.
- Flutter's file dialogs are drawn by Windows and follow Windows, not Pulse.

## References

- [Internationalizing Flutter apps](https://docs.flutter.dev/ui/internationalization), [localized messages are generated into source](https://docs.flutter.dev/release/breaking-changes/flutter-generate-i10n-source)
- [`WidgetsApp.supportedLocales`](https://api.flutter.dev/flutter/widgets/WidgetsApp/supportedLocales.html): matching, and the first entry as fallback
- [User profile languages and app manifest languages](https://learn.microsoft.com/windows/apps/design/globalizing/manage-language-and-region)
- [ADR-003](ADR-003-named-pipe-ipc.md), [ADR-014](ADR-014-open-exported-evtx.md), [05 — IPC](../05-ipc.md), [38 — rules inventory](../38-timeline-intelligence-rules-inventory.md)
