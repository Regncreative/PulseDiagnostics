import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../application/diagnostics_controller.dart';
import '../../application/shell_navigation.dart';
import '../../l10n/l10n.dart';
import '../components/pulse_dot_chips.dart';
import 'sections/advanced_settings.dart';
import 'sections/assistant_settings.dart';
import 'sections/look_settings.dart';
import 'sections/privacy_settings.dart';
import 'sections/start_settings.dart';
import 'sections/timeline_settings.dart';
import 'sections/update_settings.dart';
import 'settings_category.dart';

/// Everything that can be set, in seven parts. Each starts with what is set
/// now, and a change shows at once.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.title});

  final String title;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  SettingsCategoryId _category = SettingsCategoryId.look;
  ShellNavigation? _navigation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(context.read<DiagnosticsController>().refresh());
      _navigation = context.read<ShellNavigation?>()
        ?..addListener(_openWanted);
      _openWanted();
    });
  }

  @override
  void dispose() {
    _navigation?.removeListener(_openWanted);
    super.dispose();
  }

  /// Another page can lead to one part of the settings.
  void _openWanted() {
    final wanted = _navigation?.pendingSettingsCategory;
    if (wanted == null || !mounted) return;
    setState(() => _category = wanted);
    _navigation?.consumeSettingsCategory();
  }

  @override
  Widget build(BuildContext context) {
    final choices = PulseDotChips(
      children: [
        for (final category in SettingsCategoryId.values)
          PulseDotChip(
            label: category.label(context.l10n),
            selected: category == _category,
            onPressed: () => setState(() => _category = category),
          ),
      ],
    );
    return switch (_category) {
      SettingsCategoryId.look => LookSettings(choices: choices),
      SettingsCategoryId.start => StartSettings(choices: choices),
      SettingsCategoryId.timeline => TimelineSettings(choices: choices),
      SettingsCategoryId.privacy => PrivacySettings(choices: choices),
      SettingsCategoryId.assistant => AssistantSettings(choices: choices),
      SettingsCategoryId.updates => UpdateSettings(choices: choices),
      SettingsCategoryId.advanced => AdvancedSettings(choices: choices),
    };
  }
}
