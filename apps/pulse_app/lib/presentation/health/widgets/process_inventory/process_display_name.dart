import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../l10n/l10n.dart';
import '../../../../platform/file_version_strings.dart';

/// Resolves a Task Manager–style friendly process title.
///
/// Prefers version-resource FileDescription / ProductName when an executable
/// path is known; otherwise well-known heuristics; finally the raw image name.
class ProcessDisplayNames {
  static final Map<String, String?> _versionCache = {};
  static final Map<String, Future<String?>> _inflight = {};

  /// Synchronous best-effort label (heuristics only).
  static String friendlySync(PulseLocalizations texts, String imageName) {
    final heuristic = _heuristicFriendly(texts, imageName);
    if (heuristic != null) return heuristic;
    final trimmed = imageName.trim();
    if (trimmed.isEmpty) return '—';
    return trimmed;
  }

  /// Primary label + optional secondary executable name for list rows.
  static ({String primary, String? secondary}) splitLabels(
    PulseLocalizations texts, {
    required String imageName,
    String? productName,
  }) {
    final exe = imageName.trim();
    final product = productName?.trim();
    if (product != null && product.isNotEmpty) {
      final secondary =
          exe.isNotEmpty && !_sameIgnoreCase(product, exe) ? exe : null;
      return (primary: product, secondary: secondary);
    }
    final heuristic = _heuristicFriendly(texts, exe);
    if (heuristic != null) {
      final secondary =
          exe.isNotEmpty && !_sameIgnoreCase(heuristic, exe) ? exe : null;
      return (primary: heuristic, secondary: secondary);
    }
    return (primary: exe.isEmpty ? '—' : exe, secondary: null);
  }

  /// Async FileDescription / ProductName from the executable on disk.
  static Future<String?> productNameForPath(String path) {
    final key = path.trim().toLowerCase();
    if (key.isEmpty) return Future<String?>.value(null);
    if (_versionCache.containsKey(key)) {
      return Future<String?>.value(_versionCache[key]);
    }
    final existing = _inflight[key];
    if (existing != null) return existing;
    final future = compute(_readVersionFriendlyName, path).then((value) {
      _versionCache[key] = value;
      _inflight.remove(key);
      return value;
    });
    _inflight[key] = future;
    return future;
  }

  /// What Windows calls one of its own programs. [fileName] is its file name
  /// or path; null for every other program.
  static String? windowsProgram(PulseLocalizations texts, String fileName) =>
      switch (_baseName(fileName).toLowerCase()) {
        'explorer.exe' => texts.programExplorer,
        'system' => texts.programSystem,
        'registry' => texts.programRegistry,
        // Not translated: as Windows calls it
        'memory compression' => texts.programMemoryCompression,
        // Not translated: as Windows calls it
        'secure system' => texts.programSecureSystem,
        'csrss.exe' => texts.programClientServerRuntime,
        'smss.exe' => texts.programSessionManager,
        'wininit.exe' => texts.programStartUp,
        'services.exe' => texts.programServiceControl,
        'lsass.exe' => texts.programLocalSecurity,
        'winlogon.exe' => texts.programLogon,
        'svchost.exe' => texts.programServiceHost,
        'dwm.exe' => texts.programDesktopWindows,
        'taskhostw.exe' => texts.programTaskHost,
        'conhost.exe' => texts.programConsoleHost,
        'fontdrvhost.exe' => texts.programFontDriver,
        'sihost.exe' => texts.programShellInfrastructure,
        'runtimebroker.exe' => texts.programRuntimeBroker,
        'searchhost.exe' => texts.programSearch,
        'startmenuexperiencehost.exe' => texts.programStart,
        'shellexperiencehost.exe' => texts.programShellExperience,
        'applicationframehost.exe' => texts.programApplicationFrame,
        'systemsettings.exe' => texts.programSettings,
        'taskmgr.exe' => texts.programTaskManager,
        _ => null,
      };

  static String? _heuristicFriendly(
    PulseLocalizations texts,
    String imageName,
  ) =>
      windowsProgram(texts, imageName) ??
      _products[_baseName(imageName).toLowerCase()];

  // Not translated: names of products
  static const _products = {
    'chrome.exe': 'Google Chrome',
    'msedge.exe': 'Microsoft Edge',
    'firefox.exe': 'Mozilla Firefox',
    'discord.exe': 'Discord',
    'cursor.exe': 'Cursor',
    'code.exe': 'Visual Studio Code',
    'devenv.exe': 'Visual Studio',
    'slack.exe': 'Slack',
    'spotify.exe': 'Spotify',
    'teams.exe': 'Microsoft Teams',
    'ms-teams.exe': 'Microsoft Teams',
  };

  static String _baseName(String pathOrName) {
    final t = pathOrName.trim();
    if (t.isEmpty) return '';
    final slash = t.replaceAll('/', '\\').lastIndexOf('\\');
    return slash < 0 ? t : t.substring(slash + 1);
  }

  static bool _sameIgnoreCase(String a, String b) =>
      a.toLowerCase() == b.toLowerCase();
}

/// Runs in a worker isolate — must not touch Flutter bindings.
String? _readVersionFriendlyName(String path) {
  final version = readFileVersionStrings(path);
  return version?.description ?? version?.product;
}
