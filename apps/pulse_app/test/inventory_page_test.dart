import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/inventory_controller.dart';
import 'package:pulse/application/service_lifecycle_controller.dart';
import 'package:pulse/application/shell_navigation.dart';
import 'package:pulse/features/inventory/device_words.dart';
import 'package:pulse/features/inventory/inventory_items.dart';
import 'package:pulse/features/inventory/inventory_summary.dart';
import 'package:pulse/features/inventory/inventory_words.dart';
import 'package:pulse/features/inventory/widgets/inventory_overview.dart';
import 'package:pulse/features/reports/report_models.dart';
import 'package:pulse/ipc/pulse_ipc_client.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/presentation/inventory/inventory_page.dart';
import 'package:pulse/presentation/shell/app_shell.dart';
import 'package:pulse_protocol/pulse_wire.dart';

import 'screenshots/sample_data.dart';
import 'support/recorded_day.dart';

final _now = DateTime(2026, 12, 23, 21, 54);

class _InventoryIpc extends RecordedIpc {
  final List<InventoryDomainId> asked = [];
  InventoryDomainId? fails;
  void Function(InventoryDomainSnapshot snapshot)? change;

  @override
  Future<InventoryDomainSnapshot> getInventoryDomain({
    required InventoryDomainId domain,
    bool forceRefresh = false,
    int sinceGeneration = 0,
    int limit = 0,
  }) async {
    asked.add(domain);
    if (domain == fails) throw StateError('no answer');
    final snapshot = sampleInventory(_now, domain);
    change?.call(snapshot);
    return snapshot;
  }
}

InventorySummary _summary({
  void Function(InventoryDomainSnapshot snapshot)? change,
  PulseLocalizations? texts,
}) =>
    InventorySummary(
      texts ?? englishTexts,
      {
        for (final domain in InventoryDomainId.values)
          if (domain != InventoryDomainId.unspecified)
            domain: () {
              final snapshot = sampleInventory(_now, domain);
              change?.call(snapshot);
              return snapshot;
            }(),
      },
      windowsName: 'Windows 11 Pro, build 26100',
    );

void main() {
  setUpAll(initializeDateFormatting);

  group('words', () {
    test('sizes are the ones on the box', () {
      expect(driveSize(englishTexts, 1000204886016), '1 TB');
      expect(driveSize(englishTexts, 1920383410176), '1.9 TB');
      expect(driveSize(englishTexts, 512110190592), '512 GB');
      expect(driveSize(englishTexts, 100 * 1000 * 1000), '0.1 GB');
      expect(memorySize(englishTexts, 16 * (1 << 30)), '16 GB');
      expect(memorySize(englishTexts, 1 << 29), '0.5 GB');
      expect(gigahertz(englishTexts, 4500), '4.5 GHz');
      expect(gigahertz(englishTexts, 3000), '3 GHz');
      expect(linkSpeed(englishTexts, 2500000000), '2.5 Gbps');
      expect(linkSpeed(englishTexts, 100000000), '100 Mbps');
    });

    test('dates are read only in the form Windows documents', () {
      expect(installDateText(englishTexts, '20261218'), '18 Dec 2026');
      expect(installDateText(englishTexts, '12/18/2026'), '12/18/2026');
      expect(installDateOf('20260231'), isNull);
      expect(biosDateText(englishTexts, '08/12/2026'), '12 Aug 2026');
      expect(biosDateText(englishTexts, '2026'), '2026');
    });

    test('processor names lose what is not a name', () {
      expect(
        processorName('AMD Ryzen 7 7700X 8-Core Processor'),
        'AMD Ryzen 7 7700X',
      );
      expect(
        processorName('Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz'),
        'Intel Core i7-9700K',
      );
    });

    test('kinds of devices start with what people know', () {
      expect(
        deviceKindsPreview(
          englishTexts,
          ['System', 'MEDIA', 'Display', 'System'],
        ),
        'Graphics, sound, 2 more',
      );
      expect(deviceKindsPreview(englishTexts, ['System']), '');
      expect(deviceKind(englishTexts, 'HIDClass'), 'Input device');
      expect(deviceKind(englishTexts, 'SomethingNew'), 'SomethingNew');
    });

    test('the Windows version is read from the text of Dart', () {
      expect(
        InventoryController.windowsNameOf(
          englishTexts,
          '"Windows 11 Pro" 10.0 (Build 26100)',
        ),
        'Windows 11 Pro, build 26100',
      );
      expect(InventoryController.windowsNameOf(englishTexts, 'Linux 6.1'), '');
    });
  });

  group('summary', () {
    test('has a line for every part', () {
      final summary = _summary();
      (String, String) line(InventoryDomainId domain) {
        final line = summary.line(domain)!;
        return ('${line.count} ${line.value}'.trim(), line.detail);
      }

      expect(
        line(InventoryDomainId.cpu),
        ('AMD Ryzen 7 7700X', '8 cores, 16 threads, 4.5 GHz'),
      );
      expect(
        line(InventoryDomainId.memoryModules),
        ('32 GB DDR5', '2 modules of 16 GB, 6000 MT/s'),
      );
      expect(
        line(InventoryDomainId.storage),
        ('3 TB on 2 drives', '1 TB NVMe SSD, 2 TB SATA SSD'),
      );
      expect(
        line(InventoryDomainId.displays),
        ('2 displays', 'On NVIDIA GeForce RTX 4070'),
      );
      expect(
        line(InventoryDomainId.bios),
        ('Version F31', 'UEFI, released 12 Aug 2026'),
      );
      expect(
        line(InventoryDomainId.networkAdapters),
        ('Ethernet, 2.5 Gbps', 'Connected. Wi-Fi is not in use.'),
      );
      expect(
        line(InventoryDomainId.battery),
        ('None', 'This PC runs on mains power'),
      );
      expect(
        line(InventoryDomainId.software),
        ('7 Apps', 'Newest: Pulse Diagnostics, 21 Dec'),
      );
      expect(line(InventoryDomainId.services), ('17 Services', '14 running'));
      expect(summary.headline, 'All 28 devices in this PC work.');
      expect(
        summary.detail,
        'Windows 11 Pro, build 26100. Click a line to see everything about '
        'it.',
      );
    });

    test('a device with a problem is the headline', () {
      final summary = _summary(change: (snapshot) {
        for (final (index, device) in snapshot.usb.indexed) {
          if (index > 1) continue;
          device
            ..hasProblemCode = true
            // The second one is only turned off.
            ..problemCode = index == 0 ? 43 : deviceTurnedOffCode;
        }
      });
      expect(summary.headline, '1 of 28 devices has a problem.');
      expect(
        summary.detail,
        'USB Input Device: It reported a problem, so Windows stopped it.',
      );
      expect(summary.line(InventoryDomainId.usb)!.isProblem, isTrue);
      final (_, detail) = summary.listHeadline(InventoryDomainId.usb);
      expect(detail, '1 has a problem. 1 is turned off.');
      final choices = inventoryChoices(
        englishTexts,
        InventoryDomainId.usb,
        summary.itemsOf(InventoryDomainId.usb),
      );
      expect(firstInventoryChoice(choices), InventoryChoices.problem);
    });

    test('in Turkish', () {
      final texts = lookupPulseLocalizations(const Locale('tr'));
      final summary = _summary(texts: texts);
      (String, String) line(InventoryDomainId domain) =>
          (summary.line(domain)!.value, summary.line(domain)!.detail);

      expect(summary.headline, 'Bu bilgisayardaki 28 aygıtın hepsi çalışıyor.');
      expect(
        line(InventoryDomainId.cpu),
        ('AMD Ryzen 7 7700X', '8 çekirdek, 16 iş parçacığı, 4,5 GHz'),
      );
      expect(
        line(InventoryDomainId.memoryModules),
        ('32 GB DDR5', '16 GB boyutunda 2 modül, 6000 MT/s'),
      );
      expect(line(InventoryDomainId.storage).$1, '2 diskte 3 TB');
      expect(
        line(InventoryDomainId.networkAdapters),
        ('Ethernet, 2,5 Gb/sn', 'Bağlı. Wi-Fi kullanılmıyor.'),
      );
      expect(
        summary.listHeadline(InventoryDomainId.services),
        (
          '17 hizmetin 14 tanesi çalışıyor.',
          '3 tanesi durdurulmuş. '
              '11 tanesi Windows ile birlikte başlıyor.',
        ),
      );
      expect(
        summary.listHeadline(InventoryDomainId.usb),
        ('Bu bilgisayarda 9 USB aygıtı var.', 'Hepsi çalışıyor.'),
      );
      expect(
        deviceKindsPreview(texts, ['MEDIA', 'HIDClass', 'Bluetooth']),
        'Ses, Bluetooth, giriş aygıtı',
      );
      expect(deviceProblemText(texts, 28), 'Sürücüsü yüklü değil.');
      expect(biosDateText(texts, '08/12/2026'), '12 Ağu 2026');
      // The search does not mind which i a word is written with.
      expect(summary.search('ISLEMCI'), summary.search('islemci'));
    });

    test('says when not every device could be read', () {
      final summary = _summary(change: (snapshot) {
        if (snapshot.domain == InventoryDomainId.pci) {
          snapshot
            ..pci.clear()
            ..status = InventoryStatus.error;
        }
      });
      expect(summary.headline, 'The 17 devices Pulse could read work.');
      expect(
        summary.line(InventoryDomainId.pci)!.value,
        'Not available',
      );
    });

    test('every list has a headline, also an empty one', () {
      final full = _summary();
      final empty = InventorySummary(englishTexts, {
        for (final domain in InventoryDomainId.values)
          domain: InventoryDomainSnapshot(
            domain: domain,
            status: InventoryStatus.available,
          ),
      });
      for (final domain in [
        ...InventorySummary.builtIn,
        ...InventorySummary.connected,
        ...InventorySummary.installed,
      ]) {
        expect(full.listHeadline(domain).$1, isNotEmpty);
        expect(empty.listHeadline(domain).$1, isNotEmpty);
        expect(empty.line(domain), isNotNull);
      }
      expect(
        full.listHeadline(InventoryDomainId.services),
        (
          '14 of 17 services are running.',
          '3 are stopped. 11 start together with Windows.',
        ),
      );
      expect(
        full.listHeadline(InventoryDomainId.printers),
        ('This PC has 2 printers.', 'Office printer is the default.'),
      );
      expect(
        full.listHeadline(InventoryDomainId.usb).$1,
        'This PC has 9 USB devices.',
      );
    });
  });

  group('page', () {
    late _InventoryIpc ipc;
    late ShellNavigation navigation;

    Future<InventoryController> open(
      WidgetTester tester, {
      Size size = const Size(1440, 900),
      double textScale = 1,
      void Function(_InventoryIpc ipc)? prepare,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final logger = AppLogger();
      ipc = _InventoryIpc();
      prepare?.call(ipc);
      navigation = ShellNavigation();
      final controller = InventoryController(
        ipc: ipc,
        logger: logger,
        windowsVersion: '"Windows 11 Pro" 10.0 (Build 26100)',
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PulseIpcClient>.value(value: ipc),
            ChangeNotifierProvider.value(value: navigation),
            ChangeNotifierProvider.value(value: controller),
            ChangeNotifierProvider(
              create: (_) => ServiceLifecycleController(logger: logger),
            ),
          ],
          child: MaterialApp(
            theme: PulseTheme.dark(),
            builder: (context, child) => MediaQuery.withClampedTextScaling(
              minScaleFactor: textScale,
              maxScaleFactor: textScale,
              child: child!,
            ),
            home: const Scaffold(body: InventoryPage(title: 'Inventory')),
          ),
        ),
      );
      ipc.connect();
      await tester.pump();
      return controller;
    }

    testWidgets('reads nothing until it is shown, then every part once',
        (tester) async {
      final controller = await open(tester);
      expect(ipc.asked, isEmpty);
      controller.setPageVisible(true);
      await tester.pumpAndSettle();
      expect(ipc.asked, hasLength(16));
      expect(ipc.asked.toSet(), hasLength(16));
      controller.setPageVisible(true);
      await tester.pumpAndSettle();
      expect(ipc.asked, hasLength(16), reason: 'the parts are still fresh');
      await controller.refresh();
      expect(ipc.asked, hasLength(32));
    });

    testWidgets('a line opens its list, a row its details', (tester) async {
      (await open(tester)).setPageVisible(true);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Services'));
      await tester.pumpAndSettle();
      expect(find.text('14 of 17 services are running.'), findsOneWidget);
      expect(find.text('Windows Time'), findsNothing, reason: 'is stopped');

      await tester.tap(find.text('Pulse'));
      await tester.pumpAndSettle();
      expect(find.text('PulseService'), findsOneWidget);
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await tester.tap(find.text('Copy'));
      await tester.pump();
      expect(copied, contains('Name in Windows: PulseService'));

      await tester.tap(find.text('Stopped'));
      await tester.pumpAndSettle();
      expect(find.text('Pulse'), findsNothing);
      expect(find.textContaining('Windows Time'), findsOneWidget);

      await tester.tap(find.text('Export'));
      expect(navigation.pendingReport, ReportTemplate.serviceInventory);
      expect(navigation.pendingShellPage, PulseShellPages.reports);

      await tester.tap(find.text('This PC'));
      await tester.pumpAndSettle();
      expect(find.byType(InventoryOverview), findsOneWidget);
    });

    testWidgets('the names of the columns sort', (tester) async {
      (await open(tester)).setPageVisible(true);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apps'));
      await tester.pumpAndSettle();
      double y(String name) => tester.getTopLeft(find.text(name)).dy;
      expect(y('Blender'), lessThan(y('Steam')));
      await tester.tap(find.text('Name'));
      await tester.pumpAndSettle();
      expect(y('Blender'), greaterThan(y('Steam')));
      await tester.tap(find.text('Installed'));
      await tester.pumpAndSettle();
      expect(y('Steam'), lessThan(y('Blender')), reason: 'is older');
    });

    testWidgets('finds things in the whole PC and opens them', (tester) async {
      (await open(tester)).setPageVisible(true);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'w32time');
      await tester.pumpAndSettle();
      expect(find.byType(InventoryOverview), findsNothing);
      await tester.tap(find.textContaining('Windows Time'));
      await tester.pumpAndSettle();
      expect(find.text('14 of 17 services are running.'), findsOneWidget);
      expect(find.text('W32Time'), findsOneWidget, reason: 'is opened');

      // Back at the results, not at the overview.
      await tester.tap(find.text('This PC'));
      await tester.pumpAndSettle();
      expect(find.byType(InventoryOverview), findsNothing);
      await tester.enterText(find.byType(TextField), 'not in here');
      await tester.pumpAndSettle();
      expect(find.text('Nothing found'), findsOneWidget);
    });

    testWidgets('a failed part is said and can be read again', (tester) async {
      final controller = await open(
        tester,
        prepare: (ipc) => ipc.fails = InventoryDomainId.software,
      );
      controller.setPageVisible(true);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Not everything could be read.'),
        findsOneWidget,
      );
      ipc.fails = null;
      await tester.tap(find.byTooltip('Read everything again'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Not everything could be read.'),
        findsNothing,
      );
    });

    testWidgets('fits the smallest window and large text', (tester) async {
      for (final scale in [1.0, 1.5]) {
        (await open(
          tester,
          size: const Size(1200, 742),
          textScale: scale,
        ))
            .setPageVisible(true);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'overview $scale');
        await tester.tap(find.text('Processor'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'list $scale');
        expect(find.text('Base speed'), findsWidgets, reason: 'is opened');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });
}
