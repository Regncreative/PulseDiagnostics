import 'package:pulse_protocol/pulse_wire.dart';

import '../../l10n/l10n.dart';
import '../explanations/explanation_translations.dart';

/// An event type the user chose to hide from the Timeline (issue #25):
/// every event with this provider and Event ID.
///
/// Hiding only changes what Pulse shows. Windows' logs are untouched, the
/// events stay in reports and exports, and Settings lists every hidden type
/// so it can be shown again.
class HiddenEventType {
  const HiddenEventType({
    required this.provider,
    required this.eventId,
    required this.title,
    required this.hiddenAtUnixMs,
    this.titleTexts = const [],
  });

  /// Provider name as Windows reports it, e.g. "Microsoft-Windows-TPM-WMI".
  final String provider;
  final int eventId;

  /// The event's English title when it was hidden, so Settings can name it.
  final String title;

  /// What [title] was made from, to show it in another language. Empty for
  /// types hidden before the service sent it.
  final List<ExplanationText> titleTexts;
  final int hiddenAtUnixMs;

  String get key => hiddenEventTypeKey(provider, eventId);

  /// The name of this type in the app's language.
  String nameIn(
    PulseLocalizations texts,
    ExplanationTranslations explanations,
  ) =>
      switch (key) {
        _appCrash => texts.hiddenAppCrashes,
        _appHang => texts.hiddenAppHangs,
        _serviceCrashWithRecovery => texts.hiddenServiceCrashesWithRecovery,
        _serviceCrash => texts.hiddenServiceCrashes,
        _ when title.isEmpty => '$provider $eventId',
        _ => explanations.translate(title, titleTexts),
      };

  Map<String, dynamic> toJson() => {
        'provider': provider,
        'event_id': eventId,
        'title': title,
        if (titleTexts.isNotEmpty)
          'title_texts': [
            for (final text in titleTexts)
              {'id': text.id, 'values': text.values},
          ],
        'hidden_at_unix_ms': hiddenAtUnixMs,
      };

  static HiddenEventType? fromJson(Map<String, dynamic> json) {
    final provider = json['provider']?.toString().trim() ?? '';
    final eventId = json['event_id'];
    if (provider.isEmpty || eventId is! num) return null;
    return HiddenEventType(
      provider: provider,
      eventId: eventId.toInt(),
      title: json['title']?.toString() ?? '',
      hiddenAtUnixMs: (json['hidden_at_unix_ms'] as num?)?.toInt() ?? 0,
      titleTexts: _titleTextsFrom(json['title_texts']),
    );
  }

  static List<ExplanationText> _titleTextsFrom(Object? json) => [
        if (json is List)
          for (final text in json)
            if (text is Map)
              ExplanationText(
                id: text['id']?.toString() ?? '',
                values: {
                  if (text['values'] case final Map values)
                    for (final MapEntry(:key, :value) in values.entries)
                      '$key': '$value',
                },
              ),
      ];
}

/// Provider names are case-insensitive in Windows, so the key is too.
String hiddenEventTypeKey(String provider, int eventId) =>
    '${provider.trim().toLowerCase()}#$eventId';

/// The key of [event]'s type, or null when it has no provider to match on.
String? hiddenEventTypeKeyOf(TimelineEvent event) {
  if (event.providerName.trim().isEmpty) return null;
  return hiddenEventTypeKey(event.providerName, event.winEventId);
}

/// Event types whose titles name one app or service ("Discord Crashed"),
/// while hiding the type hides it for every app or service.
final _typeTitles = {
  _appCrash: englishTexts.hiddenAppCrashes,
  _appHang: englishTexts.hiddenAppHangs,
  _serviceCrashWithRecovery: englishTexts.hiddenServiceCrashesWithRecovery,
  _serviceCrash: englishTexts.hiddenServiceCrashes,
};

// Not translated: provider and Event ID
const _appCrash = 'application error#1000';
// Not translated: provider and Event ID
const _appHang = 'application hang#1002';
// Not translated: provider and Event ID
const _serviceCrashWithRecovery = 'service control manager#7031';
// Not translated: provider and Event ID
const _serviceCrash = 'service control manager#7034';

/// The English name of [event]'s type, stored when it is hidden.
String hiddenEventTypeTitleOf(TimelineEvent event, String displayTitle) {
  final key = hiddenEventTypeKeyOf(event);
  return _typeTitles[key] ?? displayTitle;
}
