/// The parts of the Settings page, in the order of their choices.
enum SettingsCategoryId {
  look('Look'),
  start('Start and alerts'),
  timeline('Timeline'),
  privacy('Privacy and history'),
  assistant('Assistant'),
  updates('Updates'),
  advanced('Advanced');

  const SettingsCategoryId(this.label);

  final String label;
}
