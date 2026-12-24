import '../../l10n/l10n.dart';

/// The parts of the Settings page, in the order of their choices.
enum SettingsCategoryId {
  look,
  start,
  timeline,
  privacy,
  assistant,
  updates,
  advanced;

  String label(PulseLocalizations texts) => switch (this) {
        look => texts.settingsLook,
        start => texts.settingsStart,
        timeline => texts.pageTimeline,
        privacy => texts.settingsPrivacy,
        assistant => texts.pageAssistant,
        updates => texts.settingsUpdates,
        advanced => texts.settingsAdvanced,
      };
}
