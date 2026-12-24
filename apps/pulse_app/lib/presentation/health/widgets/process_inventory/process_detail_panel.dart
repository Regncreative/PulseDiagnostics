import 'package:material_ui/material_ui.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../../../app/theme/pulse_theme.dart';
import '../../../../application/process_details_loader.dart';
import '../../../../l10n/l10n.dart';
import '../../health_view_models.dart';
import '../process_app_icon.dart';
import 'process_display_name.dart';

/// Detail sheet for a selected process (lazy enrichment from service).
class ProcessDetailPanel extends StatelessWidget {
  const ProcessDetailPanel({
    super.key,
    required this.entry,
    required this.details,
    this.access = ProcessDetailsAccess.open,
    required this.loading,
    required this.error,
    required this.onClose,
    this.compact = false,
  });

  final HealthProcessEntry entry;
  final ProcessDetails? details;
  final ProcessDetailsAccess access;
  final bool loading;
  final LocalText? error;
  final VoidCallback onClose;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final texts = context.l10n;
    final imageName = entry.name.trim().isEmpty ? kUnavailableDash : entry.name;
    final d = details;
    final product = (d?.hasProductName == true &&
            (d?.productName.isNotEmpty ?? false))
        ? d!.productName
        : null;
    final labels = ProcessDisplayNames.splitLabels(
      texts,
      imageName: imageName,
      productName: product,
    );
    final primaryTitle = labels.primary;
    final secondaryTitle = labels.secondary;
    final path = _field(
      texts,
      available: d?.hasPath == true && (d?.path.isNotEmpty ?? false),
      value: d?.path,
      fallback: entry.path.isNotEmpty ? entry.path : null,
    );
    final publisher = _field(
      texts,
      available: d?.hasCompany == true && (d?.company.isNotEmpty ?? false),
      value: d?.company,
    );
    final cmdline = _field(
      texts,
      available:
          d?.hasCommandLine == true && (d?.commandLine.isNotEmpty ?? false),
      value: d?.commandLine,
    );
    final createMs = d?.hasCreateTime == true
        ? d!.createTimeUnixMs
        : (entry.hasCreateTime ? entry.createTimeUnixMs : 0);
    final createLabel = createMs > 0
        ? DateTime.fromMillisecondsSinceEpoch(createMs).toLocal().toString()
        : texts.processNotAvailable;
    final threads = d?.threadCount ?? entry.threadCount;
    final handles = d?.handleCount ?? entry.handleCount;
    final parentPid = d?.hasParentPid == true
        ? '${d!.parentPid}'
        : texts.processNotAvailable;
    final parentName = _field(
      texts,
      available: d?.hasParentName == true && (d?.parentName.isNotEmpty ?? false),
      value: d?.parentName,
    );
    final user = _field(
      texts,
      available: d?.hasUser == true && (d?.user.isNotEmpty ?? false),
      value: d?.user,
    );
    final integrity = _field(
      texts,
      available: d?.hasIntegrityLevel == true &&
          (d?.integrityLevel.isNotEmpty ?? false),
      // The language files know the levels without a space.
      value: d == null
          ? null
          : texts.integrityLevel(d.integrityLevel.replaceAll(' ', '')),
    );
    final elevated = d?.hasElevated == true
        ? (d!.elevated ? texts.valueYes : texts.valueNo)
        : texts.processNotAvailable;
    final arch = _field(
      texts,
      available:
          d?.hasArchitecture == true && (d?.architecture.isNotEmpty ?? false),
      value: d?.architecture,
    );

    final note = switch (access) {
      ProcessDetailsAccess.open => null,
      ProcessDetailsAccess.protected => texts.processProtected,
      ProcessDetailsAccess.failed => texts.processReadFailed,
    };

    return Container(
      decoration: BoxDecoration(
        color: PulseTokens.sidebarSolid.withValues(alpha: 0.96),
        border: Border(
          top: BorderSide(color: PulseTokens.strokeSubtle),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        compact ? 10 : 14,
        compact ? 8 : 12,
        compact ? 6 : 10,
        compact ? 8 : 12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ProcessAppIcon(
                path: entry.path,
                name: imageName,
                pid: entry.pid,
                size: 20,
              ),
              SizedBox(width: compact ? 8 : 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      primaryTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    if (secondaryTitle != null)
                      Text(
                        secondaryTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: PulseTokens.textTertiary,
                            ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: texts.actionClose,
                onPressed: onClose,
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
          if (loading) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(minHeight: 2),
          ],
          if (error != null) ...[
            const SizedBox(height: 6),
            Text(
              error!(texts),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: PulseTokens.error,
                  ),
            ),
          ],
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              children: [
                if (d != null && note != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      note,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: PulseTokens.textSecondary,
                          ),
                    ),
                  ),
                _kv(context, 'PID', '${entry.pid}'),
                _kv(context, texts.processParentId, parentPid),
                _kv(context, texts.processParent, parentName),
                _kv(
                  context,
                  texts.processThreads,
                  threads > 0 ? '$threads' : texts.processNotAvailable,
                ),
                _kv(
                  context,
                  texts.processHandles,
                  handles > 0 ? '$handles' : texts.processNotAvailable,
                ),
                _kv(context, texts.processExecutable, imageName),
                _kv(context, texts.processExecutablePath, path),
                _kv(context, texts.processPublisher, publisher),
                _kv(context, texts.processUser, user),
                _kv(context, texts.processIntegrity, integrity),
                _kv(context, texts.processElevated, elevated),
                _kv(context, texts.detailsArchitecture, arch),
                _kv(context, texts.processStartTime, createLabel),
                _kv(context, texts.processCommandLine, cmdline),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _field(
    PulseLocalizations texts, {
    required bool available,
    String? value,
    String? fallback,
  }) {
    if (available && value != null && value.trim().isNotEmpty) {
      return value.trim();
    }
    if (fallback != null && fallback.trim().isNotEmpty) {
      return fallback.trim();
    }
    return texts.processNotAvailable;
  }

  Widget _kv(BuildContext context, String label, String value) {
    final texts = context.l10n;
    final missing =
        value == texts.processNotAvailable || value == kUnavailableDash;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: PulseTokens.textTertiary,
                ),
          ),
          const SizedBox(height: 2),
          SelectableText(
            value,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: missing
                      ? PulseTokens.textDisabled
                      : PulseTokens.textPrimary,
                ),
          ),
        ],
      ),
    );
  }
}
