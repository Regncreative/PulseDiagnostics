# Microsoft Store listing

The text of the [Store page](https://apps.microsoft.com/detail/9PNDTLNTJ82T), to paste into Partner Center (*Store listings > English (United States)*). Change it here first, so that a pull request shows what changes.

**Applies from:** 1.7.0, the release that contains the metric history ([ADR-018](../architecture/decisions/ADR-018-time-bar-and-metric-history.md)). Until the Store offers it, the page keeps its older text: it must not promise what the app does not do yet.

**Before the submission**

1. The [privacy policy](https://pulsediagnostics.regncreative.com/privacy) already has its section *History on this PC*.
2. *What's new in this version* comes from `docs/releases/v<version>.md`, in plain words.
3. The pictures are rendered with made-up data, never from a real PC, in English, Turkish and French:

   ```powershell
   # From apps/pulse_app: the nine pages in 2880 x 1800
   $env:PULSE_STORE_SCREENS = "C:\pulse-store"
   flutter test test/screenshots/readme_screenshots.dart
   # From the repository root: icon, poster, box art and background picture
   python tools/branding/make_store_art.py C:\pulse-store
   ```

   The Store prefers an uploaded icon over the one in the package, so a new logo has to be uploaded there too.

## Short description

> See what Windows is really doing, and what was going on when a problem happened. Read-only, and everything stays on your PC.

## Description

```text
Pulse Diagnostics shows what Windows is doing, in words you can read. When an app crashes or the PC slows down, Pulse shows what Windows reported and which apps were using the PC at that moment.

• Timeline: the events of Windows in plain language, next to a chart of what the PC was doing
• System Health: processor, memory, disk, network and graphics card, and the apps that use the most
• History: the last seven days, one row each
• Crashes: which app crashed, why, how often, and what you can do
• Inventory: the hardware, drivers, services and apps of this PC
• Reports: PDF, web page, CSV or JSON, with personal details hidden
• Assistant (optional): ask about this PC with an AI that runs on it, through Ollama or LM Studio

READ-ONLY
Pulse only observes. It changes nothing in Windows, ends no programs and cleans nothing.

WHAT PULSE KEEPS ON YOUR PC
So that it can show what was going on when a problem happened, Pulse records once a minute how busy the PC is and which apps use the most, also while its window is closed. It keeps the last 7 days on this PC and never sends them anywhere. Window titles, files, websites and anything you type are never recorded. Other users of the PC do not see the names of your apps. You can turn the history off and delete it in Settings, under Privacy and history. Please delete it there before you uninstall Pulse: the Store does not remove it.

NO ACCOUNT, NO CLOUD, NO TELEMETRY
Pulse is free and open source.
```

## Product features

One line each in Partner Center:

- Events of Windows in plain language
- What the PC was doing when a problem happened
- Seven days of history, kept on your PC only
- Processor, memory, disk, network and graphics card at a glance
- Crashes with their cause and what you can do
- Hardware, drivers, services and apps in one place
- Reports as PDF, web page, CSV or JSON
- Works with an AI on your own PC, if you want one
