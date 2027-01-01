// What French writes differently from English and Turkish (ADR-017): units,
// one and zero as the same number, and the space before some marks.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pulse/features/crashes/crash_history_summary.dart';
import 'package:pulse/features/explanations/explanation_translations.dart';
import 'package:pulse/features/inventory/inventory_words.dart';
import 'package:pulse/l10n/dates.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/l10n/numbers.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse/presentation/health/resource_usage.dart';
import 'package:pulse/presentation/health/widgets/process_inventory/process_display_name.dart';
import 'package:pulse/presentation/utils/pulse_formatters.dart';
import 'package:pulse_protocol/pulse_wire.dart';

void main() {
  final texts = lookupPulseLocalizations(const Locale('fr'));
  const megabyte = 1024 * 1024;
  setUpAll(initializeDateFormatting);

  test('dates', () {
    final time = DateTime(2026, 12, 16, 21, 47);
    expect(texts.dateAndTime(time), '16 déc. 21:47');
    expect(texts.shortDate(time), 'mer. 16 déc.');
    expect(texts.longDate(time), 'mercredi 16 décembre');
    final newYear = DateTime(2027);
    expect(texts.dayAndMonth(newYear), '1er janv.');
    expect(texts.fullDate(newYear), '1er janvier 2027');
    expect(texts.longDate(newYear), 'vendredi 1er janvier');
    expect(texts.dayAndMonth(DateTime(2027, 1, 11)), '11 janv.');
    expect(englishTexts.fullDate(newYear), '1 January 2027');
  });

  test('numbers and units', () {
    expect(texts.asPercent(82.5, 1), '82,5\u00A0%');
    expect(texts.grouped(1234567), '1\u202F234\u202F567');
    expect(formatDiskRate(texts, 50.0 * megabyte), '50,0 Mo/s');
    expect(formatMemorySize(texts, 512 * megabyte), '512 Mo');
    expect(formatMemorySize(texts, 2048 * megabyte), '2,00 Go');
    expect(memorySize(texts, 16384 * megabyte), '16 Go');
    expect(driveSize(texts, 2000398934016), '2 To');
    expect(ChartUnit.gigabytes.nameIn(texts), 'Go');
    expect(
      formatResource(texts, HealthPanelKind.network, 25e6 / 8),
      '25,0 Mbit/s',
    );
  });

  test('sizes in both kinds of units', () {
    addTearDown(() => PulseFormatters.binaryUnits = true);
    expect(formatBytesBinary(texts, 0), '0 o');
    expect(formatBytesBinary(texts, 512), '512 o');
    expect(formatBytesBinary(texts, 3 * megabyte), '3,0 Mio');
    PulseFormatters.binaryUnits = false;
    expect(formatBytesBinary(texts, 3000000), '3,0 Mo');
    expect(formatBytesBinary(englishTexts, 3000000), '3.0 MB');
  });

  test('zero and one are both singular', () {
    expect(texts.countEvents(0), '0 événement');
    expect(texts.countEvents(1), '1 événement');
    expect(texts.countEvents(2), '2 événements');
  });

  test('crashes are counted', () {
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

    final game = crash(CrashKind.appCrash, 'game.exe', count: 5);
    final blueScreen = crash(CrashKind.blueScreen, '0x9F');
    expect(said([game, blueScreen]), (
      'game a planté 5 fois en 30 jours.',
      '6 plantages en tout, dont 1 écran bleu.',
    ));
    expect(
      said([blueScreen, crash(CrashKind.appHang, 'tool.exe')]).$2,
      "Chacun s'est produit une fois, dont 1 écran bleu.",
    );
    expect(said([]).$1, 'Aucun plantage au cours des 30 derniers jours.');
  });

  test('programs have the name Windows gives them', () {
    String nameOf(String fileName) =>
        ProcessDisplayNames.friendlySync(texts, fileName);
    expect(nameOf('explorer.exe'), 'Explorateur Windows');
    expect(nameOf('Taskmgr.exe'), 'Gestionnaire des tâches');
  });

  test('a mark never starts a line', () {
    // French puts a space before these marks. A line must not break there.
    final breaks = RegExp(r'« | [:;?!%»]');
    for (final path in [
      'lib/l10n/pulse_fr.arb',
      'assets/explanation_texts/fr.json',
    ]) {
      final file = jsonDecode(File(path).readAsStringSync());
      for (final MapEntry(:key, :value) in (file as Map).entries) {
        expect(value, isNot(contains(breaks)), reason: '$key in $path');
      }
    }
  });
}
