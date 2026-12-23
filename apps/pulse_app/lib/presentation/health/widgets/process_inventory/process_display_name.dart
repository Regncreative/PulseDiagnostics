import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../platform/file_version_strings.dart';

/// Resolves a Task Manager–style friendly process title.
///
/// Prefers version-resource FileDescription / ProductName when an executable
/// path is known; otherwise well-known heuristics; finally the raw image name.
class ProcessDisplayNames {
  static final Map<String, String?> _versionCache = {};
  static final Map<String, Future<String?>> _inflight = {};

  /// Synchronous best-effort label (heuristics only).
  static String friendlySync(String imageName) {
    final heuristic = _heuristicFriendly(imageName);
    if (heuristic != null) return heuristic;
    final trimmed = imageName.trim();
    if (trimmed.isEmpty) return '—';
    return trimmed;
  }

  /// Primary label + optional secondary executable name for list rows.
  static ({String primary, String? secondary}) splitLabels({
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
    final heuristic = _heuristicFriendly(exe);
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

  static String? _heuristicFriendly(String imageName) {
    final base = _baseName(imageName).toLowerCase();
    if (base.isEmpty) return null;
    const map = <String, String>{
      'explorer.exe': 'Windows Explorer',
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
      'system': 'System',
      'registry': 'Registry',
      'memory compression': 'Memory Compression',
      'secure system': 'Secure System',
      'csrss.exe': 'Client Server Runtime Process',
      'smss.exe': 'Windows Session Manager',
      'wininit.exe': 'Windows Start-Up Application',
      'services.exe': 'Service Control Manager',
      'lsass.exe': 'Local Security Authority Process',
      'winlogon.exe': 'Windows Logon Application',
      'svchost.exe': 'Service Host',
      'dwm.exe': 'Desktop Window Manager',
      'taskhostw.exe': 'Windows Task Host',
      'conhost.exe': 'Console Window Host',
      'fontdrvhost.exe': 'Usermode Font Driver Host',
      'sihost.exe': 'Shell Infrastructure Host',
      'runtimebroker.exe': 'Runtime Broker',
      'searchhost.exe': 'Windows Search',
      'startmenuexperiencehost.exe': 'Start',
      'shellexperiencehost.exe': 'Windows Shell Experience Host',
      'applicationframehost.exe': 'Application Frame Host',
      'systemsettings.exe': 'Settings',
      'taskmgr.exe': 'Task Manager',
    };
    return map[base];
  }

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
