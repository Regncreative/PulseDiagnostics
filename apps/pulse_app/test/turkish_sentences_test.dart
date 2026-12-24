// Sentences the app puts together itself, in Turkish: the order of the words,
// the plurals and the dates differ from English (ADR-017).

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pulse/application/alert_state_engine.dart';
import 'package:pulse/application/background_mode_controller.dart';
import 'package:pulse/features/crashes/crash_display.dart';
import 'package:pulse/features/crashes/crash_history_summary.dart';
import 'package:pulse/features/explanations/explanation_translations.dart';
import 'package:pulse/features/history/moment_sentence.dart';
import 'package:pulse/features/timeline/timeline_activity.dart';
import 'package:pulse/l10n/dates.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/l10n/numbers.dart';
import 'package:pulse/presentation/health/health_sentence.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse/presentation/health/resource_usage.dart';
import 'package:pulse/presentation/health/widgets/process_inventory/process_display_name.dart';
import 'package:pulse_protocol/pulse_wire.dart';

void main() {
  final texts = lookupPulseLocalizations(const Locale('tr'));
  setUpAll(initializeDateFormatting);

  test('dates', () {
    final time = DateTime(2026, 12, 16, 21, 47);
    expect(texts.dayAndMonth(time), '16 Ara');
    expect(texts.dateAndTime(time), '16 Ara 21:47');
    expect(texts.shortDate(time), '16 Ara Çar');
    expect(texts.longDate(time), '16 Aralık Çarşamba');
    expect(englishTexts.dateAndTime(time), '16 Dec 21:47');
    expect(englishTexts.shortDate(time), 'Wed 16 Dec');
    expect(englishTexts.longDate(time), 'Wednesday 16 December');
  });

  test('numbers and units', () {
    const megabyte = 1024.0 * 1024;
    expect(texts.asPercent(82.5, 1), '%82,5');
    expect(englishTexts.asPercent(82.5, 1), '82.5%');
    expect(texts.grouped(1234567), '1.234.567');
    expect(englishTexts.grouped(1234567), '1,234,567');
    expect(formatDiskRate(texts, 50 * megabyte), '50,0 MB/sn');
    expect(
      formatResource(texts, HealthPanelKind.network, 25e6 / 8),
      '25,0 Mb/sn',
    );
    expect(
      formatUptime(texts, const Duration(hours: 9, minutes: 2).inMilliseconds),
      '9 sa 2 dk',
    );
  });

  test('what the PC is doing', () {
    HealthSentence said(double cpu, List<AppUsage> apps) =>
        HealthSentence.of(
          texts,
          HealthViewState()
            ..applySample(HealthSample(hasCpuPercent: true, cpuPercent: cpu)),
          apps,
        );
    AppUsage app(String name, double share) => AppUsage(
          id: name,
          name: name,
          shares: ResourceShares({HealthPanelKind.cpu: share}),
        );

    expect(said(90, [app('blender', 70)]).title, 'Bilgisayarınız yoğun.');
    expect(
      said(90, [app('blender', 70)]).detail,
      'İşlemcinin çoğunu blender kullanıyor (toplam kullanım %90).',
    );
    expect(
      said(90, [for (final name in 'abc'.split('')) app(name, 30)]).detail,
      'İşlemciyi en çok a kullanıyor (toplam kullanım %90).',
    );
    expect(said(90, const []).detail, 'İşlemci kullanımı %90.');
    expect(said(5, const []).title, 'Bilgisayarınız sakin.');
  });

  test('programs have the name Windows gives them', () {
    String nameOf(String fileName) =>
        ProcessDisplayNames.friendlySync(texts, fileName);
    expect(nameOf('explorer.exe'), 'Windows Gezgini');
    expect(nameOf('svchost.exe'), 'Hizmet Ana Bilgisayarı');
    expect(nameOf('Taskmgr.exe'), 'Görev Yöneticisi');
    expect(nameOf('chrome.exe'), 'Google Chrome');
  });

  test('what Windows reported', () {
    (String, String) said(List<int> severities, {bool hasMore = false}) {
      final summary = TimelineActivitySummary.of(
        [for (final severity in severities) TimelineEvent(severity: severity)],
        when: texts.windowLastHours(2),
        hasMore: hasMore,
      );
      return (summary.headline(texts), summary.detail(texts));
    }

    expect(said([Severity.error, Severity.critical, Severity.warning]), (
      'Son 2 saatte Windows 2 sorun bildirdi.',
      '3 olay · 2 hata · 1 uyarı',
    ));
    expect(said([Severity.info], hasMore: true), (
      'Son 2 saatte Windows sakindi.',
      '1 olaydan fazla',
    ));
  });

  group('crashes', () {
    CrashGroup crash(CrashKind kind, String subject, {int count = 1}) =>
        CrashGroup(kind: kind, key: subject, subject: subject, count: count);
    (String, String) said(List<CrashGroup> groups) {
      final summary = CrashHistorySummary.from(
        texts,
        ExplanationTranslations.english,
        CrashHistory(days: 30, groups: groups),
      );
      return (summary.headline, summary.detail);
    }

    test('are counted', () {
      final game = crash(CrashKind.appCrash, 'game.exe', count: 5);
      final blueScreen = crash(CrashKind.blueScreen, '0x9F');
      expect(said([game, blueScreen]), (
        'game çöktü: 30 günde 5 kez.',
        'Toplam 6 çökme oldu, biri mavi ekrandı.',
      ));
      expect(said([blueScreen, crash(CrashKind.appHang, 'tool.exe')]), (
        '30 günde 2 çökme.',
        'Her biri bir kez oldu, biri mavi ekrandı.',
      ));
      expect(said([]).$1, 'Son 30 günde çökme yok.');
    });

    test('have the same facts as in English', () {
      final group = crash(CrashKind.appCrash, 'game.exe', count: 2);
      expect(crashFacts(texts, group).first, ('Uygulama', 'game.exe'));
      expect(
        crashFacts(texts, group, complete: true).map((fact) => fact.$2),
        crashFacts(
          englishTexts,
          group,
          complete: true,
        ).map((fact) => fact.$2 == 'Unknown' ? 'Bilinmiyor' : fact.$2),
      );
    });
  });

  test('a picked moment', () {
    final picked = DateTime(2026, 12, 16, 21, 47);
    final minute = picked.millisecondsSinceEpoch;
    MomentSentence said({
      double cpuPercent = 0,
      List<TimelineEvent> events = const [],
      List<AppUsage> apps = const [],
      DateTime? now,
    }) => MomentSentence.of(
      texts,
      ExplanationTranslations.english,
      unixMs: minute,
      now: now ?? picked,
      history: MetricHistory(
        fromUnixMs: minute,
        toUnixMs: minute + const Duration(minutes: 1).inMilliseconds,
        minutesPerPoint: 1,
        points: [
          MetricPoint(startUnixMs: minute, cpu: (cpuPercent * 10).round()),
        ],
      ),
      events: events,
      apps: apps,
    );

    final busy = said(
      cpuPercent: 93,
      apps: [
        const AppUsage(
          id: 'blender.exe',
          name: 'Blender',
          shares: ResourceShares({HealthPanelKind.cpu: 80}),
        ),
      ],
    );
    expect(busy.title, 'Bilgisayarınız yoğundu (21:47).');
    expect(
      busy.detail,
      'İşlemcinin çoğunu Blender kullanıyordu (toplam kullanım %93).',
    );
    expect(
      said(now: DateTime(2026, 12, 18)).title,
      'Her şey sakindi (16 Ara Çar 21:47).',
    );
    expect(
      said(
        events: [
          TimelineEvent(
            timestampUnixMs: minute,
            severity: Severity.error,
            title: 'Discord kapandı.',
          ),
        ],
      ).title,
      'Discord kapandı (21:47).',
    );
  });

  test('what went wrong with PulseService', () {
    expect(
      texts.errorServiceAction('restart', '5'),
      startsWith('PulseService yeniden başlatılamadı (çıkış kodu 5).'),
    );
    expect(
      texts.errorServiceAction('install-start', '5'),
      startsWith('PulseService kurulamadı (çıkış kodu 5).'),
    );
  });

  testWidgets('the menu beside the clock and the notifications', (
    tester,
  ) async {
    expect(textsFor(const Locale('tr')).localeName, 'tr');

    tester.platformDispatcher.localesTestValue = const [Locale('tr', 'TR')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    expect(textsFor(null).localeName, 'tr', reason: 'Windows is Turkish');

    tester.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
    expect(textsFor(null).localeName, 'en', reason: 'Pulse has no German');

    for (final kind in AlertKind.values) {
      final (title, body) = alertTexts(texts, kind);
      final (englishTitle, englishBody) = alertTexts(englishTexts, kind);
      expect(title, isNot(englishTitle));
      expect(body, isNot(englishBody));
    }
  });
}
