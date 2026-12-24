import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/theme/pulse_theme.dart';
import '../../../application/metric_recording_controller.dart';
import '../../../application/moment_controller.dart';
import '../../../application/shell_navigation.dart';
import '../../../l10n/l10n.dart';
import '../../../presentation/components/pulse_button.dart';
import '../../../presentation/health/health_view_models.dart';
import '../../../presentation/health/resource_usage.dart';
import '../../../presentation/health/widgets/process_app_icon.dart';
import '../../../presentation/health/widgets/resource_chart.dart';
import '../../../presentation/settings/settings_category.dart';
import '../../../presentation/utils/pulse_formatters.dart';
import '../metric_history_view.dart';
import '../recorded_apps.dart';

/// The apps behind the picked moment and the picked resource (ADR-018 B3).
/// At *now* it is the last minute PulseService has recorded.
class MomentApps extends StatelessWidget {
  const MomentApps({super.key});

  @override
  Widget build(BuildContext context) {
    final moment = context.watch<MomentController>();
    final kind = moment.resource;
    final time = moment.appsUnixMs;
    final maximum = historyMaximum(kind, moment.history);
    final textTheme = Theme.of(context).textTheme;
    final texts = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MomentColumnHeader(
          title: time == null
              ? texts.momentAppsTitle(kind.name)
              : texts.momentAppsTitleAt(
                  kind.name,
                  PulseFormatters.clockTime(
                    DateTime.fromMillisecondsSinceEpoch(time),
                  ),
                ),
          detail: maximum.label.isEmpty
              ? ''
              : texts.momentFullBar(maximum.label),
        ),
        Expanded(
          child: switch (moment.apps) {
            final apps? => _list(
                texts,
                AppUsage.ranked(apps, kind),
                kind: kind,
                maximum: maximum,
                textTheme: textTheme,
              ),
            null => _Empty(moment: moment),
          },
        ),
      ],
    );
  }

  Widget _list(
    PulseLocalizations texts,
    List<AppUsage> users, {
    required HealthPanelKind kind,
    required ChartMaximum maximum,
    required TextTheme textTheme,
  }) {
    if (users.isEmpty) {
      return _note(textTheme, texts.momentNoApp);
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemExtent: _AppRow.height,
      itemCount: users.length,
      itemBuilder: (context, i) => _AppRow(
        app: users[i],
        name: recordedAppName(texts, users[i]),
        value: formatResource(kind, users[i].shares[kind]!),
        share: users[i].shares[kind]! / maximum.value,
        color: resourceColor(kind),
      ),
    );
  }
}

Widget _note(TextTheme textTheme, String text) => Padding(
      padding: const EdgeInsets.fromLTRB(
        PulseTokens.pagePadX,
        4,
        PulseTokens.pagePadX,
        0,
      ),
      child: Text(
        text,
        style: textTheme.bodyMedium?.copyWith(color: PulseTokens.textTertiary),
      ),
    );

/// Head of a column below the big chart.
class MomentColumnHeader extends StatelessWidget {
  const MomentColumnHeader({
    super.key,
    required this.title,
    required this.detail,
    this.actions = const [],
  });

  static const double height = 48;

  final String title;
  final String detail;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SizedBox(
      height: height,
      child: Padding(
        padding: EdgeInsets.only(
          left: PulseTokens.pagePadX,
          right: actions.isEmpty ? PulseTokens.pagePadX : 20,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: title,
                      style: textTheme.titleMedium?.copyWith(fontSize: 16),
                    ),
                    if (detail.isNotEmpty)
                      TextSpan(
                        text: '   $detail',
                        style: textTheme.bodySmall
                            ?.copyWith(color: PulseTokens.textTertiary),
                      ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.moment});

  final MomentController moment;

  @override
  Widget build(BuildContext context) {
    final recording = context.watch<MetricRecordingController>().recording;
    final textTheme = Theme.of(context).textTheme;
    final texts = context.l10n;
    final history = moment.history;
    if (history == null) {
      return _note(textTheme, moment.error?.call(texts) ?? texts.momentLoading);
    }
    if (moment.point != null) return _note(textTheme, texts.momentLoading);
    if (recording != null && !recording.enabled) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _note(textTheme, texts.momentRecordingOff),
          Padding(
            padding: const EdgeInsets.fromLTRB(PulseTokens.pagePadX, 12, 0, 0),
            child: PulseButton(
              label: texts.momentOpenSettings,
              variant: PulseButtonVariant.secondary,
              onPressed: () => context
                  .read<ShellNavigation>()
                  .openSettings(SettingsCategoryId.privacy),
            ),
          ),
        ],
      );
    }
    return _note(
      textTheme,
      moment.isNow
          ? texts.momentFirstMinute
          : texts.momentNoRecordShort,
    );
  }
}

class _AppRow extends StatelessWidget {
  const _AppRow({
    required this.app,
    required this.name,
    required this.value,
    required this.share,
    required this.color,
  });

  static const double height = 35;
  static const double _iconSize = 18;
  static const double _valueWidth = 92;
  static const double _barHeight = 9;

  final AppUsage app;
  final String name;
  final String value;
  final double share;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyLarge?.copyWith(
      color: app.isRest ? PulseTokens.textSecondary : PulseTokens.textPrimary,
      height: 1.2,
      letterSpacing: 0,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: PulseTokens.pagePadX),
        child: Row(
          children: [
            SizedBox(
              width: _iconSize,
              child: app.isRest
                  ? null
                  : ExcludeSemantics(
                      child: ProcessAppIcon(
                        path: '',
                        name: app.id,
                        size: _iconSize,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 5,
              child: Tooltip(
                message: name,
                waitDuration: const Duration(milliseconds: 600),
                excludeFromSemantics: true,
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 6,
              child: ResourceBar(
                share: share,
                color: color,
                height: _barHeight,
              ),
            ),
            SizedBox(
              width: _valueWidth,
              child: Text(value, textAlign: TextAlign.end, style: style),
            ),
          ],
        ),
      ),
    );
  }
}
