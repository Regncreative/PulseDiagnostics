import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../l10n/l10n.dart';
import '../../../presentation/components/pulse_button.dart';
import '../../../presentation/components/pulse_facts.dart';
import '../../../presentation/components/pulse_link.dart';
import '../../../presentation/components/pulse_page_headline.dart';
import '../../explanations/explanation_translations.dart';
import '../crash_dump_display.dart';
import '../crash_dump_files.dart';

/// The opened dump files of blue screens (ADR-019): what they point to, then
/// each blue screen with what happened, what helps and the details.
class CrashDumpView extends StatefulWidget {
  const CrashDumpView({
    super.key,
    required this.findings,
    required this.onBack,
    required this.onOpenFiles,
    required this.onCopy,
  });

  final CrashDumpFindings findings;
  final VoidCallback onBack;

  /// Null while files are read.
  final VoidCallback? onOpenFiles;
  final ValueChanged<CrashDumpFile> onCopy;

  @override
  State<CrashDumpView> createState() => _CrashDumpViewState();
}

class _CrashDumpViewState extends State<CrashDumpView> {
  /// The open blue screen of several; null for none.
  int? _open = 0;
  bool _showDrivers = false;

  @override
  void didUpdateWidget(CrashDumpView old) {
    super.didUpdateWidget(old);
    if (old.findings != widget.findings) {
      _open = 0;
      _showDrivers = false;
    }
  }

  void _toggle(int index) => setState(() {
        _open = _open == index ? null : index;
        _showDrivers = false;
      });

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final findings = widget.findings;
    final files = findings.files;
    final single = files.length == 1;
    final open = _open;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  PulseTokens.pagePadX,
                  4,
                  PulseTokens.pagePadX,
                  0,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: PulseLink(
                    icon: LucideIcons.arrowLeft,
                    label: texts.dumpBack,
                    onPressed: widget.onBack,
                  ),
                ),
              ),
              PulsePageHeadline(
                title: single
                    ? context.explanations.dumpTitle(files.single.dump)
                    : texts.dumpManyTitle(files.length),
                detail: dumpPeriod(texts, findings),
                actions: [
                  CrashDumpOpenButton(onPressed: widget.onOpenFiles),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  PulseTokens.pagePadX,
                  0,
                  PulseTokens.pagePadX,
                  PulseTokens.spaceLg,
                ),
                child: _SuspicionCard(findings: findings),
              ),
              for (final (index, file) in files.indexed) ...[
                if (!single)
                  _BlueScreenRow(
                    file: file,
                    isOpen: index == open,
                    onToggle: () => _toggle(index),
                  ),
                if (single || index == open)
                  _BlueScreenDetails(
                    file: file,
                    raised: !single,
                    showsDrivers: _showDrivers,
                    onToggleDrivers: () =>
                        setState(() => _showDrivers = !_showDrivers),
                    onCopy: () => widget.onCopy(file),
                  ),
              ],
              _Footer(count: files.length),
            ],
          ),
        ),
      ],
    );
  }
}

/// Lets the user pick dump files.
class CrashDumpOpenButton extends StatelessWidget {
  const CrashDumpOpenButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => PulseButton(
        label: context.l10n.dumpOpen,
        tooltip: context.l10n.dumpOpenTooltip,
        icon: LucideIcons.fileSearch,
        variant: PulseButtonVariant.secondary,
        onPressed: onPressed,
      );
}

/// What the files point to, and what to try first.
class _SuspicionCard extends StatelessWidget {
  const _SuspicionCard({required this.findings});

  static const double _iconSize = 24;
  static const double _washAlpha = 0.08;

  final CrashDumpFindings findings;

  @override
  Widget build(BuildContext context) {
    final words = DumpSuspicionWords.of(context.l10n, findings);
    final (icon, stands) = switch (findings.suspicion) {
      DumpSuspicion.driver => (LucideIcons.cpu, true),
      DumpSuspicion.memorySpeed => (LucideIcons.memoryStick, true),
      DumpSuspicion.differentErrors => (LucideIcons.shuffle, false),
      DumpSuspicion.none => (LucideIcons.circleQuestionMark, false),
    };
    final color = stands ? PulseTokens.warning : PulseTokens.textSecondary;
    final body = _bodyStyle(context);
    return Container(
      padding: const EdgeInsets.all(PulseTokens.spaceMd),
      decoration: BoxDecoration(
        color: stands
            ? PulseTokens.warning.withValues(alpha: _washAlpha)
            : PulseTokens.surface,
        borderRadius: BorderRadius.circular(PulseTokens.radiusLg),
        border: Border.all(
          color: stands
              ? PulseTokens.warning.withValues(alpha: 0.4)
              : PulseTokens.stroke,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: _iconSize, color: color),
          ),
          const SizedBox(width: PulseTokens.spaceMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (words.label.isNotEmpty)
                  Text(words.label, style: body?.copyWith(color: color)),
                SelectableText.rich(
                  TextSpan(
                    text: words.title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.2,
                          color: PulseTokens.textPrimary,
                        ),
                    children: [
                      if (words.maker.isNotEmpty)
                        TextSpan(
                          text: '   ${words.maker}',
                          style: body?.copyWith(
                            color: PulseTokens.textSecondary,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                    ],
                  ),
                ),
                for (final note in words.notes)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      note,
                      style: body?.copyWith(color: PulseTokens.textSecondary),
                    ),
                  ),
                if (words.advice.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      words.advice,
                      style: body?.copyWith(
                        color: PulseTokens.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One of several blue screens: when, which error, which suspect.
class _BlueScreenRow extends StatelessWidget {
  const _BlueScreenRow({
    required this.file,
    required this.isOpen,
    required this.onToggle,
  });

  static const double _timeWidth = 220;

  final CrashDumpFile file;
  final bool isOpen;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final dump = file.dump;
    final body = _bodyStyle(context);
    final time = dumpTime(texts, dump);
    final suspicion = dump.suspectDriver.isNotEmpty
        ? texts.dumpRowSuspect(dump.suspectDriver)
        : dump.memoryAboveRated
            ? texts.dumpMemoryTitle
            : null;
    return Semantics(
      button: true,
      expanded: isOpen,
      child: Material(
        color: isOpen ? PulseTokens.surface : Colors.transparent,
        shape: Border(top: BorderSide(color: PulseTokens.stroke)),
        child: InkWell(
          onTap: onToggle,
          hoverColor: PulseTokens.surface.withValues(alpha: 0.6),
          focusColor: PulseTokens.surfaceHover,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: PulseTokens.pagePadX,
              vertical: PulseTokens.spaceMd,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: _timeWidth,
                  child: Text(
                    time.isEmpty ? file.fileName : time,
                    style: body?.copyWith(
                      color: PulseTokens.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    dumpStopCode(dump),
                    overflow: TextOverflow.ellipsis,
                    style: body?.copyWith(color: PulseTokens.textSecondary),
                  ),
                ),
                const SizedBox(width: PulseTokens.spaceMd),
                Text(
                  suspicion ?? texts.dumpRowNoSuspect,
                  style: body?.copyWith(
                    color: suspicion == null
                        ? PulseTokens.textTertiary
                        : PulseTokens.warning,
                  ),
                ),
                const SizedBox(width: PulseTokens.spaceMd),
                Icon(
                  isOpen ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                  size: PulseTokens.iconLg,
                  color: PulseTokens.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What happened, what helps, the drivers and the details of one blue screen.
class _BlueScreenDetails extends StatelessWidget {
  const _BlueScreenDetails({
    required this.file,
    required this.raised,
    required this.showsDrivers,
    required this.onToggleDrivers,
    required this.onCopy,
  });

  static const double _detailsWidth = 400;

  /// More of them say little: they are further from the crash.
  static const int _maxAtWork = 8;

  final CrashDumpFile file;

  /// Belongs to an open row above it.
  final bool raised;
  final bool showsDrivers;
  final VoidCallback onToggleDrivers;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final dump = file.dump;
    final body = _bodyStyle(context);
    final recommendation = context.explanations.dumpRecommendation(dump);
    final atWork = dump.driversAtWork;
    return ColoredBox(
      color: raised ? PulseTokens.surface : Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          PulseTokens.pagePadX,
          PulseTokens.spaceSm,
          PulseTokens.pagePadX,
          PulseTokens.spaceLg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Heading(texts.crashWhatHappened),
                      SelectableText(
                        context.explanations.dumpSummary(dump),
                        style: body?.copyWith(color: PulseTokens.textSecondary),
                      ),
                      if (recommendation.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _Heading(texts.adviceTitle, color: PulseTokens.warning),
                        SelectableText(
                          recommendation,
                          style: body?.copyWith(color: PulseTokens.textPrimary),
                        ),
                      ],
                      if (atWork.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        _Heading(texts.dumpDriversAtWork),
                        for (final driver in atWork.take(_maxAtWork))
                          _DriverRow(
                            driver,
                            suspected: driver.name == dump.suspectDriver,
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 40),
                SizedBox(
                  width: _detailsWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Heading(texts.crashDetails),
                      PulseFacts(dumpFacts(texts, file)),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 20,
                        children: [
                          PulseLink(
                            label: showsDrivers
                                ? texts.dumpHideDrivers
                                : texts.dumpShowDrivers,
                            onPressed: onToggleDrivers,
                          ),
                          PulseLink(label: texts.crashCopy, onPressed: onCopy),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (showsDrivers) _TechnicalDetails(dump: dump),
          ],
        ),
      ),
    );
  }
}

/// Level 3: the parameters and every driver, as the file has them.
class _TechnicalDetails extends StatelessWidget {
  const _TechnicalDetails({required this.dump});

  static const double _minColumn = 340;

  final CrashDump dump;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final body = _bodyStyle(context)?.copyWith(
      color: PulseTokens.textSecondary,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: PulseTokens.spaceMd),
        _Heading(texts.dumpParameters),
        SelectableText(dump.parameters.join('   '), style: body),
        if (dump.unloadedDrivers.isNotEmpty) ...[
          const SizedBox(height: 14),
          _Heading(texts.dumpUnloadedDrivers),
          SelectableText(dump.unloadedDrivers.join(', '), style: body),
        ],
        const SizedBox(height: 14),
        _Heading(texts.dumpAllDrivers),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns =
                (constraints.maxWidth / _minColumn).floor().clamp(1, 4);
            const gap = PulseTokens.spaceLg;
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              children: [
                for (final driver in dump.drivers)
                  SizedBox(
                    width: width.floorToDouble(),
                    child: _DriverRow(
                      driver,
                      suspected: driver.name == dump.suspectDriver,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _DriverRow extends StatelessWidget {
  const _DriverRow(this.driver, {required this.suspected});

  final CrashDumpDriver driver;
  final bool suspected;

  @override
  Widget build(BuildContext context) {
    final body = _bodyStyle(context);
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: PulseTokens.stroke)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                driver.name,
                overflow: TextOverflow.ellipsis,
                style: body?.copyWith(
                  color: suspected
                      ? PulseTokens.warning
                      : PulseTokens.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                driver.company.isEmpty
                    ? context.l10n.unknown
                    : driver.company,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: body?.copyWith(color: PulseTokens.textTertiary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Semantics(
          header: true,
          child: Text(
            text,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: color ?? PulseTokens.textPrimary,
                ),
          ),
        ),
      );
}

class _Footer extends StatelessWidget {
  const _Footer({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: PulseTokens.stroke)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: PulseTokens.pagePadX,
          vertical: PulseTokens.spaceMd,
        ),
        child: Text(
          [
            texts.dumpReadHere(count),
            if (count > 1) texts.dumpSamePc,
          ].join(' '),
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontSize: 13.5,
                color: PulseTokens.textTertiary,
              ),
        ),
      ),
    );
  }
}

TextStyle? _bodyStyle(BuildContext context) =>
    Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontSize: 14.5,
          height: 1.5,
          letterSpacing: 0,
        );
