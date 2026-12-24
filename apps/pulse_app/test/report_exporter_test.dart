import 'dart:convert';
import 'dart:isolate';
import 'dart:ui' show Locale;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pulse/features/diagnostics/pulse_measurements.dart';
import 'package:pulse/features/explanations/explanation_translations.dart';
import 'package:pulse/features/reports/report_contents.dart';
import 'package:pulse/features/reports/report_data.dart';
import 'package:pulse/features/reports/report_document.dart';
import 'package:pulse/features/reports/report_exporter.dart';
import 'package:pulse/features/reports/report_html.dart';
import 'package:pulse/features/reports/report_input.dart';
import 'package:pulse/features/reports/report_language.dart';
import 'package:pulse/features/reports/report_models.dart';
import 'package:pulse/features/reports/report_pdf.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/l10n/dates.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import 'screenshots/sample_data.dart';
import 'support/explanation_ids.dart';

Map<InventoryDomainId, InventoryDomainSnapshot> _parts(
  List<InventoryDomainSnapshot> snapshots,
) =>
    {for (final snapshot in snapshots) snapshot.domain: snapshot};

/// The text of the file, as it is saved.
Future<String> _saved(ReportInput input, {bool mask = true}) async {
  // Only a PDF needs fonts.
  final none = ByteData(0);
  final draft = await makeReport(
    input,
    mask: mask,
    fonts: ReportFonts(regular: none, medium: none, semiBold: none),
  );
  return utf8.decode(draft.bytes);
}

const _textFormats = [ReportFormat.json, ReportFormat.csv, ReportFormat.html];

void main() {
  group('JSON', () {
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

      final json = reportJson(
        ReportInput(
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
      final input = ReportInput(
        template: ReportTemplate.systemInventory,
        format: ReportFormat.json,
        events: [
          TimelineEvent(
            eventId: 'e1',
            computerName: 'SHOP-PC',
            summary: r'Crash in C:\Users\jane\app.exe',
          ),
        ],
        inventory: _parts([InventoryDomainSnapshot(
          domain: InventoryDomainId.storage,
          storage: [
            InventoryStorageEntry(
              id: 'disk0',
              model: 'Test SSD',
              serialNumber: 'S5GXNX0T123456',
            ),
          ],
        )]),
      );
      final json = reportJson(
        input,
        redactor: reportRedactor(input),
      );
      expect(json, isNot(contains('S5GXNX0T123456')));
      expect(json, contains('[serial]'));
      expect(json, contains('Test SSD'));

      final timeline = ReportInput(
        template: ReportTemplate.timeline,
        format: ReportFormat.json,
        events: input.events,
      );
      final timelineJson = reportJson(
        timeline,
        redactor: reportRedactor(timeline),
      );
      expect(timelineJson, isNot(contains('SHOP-PC')));
      expect(timelineJson, isNot(contains('jane')));
      expect(timelineJson, contains('[computer]'));
    });

    test('masks accounts of other PCs in every text format', () async {
      for (final format in [
        ReportFormat.json,
        ReportFormat.csv,
        ReportFormat.html,
      ]) {
        final input = ReportInput(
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
        final text = await _saved(input);
        expect(text, isNot(contains('alice')), reason: format.name);
        expect(text, isNot(contains('SHOP-PC')), reason: format.name);
        expect(text, contains('[user] restarted the PC.'), reason: format.name);
      }
    });

    test('masks computers that only an event field names', () async {
      for (final format in _textFormats) {
        final text = await _saved(ReportInput(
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
      ReportInput services(ReportFormat format) => ReportInput(
            template: ReportTemplate.serviceInventory,
            format: format,
            inventory: _parts([InventoryDomainSnapshot(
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
            )]),
          );

      test('masks their accounts, not the built-in ones', () async {
        for (final format in _textFormats) {
          final text = await _saved(services(format));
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
          if (format == ReportFormat.html) {
            // The web page says who that is.
            expect(text, contains('>[computer]\\[user]<'));
            for (final kept in ['Windows', 'Local service', 'Network service']) {
              expect(text, contains('>$kept<'), reason: kept);
            }
            continue;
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
            'Makes a backup.',
          ]) {
            expect(text, contains(kept), reason: '${format.name} $kept');
          }
        }
      });

      test('keeps their accounts when masking is off', () async {
        for (final format in _textFormats) {
          final text = await _saved(services(format), mask: false);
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

      final json = reportJson(
        ReportInput(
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

      final json = reportJson(
        ReportInput(
          template: ReportTemplate.diagnostics,
          format: ReportFormat.json,
          pulse: PulseMeasurements(
            ipc: const IpcStatus(state: IpcConnectionState.connected),
            service: snap,
          ),
        ),
      );

      expect(json, contains('"template": "diagnostics"'));
      expect(json, contains('0.1.3'));
      expect(json, contains('live_subscribed'));
      expect(json, contains('System'));
    });

    test('encodes hardware inventory from Inventory USB/PCI', () {
      final json = reportJson(
        ReportInput(
          template: ReportTemplate.hardwareInventory,
          format: ReportFormat.json,
          inventory: _parts([InventoryDomainSnapshot(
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
          InventoryDomainSnapshot(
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
          )]),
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
      final json = reportJson(
        ReportInput(
          template: ReportTemplate.systemInventory,
          format: ReportFormat.json,
          // Health present but must NOT be the identity source for this
          // template — System Inventory identity must come from Inventory.
          health: HealthSnapshot(
            info: HealthStaticInfo(cpuModel: 'Health CPU (must not appear)'),
          ),
          inventory: _parts([InventoryDomainSnapshot(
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
          InventoryDomainSnapshot(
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
          )]),
        ),
      );

      expect(json, contains('"pulse_export": "pulse-system-inventory"'));
      expect(json, contains('"source": "inventory_engine"'));
      expect(json, contains('Test Board X570'));
      expect(json, contains('Test CPU 9000X'));
      expect(json, isNot(contains('Health CPU')));
    });
  });

  group('CSV', () {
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

      final csv = reportCsv(
        ReportInput(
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

      final csv = reportCsv(
        ReportInput(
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
      final csv = reportCsv(
        ReportInput(
          template: ReportTemplate.hardwareInventory,
          format: ReportFormat.csv,
          inventory: _parts([InventoryDomainSnapshot(
            domain: InventoryDomainId.usb,
            status: InventoryStatus.available,
            usb: [
              InventoryUsbEntry(id: r'USB\VID_1\1', description: 'Hub'),
            ],
          ),
          InventoryDomainSnapshot(
            domain: InventoryDomainId.pci,
            status: InventoryStatus.partial,
            statusDetail: 'truncated',
            truncated: true,
            pci: [
              InventoryPciEntry(id: r'PCI\VEN_1\0', description: 'Bridge'),
            ],
          )]),
        ),
      );

      expect(csv, contains('source=inventory_engine'));
      expect(csv, contains('## usb'));
      expect(csv, contains('## pci'));
      expect(csv, contains('Hub'));
      expect(csv, contains('Bridge'));
    });

    test('service inventory CSV uses Inventory Engine rows', () {
      final csv = reportCsv(
        ReportInput(
          template: ReportTemplate.serviceInventory,
          format: ReportFormat.csv,
          inventory: _parts([InventoryDomainSnapshot(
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
          )]),
        ),
      );

      expect(csv, contains('status,status_detail,generation,truncated,count'));
      expect(csv, contains('EventLog'));
      expect(csv, contains('Windows Event Log'));
    });

    test('system inventory CSV covers all six P2 domains', () {
      final csv = reportCsv(
        ReportInput(
          template: ReportTemplate.systemInventory,
          format: ReportFormat.csv,
          inventory: _parts([InventoryDomainSnapshot(
            domain: InventoryDomainId.motherboard,
            status: InventoryStatus.available,
            motherboard: [
              InventoryMotherboardEntry(id: 'motherboard', product: 'Board'),
            ],
          ),
          InventoryDomainSnapshot(
            domain: InventoryDomainId.storage,
            status: InventoryStatus.available,
            storage: [
              InventoryStorageEntry(id: r'disk\0', model: 'Test SSD'),
            ],
          )]),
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
        () => reportCsv(
          ReportInput(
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

  test('the reports of the inventory cover every part once', () {
    final covered = [
      for (final template in ReportTemplate.values) ...template.domains,
    ];
    expect(
      covered.toSet(),
      InventoryDomainId.values.toSet()..remove(InventoryDomainId.unspecified),
    );
    expect(covered, hasLength(covered.toSet().length));
    for (final template in ReportTemplate.values) {
      for (final domain in template.domains) {
        expect(ReportTemplateX.forDomain(domain), template);
      }
    }
    expect(
      [for (final group in ReportGroup.values) ...group.templates],
      unorderedEquals(ReportTemplate.values),
    );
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
    final input = ReportInput(
      template: ReportTemplate.crashHistory,
      format: ReportFormat.json,
      crashHistory: history,
    );

    test('JSON lists groups and masks profile paths', () {
      final json = reportJson(
        input,
        redactor: reportRedactor(input),
      );
      expect(json, contains('"pulse_export": "pulse-crashes"'));
      expect(json, contains('"title": "Tool Crashed"'));
      expect(json, contains('"code": "0xC0000005"'));
      expect(json, contains('"origin": "app"'));
      expect(json, contains('"record_id": 7'));
      expect(json, isNot(contains('jane')));
    });

    test('CSV has one row per group', () {
      final csv = reportCsv(input);
      final lines = csv.trim().split('\n');
      expect(lines.first, startsWith('kind,title,count,first,last'));
      expect(lines, hasLength(2));
      expect(lines[1], startsWith('App crash,Tool Crashed,3,'));
      expect(lines[1], contains("The app's own file"));
    });

    test('is explained for people', () {
      final document = reportDocument(input);
      expect(document.title, 'Crash history');
      expect(document.statement, 'Tool crashed 3 times in 30 days. Nothing else crashed.');
      final table = document.blocks.whereType<ReportTable>().single;
      expect(table.rows.single.name, 'Tool crashed');
      expect(table.rows.single.detail, 'Closed by itself, in tool.dll');
      expect(table.rows.single.cells.first, '3');
      final days = document.blocks.whereType<ReportDays>().single;
      expect(days.marked, hasLength(31));
      expect(days.marked.where((marked) => marked), hasLength(2));
      expect(
        document.blocks.whereType<ReportParagraph>().map((p) => p.text),
        contains('What you can do: Update the app.'),
      );
    });

    test('says when it could not be read', () {
      final empty = reportDocument(
        ReportInput(
          template: ReportTemplate.crashHistory,
          format: ReportFormat.html,
        ),
      );
      expect(empty.statement, 'The crash history could not be read.');
      expect(empty.blocks, isEmpty);
    });
  });

  group('For people', () {
    final now = DateTime(2026, 12, 23, 21, 54);

    ReportInput sample(
      ReportTemplate template,
      ReportFormat format, {
      ReportLanguage? language,
    }) =>
        ReportInput(
          template: template,
          format: format,
          language: language,
          windowsVersion: '"Windows 11 Pro" 10.0 (Build 26100)',
          crashHistory: sampleCrashHistory(now, 30),
          events: sampleTimelineEvents(now),
          health: HealthSnapshot(
            info: sampleHealthInfo(),
            sample: sampleHealthSample(now, 59),
          ),
          pulse: PulseMeasurements(
            ipc: const IpcStatus(state: IpcConnectionState.connected),
            service: sampleDiagnostics(now, '1.7.0'),
          ),
          lastLiveEvent: switch (sampleTimelineEvents(now).first) {
            final event => event
              ..titleTexts = explanationIdsOf(event.title),
          },
          inventory: _parts([
            for (final domain in template.domains) sampleInventory(now, domain),
          ]),
        );

    test('every report has a statement and says what made it', () {
      for (final template in ReportTemplate.values) {
        final document = reportDocument(sample(template, ReportFormat.pdf));
        expect(document.title, template.titleIn(englishTexts));
        expect(document.statement, endsWith('.'), reason: template.name);
        expect(
          document.about,
          endsWith('on Windows 11 Pro, build 26100.'),
          reason: template.name,
        );
        expect(document.blocks, isNotEmpty, reason: template.name);
      }
    });

    test('lists put what a thing is for below its name', () {
      final document = reportDocument(
        sample(ReportTemplate.serviceInventory, ReportFormat.pdf),
      );
      expect(
        document.statement,
        '14 of 17 services are running. 3 are stopped. 11 start together with '
        'Windows.',
      );
      final table = document.blocks.single as ReportTable;
      expect(
        [for (final column in table.columns) column.name],
        ['Name', 'State', 'Starts', 'Runs as'],
      );
      final fax = table.rows.firstWhere((row) => row.name == 'Fax');
      expect(fax.detail, 'Sends and receives faxes.');
      expect(fax.cells, ['Stopped', 'When needed', 'Network service']);
    });

    group('in Turkish', () {
      late ReportLanguage turkish;

      setUpAll(() async {
        TestWidgetsFlutterBinding.ensureInitialized();
        await initializeDateFormatting();
        const locale = Locale('tr');
        turkish = ReportLanguage(
          textsFor(locale),
          await const ExplanationTranslationsDelegate().load(locale),
        );
      });

      test('every report is translated, also what Windows recorded', () {
        final english = RegExp(r'\b(?:the|and|of|is|was|with|from|to|on)\b');
        for (final template in ReportTemplate.values) {
          final document = reportDocument(
            sample(template, ReportFormat.html, language: turkish),
          );
          expect(document.title, template.titleIn(turkish.texts));
          expect(document.about, endsWith('Windows 11 Pro, derleme 26100.'));
          expect(
            english.allMatches(document.statement),
            isEmpty,
            reason: document.statement,
          );
        }
        final pulse = reportDocument(
          sample(
            ReportTemplate.diagnostics,
            ReportFormat.html,
            language: turkish,
          ),
        );
        expect(
          [
            for (final facts in pulse.blocks.whereType<ReportFacts>())
              for (final (_, value) in facts.facts) value,
          ],
          contains('Windows güncelleştirmesi yüklendi'),
        );
        final events = reportDocument(
          sample(ReportTemplate.timeline, ReportFormat.html, language: turkish),
        ).blocks.whereType<ReportTable>().single;
        expect(
          [for (final column in events.columns) column.name],
          ['Ne oldu', 'Kaydeden', 'Tür', 'Ne zaman'],
        );
      });

      test('the web page says its language', () async {
        final html = await _saved(
          sample(
            ReportTemplate.crashHistory,
            ReportFormat.html,
            language: turkish,
          ),
        );
        expect(html, contains('<html lang="tr">'));
        expect(html, contains('<h1>Çökme geçmişi</h1>'));
        expect(html, isNot(contains('What')));
      });

      test('files for programs stay English', () async {
        final madeAt = RegExp('"exported_at": "[^"]*"');
        for (final format in [ReportFormat.csv, ReportFormat.json]) {
          const template = ReportTemplate.serviceInventory;
          final inTurkish =
              await _saved(sample(template, format, language: turkish));
          final inEnglish = await _saved(sample(template, format));
          expect(
            inTurkish.replaceAll(madeAt, ''),
            inEnglish.replaceAll(madeAt, ''),
          );
        }
      });

      test('another isolate knows the names of the months', () async {
        final language = turkish;
        final date = await Isolate.run(() {
          language.useInThisIsolate();
          return language.texts.fullDate(DateTime(2026, 8, 3));
        });
        expect(date, '3 Ağustos 2026');
        final english = ReportLanguage.english;
        final englishDate = await Isolate.run(() {
          english.useInThisIsolate();
          return english.texts.fullDate(DateTime(2026, 8, 3));
        });
        expect(englishDate, '3 August 2026');
      });
    });

    test('the web page escapes what comes from Windows', () {
      final html = reportHtml(
        const ReportDocument(
          title: 'Apps',
          about: 'Today',
          statement: 'One & <only>.',
          blocks: [
            ReportTable(
              columns: [ReportColumn('Name'), ReportColumn('Version', 92)],
              rows: [
                ReportRow('<script>alert(1)</script>', '"quoted"', ['1']),
              ],
            ),
          ],
        ),
        englishTexts,
      );
      expect(html, contains('One &amp; &lt;only&gt;.'));
      expect(html, isNot(contains('<script>')));
      expect(html, isNot(contains('http')), reason: 'needs no other file');
    });

    test('a PDF has the pages it says, also a long one', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final fonts = await ReportFonts.load(rootBundle);
      final short = await makeReport(
        sample(ReportTemplate.softwareInventory, ReportFormat.pdf),
        mask: true,
        fonts: fonts,
      );
      expect(short.pageCount, 1);
      expect(latin1.decode(short.bytes.sublist(0, 5)), '%PDF-');

      // More than the 20 pages the package allows by itself.
      final long = await makeReport(
        ReportInput(
          template: ReportTemplate.timeline,
          format: ReportFormat.pdf,
          events: [
            for (var i = 0; i < 700; i++)
              TimelineEvent(
                eventId: '$i',
                timestampUnixMs: now.millisecondsSinceEpoch - i * 60000,
                title: 'Hizmet durduruldu, ığüşöç $i',
                summary: 'word ' * 2000,
              ),
          ],
        ),
        mask: true,
        fonts: fonts,
      );
      expect(long.pageCount, greaterThan(20));
    });
  });

  test('the name of the file has the time', () {
    expect(
      reportFileName(
        ReportTemplate.crashHistory,
        ReportFormat.pdf,
        DateTime(2026, 12, 23, 21, 54, 7),
      ),
      'pulse-crashes-2026-12-23-215407.pdf',
    );
  });
}
