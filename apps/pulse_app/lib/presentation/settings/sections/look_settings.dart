import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/settings_controller.dart';
import '../../components/pulse_button.dart';
import '../../components/pulse_segmented_control.dart';
import '../../components/pulse_switch.dart';
import '../../components/pulse_two_columns.dart';
import '../widgets/look_preview.dart';
import '../widgets/settings_frame.dart';
import '../widgets/theme_picture.dart';

/// Theme, colour, text and movement, and how times and sizes are written.
class LookSettings extends StatelessWidget {
  const LookSettings({super.key, required this.choices});

  static const double _previewShare = 0.417;
  static const double _previewMin = 480;
  static const double _previewMax = 640;
  static const double _tileGap = 26;
  static const double _tileMax = 212;

  static const List<(String mode, String name)> _themes = [
    ('system', 'Same as Windows'),
    ('light', 'Light'),
    ('dark', 'Dark'),
  ];
  static const List<(String preset, String name)> _colors = [
    ('lime', 'Lime'),
    ('blue', 'Blue'),
    ('green', 'Green'),
    ('purple', 'Purple'),
    ('orange', 'Orange'),
    ('custom', 'Your own'),
  ];

  final Widget choices;

  static String _nameOf(List<(String, String)> choices, String value) =>
      choices.firstWhere((choice) => choice.$1 == value).$2;

  static String textSizeWord(double scale) => switch (scale) {
        < 0.99 => 'Small',
        < 1.01 => 'Normal',
        < 1.16 => 'Large',
        _ => 'Very large',
      };

  static String _speedWord(double speed) => switch (speed) {
        < 0.99 => 'Slower',
        < 1.01 => 'Normal',
        _ => 'Faster',
      };

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final color = settings.accentPreset == 'custom'
        ? 'your own color'
        : _nameOf(_colors, settings.accentPreset).toLowerCase();
    return SettingsFrame(
      title: '${_nameOf(_themes, settings.themeMode)}, $color, '
          '${textSizeWord(settings.textScale).toLowerCase()} text.',
      detail: 'How Pulse looks on this PC.',
      choices: choices,
      actions: [
        PulseButton(
          label: 'Reset the look',
          variant: PulseButtonVariant.secondary,
          onPressed: settings.resetLook,
        ),
      ],
      body: PulseTwoColumns(
        sideShare: _previewShare,
        sideMin: _previewMin,
        sideMax: _previewMax,
        sidePadX: 0,
        side: const [LookPreview()],
        main: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PulseHeading('Theme'),
            const SizedBox(height: 14),
            _themeTiles(settings),
            const SizedBox(height: 28),
            const PulseHeading('Color'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (preset, name) in _colors)
                  _ColorChoice(
                    name: name,
                    color: preset == 'custom'
                        ? Color(settings.customAccentArgb)
                        : PulseThemeData.accentForPreset(
                            preset,
                            Theme.of(context).brightness,
                          ),
                    isEmpty: preset == 'custom' &&
                        settings.accentPreset != 'custom',
                    isSelected: settings.accentPreset == preset,
                    onPressed: () => settings.setAccentPreset(preset),
                  ),
              ],
            ),
            if (settings.accentPreset == 'custom') ...[
              const SizedBox(height: 14),
              _OwnColor(
                argb: settings.customAccentArgb,
                onChanged: settings.setCustomAccentArgb,
              ),
            ],
            const SizedBox(height: 24),
            SettingRow(
              name: 'Text size',
              detail: textSizeWord(settings.textScale),
              control: SettingSlider(
                name: 'Text size',
                value: settings.textScale,
                min: 0.9,
                max: 1.3,
                divisions: 8,
                words: (value) => '${(value * 100).round()}%',
                onChanged: settings.setTextScale,
              ),
            ),
            SettingRow(
              name: 'Closer rows',
              detail: 'Shows more lines at once',
              control: PulseSwitch(
                label: 'Closer rows',
                value: settings.compactMode,
                onChanged: settings.setCompactMode,
              ),
            ),
            SettingRow(
              name: 'Movement',
              detail: 'Panels slide and charts glide',
              control: PulseSwitch(
                label: 'Movement',
                value: settings.animationsEnabled,
                onChanged: settings.setAnimationsEnabled,
              ),
            ),
            if (settings.animationsEnabled)
              SettingRow(
                name: 'Speed of movement',
                detail: _speedWord(settings.animationSpeed),
                control: SettingSlider(
                  name: 'Speed of movement',
                  value: settings.animationSpeed,
                  min: 0.5,
                  max: 1.5,
                  divisions: 10,
                  words: (value) => '${(value * 100).round()}%',
                  onChanged: settings.setAnimationSpeed,
                ),
              ),
            const SizedBox(height: 28),
            const PulseHeading('Times and sizes'),
            const SizedBox(height: 14),
            SettingRow(
              name: 'Clock',
              detail: settings.clock24h ? 'Such as 21:24' : 'Such as 9:24 PM',
              control: PulseSegmentedControl<bool>(
                segments: const [
                  PulseSegment(value: true, label: '24 hours'),
                  PulseSegment(value: false, label: '12 hours'),
                ],
                selected: settings.clock24h,
                onChanged: settings.setClock24h,
              ),
            ),
            SettingRow(
              name: 'Temperature',
              detail: settings.temperatureCelsius ? 'Celsius' : 'Fahrenheit',
              control: PulseSegmentedControl<bool>(
                segments: const [
                  PulseSegment(value: true, label: '°C'),
                  PulseSegment(value: false, label: '°F'),
                ],
                selected: settings.temperatureCelsius,
                onChanged: settings.setTemperatureCelsius,
              ),
            ),
            SettingRow(
              name: 'Sizes',
              detail: settings.byteUnitBinary
                  ? '1 KiB is 1,024 bytes, as Windows counts'
                  : '1 KB is 1,000 bytes, as drives are sold',
              control: PulseSegmentedControl<bool>(
                segments: const [
                  PulseSegment(value: true, label: 'By 1,024'),
                  PulseSegment(value: false, label: 'By 1,000'),
                ],
                selected: settings.byteUnitBinary,
                onChanged: settings.setByteUnitBinary,
              ),
            ),
            Divider(height: 1, color: PulseTokens.stroke),
          ],
        ),
      ),
    );
  }

  Widget _themeTiles(SettingsController settings) {
    final dark = PulseThemeData.dark(accent: settings.resolvedAccent);
    final light = PulseThemeData.light(accent: settings.resolvedAccent);
    return LayoutBuilder(
      builder: (context, constraints) {
        final room = constraints.maxWidth - (_themes.length - 1) * _tileGap;
        final width = (room / _themes.length).clamp(0.0, _tileMax);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (index, (mode, name)) in _themes.indexed) ...[
              if (index > 0) const SizedBox(width: _tileGap),
              SizedBox(
                width: width,
                child: _ThemeTile(
                  name: name,
                  picture: ThemePicture(
                    left: mode == 'light' ? light : dark,
                    right: mode == 'dark' ? dark : light,
                  ),
                  isSelected: settings.themeMode == mode,
                  onPressed: () => settings.setThemeMode(mode),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    required this.name,
    required this.picture,
    required this.isSelected,
    required this.onPressed,
  });

  final String name;
  final Widget picture;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(PulseTokens.radiusLg);
    return Semantics(
      button: true,
      selected: isSelected,
      inMutuallyExclusiveGroup: true,
      label: name,
      onTap: onPressed,
      excludeSemantics: true,
      child: InkWell(
        onTap: onPressed,
        borderRadius: radius,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color:
                      isSelected ? PulseTokens.accent : PulseTokens.strokeStrong,
                  width: isSelected ? 3 : 1,
                  strokeAlign: BorderSide.strokeAlignOutside,
                ),
              ),
              child: ClipRRect(borderRadius: radius, child: picture),
            ),
            const SizedBox(height: 11),
            Row(
              children: [
                Flexible(
                  child: Text(
                    name,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          letterSpacing: 0,
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w400,
                          color: isSelected
                              ? PulseTokens.textPrimary
                              : PulseTokens.textSecondary,
                        ),
                  ),
                ),
                if (isSelected) ...[
                  const SizedBox(width: 7),
                  Icon(LucideIcons.check, size: 16, color: PulseTokens.accent),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorChoice extends StatelessWidget {
  const _ColorChoice({
    required this.name,
    required this.color,
    required this.isEmpty,
    required this.isSelected,
    required this.onPressed,
  });

  static const double _size = 42;
  static const double _ringGap = 4;
  static const double _ringWidth = 2;

  final String name;
  final Color color;

  /// Only an outline, for a colour that is still to be chosen.
  final bool isEmpty;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: isSelected,
        inMutuallyExclusiveGroup: true,
        label: name,
        onTap: onPressed,
        excludeSemantics: true,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(PulseTokens.radiusMd),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 4),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(_ringGap),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      width: _ringWidth,
                      color: isSelected ? color : Colors.transparent,
                    ),
                  ),
                  child: Container(
                    width: _size,
                    height: _size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isEmpty ? null : color,
                      border: isEmpty
                          ? Border.all(
                              width: 1.5,
                              color: PulseTokens.textTertiary,
                            )
                          : null,
                    ),
                    child: isEmpty
                        ? Icon(
                            LucideIcons.plus,
                            size: 18,
                            color: PulseTokens.textTertiary,
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  name,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 13.5,
                        letterSpacing: 0,
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.w400,
                        color: isSelected
                            ? PulseTokens.textPrimary
                            : PulseTokens.textSecondary,
                      ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// Six digits for a colour of one's own; it is used as soon as it is whole.
class _OwnColor extends StatefulWidget {
  const _OwnColor({required this.argb, required this.onChanged});

  static const int _digits = 6;

  final int argb;
  final ValueChanged<int> onChanged;

  @override
  State<_OwnColor> createState() => _OwnColorState();
}

class _OwnColorState extends State<_OwnColor> {
  static const int _opaque = 0xFF000000;

  late final _text = TextEditingController(text: _hex(widget.argb));

  static String _hex(int argb) => (argb & ~_opaque)
      .toRadixString(16)
      .padLeft(_OwnColor._digits, '0')
      .toUpperCase();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _use(String digits) {
    if (digits.length != _OwnColor._digits) return;
    widget.onChanged(_opaque | int.parse(digits, radix: 16));
  }

  @override
  Widget build(BuildContext context) => Row(
        children: [
          SizedBox(
            width: 150,
            child: TextField(
              controller: _text,
              onChanged: _use,
              decoration: const InputDecoration(
                prefixText: '#',
                hintText: '60CDFF',
                isDense: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]')),
                LengthLimitingTextInputFormatter(_OwnColor._digits),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              'Six digits, as other programs write colors.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: PulseTokens.textTertiary,
                    letterSpacing: 0,
                  ),
            ),
          ),
        ],
      );
}
