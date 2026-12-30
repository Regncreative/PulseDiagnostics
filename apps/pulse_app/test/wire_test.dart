import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_protocol/pulse_wire.dart';

void main() {
  test('Ping envelope roundtrip', () {
    final env = Envelope(
      requestId: 7,
      body: Ping(nonce: 3, unixMs: 100),
    );
    final bytes = encodeEnvelope(env);
    final decoded = decodeEnvelope(bytes);
    expect(decoded.requestId, 7);
    expect(decoded.body, isA<Ping>());
    expect((decoded.body! as Ping).nonce, 3);
  });

  test('frame roundtrip', () {
    final payload = encodeEnvelope(Envelope(requestId: 1, body: Ping(nonce: 1)));
    final frame = encodeFrame(payload);
    final decoded = tryDecodeFrame(frame)!;
    expect(decoded.payload, payload);
  });

  test('HealthProcessInventoryUpdate roundtrip', () {
    final inv = HealthProcessInventoryUpdate(
      seq: 9,
      fullResync: true,
      upserts: [
        HealthProcessEntry(
          pid: 1234,
          name: 'Pulse.exe',
          hasCpuPercent: true,
          cpuPercent: 3.5,
          hasMemoryBytes: true,
          memoryBytes: 50 * 1024 * 1024,
          hasCreateTime: true,
          createTimeUnixMs: 1_700_000_000_000,
          hasIsCritical: true,
          isCritical: false,
        ),
      ],
      removedPids: [99],
    );
    final env = Envelope(
      requestId: 0,
      body: HealthUpdate(
        sample: HealthSample(unixMs: 1),
        processInventory: inv,
      ),
    );
    final decoded = decodeEnvelope(encodeEnvelope(env));
    expect(decoded.body, isA<HealthUpdate>());
    final hu = decoded.body! as HealthUpdate;
    final out = hu.processInventory!;
    expect(out.seq, 9);
    expect(out.fullResync, isTrue);
    expect(out.removedPids, [99]);
    expect(out.upserts, hasLength(1));
    expect(out.upserts.first.pid, 1234);
    expect(out.upserts.first.name, 'Pulse.exe');
    expect(out.upserts.first.createTimeUnixMs, 1_700_000_000_000);
    expect(out.upserts.first.hasIsCritical, isTrue);
  });

  test('ProcessDetails envelope roundtrip', () {
    final env = Envelope(
      requestId: 42,
      body: ProcessDetails(
        pid: 7,
        name: 'notepad.exe',
        path: r'C:\Windows\System32\notepad.exe',
        company: 'Microsoft Corporation',
        commandLine: 'notepad.exe file.txt',
        hasPath: true,
        hasCompany: true,
        hasCommandLine: true,
        hasCreateTime: true,
        createTimeUnixMs: 1000,
        threadCount: 2,
        handleCount: 80,
        parentPid: 4,
        hasParentPid: true,
        parentName: 'System',
        hasParentName: true,
        user: r'NT AUTHORITY\SYSTEM',
        hasUser: true,
        integrityLevel: 'System',
        hasIntegrityLevel: true,
        elevated: true,
        hasElevated: true,
        architecture: 'x64',
        hasArchitecture: true,
        productName: 'Notepad',
        hasProductName: true,
        cpuTimeMs: 123456789012,
        hasCpuTime: true,
      ),
    );
    final decoded = decodeEnvelope(encodeEnvelope(env));
    expect(decoded.body, isA<ProcessDetails>());
    final d = decoded.body! as ProcessDetails;
    expect(d.pid, 7);
    expect(d.company, 'Microsoft Corporation');
    expect(d.hasCommandLine, isTrue);
    expect(d.threadCount, 2);
    expect(d.parentPid, 4);
    expect(d.user, r'NT AUTHORITY\SYSTEM');
    expect(d.architecture, 'x64');
    expect(d.productName, 'Notepad');
    expect(d.elevated, isTrue);
    expect(d.hasCpuTime, isTrue);
    expect(d.cpuTimeMs, 123456789012);
  });

  test('GetProcessDetails request roundtrip', () {
    final env = Envelope(
      requestId: 5,
      body: GetProcessDetails(pid: 4242),
    );
    final decoded = decodeEnvelope(encodeEnvelope(env));
    expect(decoded.body, isA<GetProcessDetails>());
    expect((decoded.body! as GetProcessDetails).pid, 4242);
  });

  test('TimelineEventDetail R2 fields roundtrip', () {
    final env = Envelope(
      requestId: 15,
      body: TimelineEventDetail(
        found: true,
        event: TimelineEvent(
          eventId: 'System|1|1000|x',
          hasProcessId: true,
          processId: 4242,
          processName: 'app.exe',
          hasKeywords: true,
          keywords: 0x11,
          userSid: 'S-1-5-18',
          activityId: '{11111111-2222-3333-4444-555555555555}',
          levelName: 'Error',
          rawXml: '<Event/>',
        ),
      ),
    );
    final decoded = decodeEnvelope(encodeEnvelope(env));
    expect(decoded.body, isA<TimelineEventDetail>());
    final d = decoded.body! as TimelineEventDetail;
    expect(d.found, isTrue);
    expect(d.event.hasProcessId, isTrue);
    expect(d.event.processId, 4242);
    expect(d.event.processName, 'app.exe');
    expect(d.event.hasKeywords, isTrue);
    expect(d.event.keywords, 0x11);
    expect(d.event.rawXml, '<Event/>');
  });

  test('explanation texts are encoded as the service encodes them', () {
    // pulse_wire_test.cpp checks the same bytes.
    final tail = [
      0x92, 0x02, 0x0B, 0x0A, 0x01, ...'t'.codeUnits, // title_texts
      0x12, 0x06, 0x0A, 0x01, ...'a'.codeUnits, 0x12, 0x01, ...'b'.codeUnits,
      0x9A, 0x02, 0x04, 0x0A, 0x02, ...'s1'.codeUnits, // summary_texts
      0x9A, 0x02, 0x04, 0x0A, 0x02, ...'s2'.codeUnits,
      0xA2, 0x02, 0x03, 0x0A, 0x01, ...'r'.codeUnits, // recommendation_texts
    ];

    final encoded = encodeEnvelope(
      Envelope(
        requestId: 17,
        body: TimelineEvent(
          titleTexts: [
            ExplanationText(id: 't', values: {'a': 'b'}),
          ],
          summaryTexts: [ExplanationText(id: 's1'), ExplanationText(id: 's2')],
          recommendationTexts: [ExplanationText(id: 'r')],
        ),
      ),
    );
    expect(encoded.sublist(encoded.length - tail.length), tail);

    final event = decodeEnvelope(encoded).body! as TimelineEvent;
    expect(event.titleTexts.single.id, 't');
    expect(event.titleTexts.single.values, {'a': 'b'});
    expect(event.summaryTexts.map((text) => text.id), ['s1', 's2']);
    expect(event.recommendationTexts.single.id, 'r');
  });

  test('an event of an older service has no explanation texts', () {
    final event = decodeEnvelope(
      encodeEnvelope(Envelope(requestId: 18, body: TimelineEvent(title: 'A'))),
    ).body! as TimelineEvent;
    expect(event.title, 'A');
    expect(event.titleTexts, isEmpty);
    expect(event.summaryTexts, isEmpty);
    expect(event.recommendationTexts, isEmpty);
  });

  test('GetTimelineSnapshot asks for one log alone, as the service reads it',
      () {
    // pulse_wire_test.cpp checks the same bytes.
    final wire = [
      0x08, 0x08, // request id 8
      0xA2, 0x01, 0x0D, // field 20, 13 bytes
      0x08, 0xF4, 0x03, // limit 500
      0x12, 0x06, ...'System'.codeUnits, // channel
      0x18, 0x01, // single_channel true
    ];

    final encoded = encodeEnvelope(
      Envelope(
        requestId: 8,
        body: GetTimelineSnapshot(
          limit: 500,
          channel: 'System',
          singleChannel: true,
        ),
      ),
    );
    expect(encoded, wire);

    final decoded = decodeEnvelope(encoded).body! as GetTimelineSnapshot;
    expect(decoded.limit, 500);
    expect(decoded.channel, 'System');
    expect(decoded.singleChannel, isTrue);
  });

  test('GetTimelineSnapshot asks for every log by default', () {
    final decoded = decodeEnvelope(
      encodeEnvelope(Envelope(requestId: 8, body: GetTimelineSnapshot())),
    ).body! as GetTimelineSnapshot;
    expect(decoded.channel, 'System');
    expect(decoded.singleChannel, isFalse);
  });

  test('uint64 keywords high-bit varint roundtrip', () {
    final high = BigInt.parse('8000000000000011', radix: 16).toInt();
    final env = Envelope(
      requestId: 16,
      body: TimelineEvent(hasKeywords: true, keywords: high),
    );
    final decoded = decodeEnvelope(encodeEnvelope(env));
    final ev = decoded.body! as TimelineEvent;
    expect(ev.hasKeywords, isTrue);
    expect(ev.keywords.toUnsigned(64), high.toUnsigned(64));
  });

  test('InventoryDomainSnapshot R3 services roundtrip', () {
    final env = Envelope(
      requestId: 38,
      body: InventoryDomainSnapshot(
        domain: InventoryDomainId.services,
        status: InventoryStatus.available,
        generation: 9,
        cacheTtlMs: 30000,
        fullResync: true,
        services: [
          InventoryServiceEntry(
            id: 'EventLog',
            displayName: 'Windows Event Log',
            state: 'running',
            startType: 'automatic',
          ),
        ],
      ),
    );
    final decoded = decodeEnvelope(encodeEnvelope(env));
    expect(decoded.body, isA<InventoryDomainSnapshot>());
    final snap = decoded.body! as InventoryDomainSnapshot;
    expect(snap.domain, InventoryDomainId.services);
    expect(snap.status, InventoryStatus.available);
    expect(snap.generation, 9);
    expect(snap.services, hasLength(1));
    expect(snap.services.first.id, 'EventLog');
  });

  test('InventoryDomainSnapshot R3 drivers roundtrip', () {
    final env = Envelope(
      requestId: 39,
      body: InventoryDomainSnapshot(
        domain: InventoryDomainId.drivers,
        status: InventoryStatus.partial,
        generation: 2,
        drivers: [
          InventoryDriverEntry(
            id: 'Wdf01000',
            displayName: 'Kernel Mode Driver Frameworks',
            state: 'running',
            startType: 'boot',
            driverType: 'kernel',
          ),
        ],
      ),
    );
    final decoded = decodeEnvelope(encodeEnvelope(env));
    final snap = decoded.body! as InventoryDomainSnapshot;
    expect(snap.domain, InventoryDomainId.drivers);
    expect(snap.drivers, hasLength(1));
    expect(snap.drivers.first.id, 'Wdf01000');
    expect(snap.drivers.first.driverType, 'kernel');
  });

  test('InventoryDomainSnapshot R3 software roundtrip', () {
    final env = Envelope(
      requestId: 40,
      body: InventoryDomainSnapshot(
        domain: InventoryDomainId.software,
        status: InventoryStatus.available,
        generation: 4,
        software: [
          InventorySoftwareEntry(
            id: '{ABCDEF12-3456-7890-ABCD-EF1234567890}',
            displayName: 'Pulse Test App',
            version: '1.0.0',
            publisher: 'Pulse',
            architecture: 'x64',
          ),
        ],
      ),
    );
    final decoded = decodeEnvelope(encodeEnvelope(env));
    final snap = decoded.body! as InventoryDomainSnapshot;
    expect(snap.software, hasLength(1));
    expect(snap.software.first.displayName, 'Pulse Test App');
    expect(snap.software.first.architecture, 'x64');
  });

  test('InventoryDomainSnapshot R3 usb roundtrip', () {
    final env = Envelope(
      requestId: 41,
      body: InventoryDomainSnapshot(
        domain: InventoryDomainId.usb,
        status: InventoryStatus.available,
        generation: 5,
        usb: [
          InventoryUsbEntry(
            id: r'USB\VID_046D&PID_C52B\5&12345678&0&2',
            description: 'USB Receiver',
            hardwareId: r'USB\VID_046D&PID_C52B',
            manufacturer: 'Logitech',
            className: 'USB',
          ),
        ],
      ),
    );
    final decoded = decodeEnvelope(encodeEnvelope(env));
    final snap = decoded.body! as InventoryDomainSnapshot;
    expect(snap.usb, hasLength(1));
    expect(snap.usb.first.manufacturer, 'Logitech');
    expect(snap.usb.first.id, contains(r'USB\VID_046D'));
  });

  test('InventoryDomainSnapshot R3 pci roundtrip', () {
    final env = Envelope(
      requestId: 42,
      body: InventoryDomainSnapshot(
        domain: InventoryDomainId.pci,
        status: InventoryStatus.available,
        generation: 6,
        pci: [
          InventoryPciEntry(
            id: r'PCI\VEN_10DE&DEV_2684&SUBSYS_1234&REV_A1\4&ABCD&0&0008',
            description: 'NVIDIA GeForce',
            hardwareId: r'PCI\VEN_10DE&DEV_2684',
            manufacturer: 'NVIDIA',
            className: 'Display',
            locationInfo: 'PCI bus 1, device 0, function 0',
          ),
        ],
      ),
    );
    final decoded = decodeEnvelope(encodeEnvelope(env));
    final snap = decoded.body! as InventoryDomainSnapshot;
    expect(snap.pci, hasLength(1));
    expect(snap.pci.first.locationInfo, contains('PCI bus'));
  });

  test('GetInventoryDomain request roundtrip', () {
    final env = Envelope(
      requestId: 37,
      body: GetInventoryDomain(
        domain: InventoryDomainId.services,
        forceRefresh: true,
        sinceGeneration: 3,
        limit: 100,
      ),
    );
    final decoded = decodeEnvelope(encodeEnvelope(env));
    expect(decoded.body, isA<GetInventoryDomain>());
    final req = decoded.body! as GetInventoryDomain;
    expect(req.domain, InventoryDomainId.services);
    expect(req.forceRefresh, isTrue);
    expect(req.sinceGeneration, 3);
    expect(req.limit, 100);
  });

  test('CrashHistory roundtrip', () {
    final request = decodeEnvelope(encodeEnvelope(
      Envelope(requestId: 39, body: GetCrashHistory(days: 90)),
    ));
    expect((request.body! as GetCrashHistory).days, 90);

    final env = Envelope(
      requestId: 40,
      body: CrashHistory(
        days: 30,
        collectedUnixMs: 1760200000000,
        scannedEvents: 12,
        truncated: true,
        unreadableChannels: ['Security'],
        groups: [
          CrashGroup(
            kind: CrashKind.appCrash,
            key: 'app|discord.exe|nvwgf2umx.dll|c0000005',
            subject: 'Discord.exe',
            moduleName: 'nvwgf2umx.dll',
            moduleCompany: 'NVIDIA Corporation',
            moduleOrigin: FaultingModuleOrigin.driver,
            code: 0xC0000005,
            hasCode: true,
            title: 'Discord Crashed',
            count: 2,
            firstUnixMs: 1760000000000,
            lastUnixMs: 1760100000000,
            occurrenceUnixMs: [1760100000000, 1760000000000],
            versions: [
              CrashVersion(version: '1.0.9170', count: 2, lastUnixMs: 1760100000000),
            ],
            recent: [
              CrashOccurrence(
                timestampUnixMs: 1760100000000,
                channel: 'Application',
                recordId: 9876543210,
                version: '1.0.9170',
              ),
            ],
            titleTexts: [
              ExplanationText(
                id: 'app_crash.title',
                values: {'app': 'Discord'},
              ),
            ],
            summaryTexts: [ExplanationText(id: 'app_crash.file.unknown')],
            recommendationTexts: [
              ExplanationText(id: 'app_crash.recommendation.driver'),
            ],
          ),
        ],
      ),
    );
    final decoded = decodeEnvelope(encodeEnvelope(env));
    final history = decoded.body! as CrashHistory;
    expect(history.days, 30);
    expect(history.truncated, isTrue);
    expect(history.unreadableChannels, ['Security']);
    expect(history.groups, hasLength(1));
    final group = history.groups.single;
    expect(group.kind, CrashKind.appCrash);
    expect(group.moduleOrigin, FaultingModuleOrigin.driver);
    expect(group.code, 0xC0000005);
    expect(group.hasCode, isTrue);
    expect(group.moduleCompany, 'NVIDIA Corporation');
    expect(group.occurrenceUnixMs, [1760100000000, 1760000000000]);
    expect(group.versions.single.version, '1.0.9170');
    expect(group.recent.single.recordId, 9876543210);
    expect(group.recent.single.channel, 'Application');
    expect(group.titleTexts.single.id, 'app_crash.title');
    expect(group.titleTexts.single.values, {'app': 'Discord'});
    expect(group.summaryTexts.single.id, 'app_crash.file.unknown');
    expect(
      group.recommendationTexts.single.id,
      'app_crash.recommendation.driver',
    );
  });

  test('CrashDump roundtrip', () {
    final decoded = decodeEnvelope(encodeEnvelope(
      Envelope(
        body: CrashDump(
          stopCode: 0x4E,
          stopCodeName: 'PFN_LIST_CORRUPT',
          parameters: ['0x0000000000000099', '0xFFFFFFFFC0000005'],
          crashUnixMs: 1798437678000,
          uptimeSeconds: 114,
          windowsBuild: 26100,
          processorCount: 12,
          drivers: [
            CrashDumpDriver(name: 'tcpip.sys', company: 'Microsoft Corporation'),
            CrashDumpDriver(name: 'samplenet.sys', stackPosition: 1),
          ],
          unloadedDrivers: ['dam.sys'],
          title: 'Windows Crashed With a Blue Screen',
          summary: 'Stop code',
          recommendation: 'Update',
          titleTexts: [ExplanationText(id: 'blue_screen.title_crashed')],
          summaryTexts: [
            ExplanationText(
              id: 'blue_screen.stop_code',
              values: {'name': 'PFN_LIST_CORRUPT', 'code': '0x0000004E'},
            ),
          ],
          recommendationTexts: [
            ExplanationText(id: 'blue_screen.recommendation.memory'),
          ],
          suspectDriver: 'samplenet.sys',
          memoryType: 'DDR5',
          memorySpeedMts: 6000,
          memoryRatedSpeedMts: 4800,
          biosVersion: '4.10',
          biosDate: '10/17/2024',
          hasStack: true,
        ),
      ),
    ));
    final dump = decoded.body! as CrashDump;
    expect(dump.stopCode, 0x4E);
    expect(dump.stopCodeName, 'PFN_LIST_CORRUPT');
    expect(dump.parameters, ['0x0000000000000099', '0xFFFFFFFFC0000005']);
    expect(dump.crashUnixMs, 1798437678000);
    expect(dump.uptimeSeconds, 114);
    expect(dump.windowsBuild, 26100);
    expect(dump.processorCount, 12);
    expect(dump.drivers, hasLength(2));
    expect(dump.drivers.first.company, 'Microsoft Corporation');
    expect(dump.drivers.first.stackPosition, 0);
    expect(dump.drivers.last.name, 'samplenet.sys');
    expect(dump.drivers.last.stackPosition, 1);
    expect(dump.unloadedDrivers, ['dam.sys']);
    expect(dump.title, 'Windows Crashed With a Blue Screen');
    expect(dump.summary, 'Stop code');
    expect(dump.recommendation, 'Update');
    expect(dump.titleTexts.single.id, 'blue_screen.title_crashed');
    expect(dump.summaryTexts.single.values['name'], 'PFN_LIST_CORRUPT');
    expect(dump.suspectDriver, 'samplenet.sys');
    expect(dump.memoryType, 'DDR5');
    expect(dump.memorySpeedMts, 6000);
    expect(dump.memoryRatedSpeedMts, 4800);
    expect(dump.biosVersion, '4.10');
    expect(dump.biosDate, '10/17/2024');
    expect(dump.hasStack, isTrue);
    expect(
      dump.recommendationTexts.single.id,
      'blue_screen.recommendation.memory',
    );
  });

  test('Event Log channel messages roundtrip', () {
    final listRequest = decodeEnvelope(encodeEnvelope(
      Envelope(requestId: 41, body: ListEventLogChannels()),
    ));
    expect(listRequest.requestId, 41);
    expect(listRequest.body, isA<ListEventLogChannels>());

    final list = decodeEnvelope(encodeEnvelope(Envelope(
      requestId: 41,
      body: EventLogChannelList(
        collectedUnixMs: 1762000000000,
        maxTracked: 16,
        skippedChannels: 512,
        channels: [
          EventLogChannelInfo(
            path: 'Microsoft-Windows-TaskScheduler/Operational',
            type: EventLogChannelType.operational,
            access: EventLogChannelAccess.readable,
            hasRecordCount: true,
            tracked: true,
          ),
          EventLogChannelInfo(
            path: 'Security',
            type: EventLogChannelType.admin,
            enabled: true,
            access: EventLogChannelAccess.denied,
            builtIn: true,
            detail: 'Access is denied.',
          ),
        ],
      ),
    ))).body! as EventLogChannelList;
    expect(list.maxTracked, 16);
    expect(list.skippedChannels, 512);
    expect(list.collectedUnixMs, 1762000000000);
    expect(list.channels, hasLength(2));
    expect(list.channels[0].type, EventLogChannelType.operational);
    expect(list.channels[0].enabled, isFalse);
    expect(list.channels[0].hasRecordCount, isTrue);
    expect(list.channels[0].tracked, isTrue);
    expect(list.channels[1].access, EventLogChannelAccess.denied);
    expect(list.channels[1].builtIn, isTrue);
    expect(list.channels[1].detail, 'Access is denied.');

    final set = decodeEnvelope(encodeEnvelope(Envelope(
      requestId: 43,
      body: SetTrackedChannels(
        channels: ['Microsoft-Windows-TaskScheduler/Operational', 'Security'],
      ),
    ))).body! as SetTrackedChannels;
    expect(set.channels, [
      'Microsoft-Windows-TaskScheduler/Operational',
      'Security',
    ]);

    final tracked = decodeEnvelope(encodeEnvelope(Envelope(
      requestId: 43,
      body: TrackedChannels(
        maxTracked: 16,
        tracked: ['Microsoft-Windows-TaskScheduler/Operational'],
        results: [
          TrackedChannelResult(
            path: 'Microsoft-Windows-TaskScheduler/Operational',
            status: TrackedChannelStatus.disabled,
          ),
          TrackedChannelResult(
            path: 'Security',
            status: TrackedChannelStatus.builtIn,
          ),
          TrackedChannelResult(
            path: 'Missing/Channel',
            status: TrackedChannelStatus.notFound,
            detail: 'The specified channel could not be found.',
          ),
        ],
      ),
    ))).body! as TrackedChannels;
    expect(tracked.maxTracked, 16);
    expect(tracked.tracked, ['Microsoft-Windows-TaskScheduler/Operational']);
    expect(tracked.results.map((r) => r.status), [
      TrackedChannelStatus.disabled,
      TrackedChannelStatus.builtIn,
      TrackedChannelStatus.notFound,
    ]);
    expect(tracked.results[2].detail, isNotEmpty);
  });

  test('C++ and Dart agree on channel enum wire values', () {
    // pulse.proto: EVT_CHANNEL_TYPE + 1, access and status enums.
    expect(EventLogChannelType.debug.index, 4);
    expect(EventLogChannelAccess.error.index, 4);
    expect(TrackedChannelStatus.failed.index, 8);
  });

  group('metric history (ADR-018)', () {
    T roundTrip<T>(T body) =>
        decodeEnvelope(encodeEnvelope(Envelope(requestId: 5, body: body))).body!
            as T;

    test('time range of a timeline request and its answer', () {
      final request = roundTrip(GetTimelineSnapshot(
        fromUnixMs: 1790000000000,
        toUnixMs: 1790003600000,
        problemsOnly: true,
      ));
      expect(request.fromUnixMs, 1790000000000);
      expect(request.toUnixMs, 1790003600000);
      expect(request.problemsOnly, isTrue);

      final answer = roundTrip(TimelineSnapshot(
        collectedUnixMs: 3,
        fromUnixMs: 1,
        toUnixMs: 2,
        truncated: true,
      ));
      expect(answer.collectedUnixMs, 3);
      expect((answer.fromUnixMs, answer.toUnixMs), (1, 2));
      expect(answer.truncated, isTrue);
    });

    test('a missing value stays apart from zero', () {
      final history = roundTrip(MetricHistory(
        fromUnixMs: 1790000000000,
        toUnixMs: 1790003600000,
        minutesPerPoint: 2,
        points: [
          MetricPoint(
            startUnixMs: 1790000000000,
            cpu: 0,
            cpuMax: 1000,
            networkMax: 125000000,
          ),
          MetricPoint(),
        ],
        powerPeriods: [
          PowerPeriod(startUnixMs: 1, endUnixMs: 2, state: PowerState.asleep),
        ],
        oldestUnixMs: 1789000000000,
        highestDisk: 5000000000,
        highestNetwork: 7,
        installedMemory: 34359738368,
      ));
      expect(history.minutesPerPoint, 2);
      expect(history.points, hasLength(2));
      expect(history.points.first.cpu, 0);
      expect(history.points.first.cpuMax, 1000);
      expect(history.points.first.memory, isNull);
      expect(history.points.first.networkMax, 125000000);
      expect(history.points.first.gpuMax, isNull);
      expect(history.points.last.cpu, isNull);
      expect(history.powerPeriods.single.state, PowerState.asleep);
      expect(history.oldestUnixMs, 1789000000000);
      expect(history.highestDisk, 5000000000);
      expect(history.highestNetwork, 7);
      expect(history.installedMemory, 34359738368);
    });

    test('apps of a minute, with and without other users', () {
      final apps = roundTrip(MinuteApps(
        minuteUnixMs: 60000,
        recorded: true,
        apps: [
          MinuteAppUsage(
            executable: 'render.exe',
            cpu: 310,
            memory: 6200,
            disk: 8000000,
            network: 12,
            gpu: 870,
          ),
        ],
        otherUsers: MinuteAppUsage(memory: 900),
      ));
      expect(apps.minuteUnixMs, 60000);
      expect(apps.recorded, isTrue);
      final app = apps.apps.single;
      expect(app.executable, 'render.exe');
      expect(
        [app.cpu, app.memory, app.disk, app.network, app.gpu],
        [310, 6200, 8000000, 12, 870],
      );
      expect(apps.otherUsers!.memory, 900);
      expect(roundTrip(MinuteApps()).otherUsers, isNull);
    });

    test('recording state and requests', () {
      final recording = roundTrip(MetricRecording(
        enabled: true,
        oldestUnixMs: 5,
        fileBytes: 3400000,
        retentionDays: 7,
        problem: RecordingProblem.cannotWrite,
        problemDetail: 'disk full',
        problemSinceUnixMs: 6,
      ));
      expect(recording.enabled, isTrue);
      expect(recording.oldestUnixMs, 5);
      expect(recording.fileBytes, 3400000);
      expect(recording.retentionDays, 7);
      expect(recording.problem, RecordingProblem.cannotWrite);
      expect(recording.problemDetail, 'disk full');
      expect(recording.problemSinceUnixMs, 6);

      final set =
          roundTrip(SetMetricRecording(enabled: true, deleteHistory: true));
      expect((set.enabled, set.deleteHistory), (true, true));
      expect(roundTrip(GetMetricRecording()), isA<GetMetricRecording>());
      expect(roundTrip(GetMinuteApps(minuteUnixMs: 9)).minuteUnixMs, 9);
      final get = roundTrip(GetMetricHistory(
        fromUnixMs: 1,
        toUnixMs: 2,
        maxPoints: 3,
        includePowerPeriods: true,
      ));
      expect((get.fromUnixMs, get.toUnixMs, get.maxPoints), (1, 2, 3));
      expect(get.includePowerPeriods, isTrue);
    });

    test('C++ and Dart agree on the enum wire values', () {
      expect(PowerState.asleep.index, 2);
      expect(RecordingProblem.olderDamaged.index, 4);
    });
  });
}
