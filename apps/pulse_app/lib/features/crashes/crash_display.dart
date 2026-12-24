import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../app/theme/pulse_theme.dart';
import '../../presentation/health/widgets/process_inventory/app_group_engine.dart';
import '../../presentation/utils/pulse_formatters.dart';

/// How a crash kind looks in the Crashes page.
class CrashKindVisual {
  const CrashKindVisual({
    required this.label,
    required this.icon,
    required this.color,
  });

  /// Singular label, e.g. "Blue screen".
  final String label;
  final IconData icon;
  final Color color;

  static CrashKindVisual of(CrashKind kind) {
    return switch (kind) {
      CrashKind.blueScreen => CrashKindVisual(
          label: 'Blue screen',
          icon: LucideIcons.monitorX,
          color: PulseTokens.severityCritical,
        ),
      CrashKind.appCrash => CrashKindVisual(
          label: 'App crash',
          icon: LucideIcons.appWindow,
          color: PulseTokens.severityError,
        ),
      CrashKind.appHang => CrashKindVisual(
          label: 'Not responding',
          icon: LucideIcons.hourglass,
          color: PulseTokens.severityWarning,
        ),
      CrashKind.unexpectedRestart => CrashKindVisual(
          label: 'Unexpected restart',
          icon: LucideIcons.power,
          color: PulseTokens.severityError,
        ),
      CrashKind.gpuReset => CrashKindVisual(
          label: 'Graphics driver reset',
          icon: LucideIcons.gpu,
          color: PulseTokens.severityWarning,
        ),
      CrashKind.serviceCrash => CrashKindVisual(
          label: 'Service crash',
          icon: LucideIcons.cog,
          color: PulseTokens.severityWarning,
        ),
      CrashKind.hardwareError => CrashKindVisual(
          label: 'Hardware error',
          icon: LucideIcons.cpu,
          color: PulseTokens.severityCritical,
        ),
      CrashKind.unspecified => CrashKindVisual(
          label: 'Crash',
          icon: LucideIcons.octagonAlert,
          color: PulseTokens.severityError,
        ),
    };
  }
}

/// What crashed and how, for people who do not know the terms of Windows.
class CrashWords {
  const CrashWords(this.name, this.what, this.sentence);

  factory CrashWords.of(CrashGroup group) {
    final subject = group.subject;
    // The second part of the key says which kind it was (doc 43).
    final cause = group.key.split('|').elementAtOrNull(1) ?? '';
    switch (group.kind) {
      case CrashKind.appCrash:
        final app = _appName(subject);
        return CrashWords(app, 'Closed by itself', '$app crashed');
      case CrashKind.appHang:
        final app = _appName(subject);
        return CrashWords(app, 'Stopped responding', '$app stopped responding');
      case CrashKind.blueScreen:
        // DRIVER_POWER_STATE_FAILURE reads well without its underscores.
        final code = subject.contains('_')
            ? subject.toLowerCase().replaceAll('_', ' ')
            : subject;
        return CrashWords(
          'Windows',
          code.isEmpty ? 'Blue screen' : 'Blue screen, $code',
          'Windows stopped with a blue screen',
        );
      case CrashKind.unexpectedRestart:
        return CrashWords(
          'The whole PC',
          switch (cause) {
            'power_loss' => 'Lost power or stopped suddenly',
            'power_button' => 'Forced off with the power button',
            _ => 'Restarted unexpectedly',
          },
          'Your PC stopped without shutting down',
        );
      case CrashKind.gpuReset:
        return const CrashWords(
          'Graphics card',
          'Its driver stopped and Windows restarted it',
          'The graphics driver stopped responding',
        );
      case CrashKind.serviceCrash:
        final service = subject.isEmpty ? 'A Windows service' : subject;
        return CrashWords(
          service,
          'A Windows service that stopped by itself',
          '$service stopped by itself',
        );
      case CrashKind.hardwareError:
        return const CrashWords(
          'Hardware',
          'Reported a fatal error',
          'Hardware reported a fatal error',
        );
      case CrashKind.unspecified:
        final title = group.title.isEmpty ? 'Something' : group.title;
        return CrashWords(title, 'Crashed', '$title crashed');
    }
  }

  static String _appName(String executable) => executable.isEmpty
      ? 'An app'
      : AppGroupEngine.displayNameOf(executable);

  /// What it happened to, for example `Discord` or `Windows`.
  final String name;

  /// What happened to it, for example `Closed by itself`.
  final String what;

  /// Both in the past tense, without how often: `Discord crashed`.
  final String sentence;
}

/// "0xC0000005" — the eight-digit form Windows shows codes in.
String formatCrashCode(int code) =>
    '0x${code.toUnsigned(32).toRadixString(16).toUpperCase().padLeft(8, '0')}';

/// Plain-language owner of the file an app crashed in; empty when unknown.
String faultingModuleOriginLabel(FaultingModuleOrigin origin) {
  return switch (origin) {
    FaultingModuleOrigin.app => "The app's own file",
    FaultingModuleOrigin.windows => 'Part of Windows',
    FaultingModuleOrigin.driver => 'Part of a device driver',
    FaultingModuleOrigin.other => 'Another program loaded into the app',
    FaultingModuleOrigin.unknown => '',
  };
}

/// "1 time" / "12 times".
String crashTimesLabel(int count) => count == 1 ? '1 time' : '$count times';

/// What is known about a crash besides its explanation, the most telling
/// first. With [complete] also what the page leaves out for being long.
List<(String name, String value)> crashFacts(
  CrashGroup group, {
  bool complete = false,
}) {
  final file = group.moduleName.toLowerCase() == 'unknown'
      ? ''
      : group.moduleName;
  final origin = [
    faultingModuleOriginLabel(group.moduleOrigin),
    group.moduleCompany,
  ].where((part) => part.isNotEmpty).join(', ');
  final code = group.hasCode ? formatCrashCode(group.code) : '';
  final isApp =
      group.kind == CrashKind.appCrash || group.kind == CrashKind.appHang;
  final versions = [
    for (final version in group.versions)
      '${version.version}, ${crashTimesLabel(version.count)}',
  ];
  final shown = complete ? versions.length : _shownVersions;
  return [
    (
      switch (group.kind) {
        _ when isApp => 'App',
        CrashKind.blueScreen => 'Stop code',
        CrashKind.gpuReset => 'Driver',
        CrashKind.serviceCrash => 'Service',
        _ => 'Source',
      },
      group.subject,
    ),
    if (group.kind == CrashKind.appCrash) ...[
      ('File', file.isEmpty ? 'Unknown' : file),
      if (file.isNotEmpty) ('Belongs to', origin),
      if (file.isNotEmpty && complete) ('Path', group.modulePath),
    ],
    ('Error code', code == group.subject ? '' : code),
    (
      versions.length == 1 ? 'Version' : 'Versions',
      [
        ...versions.take(shown),
        if (versions.length > shown) 'and ${versions.length - shown} more',
      ].join('\n'),
    ),
    if (complete) ...[
      ('Last time', formatCrashTime(group.lastUnixMs)),
      if (group.count > 1) ('First time', formatCrashTime(group.firstUnixMs)),
    ],
  ];
}

const int _shownVersions = 3;

/// Everything about [group] as text, for the clipboard.
String crashAsText(CrashGroup group) => [
      group.title,
      group.summary,
      if (group.recommendation.isNotEmpty)
        'What you can do: ${group.recommendation}',
      '',
      'Happened: ${crashTimesLabel(group.count)}',
      for (final (name, value) in crashFacts(group, complete: true))
        if (value.isNotEmpty) '$name: ${value.replaceAll('\n', '; ')}',
    ].join('\n');

/// Local date and clock time, e.g. "2026-10-24 19:32".
String formatCrashTime(int unixMs) {
  final local = DateTime.fromMillisecondsSinceEpoch(unixMs);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${PulseFormatters.clockTime(local)}';
}
