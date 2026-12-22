import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/presentation/reports/report_exporter.dart';
import 'package:pulse/presentation/reports/report_models.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ReportExporter JSON', () {
    test('encodes health snapshot metrics', () {
      final health = HealthSnapshot(
        info: HealthStaticInfo(
          windowsEdition: 'Windows 11 Pro',
          windowsVersion: '24H2',
          cpuModel: 'Test CPU',
          gpuModel: 'Test GPU',
          installedRamBytes: 16 * 1024 * 1024 * 1024,
        ),
        sample: HealthSample(
          unixMs: 1700000000000,
          hasCpuPercent: true,
          cpuPercent: 42.5,
          memoryUsedBytes: 8 * 1024 * 1024 * 1024,
          memoryTotalBytes: 16 * 1024 * 1024 * 1024,
        ),
      );

      final json = ReportExporter.buildJson(
        ReportExportInput(
          template: ReportTemplate.healthSnapshot,
          format: ReportFormat.json,
          health: health,
        ),
      );

      expect(json, contains('"pulse_export": "pulse-health"'));
      expect(json, contains('"template": "healthSnapshot"'));
      expect(json, contains('Test CPU'));
      expect(json, contains('42.5'));
      expect(json, contains('cpu_percent'));
    });

    test('masks personal details when a redactor is given', () {
      final input = ReportExportInput(
        template: ReportTemplate.systemInventory,
        format: ReportFormat.json,
        events: [
          TimelineEvent(
            eventId: 'e1',
            computerName: 'SHOP-PC',
            summary: r'Crash in C:\Users\jane\app.exe',
          ),
        ],
        inventoryStorage: InventoryDomainSnapshot(
          domain: InventoryDomainId.storage,
          storage: [
            InventoryStorageEntry(
              id: 'disk0',
              model: 'Test SSD',
              serialNumber: 'S5GXNX0T123456',
            ),
          ],
        ),
      );
      final exporter = ReportExporter();
      final json = ReportExporter.buildJson(
        input,
        redactor: exporter.redactorFor(input),
      );
      expect(json, isNot(contains('S5GXNX0T123456')));
      expect(json, contains('[serial]'));
      expect(json, contains('Test SSD'));

      final timeline = ReportExportInput(
        template: ReportTemplate.timeline,
        format: ReportFormat.json,
        events: input.events,
      );
      final timelineJson = ReportExporter.buildJson(
        timeline,
        redactor: exporter.redactorFor(timeline),
      );
      expect(timelineJson, isNot(contains('SHOP-PC')));
      expect(timelineJson, isNot(contains('jane')));
      expect(timelineJson, contains('[computer]'));
    });

    test('masks accounts of other PCs in every text format', () {
      final exporter = ReportExporter();
      for (final format in [
        ReportFormat.json,
        ReportFormat.csv,
        ReportFormat.html,
      ]) {
        final input = ReportExportInput(
          template: ReportTemplate.timeline,
          format: format,
          events: [
            TimelineEvent(
              eventId: 'e1',
              computerName: 'SHOP-PC',
              summary: r'SHOP-PC\alice restarted the PC.',
              message: 'Account Name:\t\talice\r\nAccount Domain:\tSHOP-PC',
            ),
          ],
        );
        final redactor = exporter.redactorFor(input)!;
        final text = switch (format) {
          ReportFormat.json =>
            ReportExporter.buildJson(input, redactor: redactor),
          ReportFormat.csv => redactor.redact(ReportExporter.buildCsv(input)),
          _ => redactor.redact(ReportExporter.buildHtml(input)),
        };
        expect(text, isNot(contains('alice')), reason: format.name);
        expect(text, isNot(contains('SHOP-PC')), reason: format.name);
        expect(text, contains('[user] restarted the PC.'), reason: format.name);
      }
    });

    /// The report as text, masked the way [ReportExporter.export] does it.
    String exported(ReportExportInput input, {ReportExporter? exporter}) {
      final redactor = (exporter ?? ReportExporter()).redactorFor(input);
      String clean(String text) => redactor?.redact(text) ?? text;
      return switch (input.format) {
        ReportFormat.json =>
          ReportExporter.buildJson(input, redactor: redactor),
        ReportFormat.csv => clean(ReportExporter.buildCsv(input)),
        _ => clean(ReportExporter.buildHtml(input)),
      };
    }

    const textFormats = [ReportFormat.json, ReportFormat.csv, ReportFormat.html];

    test('masks computers that only an event field names', () {
      for (final format in textFormats) {
        final text = exported(ReportExportInput(
          template: ReportTemplate.timeline,
          format: format,
          events: [
            TimelineEvent(
              eventId: 'e1',
              computerName: 'SHOP-PC',
              providerName: 'Microsoft-Windows-Security-Auditing',
              winEventId: 4776,
              summary: 'FRONTDESK checked the credentials of an account.',
              message: 'Source Workstation:\tFRONTDESK\r\nError Code:\t0x0',
              rawXml: '<Event><EventData>'
                  "<Data Name='Workstation'>FRONTDESK</Data>"
                  '</EventData></Event>',
            ),
          ],
        ));
        expect(text, isNot(contains('FRONTDESK')), reason: format.name);
        expect(text, contains('[computer] checked'), reason: format.name);
      }
    });

    group('of services', () {
      ReportExportInput services(ReportFormat format) => ReportExportInput(
            template: ReportTemplate.serviceInventory,
            format: format,
            inventory: InventoryDomainSnapshot(
              domain: InventoryDomainId.services,
              services: [
                for (final (id, account) in [
                  ('Orders', r'.\alice'),
                  ('Archive', r'SHOP-PC\bob'),
                  ('Mirror', r'CONTOSO\carol'),
                  ('Nightly', r'.\backup'),
                  ('Farm', r'CONTOSO\svc-farm$'),
                  ('Spooler', 'LocalSystem'),
                  ('Dhcp', r'NT AUTHORITY\LocalService'),
                  ('Dnscache', r'NT Authority\NetworkService'),
                  ('MSSQLSERVER', r'NT SERVICE\MSSQLSERVER'),
                ])
                  InventoryServiceEntry(
                    id: id,
                    displayName: '$id service',
                    account: account,
                    description: 'Makes a backup.',
                  ),
              ],
            ),
          );

      test('masks their accounts, not the built-in ones', () {
        for (final format in textFormats) {
          final text = exported(services(format));
          for (final name in [
            'alice',
            'SHOP-PC',
            'bob',
            'CONTOSO',
            'carol',
            r'\backup',
            'svc-farm',
          ]) {
            expect(text, isNot(contains(name)), reason: '${format.name} $name');
          }
          final slash = format == ReportFormat.json ? r'\\' : r'\';
          for (final kept in [
            '.$slash[user]',
            '[computer]$slash[user]',
            'LocalSystem',
            'NT AUTHORITY${slash}LocalService',
            'NT Authority${slash}NetworkService',
            'NT SERVICE${slash}MSSQLSERVER',
            'Orders service',
            if (format != ReportFormat.html) 'Makes a backup.',
          ]) {
            expect(text, contains(kept), reason: '${format.name} $kept');
          }
        }
      });

      test('keeps their accounts when masking is off', () async {
        SharedPreferences.setMockInitialValues({});
        final settings = SettingsController(logger: AppLogger());
        await settings.load();
        await settings.setMaskPersonalDataInExports(false);
        final exporter = ReportExporter(settings: settings);
        for (final format in textFormats) {
          final text = exported(services(format), exporter: exporter);
          for (final name in ['alice', 'SHOP-PC', 'carol', 'svc-farm']) {
            expect(text, contains(name), reason: '${format.name} $name');
          }
        }
      });
    });

    test('encodes timeline events', () {
      final events = [
        TimelineEvent(
          eventId: 'e1',
          title: 'Explorer restarted',
          summary: 'Windows restarted Explorer.',
          severity: Severity.warning,
          providerName: 'Application Error',
          timestampIso: '2026-08-01T12:00:00Z',
        ),
      ];

      final json = ReportExporter.buildJson(
        ReportExportInput(
          template: ReportTemplate.timeline,
          format: ReportFormat.json,
          events: events,
        ),
      );

      expect(json, contains('"count": 1'));
      expect(json, contains('Explorer restarted'));
      expect(json, contains('warning'));
      expect(json, contains('Application Error'));
    });

    test('encodes diagnostics fields', () {
      final snap = DiagnosticsSnapshot(
        serviceVersion: '0.1.3',
        protocolVersion: 1,
        runMode: 'service',
        windowsEdition: 'Windows 11',
        liveSubscribed: true,
        liveChannel: 'System',
      );

      final json = ReportExporter.buildJson(
        ReportExportInput(
          template: ReportTemplate.diagnostics,
          format: ReportFormat.json,
          diagnostics: snap,
        ),
      );

      expect(json, contains('"template": "diagnostics"'));
      expect(json, contains('0.1.3'));
      expect(json, contains('live_subscribed'));
      expect(json, contains('System'));
    });

    test('encodes hardware inventory from Inventory USB/PCI', () {
      final json = ReportExporter.buildJson(
        ReportExportInput(
          template: ReportTemplate.hardwareInventory,
          format: ReportFormat.json,
          inventoryUsb: InventoryDomainSnapshot(
            domain: InventoryDomainId.usb,
            status: InventoryStatus.available,
            generation: 1,
            usb: [
              InventoryUsbEntry(
                id: r'USB\VID_1234&PID_5678\1',
                description: 'Test USB Device',
                manufacturer: 'PulseLab',
              ),
            ],
          ),
          inventoryPci: InventoryDomainSnapshot(
            domain: InventoryDomainId.pci,
            status: InventoryStatus.available,
            generation: 2,
            pci: [
              InventoryPciEntry(
                id: r'PCI\VEN_10DE&DEV_2684\0',
                description: 'Test GPU',
                hardwareId: r'PCI\VEN_10DE&DEV_2684',
              ),
            ],
          ),
        ),
      );

      expect(json, contains('"pulse_export": "pulse-hardware"'));
      expect(json, contains('"source": "inventory_engine"'));
      expect(json, contains('Test USB Device'));
      expect(json, contains('Test GPU'));
      expect(json, isNot(contains('Ryzen')));
    });

    test('encodes system inventory from Inventory P2 domains, not Health',
        () {
      final json = ReportExporter.buildJson(
        ReportExportInput(
          template: ReportTemplate.systemInventory,
          format: ReportFormat.json,
          // Health present but must NOT be the identity source for this
          // template — System Inventory identity must come from Inventory.
          health: HealthSnapshot(
            info: HealthStaticInfo(cpuModel: 'Health CPU (must not appear)'),
          ),
          inventoryMotherboard: InventoryDomainSnapshot(
            domain: InventoryDomainId.motherboard,
            status: InventoryStatus.available,
            generation: 1,
            motherboard: [
              InventoryMotherboardEntry(
                id: 'motherboard',
                manufacturer: 'PulseLab',
                product: 'Test Board X570',
              ),
            ],
          ),
          inventoryCpu: InventoryDomainSnapshot(
            domain: InventoryDomainId.cpu,
            status: InventoryStatus.available,
            generation: 2,
            cpu: [
              InventoryCpuEntry(
                id: 'cpu',
                name: 'Test CPU 9000X',
                manufacturer: 'PulseLab',
                hasPhysicalCores: true,
                physicalCores: 8,
              ),
            ],
          ),
        ),
      );

      expect(json, contains('"pulse_export": "pulse-system-inventory"'));
      expect(json, contains('"source": "inventory_engine"'));
      expect(json, contains('Test Board X570'));
      expect(json, contains('Test CPU 9000X'));
      expect(json, isNot(contains('Health CPU')));
    });
  });

  group('ReportExporter CSV', () {
    test('timeline CSV has required columns and escaped cells', () {
      final events = [
        TimelineEvent(
          title: 'Title, with comma',
          summary: 'Summary "quoted"',
          severity: Severity.error,
          providerName: 'Provider',
          timestampIso: '2026-08-01T12:00:00Z',
        ),
      ];

      final csv = ReportExporter.buildCsv(
        ReportExportInput(
          template: ReportTemplate.timeline,
          format: ReportFormat.csv,
          events: events,
        ),
      );

      expect(csv, startsWith('time,severity,provider,title,summary\n'));
      expect(csv, contains('error'));
      expect(csv, contains('Provider'));
      expect(csv, contains('"Title, with comma"'));
      expect(csv, contains('"Summary ""quoted"""'));
    });

    test('health CSV is key,value rows', () {
      final health = HealthSnapshot(
        sample: HealthSample(
          hasCpuPercent: true,
          cpuPercent: 10,
          memoryUsedBytes: 100,
          memoryTotalBytes: 200,
        ),
      );

      final csv = ReportExporter.buildCsv(
        ReportExportInput(
          template: ReportTemplate.healthSnapshot,
          format: ReportFormat.csv,
          health: health,
        ),
      );

      expect(csv, startsWith('key,value\n'));
      expect(csv, contains('cpu_percent,10.0'));
      expect(csv, contains('memory_used_bytes,100'));
    });

    test('hardware CSV uses Inventory USB/PCI catalogs', () {
      final csv = ReportExporter.buildCsv(
        ReportExportInput(
          template: ReportTemplate.hardwareInventory,
          format: ReportFormat.csv,
          inventoryUsb: InventoryDomainSnapshot(
            domain: InventoryDomainId.usb,
            status: InventoryStatus.available,
            usb: [
              InventoryUsbEntry(id: r'USB\VID_1\1', description: 'Hub'),
            ],
          ),
          inventoryPci: InventoryDomainSnapshot(
            domain: InventoryDomainId.pci,
            status: InventoryStatus.partial,
            statusDetail: 'truncated',
            truncated: true,
            pci: [
              InventoryPciEntry(id: r'PCI\VEN_1\0', description: 'Bridge'),
            ],
          ),
        ),
      );

      expect(csv, contains('source=inventory_engine'));
      expect(csv, contains('## usb'));
      expect(csv, contains('## pci'));
      expect(csv, contains('Hub'));
      expect(csv, contains('Bridge'));
    });

    test('service inventory CSV uses Inventory Engine rows', () {
      final csv = ReportExporter.buildCsv(
        ReportExportInput(
          template: ReportTemplate.serviceInventory,
          format: ReportFormat.csv,
          inventory: InventoryDomainSnapshot(
            domain: InventoryDomainId.services,
            status: InventoryStatus.available,
            generation: 3,
            services: [
              InventoryServiceEntry(
                id: 'EventLog',
                displayName: 'Windows Event Log',
                state: 'running',
                startType: 'automatic',
              ),
            ],
          ),
        ),
      );

      expect(csv, contains('status,status_detail,generation,truncated,count'));
      expect(csv, contains('EventLog'));
      expect(csv, contains('Windows Event Log'));
    });

    test('system inventory CSV covers all six P2 domains', () {
      final csv = ReportExporter.buildCsv(
        ReportExportInput(
          template: ReportTemplate.systemInventory,
          format: ReportFormat.csv,
          inventoryMotherboard: InventoryDomainSnapshot(
            domain: InventoryDomainId.motherboard,
            status: InventoryStatus.available,
            motherboard: [
              InventoryMotherboardEntry(id: 'motherboard', product: 'Board'),
            ],
          ),
          inventoryStorage: InventoryDomainSnapshot(
            domain: InventoryDomainId.storage,
            status: InventoryStatus.available,
            storage: [
              InventoryStorageEntry(id: r'disk\0', model: 'Test SSD'),
            ],
          ),
        ),
      );

      expect(csv, contains('source=inventory_engine'));
      expect(csv, contains('## motherboard'));
      expect(csv, contains('## bios'));
      expect(csv, contains('## cpu'));
      expect(csv, contains('## memory_modules'));
      expect(csv, contains('## storage'));
      expect(csv, contains('## network_adapters'));
      expect(csv, contains('Board'));
      expect(csv, contains('Test SSD'));
    });

    test('diagnostics rejects CSV', () {
      expect(
        () => ReportExporter.buildCsv(
          const ReportExportInput(
            template: ReportTemplate.diagnostics,
            format: ReportFormat.csv,
          ),
        ),
        throwsArgumentError,
      );
    });
  });

  test('ReportTemplate.supportsCsv matches plan', () {
    expect(ReportTemplate.healthSnapshot.supportsCsv, isTrue);
    expect(ReportTemplate.timeline.supportsCsv, isTrue);
    expect(ReportTemplate.hardwareInventory.supportsCsv, isTrue);
    expect(ReportTemplate.systemInventory.supportsCsv, isTrue);
    expect(ReportTemplate.diagnostics.supportsCsv, isFalse);
  });

  test('ReportTemplate.systemInventory uses the Inventory Engine', () {
    expect(ReportTemplate.systemInventory.usesInventoryEngine, isTrue);
    expect(ReportTemplate.systemInventory.inventoryDomain, isNull);
    expect(ReportTemplateX.systemInventoryDomains, [
      InventoryDomainId.motherboard,
      InventoryDomainId.bios,
      InventoryDomainId.cpu,
      InventoryDomainId.memoryModules,
      InventoryDomainId.storage,
      InventoryDomainId.networkAdapters,
    ]);
  });

  group('Crash history report', () {
    final history = CrashHistory(
      days: 30,
      collectedUnixMs: 1760200000000,
      groups: [
        CrashGroup(
          kind: CrashKind.appCrash,
          key: 'app|tool.exe|tool.dll|0xC0000005',
          subject: 'Tool.exe',
          moduleName: 'tool.dll',
          modulePath: r'C:\Users\jane\AppData\Local\Tool\tool.dll',
          moduleOrigin: FaultingModuleOrigin.app,
          code: 0xC0000005,
          hasCode: true,
          title: 'Tool Crashed',
          summary: 'Tool closed unexpectedly after a memory access error.',
          recommendation: 'Update the app.',
          count: 3,
          firstUnixMs: 1760000000000,
          lastUnixMs: 1760100000000,
          versions: [CrashVersion(version: '1.2', count: 3)],
          recent: [
            CrashOccurrence(
              timestampUnixMs: 1760100000000,
              channel: 'Application',
              recordId: 7,
              version: '1.2',
            ),
          ],
        ),
      ],
    );
    final input = ReportExportInput(
      template: ReportTemplate.crashHistory,
      format: ReportFormat.json,
      crashHistory: history,
    );

    test('JSON lists groups and masks profile paths', () {
      final exporter = ReportExporter();
      final json = ReportExporter.buildJson(
        input,
        redactor: exporter.redactorFor(input),
      );
      expect(json, contains('"pulse_export": "pulse-crashes"'));
      expect(json, contains('"title": "Tool Crashed"'));
      expect(json, contains('"code": "0xC0000005"'));
      expect(json, contains('"origin": "app"'));
      expect(json, contains('"record_id": 7'));
      expect(json, isNot(contains('jane')));
    });

    test('CSV has one row per group', () {
      final csv = ReportExporter.buildCsv(input);
      final lines = csv.trim().split('\n');
      expect(lines.first, startsWith('kind,title,count,first,last'));
      expect(lines, hasLength(2));
      expect(lines[1], startsWith('App crash,Tool Crashed,3,'));
      expect(lines[1], contains("The app's own file"));
    });

    test('HTML and missing history', () {
      final html = ReportExporter.buildHtml(input);
      expect(html, contains('Crashes in the last 30 days</h2>'));
      expect(html, contains('Tool Crashed'));
      final empty = ReportExporter.buildHtml(
        const ReportExportInput(
          template: ReportTemplate.crashHistory,
          format: ReportFormat.html,
        ),
      );
      expect(empty, contains('No crash history available.'));
      expect(ReportTemplate.crashHistory.supportsCsv, isTrue);
    });
  });
}
