import '../../l10n/l10n.dart';

/// Maps technical IPC / transport failures to calm, user-facing copy.
abstract final class PulseUserErrors {
  static LocalText fromObject(Object error) => error is ExplainedException
      ? error.message
      : fromMessage(error.toString());

  static LocalText fromMessage(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('timeout')) return (texts) => texts.errorTimeout;
    if (lower.contains('createfile') ||
        lower.contains('named pipe') ||
        (lower.contains('pipe') &&
            (lower.contains('2') ||
                lower.contains('fail') ||
                lower.contains('error') ||
                lower.contains('broken'))) ||
        lower.contains('offline') ||
        lower.contains('not connected') ||
        lower.contains('disconnected')) {
      return (texts) => texts.errorServiceOffline;
    }
    if (lower.contains('protocol') || lower.contains('version')) {
      return (texts) => texts.errorVersions;
    }
    if (lower.contains('unsupported') ||
        lower.contains('only the system') ||
        lower.contains('diagnostics event log channel set')) {
      return (texts) => texts.errorChannel;
    }
    if (lower.contains('another diagnostics action') ||
        lower.contains('another service action')) {
      return (texts) => texts.errorBusy;
    }
    // Strip StateError / Exception wrappers when present.
    final cleaned = raw
        .replaceFirst(RegExp(r'^Bad state:\s*'), '')
        .replaceFirst(RegExp(r'^Exception:\s*'), '')
        .replaceFirst(RegExp(r'^StateError:\s*'), '')
        .trim();
    if (cleaned.isEmpty) return (texts) => texts.errorOther;
    return (_) =>
        cleaned.length > 160 ? '${cleaned.substring(0, 157)}…' : cleaned;
  }
}
