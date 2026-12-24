import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../app/theme/pulse_theme.dart';
import '../../l10n/l10n.dart';
import '../../presentation/health/widgets/process_inventory/app_group_engine.dart';
import '../../presentation/utils/pulse_formatters.dart';
import '../explanations/explanation_translations.dart';

/// How a crash kind looks in the Crashes page.
class CrashKindVisual {
  const CrashKindVisual({
    required this.icon,
    required this.color,
  });

  final IconData icon;
  final Color color;

  static CrashKindVisual of(CrashKind kind) {
    return switch (kind) {
      CrashKind.blueScreen => CrashKindVisual(
          icon: LucideIcons.monitorX,
          color: PulseTokens.severityCritical,
        ),
      CrashKind.appCrash => CrashKindVisual(
          icon: LucideIcons.appWindow,
          color: PulseTokens.severityError,
        ),
      CrashKind.appHang => CrashKindVisual(
          icon: LucideIcons.hourglass,
          color: PulseTokens.severityWarning,
        ),
      CrashKind.unexpectedRestart => CrashKindVisual(
          icon: LucideIcons.power,
          color: PulseTokens.severityError,
        ),
      CrashKind.gpuReset => CrashKindVisual(
          icon: LucideIcons.gpu,
          color: PulseTokens.severityWarning,
        ),
      CrashKind.serviceCrash => CrashKindVisual(
          icon: LucideIcons.cog,
          color: PulseTokens.severityWarning,
        ),
      CrashKind.hardwareError => CrashKindVisual(
          icon: LucideIcons.cpu,
          color: PulseTokens.severityCritical,
        ),
      CrashKind.unspecified => CrashKindVisual(
          icon: LucideIcons.octagonAlert,
          color: PulseTokens.severityError,
        ),
    };
  }
}

/// One crash of this kind, for example `Blue screen`.
String crashKindName(PulseLocalizations texts, CrashKind kind) =>
    switch (kind) {
      CrashKind.blueScreen => texts.crashKindBlueScreen,
      CrashKind.appCrash => texts.crashKindApp,
      CrashKind.appHang => texts.crashKindHang,
      CrashKind.unexpectedRestart => texts.crashKindRestart,
      CrashKind.gpuReset => texts.crashKindGpu,
      CrashKind.serviceCrash => texts.crashKindService,
      CrashKind.hardwareError => texts.crashKindHardware,
      CrashKind.unspecified => texts.crashKindOther,
    };

/// What crashed and how, for people who do not know the terms of Windows.
class CrashWords {
  const CrashWords(this.name, this.what, this.sentence);

  factory CrashWords.of(
    PulseLocalizations texts,
    ExplanationTranslations explanations,
    CrashGroup group,
  ) {
    final subject = group.subject;
    // The second part of the key says which kind it was (doc 43).
    final cause = group.key.split('|').elementAtOrNull(1) ?? '';
    switch (group.kind) {
      case CrashKind.appCrash:
        final app = _appName(texts, subject);
        return CrashWords(app, texts.crashAppWhat, texts.crashAppSentence(app));
      case CrashKind.appHang:
        final app = _appName(texts, subject);
        return CrashWords(
          app,
          texts.crashHangWhat,
          texts.crashHangSentence(app),
        );
      case CrashKind.blueScreen:
        // DRIVER_POWER_STATE_FAILURE reads well without its underscores.
        final code = subject.contains('_')
            ? subject.toLowerCase().replaceAll('_', ' ')
            : subject;
        return CrashWords(
          'Windows',
          code.isEmpty
              ? texts.crashKindBlueScreen
              : texts.crashBlueScreenCode(code),
          texts.crashBlueScreenSentence,
        );
      case CrashKind.unexpectedRestart:
        return CrashWords(
          texts.crashWholePc,
          switch (cause) {
            'power_loss' => texts.crashPowerLoss,
            'power_button' => texts.crashPowerButton,
            _ => texts.crashRestarted,
          },
          texts.crashRestartSentence,
        );
      case CrashKind.gpuReset:
        return CrashWords(
          texts.crashGraphicsCard,
          texts.crashGpuWhat,
          texts.crashGpuSentence,
        );
      case CrashKind.serviceCrash:
        final service = subject.isEmpty ? texts.crashUnknownService : subject;
        return CrashWords(
          service,
          texts.crashServiceWhat,
          texts.crashServiceSentence(service),
        );
      case CrashKind.hardwareError:
        return CrashWords(
          texts.panelHardware,
          texts.crashHardwareWhat,
          texts.crashHardwareSentence,
        );
      case CrashKind.unspecified:
        final title = explanations.crashTitle(group);
        final name = title.isEmpty ? texts.crashSomething : title;
        return CrashWords(
          name,
          texts.crashOtherWhat,
          texts.crashAppSentence(name),
        );
    }
  }

  static String _appName(PulseLocalizations texts, String executable) =>
      executable.isEmpty
          ? texts.crashUnknownApp
          : AppGroupEngine.displayNameOf(texts, executable);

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
String faultingModuleOriginLabel(
  PulseLocalizations texts,
  FaultingModuleOrigin origin,
) =>
    switch (origin) {
      FaultingModuleOrigin.app => texts.originApp,
      FaultingModuleOrigin.windows => texts.originWindows,
      FaultingModuleOrigin.driver => texts.originDriver,
      FaultingModuleOrigin.other => texts.originOther,
      FaultingModuleOrigin.unknown => '',
    };

/// What is known about a crash besides its explanation, the most telling
/// first. With [complete] also what the page leaves out for being long.
List<(String name, String value)> crashFacts(
  PulseLocalizations texts,
  CrashGroup group, {
  bool complete = false,
}) {
  final file = group.moduleName.toLowerCase() == 'unknown'
      ? ''
      : group.moduleName;
  final origin = [
    faultingModuleOriginLabel(texts, group.moduleOrigin),
    group.moduleCompany,
  ].where((part) => part.isNotEmpty).join(', ');
  final code = group.hasCode ? formatCrashCode(group.code) : '';
  final isApp =
      group.kind == CrashKind.appCrash || group.kind == CrashKind.appHang;
  final versions = [
    for (final version in group.versions)
      texts.crashVersionTimes(version.count, version.version),
  ];
  final shown = complete ? versions.length : _shownVersions;
  return [
    (
      switch (group.kind) {
        _ when isApp => texts.factApp,
        CrashKind.blueScreen => texts.factStopCode,
        CrashKind.gpuReset => texts.factDriver,
        CrashKind.serviceCrash => texts.factService,
        _ => texts.factSource,
      },
      group.subject,
    ),
    if (group.kind == CrashKind.appCrash) ...[
      (texts.factFile, file.isEmpty ? texts.unknown : file),
      if (file.isNotEmpty) (texts.factBelongsTo, origin),
      if (file.isNotEmpty && complete) (texts.factPath, group.modulePath),
    ],
    (texts.factErrorCode, code == group.subject ? '' : code),
    (
      texts.factVersions(versions.length),
      [
        ...versions.take(shown),
        if (versions.length > shown) texts.andMore(versions.length - shown),
      ].join('\n'),
    ),
    if (complete) ...[
      (texts.factLastTime, formatCrashTime(group.lastUnixMs)),
      if (group.count > 1)
        (texts.factFirstTime, formatCrashTime(group.firstUnixMs)),
    ],
  ];
}

const int _shownVersions = 3;

/// Everything about [group] as text, for the clipboard.
String crashAsText(
  PulseLocalizations texts,
  ExplanationTranslations explanations,
  CrashGroup group,
) {
  final recommendation = explanations.crashRecommendation(group);
  return [
    explanations.crashTitle(group),
    explanations.crashSummary(group),
    if (recommendation.isNotEmpty) '${texts.adviceTitle}: $recommendation',
    '',
    '${texts.factHappened}: ${texts.crashTimes(group.count)}',
    for (final (name, value) in crashFacts(texts, group, complete: true))
      if (value.isNotEmpty) '$name: ${value.replaceAll('\n', '; ')}',
  ].join('\n');
}

/// Local date and clock time, e.g. "2026-10-24 19:32".
String formatCrashTime(int unixMs) {
  final local = DateTime.fromMillisecondsSinceEpoch(unixMs);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${PulseFormatters.clockTime(local)}';
}
