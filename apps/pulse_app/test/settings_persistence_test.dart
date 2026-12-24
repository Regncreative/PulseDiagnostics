import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse/presentation/utils/pulse_formatters.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('settings persist across controller reload', () async {
    SharedPreferences.setMockInitialValues({});
    final logger = AppLogger();
    final a = SettingsController(logger: logger);
    await a.load();

    await a.setAutoScroll(false);
    await a.setLiveMonitoringEnabled(false);
    await a.setMaxStoredEvents(250);
    await a.setStartupSnapshotSize(40);
    await a.setLanguage('tr');
    await a.setCompactMode(true);
    await a.setAnimationsEnabled(false);
    await a.setDebugLogging(true);
    await a.setThemeMode('light');
    await a.setAccentPreset('purple');
    await a.setCustomAccentArgb(0xFF112233);
    await a.setAnimationSpeed(1.25);
    await a.setTextScale(1.15);
    await a.setByteUnitBinary(false);
    await a.setTemperatureCelsius(false);
    await a.setClock24h(false);
    await a.setShowAdvancedDiagnostics(true);
    await a.setExportDirectory(r'C:\PulseExports');
    await a.setBackgroundMode(true);
    await a.setStartWithWindows(true);
    await a.setSystemNotifications(true);
    await a.setNotificationsPaused(true);
    await a.setNotificationCooldownMinutes(30);
    await a.completeWelcome();

    final b = SettingsController(logger: AppLogger());
    await b.load();

    expect(b.autoScroll, isFalse);
    expect(b.liveMonitoringEnabled, isFalse);
    expect(b.maxStoredEvents, 250);
    expect(b.startupSnapshotSize, 40);
    expect(b.language, 'tr');
    expect(b.compactMode, isTrue);
    expect(b.animationsEnabled, isFalse);
    expect(b.debugLogging, isTrue);
    expect(b.logger.debugEnabled, isTrue);
    expect(b.welcomeCompleted, isTrue);
    expect(b.themeMode, 'light');
    expect(b.accentPreset, 'purple');
    expect(b.customAccentArgb, 0xFF112233);
    expect(b.animationSpeed, 1.25);
    expect(b.textScale, 1.15);
    expect(b.byteUnitBinary, isFalse);
    expect(b.temperatureCelsius, isFalse);
    expect(b.clock24h, isFalse);
    expect(b.showAdvancedDiagnostics, isTrue);
    expect(b.exportDirectory, r'C:\PulseExports');
    expect(b.backgroundMode, isTrue);
    expect(b.startWithWindows, isTrue);
    expect(b.systemNotifications, isTrue);
    expect(b.notificationsPaused, isTrue);
    expect(b.notificationCooldownMinutes, 30);
    expect(b.materialThemeMode, ThemeMode.light);
    expect(b.resolvedAccent, PulseThemeData.accentPurple);
  });

  test('language follows Windows and an unknown one counts as unset',
      () async {
    SharedPreferences.setMockInitialValues({'interface.language': 'xx'});
    final settings = SettingsController(logger: AppLogger());
    expect(settings.language, SettingsController.systemLanguage);
    await settings.load();
    expect(settings.language, SettingsController.systemLanguage);
    expect(settings.locale, isNull, reason: 'null follows Windows');

    await settings.setLanguage('en');
    expect(settings.locale, const Locale('en'));
    await settings.applyFromMap({'language': 'tr'});
    expect(settings.toMap()['language'], 'tr');
    await settings.applyFromMap({'language': 'xx'});
    expect(settings.language, SettingsController.systemLanguage);

    await settings.setLanguage('tr');
    await settings.resetAll();
    expect(settings.language, SettingsController.systemLanguage);
  });

  test('Midnight starts on lime and ignores the pre-Midnight accent key',
      () async {
    SharedPreferences.setMockInitialValues({
      'appearance.accent_preset': 'blue',
    });
    final settings = SettingsController(logger: AppLogger());
    await settings.load();

    expect(settings.accentPreset, 'lime');
    expect(settings.accentPresetEnum, PulseAccentPreset.lime);
    expect(settings.resolvedAccent, PulseThemeData.accentLime);
  });

  test('toMap and applyFromMap roundtrip new prefs', () async {
    SharedPreferences.setMockInitialValues({});
    final a = SettingsController(logger: AppLogger());
    await a.load();
    await a.setByteUnitBinary(false);
    await a.setTemperatureCelsius(false);
    await a.setClock24h(false);
    await a.setShowAdvancedDiagnostics(true);
    await a.setExportDirectory('/tmp/pulse');
    await a.setThemeMode('system');
    await a.setBackgroundMode(true);
    await a.setSystemNotifications(true);
    await a.setNotificationCooldownMinutes(60);

    final map = a.toMap();
    expect(map['byte_unit_binary'], isFalse);
    expect(map['temperature_celsius'], isFalse);
    expect(map['clock_24h'], isFalse);
    expect(map.containsKey('performance_mode'), isFalse);
    expect(map['show_advanced_diagnostics'], isTrue);
    expect(map['export_directory'], '/tmp/pulse');
    expect(map['background_mode'], isTrue);
    expect(map['system_notifications'], isTrue);
    expect(map['notification_cooldown_minutes'], 60);

    SharedPreferences.setMockInitialValues({});
    final b = SettingsController(logger: AppLogger());
    await b.load();
    await b.applyFromMap(map);

    expect(b.byteUnitBinary, isFalse);
    expect(b.temperatureCelsius, isFalse);
    expect(b.clock24h, isFalse);
    expect(b.showAdvancedDiagnostics, isTrue);
    expect(b.exportDirectory, '/tmp/pulse');
    expect(b.themeMode, 'system');
    expect(b.backgroundMode, isTrue);
    expect(b.systemNotifications, isTrue);
    expect(b.notificationCooldownMinutes, 60);

    final c = SettingsController(logger: AppLogger());
    await c.load();
    expect(c.byteUnitBinary, isFalse);
    expect(c.showAdvancedDiagnostics, isTrue);
  });

  test('importSettingsFromJsonString applies exported JSON', () async {
    SharedPreferences.setMockInitialValues({});
    final a = SettingsController(logger: AppLogger());
    await a.load();
    await a.setMaxStoredEvents(333);
    await a.setByteUnitBinary(false);
    final json = '{"max_stored_events":333,"byte_unit_binary":false,'
        '"performance_mode":"battery","animations_enabled":true}';

    SharedPreferences.setMockInitialValues({});
    final b = SettingsController(logger: AppLogger());
    await b.load();
    await b.importSettingsFromJsonString(json);
    expect(b.maxStoredEvents, 333);
    expect(b.byteUnitBinary, isFalse);
    expect(b.animationsEnabled, isTrue);
  });

  test('a file that is not from Pulse changes nothing', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsController(logger: AppLogger());
    await settings.load();
    await settings.setTextScale(1.2);

    for (final json in ['[1, 2]', '{"name": "something else"}', 'no json']) {
      await expectLater(
        settings.importSettingsFromJsonString(json),
        throwsFormatException,
      );
    }
    expect(settings.textScale, 1.2);
  });

  test('resetLook changes the look and nothing else', () async {
    SharedPreferences.setMockInitialValues({});
    final a = SettingsController(logger: AppLogger());
    await a.load();
    await a.setThemeMode('light');
    await a.setAccentPreset('custom');
    await a.setCustomAccentArgb(0xFF112233);
    await a.setTextScale(1.3);
    await a.setCompactMode(true);
    await a.setAnimationsEnabled(false);
    await a.setAnimationSpeed(1.5);
    await a.setClock24h(false);
    await a.setTemperatureCelsius(false);
    await a.setByteUnitBinary(false);
    await a.setBackgroundMode(true);
    await a.setMaxStoredEvents(2000);
    await a.resetLook();

    final b = SettingsController(logger: AppLogger());
    await b.load();
    for (final settings in [a, b]) {
      expect(settings.themeMode, 'dark');
      expect(settings.accentPreset, 'lime');
      expect(settings.textScale, 1);
      expect(settings.compactMode, isFalse);
      expect(settings.animationsEnabled, isTrue);
      expect(settings.animationSpeed, 1);
      expect(settings.clock24h, isTrue);
      expect(settings.temperatureCelsius, isTrue);
      expect(settings.byteUnitBinary, isTrue);
      expect(settings.backgroundMode, isTrue);
      expect(settings.maxStoredEvents, 2000);
    }
  });

  test('resetAll clears Phase C prefs', () async {
    SharedPreferences.setMockInitialValues({});
    final a = SettingsController(logger: AppLogger());
    await a.load();
    await a.setByteUnitBinary(false);
    await a.setShowAdvancedDiagnostics(true);
    await a.setExportDirectory(r'D:\out');
    await a.markHistoryNoticeSeen();
    await a.resetAll();
    expect(a.historyNoticeSeen, isFalse);
    expect(a.byteUnitBinary, isTrue);
    expect(a.temperatureCelsius, isTrue);
    expect(a.clock24h, isTrue);
    expect(a.showAdvancedDiagnostics, isFalse);
    expect(a.exportDirectory, isEmpty);
    expect(a.animationsEnabled, isTrue);
  });

  test('cycleThemeMode rotates dark light system', () async {
    SharedPreferences.setMockInitialValues({});
    final a = SettingsController(logger: AppLogger());
    await a.load();
    expect(a.themeMode, 'dark');
    await a.cycleThemeMode();
    expect(a.themeMode, 'light');
    await a.cycleThemeMode();
    expect(a.themeMode, 'system');
    await a.cycleThemeMode();
    expect(a.themeMode, 'dark');
  });

  test('PulseFormatters drive byte and temperature labels', () {
    PulseFormatters.binaryUnits = true;
    expect(formatBytesBinary(englishTexts, 2048, fractionDigits: 0), '2 KiB');
    PulseFormatters.binaryUnits = false;
    expect(formatBytesBinary(englishTexts, 2000, fractionDigits: 0), '2 KB');

    PulseFormatters.temperatureCelsius = true;
    expect(formatTempC(englishTexts, true, 40), '40 °C');
    PulseFormatters.temperatureCelsius = false;
    expect(formatTempC(englishTexts, true, 40), '104 °F');

    PulseFormatters.binaryUnits = true;
    PulseFormatters.temperatureCelsius = true;
  });
}
