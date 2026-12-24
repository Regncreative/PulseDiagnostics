import 'package:pulse_protocol/pulse_constants.dart';

import '../../l10n/l10n.dart';
import 'pulse_measurements.dart';

/// Everything Pulse knows about itself as plain text, in English for whoever
/// reads a bug report.
String diagnosticsText(PulseMeasurements measured) {
  final s = measured.service;
  final st = measured.ipc;
  final window = measured.window;
  final buf = StringBuffer()
    ..writeln('Pulse Diagnostics')
    ..writeln('App: $kAppVersion')
    ..writeln('Protocol: ${s?.protocolVersion ?? kProtocolVersion}')
    ..writeln('IPC state: ${st.state.name}')
    ..writeln(
        'Service version: ${s?.serviceVersion.isNotEmpty == true ? s!.serviceVersion : (st.serviceVersion.isEmpty ? '—' : st.serviceVersion)}')
    ..writeln(
        'Build version: ${s?.buildVersion.isNotEmpty == true ? s!.buildVersion : '—'}')
    ..writeln(
        'Git commit: ${s?.gitCommit.isNotEmpty == true ? s!.gitCommit : '—'}')
    ..writeln(
        'Executable: ${s?.executablePath.isNotEmpty == true ? s!.executablePath : '—'}')
    ..writeln(
        'Install path: ${s?.installPath.isNotEmpty == true ? s!.installPath : '—'}')
    ..writeln(
        'SHA256: ${s?.binarySha256.isNotEmpty == true ? s!.binarySha256 : '—'}')
    ..writeln(
        'SCM: ${s?.scmState.isNotEmpty == true ? s!.scmState : '—'} / ${s?.scmStartupType.isNotEmpty == true ? s!.scmStartupType : '—'}')
    ..writeln('Client reconnects: ${st.reconnectCount}')
    ..writeln('Last ping: ${st.lastPingLatencyMs ?? '—'} ms')
    ..writeln('Snapshot RPC: ${measured.snapshotMs ?? '—'} ms')
    ..writeln(
        'Avg ping: ${st.avgPingLatencyMs?.toStringAsFixed(1) ?? '—'} ms')
    ..writeln('Messages sent: ${st.messagesSent}')
    ..writeln('Messages failed: ${st.messagesFailed}')
    ..writeln('Client FPS: ${window.fps?.toStringAsFixed(1) ?? '—'}')
    ..writeln(
        'Client frame ms: ${window.frameMs?.toStringAsFixed(2) ?? '—'}')
    ..writeln('Client RSS: ${window.rssBytes ?? '—'}');
  if (s != null) {
    buf
      ..writeln('Run mode: ${s.runMode}')
      ..writeln('Service uptime ms: ${s.serviceUptimeMs}')
      ..writeln('Windows: ${s.windowsEdition} ${s.windowsVersion}'.trim())
      ..writeln('Live subscribed: ${s.liveSubscribed}')
      ..writeln('Live channel: ${s.liveChannel}')
      ..writeln('Live events pushed: ${s.liveEventsPushed}')
      ..writeln('Live dropped: ${s.liveEventsDropped}')
      ..writeln('Queue: ${s.liveQueueDepth}/${s.liveQueueCapacity}')
      ..writeln(
          'Service CPU: ${s.hasCpuPercent ? '${s.cpuPercent.toStringAsFixed(1)}%' : '—'}')
      ..writeln('Working set: ${s.workingSetBytes}')
      ..writeln('Threads: ${s.threadCount} Handles: ${s.handleCount}')
      ..writeln('IPC bytes rx/tx: ${s.ipcBytesReceived}/${s.ipcBytesSent}')
      ..writeln(
          'IPC msg/s: ${s.hasIpcMessagesPerSec ? s.ipcMessagesPerSec.toStringAsFixed(1) : '—'}')
      ..writeln(
          'IPC bytes/s: ${s.hasIpcBytesPerSec ? s.ipcBytesPerSec.toStringAsFixed(0) : '—'}')
      ..writeln('Health monitoring: ${s.healthMonitoringActive}')
      ..writeln('Health sample Hz: ${s.healthSampleRateHz}')
      ..writeln('Network ETW: ${s.networkEtwRunning}')
      ..writeln(
          'Network ETW error: ${s.networkEtwLastError.isEmpty ? '—' : s.networkEtwLastError}');
  } else if (measured.serviceError case final error?) {
    buf.writeln('Snapshot error: ${error(englishTexts)}');
  }
  if (measured.reconnects.isNotEmpty) {
    buf.writeln('Reconnect history:');
    for (final e in measured.reconnects.reversed) {
      buf.writeln(
          '  ${DateTime.fromMillisecondsSinceEpoch(e.unixMs).toLocal()} — ${e.reason}');
    }
  }
  return buf.toString();
}
