import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/platform/notification_shortcut.dart';
import 'package:win32/win32.dart' show COMException, E_FAIL;

void main() {
  const installedExe = r'C:\Program Files\Pulse Diagnostics\Pulse.exe';

  late Directory root;
  late String appData;
  late String commonPrograms;
  late File appShortcut;
  late File setupShortcut;

  /// What the fake reader returns for each shortcut path.
  late Map<String, ShortcutDetails> shortcuts;

  setUp(() {
    root = Directory.systemTemp.createTempSync('pulse_shortcut_test');
    appData = '${root.path}\\Roaming';
    commonPrograms = '${root.path}\\CommonPrograms';
    appShortcut = File(
      '$appData\\Microsoft\\Windows\\Start Menu\\Programs\\$kNotificationAppName.lnk',
    );
    setupShortcut = File(
      '$commonPrograms\\$kNotificationAppName\\$kNotificationAppName.lnk',
    );
    shortcuts = {};
  });

  tearDown(() => root.deleteSync(recursive: true));

  void addShortcut(File file, ShortcutDetails details) {
    file.createSync(recursive: true);
    shortcuts[file.path] = details;
  }

  ShortcutDetails? read(String path) => shortcuts[path];

  group('removeStaleNotificationShortcut', () {
    bool run(String? target) {
      addShortcut(appShortcut, ShortcutDetails(target: target));
      return removeStaleNotificationShortcut(
        logger: AppLogger(),
        appData: appData,
        currentExecutable: installedExe,
        readShortcut: read,
      );
    }

    test('removes a shortcut that points to another Pulse.exe', () {
      expect(run(r'C:\dev\old-build\Pulse.exe'), isTrue);
      expect(appShortcut.existsSync(), isFalse);
    });

    test('removes a shortcut whose target cannot be read', () {
      expect(run(null), isTrue);
      expect(appShortcut.existsSync(), isFalse);
    });

    test('keeps a shortcut that already points to this executable', () {
      expect(run(r'c:\program files\pulse diagnostics\PULSE.EXE'), isFalse);
      expect(appShortcut.existsSync(), isTrue);
    });
  });

  group('prepareNotificationShortcut (#60)', () {
    bool run({String currentExecutable = installedExe}) =>
        prepareNotificationShortcut(
          logger: AppLogger(),
          appData: appData,
          commonPrograms: commonPrograms,
          currentExecutable: currentExecutable,
          readShortcut: read,
        );

    test('uses the Setup shortcut and removes the per-user duplicate', () {
      addShortcut(
        setupShortcut,
        const ShortcutDetails(
          target: installedExe,
          appUserModelId: kNotificationAppName,
        ),
      );
      addShortcut(
        appShortcut,
        const ShortcutDetails(
          target: installedExe,
          appUserModelId: kNotificationAppName,
        ),
      );

      expect(run(), isTrue);
      expect(appShortcut.existsSync(), isFalse);
      expect(setupShortcut.existsSync(), isTrue);
    });

    test('uses the Setup shortcut when there is no per-user one', () {
      addShortcut(
        setupShortcut,
        const ShortcutDetails(
          target: installedExe,
          appUserModelId: kNotificationAppName,
        ),
      );

      expect(run(), isTrue);
      expect(appShortcut.existsSync(), isFalse);
    });

    test('a 1.6.1 Setup shortcut without the app id is not enough', () {
      addShortcut(
        setupShortcut,
        const ShortcutDetails(target: installedExe),
      );
      addShortcut(
        appShortcut,
        const ShortcutDetails(
          target: installedExe,
          appUserModelId: kNotificationAppName,
        ),
      );

      expect(run(), isFalse);
      expect(appShortcut.existsSync(), isTrue);
    });

    test('a Setup shortcut with another app id is not used', () {
      addShortcut(
        setupShortcut,
        const ShortcutDetails(target: installedExe, appUserModelId: 'Pulse'),
      );

      expect(run(), isFalse);
    });

    test('a dev build next to an installed Pulse keeps its own shortcut', () {
      const devExe = r'C:\src\Pulse\build\windows\x64\runner\Debug\Pulse.exe';
      addShortcut(
        setupShortcut,
        const ShortcutDetails(
          target: installedExe,
          appUserModelId: kNotificationAppName,
        ),
      );
      addShortcut(
        appShortcut,
        const ShortcutDetails(target: installedExe),
      );

      expect(run(currentExecutable: devExe), isFalse);
      // The per-user shortcut pointed to the installed exe, so it was stale
      // for the dev build and is left for WinToast to recreate.
      expect(appShortcut.existsSync(), isFalse);
    });

    test('the zip build (no Setup shortcut) keeps the per-user shortcut', () {
      const zipExe = r'D:\Tools\PulseDiagnostics\Pulse.exe';
      addShortcut(
        appShortcut,
        const ShortcutDetails(
          target: zipExe,
          appUserModelId: kNotificationAppName,
        ),
      );

      expect(run(currentExecutable: zipExe), isFalse);
      expect(appShortcut.existsSync(), isTrue);
    });

    test('a Setup shortcut that cannot be read is not used', () {
      setupShortcut.createSync(recursive: true); // reader returns null

      expect(run(), isFalse);
    });

    test('a COM failure while reading does not stop the notification setup',
        () {
      setupShortcut.createSync(recursive: true);
      final result = prepareNotificationShortcut(
        logger: AppLogger(),
        appData: appData,
        commonPrograms: commonPrograms,
        currentExecutable: installedExe,
        readShortcut: (_) => throw COMException(E_FAIL),
      );

      expect(result, isFalse);
    });
  });

  test('outside a Store package there is no package app id', () {
    // flutter test runs unpackaged; the Store build gets
    // "<PackageFamilyName>!pulse" from Windows instead.
    expect(packagedAppUserModelId(), isNull);
  });
}
