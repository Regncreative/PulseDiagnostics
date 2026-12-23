import '../../platform/export_writer.dart';

/// Maps technical IPC / transport failures to calm, user-facing copy.
abstract final class PulseUserErrors {
  static String fromObject(Object error) {
    if (error is ExportWriteException) return error.message;
    final raw = error.toString();
    return fromMessage(raw);
  }

  static String fromMessage(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('timeout')) {
      return 'The service took too long to respond. Pulse will keep trying.';
    }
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
      return 'PulseService is offline. Start it to resume observation.';
    }
    if (lower.contains('protocol') || lower.contains('version')) {
      return 'Pulse and PulseService protocol versions do not match.';
    }
    if (lower.contains('unsupported') ||
        lower.contains('only the system') ||
        lower.contains('diagnostics event log channel set')) {
      return 'That channel is not available in this build.';
    }
    if (lower.contains('another diagnostics action') ||
        lower.contains('another service action')) {
      return 'Wait for the current action to finish.';
    }
    // Keep "you said No" apart from "Windows refused": the old single
    // message hid policy / security-software blocks behind a consent prompt.
    if (lower.contains('administrator approval was cancelled')) {
      return 'The administrator prompt was cancelled. PulseService was not changed.';
    }
    if (lower.contains('windows blocked the administrator request')) {
      return 'Windows blocked the administrator request (error 5). A security '
          'policy or security software may be preventing Pulse from controlling '
          'PulseService. You can use Services (services.msc) instead.';
    }
    if (lower.contains('not installed') ||
        lower.contains('not registered by this store') ||
        lower.contains('repair or reinstall pulse diagnostics from the microsoft store')) {
      if (lower.contains('store')) {
        return 'PulseService is registered by the Store package. '
            'Repair or reinstall Pulse Diagnostics from the Microsoft Store.';
      }
      return 'PulseService is not installed. Use Repair / Install service.';
    }
    if (lower.contains('pulseservice.exe was not found') ||
        lower.contains('pulseservice.exe is missing') ||
        lower.contains('could not locate the installed pulseservice') ||
        lower.contains('could not locate pulseservice in this store')) {
      if (lower.contains('store')) {
        return 'PulseService is missing from this Store package. '
            'Repair or reinstall Pulse Diagnostics from the Microsoft Store.';
      }
      return 'PulseService.exe is missing from the install folder. '
          'Reinstall Pulse, then try Repair / Install service.';
    }
    // Strip StateError / Exception wrappers when present.
    final cleaned = raw
        .replaceFirst(RegExp(r'^Bad state:\s*'), '')
        .replaceFirst(RegExp(r'^Exception:\s*'), '')
        .replaceFirst(RegExp(r'^StateError:\s*'), '')
        .trim();
    if (cleaned.length > 160) {
      return '${cleaned.substring(0, 157)}…';
    }
    return cleaned.isEmpty
        ? 'Something went wrong talking to PulseService.'
        : cleaned;
  }
}
