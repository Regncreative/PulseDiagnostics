# 49 — Settings

| Field | Value |
|-------|-------|
| Status | In development (branch `feat/time-bar-interface`) |
| Decision | [ADR-018](decisions/ADR-018-time-bar-and-metric-history.md) |
| Code | `lib/presentation/settings/`, `lib/application/settings_controller.dart` |

Seven parts, each with the same layout: what is set now as one sentence, the names of all parts, then the settings. A change applies at once; there is no Save button.

## Architecture

```text
SettingsPage → one of sections/*.dart → SettingsFrame     sentence, choices, content
                      ↓                    SettingRow      name, what it does, control
              SettingsController → SharedPreferences       this user
              MetricRecordingController → PulseService      recorded history, everyone on the PC
              LocalAiTokenStore → Windows Credential Manager
```

## Responsibilities

| Part | Holds |
|------|-------|
| `LookSettings` | Theme, color, text size, density, movement, units; a made-up moment of the Timeline shows a change before the page is left |
| `StartSettings` | Staying beside the clock, starting with Windows, alerts and what they are about |
| `TimelineSettings` | How many events, new ones as they happen, events the user hid |
| `PrivacySettings` | Everything Pulse keeps and for how long, and the few things that could go out |
| `AssistantSettings` | Port of Ollama; port and key of LM Studio or another OpenAI-compatible server |
| `UpdateSettings` | The version of each part, whether a newer one is out |
| `AdvancedSettings` | Folder for files, settings as a file, what helps with a fault of Pulse itself |

`resetAllSettings` asks first and is shared by Privacy and Advanced.

## Rules

- *Privacy and history* names **everything** Pulse writes to the disk. Whoever adds a new file adds a `KeptData` line for it.
- The recorded history belongs to the PC. Its switch and *Delete* say so, and both ask first.
- There is no field for an address of an AI, only for its port. The address is 127.0.0.1.
- The API key is never part of `SettingsController.toMap`, so a saved settings file does not hold it.
- The Store edition shows nothing about updates that Pulse would look for itself.

## Public API

| Name | Use |
|------|-----|
| `ShellNavigation.openSettings(category)` | Opens one part from another page |
| `SettingsController.resetLook()` | Puts back what *Look* holds and nothing else |
| `SettingsController.importSettingsJson(path)` | Reads a settings file; throws `FormatException` and changes nothing when it holds no setting of Pulse |
| `ReportsController.findSaved()` | How many files Pulse has saved for the user, and since when |
| `PulseThemeScope.closeRows` | Whether the rows of long lists stand closer together |

## Example

A new switch: add the field, its key, `set…`, `toMap`, `applyFromMap` and `resetAll` in `SettingsController`, then a `SettingRow` with a `PulseSwitch` in the part it belongs to. `settings_page_test.dart` opens every part in the smallest window with large text.

## Limitations

- App and service each delete their own log after 14 days ([13](13-logging.md)). The two limits, `kAppLogRetentionDays` and `kServiceLogRetention`, are set apart; the page shows the one of the app.
- *Load settings from a file* takes over what the file holds and leaves the rest as it is.

## Future improvements

- One limit for both logs: PulseService could send its own, so that the page never shows a number from the app for a file of the service.
