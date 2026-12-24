import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/features/timeline/timeline_activity.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse_protocol/pulse_wire.dart';

void main() {
  TimelineActivitySummary summary(
    List<int> severities, {
    bool hasMore = false,
  }) =>
      TimelineActivitySummary.of(
        [for (final severity in severities) TimelineEvent(severity: severity)],
        when: 'in the last hour',
        hasMore: hasMore,
      );

  test('problems come before warnings, and critical counts as one', () {
    final mixed = summary([
      Severity.error,
      Severity.warning,
      Severity.info,
      Severity.critical,
    ]);
    expect(mixed.headline(englishTexts), 'Windows reported 2 problems in the last hour.');
    expect(mixed.detail(englishTexts), '4 events · 2 errors · 1 warning');
    expect(
      summary([Severity.error]).headline(englishTexts),
      'Windows reported a problem in the last hour.',
    );
  });

  test('without problems it is quiet, without events nothing was reported', () {
    expect(
      summary([Severity.warning, Severity.info]).headline(englishTexts),
      'Windows was mostly quiet in the last hour.',
    );
    expect(
      summary([Severity.info, Severity.verbose]).headline(englishTexts),
      'Windows was quiet in the last hour.',
    );
    expect(
      summary([]).headline(englishTexts),
      'Windows reported nothing in the last hour.',
    );
    expect(summary([]).detail(englishTexts), contains('New events appear here'));
  });

  test('says when Pulse has not loaded all of them', () {
    expect(
      summary([Severity.info], hasMore: true).detail(englishTexts),
      'More than 1 event',
    );
  });
}
