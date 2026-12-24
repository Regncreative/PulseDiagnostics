import 'dart:convert';

import 'package:pulse_protocol/pulse_constants.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/hardware_words.dart';
import '../../l10n/l10n.dart';
import '../crashes/crash_display.dart';
import '../inventory/inventory_records.dart';
import '../privacy/personal_data_redactor.dart';
import '../timeline/timeline_display.dart';
import '../timeline/timeline_export.dart';
import 'report_input.dart';
import 'report_models.dart';

/// The report for other programs: complete, with the values as they were read.
/// The names of the fields are kept between versions.
String reportJson(ReportInput input, {PersonalDataRedactor? redactor}) {
  final payload = _payload(input);
  return const JsonEncoder.withIndent('  ')
      .convert(redactor == null ? payload : redactor.redactJson(payload));
}

/// Like [reportJson], as one or more tables.
String reportCsv(ReportInput input) => switch (input.template) {
      ReportTemplate.timeline => _timelineCsv(input.events),
      ReportTemplate.crashHistory => _crashHistoryCsv(input.crashHistory),
      ReportTemplate.healthSnapshot =>
        _csv(['key', 'value'], [
          for (final (key, value) in _healthRows(input.health)) [key, value],
        ]),
      ReportTemplate.hardwareInventory => _inventoryCsv('pulse-hardware', input),
      ReportTemplate.systemInventory =>
        _inventoryCsv('pulse-system-inventory', input),
      ReportTemplate.serviceInventory ||
      ReportTemplate.driverInventory ||
      ReportTemplate.softwareInventory =>
        _domainCsv(input.inventory[input.template.domains.single]),
      ReportTemplate.diagnostics =>
        throw ArgumentError('CSV is not supported for this report.'),
    };

Map<String, dynamic> _payload(ReportInput input) {
  final template = input.template;
  return {
    'pulse_export': template.fileStem,
    'template': template.name,
    'version': 1,
    'exported_at': DateTime.now().toIso8601String(),
    'pulse_version': kAppVersion,
    'system_identity': {
      for (final (key, value) in _systemIdentity(input)) key: value,
    },
    ...switch (template) {
      ReportTemplate.healthSnapshot => {
          'metrics': {
            for (final (key, value) in _healthRows(input.health)) key: value,
          },
          if (input.health case final health?) ...{
            'info': _infoJson(health.info),
            'sample': _sampleJson(health.sample),
          },
        },
      ReportTemplate.timeline => {
          'count': input.events.length,
          'events': [
            for (final event in input.events) TimelineExport.eventToJson(event),
          ],
        },
      ReportTemplate.crashHistory => {
          'crash_history': _crashHistoryJson(input.crashHistory),
        },
      ReportTemplate.diagnostics => {
          'fields': {
            for (final (key, value) in diagnosticsRows(input)) key: value,
          },
        },
      ReportTemplate.hardwareInventory => {
          'source': _inventorySource,
          ..._domainsJson(input),
        },
      ReportTemplate.systemInventory => {
          'source': _inventorySource,
          'system': _domainsJson(input),
        },
      ReportTemplate.serviceInventory ||
      ReportTemplate.driverInventory ||
      ReportTemplate.softwareInventory =>
        {'inventory': _domainJson(input.inventory[template.domains.single])},
    },
  };
}

const _inventorySource = 'inventory_engine';

/// Windows and what the report is about, at the top of every file.
List<(String, String)> _systemIdentity(ReportInput input) {
  final info = input.health?.info;
  final diagnostics = input.pulse?.service;
  final windows = [
    if (info != null) '${info.windowsEdition} ${info.windowsVersion}'.trim(),
    if (diagnostics != null)
      '${diagnostics.windowsEdition} ${diagnostics.windowsVersion}'.trim(),
    englishTexts.windowsName(input.windowsVersion),
  ].firstWhere((name) => name.isNotEmpty, orElse: () => '');
  final computer = input.events
      .map((e) => e.computerName)
      .firstWhere((name) => name.isNotEmpty, orElse: () => '');
  final board =
      input.inventory[InventoryDomainId.motherboard]?.motherboard.firstOrNull;
  final bios = input.inventory[InventoryDomainId.bios]?.bios.firstOrNull;
  final cpu = input.inventory[InventoryDomainId.cpu]?.cpu.firstOrNull;
  return [
    ('windows', windows),
    ('computer', computer),
    ('motherboard', board?.product ?? ''),
    ('bios_vendor', bios?.vendor ?? ''),
    // The inventory is the source of its own reports (ADR-011).
    ('cpu', cpu?.name ?? info?.cpuModel ?? ''),
    ('gpu', info?.gpuModel ?? ''),
  ].where((row) => row.$2.isNotEmpty).toList();
}

List<(String, String)> _healthRows(HealthSnapshot? health) {
  final sample = health?.sample;
  final info = health?.info;
  if (sample == null && info == null) {
    return const [('status', 'No health snapshot available')];
  }
  final rows = <(String, String)>[];
  if (info != null) {
    rows.addAll([
      ('windows_edition', info.windowsEdition),
      ('windows_version', info.windowsVersion),
      ('cpu_model', info.cpuModel),
      ('gpu_model', info.gpuModel),
      ('installed_ram_bytes', '${info.installedRamBytes}'),
      ('primary_storage_bytes', '${info.primaryStorageBytes}'),
      ('active_network_adapter', info.activeNetworkAdapter),
    ]);
  }
  if (sample != null) {
    rows.addAll([
      ('sample_unix_ms', '${sample.unixMs}'),
      if (sample.hasCpuPercent)
        ('cpu_percent', sample.cpuPercent.toStringAsFixed(1)),
      ('memory_used_bytes', '${sample.memoryUsedBytes}'),
      ('memory_total_bytes', '${sample.memoryTotalBytes}'),
      if (sample.hasGpuPercent)
        ('gpu_percent', sample.gpuPercent.toStringAsFixed(1)),
      // Every hardware GPU (issue #9); gpu_* above is the primary one.
      for (final (index, gpu) in sample.gpus.indexed) ...[
        ('gpu_${index + 1}_name', gpu.name),
        if (gpu.hasPercent)
          ('gpu_${index + 1}_percent', gpu.percent.toStringAsFixed(1)),
        if (gpu.hasDedicatedUsed)
          ('gpu_${index + 1}_dedicated_used_bytes', '${gpu.dedicatedUsedBytes}'),
      ],
      if (sample.hasNetDownloadBps)
        ('net_download_bps', sample.netDownloadBps.toStringAsFixed(0)),
      if (sample.hasNetUploadBps)
        ('net_upload_bps', sample.netUploadBps.toStringAsFixed(0)),
      if (sample.hasDiskReadBps)
        ('disk_read_bps', sample.diskReadBps.toStringAsFixed(0)),
      if (sample.hasDiskWriteBps)
        ('disk_write_bps', sample.diskWriteBps.toStringAsFixed(0)),
      ('disk_used_bytes', '${sample.diskUsedBytes}'),
      ('disk_total_bytes', '${sample.diskTotalBytes}'),
      ('uptime_ms', '${sample.uptimeMs}'),
      if (sample.ipv4.isNotEmpty) ('ipv4', sample.ipv4),
      if (sample.gateway.isNotEmpty) ('gateway', sample.gateway),
    ]);
  }
  return rows;
}

Map<String, dynamic> _infoJson(HealthStaticInfo i) => {
      'windows_edition': i.windowsEdition,
      'windows_version': i.windowsVersion,
      'cpu_model': i.cpuModel,
      'cpu_architecture': i.cpuArchitecture,
      'cpu_cores': i.cpuCores,
      'cpu_logical_processors': i.cpuLogicalProcessors,
      'cpu_base_mhz': i.cpuBaseMhz,
      'gpu_model': i.gpuModel,
      'gpu_vendor': i.gpuVendor,
      'gpu_driver_version': i.gpuDriverVersion,
      'gpu_dedicated_bytes': i.gpuDedicatedBytes,
      'installed_ram_bytes': i.installedRamBytes,
      'primary_storage_bytes': i.primaryStorageBytes,
      'disk_model': i.diskModel,
      'active_network_adapter': i.activeNetworkAdapter,
      'net_mac_address': i.netMacAddress,
    };

Map<String, dynamic> _sampleJson(HealthSample s) => {
      'unix_ms': s.unixMs,
      if (s.hasCpuPercent) 'cpu_percent': s.cpuPercent,
      'memory_used_bytes': s.memoryUsedBytes,
      'memory_total_bytes': s.memoryTotalBytes,
      if (s.hasGpuPercent) 'gpu_percent': s.gpuPercent,
      if (s.gpus.isNotEmpty)
        'gpus': [
          for (final gpu in s.gpus)
            {
              'name': gpu.name,
              'vendor': gpu.vendor,
              'primary': gpu.isPrimary,
              if (gpu.hasPercent) 'percent': gpu.percent,
              'dedicated_total_bytes': gpu.dedicatedTotalBytes,
              if (gpu.hasDedicatedUsed)
                'dedicated_used_bytes': gpu.dedicatedUsedBytes,
              'shared_total_bytes': gpu.sharedTotalBytes,
              if (gpu.hasSharedUsed) 'shared_used_bytes': gpu.sharedUsedBytes,
            },
        ],
      if (s.hasNetDownloadBps) 'net_download_bps': s.netDownloadBps,
      if (s.hasNetUploadBps) 'net_upload_bps': s.netUploadBps,
      if (s.hasDiskReadBps) 'disk_read_bps': s.diskReadBps,
      if (s.hasDiskWriteBps) 'disk_write_bps': s.diskWriteBps,
      'disk_used_bytes': s.diskUsedBytes,
      'disk_total_bytes': s.diskTotalBytes,
      'uptime_ms': s.uptimeMs,
      'ipv4': s.ipv4,
      'gateway': s.gateway,
      'dns': s.dns,
    };

/// One JSON object per crash group, newest first.
Map<String, dynamic> _crashHistoryJson(CrashHistory? history) {
  if (history == null) return {'status': 'No crash history available'};
  String time(int unixMs) =>
      DateTime.fromMillisecondsSinceEpoch(unixMs).toIso8601String();
  return {
    'days': history.days,
    'collected_at': time(history.collectedUnixMs),
    'truncated': history.truncated,
    if (history.unreadableChannels.isNotEmpty)
      'unreadable_logs': history.unreadableChannels,
    'groups': [
      for (final g in history.groups)
        {
          'kind': g.kind.name,
          'title': g.title,
          'summary': g.summary,
          if (g.recommendation.isNotEmpty) 'recommendation': g.recommendation,
          'count': g.count,
          'first': time(g.firstUnixMs),
          'last': time(g.lastUnixMs),
          if (g.subject.isNotEmpty) 'subject': g.subject,
          if (g.moduleName.isNotEmpty)
            'module': {
              'name': g.moduleName,
              if (g.modulePath.isNotEmpty) 'path': g.modulePath,
              'origin': g.moduleOrigin.name,
              if (g.moduleCompany.isNotEmpty) 'company': g.moduleCompany,
            },
          if (g.hasCode) 'code': formatCrashCode(g.code),
          if (g.versions.isNotEmpty)
            'versions': [
              for (final v in g.versions)
                {'version': v.version, 'count': v.count},
            ],
          'events': [
            for (final o in g.recent)
              {
                'time': time(o.timestampUnixMs),
                'log': o.channel,
                'record_id': o.recordId,
                if (o.version.isNotEmpty) 'version': o.version,
              },
          ],
        },
    ],
  };
}

/// One row per crash group, newest first.
String _crashHistoryCsv(CrashHistory? history) {
  if (history == null) return 'status\nNo crash history available\n';
  String time(int unixMs) =>
      DateTime.fromMillisecondsSinceEpoch(unixMs).toIso8601String();
  return _csv(
    const [
      'kind',
      'title',
      'count',
      'first',
      'last',
      'subject',
      'file',
      'file_owner',
      'file_company',
      'code',
      'summary',
      'recommendation',
    ],
    [
      for (final g in history.groups)
        [
          crashKindName(englishTexts, g.kind),
          g.title,
          g.count,
          time(g.firstUnixMs),
          time(g.lastUnixMs),
          g.subject,
          g.moduleName,
          faultingModuleOriginLabel(englishTexts, g.moduleOrigin),
          g.moduleCompany,
          g.hasCode ? formatCrashCode(g.code) : '',
          g.summary,
          g.recommendation,
        ],
    ],
  );
}

String _timelineCsv(List<TimelineEvent> events) => _csv(
      const ['time', 'severity', 'provider', 'title', 'summary'],
      [
        for (final e in events)
          [
            _eventTime(e),
            _severityName(e.severity),
            e.providerName,
            e.displayTitle,
            e.displaySummary,
          ],
      ],
    );

String _eventTime(TimelineEvent event) {
  if (event.timestampIso.isNotEmpty) return event.timestampIso;
  if (event.timestampUnixMs <= 0) return '';
  return DateTime.fromMillisecondsSinceEpoch(event.timestampUnixMs)
      .toIso8601String();
}

String _severityName(int severity) => switch (severity) {
      Severity.critical => 'critical',
      Severity.error => 'error',
      Severity.warning => 'warning',
      Severity.info => 'info',
      Severity.verbose => 'verbose',
      _ => 'unknown',
    };

/// The tables of several parts of the inventory below each other.
String _inventoryCsv(String name, ReportInput input) => [
      '# $name\n# source=$_inventorySource\n',
      for (final domain in input.template.domains)
        '## ${inventoryRecordsName(domain)}\n'
            '${_domainCsv(input.inventory[domain])}',
    ].join('\n');

String _domainCsv(InventoryDomainSnapshot? snapshot) {
  if (snapshot == null) {
    return 'status,status_detail\nerror,No inventory snapshot\n';
  }
  final records = inventoryRecords(snapshot);
  final about = _csv(
    const ['status', 'status_detail', 'generation', 'truncated', 'count'],
    [
      [
        snapshot.status.name,
        snapshot.statusDetail,
        snapshot.generation,
        snapshot.truncated,
        records.rows.length,
      ],
    ],
  );
  return '$about\n${_csv(records.columns, records.rows)}';
}

Map<String, dynamic> _domainsJson(ReportInput input) => {
      for (final domain in input.template.domains)
        inventoryRecordsName(domain): _domainJson(input.inventory[domain]),
    };

Map<String, dynamic> _domainJson(InventoryDomainSnapshot? snapshot) {
  if (snapshot == null) {
    return {'status': 'error', 'status_detail': 'No inventory snapshot'};
  }
  final records = inventoryRecords(snapshot);
  return {
    'domain': snapshot.domain.name,
    'status': snapshot.status.name,
    'status_detail': snapshot.statusDetail,
    'truncated': snapshot.truncated,
    'generation': snapshot.generation,
    'generated_at_unix_ms': snapshot.generatedAtUnixMs,
    'full_resync': snapshot.fullResync,
    'cache_ttl_ms': snapshot.cacheTtlMs,
    'count': records.rows.length,
    inventoryRecordsName(snapshot.domain): [
      for (final row in records.rows)
        {
          for (final (index, value) in row.indexed)
            records.columns[index]: ?value,
        },
    ],
  };
}

String _csv(List<String> columns, List<List<Object?>> rows) => [
      for (final row in [columns, ...rows]) '${row.map(_csvCell).join(',')}\n',
    ].join();

String _csvCell(Object? value) {
  final text = switch (value) {
    null => '',
    List() => value.join('|'),
    _ => '$value',
  };
  return text.contains(RegExp('[,"\r\n]'))
      ? '"${text.replaceAll('"', '""')}"'
      : text;
}

/// Every field of the diagnostics, for a bug report.
List<(String, String)> diagnosticsRows(ReportInput input) {
  final pulse = input.pulse;
  final snap = pulse?.service;
  final status = pulse?.ipc;
  final window = pulse?.window;
  final snapshotError = pulse?.serviceError?.call(englishTexts);
  final rows = <(String, String)>[
    ('pulse_version', kAppVersion),
    if (snapshotError != null && snapshotError.isNotEmpty)
      ('snapshot_error', snapshotError),
  ];
  if (status != null) {
    rows.addAll([
      ('ipc_state', status.state.name),
      ('service_version_client', status.serviceVersion),
      ('reconnect_count', '${status.reconnectCount}'),
      ('messages_sent', '${status.messagesSent}'),
      ('messages_failed', '${status.messagesFailed}'),
      (
        'last_ping_ms',
        status.lastPingLatencyMs?.toString() ?? '—',
      ),
    ]);
  }
  if (window != null) {
    rows.addAll([
      ('client_fps', window.fps?.toStringAsFixed(1) ?? '—'),
      (
        'client_frame_ms',
        window.frameMs?.toStringAsFixed(2) ?? '—',
      ),
      ('client_rss_bytes', window.rssBytes?.toString() ?? '—'),
    ]);
  }
  if (snap != null) {
    rows.addAll([
      ('service_version', snap.serviceVersion),
      ('protocol_version', '${snap.protocolVersion}'),
      ('build_version', snap.buildVersion),
      ('git_commit', snap.gitCommit),
      ('run_mode', snap.runMode),
      ('service_pid', '${snap.servicePid}'),
      ('service_uptime_ms', '${snap.serviceUptimeMs}'),
      ('windows_edition', snap.windowsEdition),
      ('windows_version', snap.windowsVersion),
      ('executable_path', snap.executablePath),
      ('install_path', snap.installPath),
      ('scm_state', snap.scmState),
      ('scm_startup_type', snap.scmStartupType),
      ('live_subscribed', '${snap.liveSubscribed}'),
      ('live_channel', snap.liveChannel),
      ('live_events_pushed', '${snap.liveEventsPushed}'),
      ('live_events_dropped', '${snap.liveEventsDropped}'),
      ('live_queue', '${snap.liveQueueDepth}/${snap.liveQueueCapacity}'),
      if (snap.hasCpuPercent)
        ('service_cpu_percent', snap.cpuPercent.toStringAsFixed(1)),
      ('working_set_bytes', '${snap.workingSetBytes}'),
      ('thread_count', '${snap.threadCount}'),
      ('handle_count', '${snap.handleCount}'),
      ('health_monitoring_active', '${snap.healthMonitoringActive}'),
      ('health_sample_rate_hz', snap.healthSampleRateHz.toStringAsFixed(1)),
      ('network_etw_running', '${snap.networkEtwRunning}'),
      if (snap.networkEtwLastError.isNotEmpty)
        ('network_etw_last_error', snap.networkEtwLastError),
      ('stage_event_log', '${snap.stageEventLog}'),
      ('stage_collector', '${snap.stageCollector}'),
      ('stage_intelligence', '${snap.stageIntelligence}'),
      ('stage_ipc', '${snap.stageIpc}'),
    ]);
  }
  return rows;
}
