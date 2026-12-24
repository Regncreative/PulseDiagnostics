import 'dart:io';

import 'package:pulse_protocol/pulse_wire.dart';

import 'event_account_names.dart';
import 'name_pattern.dart';
import 'ordinary_words.dart';

/// Masks details that identify a person or a machine in exported files, so a
/// report can be shared (for example in a forum or support ticket).
///
/// Masked:
/// - user names and the user part of `C:\Users\<name>\` paths → `[user]`
/// - account names found in the exported events → `[user]`. A name that is
///   also an ordinary word ("test") is masked only where an account stands:
///   behind `DOMAIN\` or `.\`, behind a label ("Account Name: test") and in the
///   account fields of Event XML
/// - computer names, also those the exported events name → `[computer]`. One
///   that is an ordinary word ("SERVER") is masked only in front of an
///   account, behind a label and in the computer fields of Event XML
/// - account SIDs (`S-1-5-21-…`) → `S-1-5-21-[sid]`
/// - e-mail addresses → `[email]`
/// - IPv4 and MAC addresses → `[ip]` / `[mac]`
/// - hardware identifiers given as [secrets] (serial numbers, asset tags)
///   → `[serial]`
///
/// Tokens use square brackets so they survive HTML, CSV, JSON and PDF.
///
/// Kept: Event IDs, providers, timestamps, versions, hardware models — what
/// is needed to understand a problem. Well-known accounts and SIDs (SYSTEM,
/// S-1-5-18, …) and loopback / unspecified IPs are not personal and stay.
///
/// Mask JSON with [redactJson] before it is encoded: in encoded text the
/// escape sequence in `\talice` hides where the name starts.
class PersonalDataRedactor {
  PersonalDataRedactor({
    Iterable<String> userNames = const [],
    Iterable<String> computerNames = const [],
    Iterable<String> accountNames = const [],
    Iterable<String> accountDomains = const [],
    Iterable<String> secrets = const [],
  })  : _users = _anyWord([
          ...userNames,
          ...accountNames.where((name) => !isOrdinaryWord(name)),
        ]),
        _computers = _anyWord([
          ...computerNames,
          ...accountDomains.where((name) => !isOrdinaryWord(name)),
        ]),
        _secrets = _usable(secrets.where((s) => !_isPlaceholder(s))) {
    final names = _usable(accountNames.where(isOrdinaryWord), minLength: 1);
    if (names.isNotEmpty) {
      final name = anyNamePattern(names);
      final domain = anyNamePattern(_usable([
        ...EventAccountNames.sharedDomains,
        ...computerNames,
        ...accountDomains,
      ]));
      // Not part of a longer path: "\\server\backup" is a share.
      _accountBehindDomain = RegExp(
        '(?<=(?<![\\w\\\\.-])(?:$domain)\\\\+)(?:$name)(?![\\w\\\\])',
        caseSensitive: false,
      );
      _accountBehindLabel = _behindLabel(name);
      // The whole value of a cell or label: ".\backup\run.cmd" is a path.
      _accountBehindDot = RegExp(
        '(?<=(?:^|[,">]|[:=][ \\t]*)\\.\\\\+)(?:$name)'
        '(?=\\\$?[ \\t]*(?:[,;"<\\r\\n]|\$))',
        caseSensitive: false,
      );
      _ordinaryAccountNames = {for (final n in names) n.toLowerCase()};
    }
    final domains = _usable(accountDomains.where(isOrdinaryWord));
    if (domains.isNotEmpty) {
      final domain = anyNamePattern(domains);
      _domainBeforeAccount = RegExp(
        '(?<![\\w\\\\.-])(?:$domain)(?=\\\\+\\[user\\])',
        caseSensitive: false,
      );
      // Also "Server name: \\SERVER", but not the end of "Path: C:\server".
      _domainBehindLabel =
          _behindLabel(domain, prefix: r'(?:(?<=[ \t])\\{1,2})?');
      _ordinaryDomainNames = {for (final d in domains) d.toLowerCase()};
    }
  }

  /// Uses this PC's user, profile folder and computer name, plus the accounts
  /// and computers named in the exported [events]: other people use this PC,
  /// and an imported .evtx may come from another one. [serviceAccounts] are
  /// the accounts of exported Windows services.
  factory PersonalDataRedactor.forThisPc({
    Iterable<TimelineEvent> events = const [],
    Iterable<String> serviceAccounts = const [],
    Iterable<String> secrets = const [],
  }) {
    final env = Platform.environment;
    final profile = env['USERPROFILE'] ?? '';
    final profileName = profile.isEmpty
        ? ''
        : profile.split(RegExp(r'[\\/]')).lastWhere(
              (part) => part.isNotEmpty,
              orElse: () => '',
            );
    final computer = env['COMPUTERNAME'] ?? '';
    final domain = env['USERDOMAIN'] ?? '';
    final accounts = EventAccountNames.of(
      events,
      knownDomains: [computer, domain],
      serviceAccounts: serviceAccounts,
    );
    return PersonalDataRedactor(
      userNames: [env['USERNAME'] ?? '', profileName],
      computerNames: [
        computer,
        if (domain.toUpperCase() != computer.toUpperCase()) domain,
        ...{for (final e in events) e.computerName},
      ],
      accountNames: accounts.users,
      accountDomains: accounts.domains,
      secrets: secrets,
    );
  }

  static const userToken = '[user]';
  static const computerToken = '[computer]';
  static const serialToken = '[serial]';

  /// Shorter names would match inside ordinary words.
  static const _minNameLength = 2;

  /// Shorter hardware identifiers are not identifying (and are often "0").
  static const _minSecretLength = 4;

  /// Values firmware ships when nobody set a real serial number.
  static const _placeholders = {
    'to be filled by o.e.m.',
    'default string',
    'not specified',
    'not applicable',
    'none',
    'n/a',
    'unknown',
    'system serial number',
    'chassis serial number',
    'base board serial number',
    '0123456789',
  };

  static final _profilePath = RegExp(
    r'([A-Za-z]:\\+Users\\+)([^\\/:*?"<>|\r\n]+)',
    caseSensitive: false,
  );

  /// Shared profile folders that do not identify anyone.
  static const _sharedProfiles = {'public', 'default', 'default user',
      'all users'};

  static final _leadingBackslashes = RegExp(r'^\\+');

  static final _accountSid = RegExp(r'S-1-5-21(?:-\d+){3,4}');

  /// Starts only at the first character of a word. Trying every character
  /// took 10 seconds for one PowerShell event with a long encoded command.
  static final _email = RegExp(r'(?<![\w.+-])[\w.+-]+@[\w-]+(?:\.[\w-]+)+');
  static final _mac = RegExp(r'\b(?:[0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}\b');
  static final _ipv4 = RegExp(r'\b(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})\b');

  final RegExp? _users;
  final RegExp? _computers;
  final List<String> _secrets;

  /// Account names and domains that are ordinary words: where they stand as
  /// an account, and in lower case for the fields of Event XML.
  RegExp? _accountBehindDomain;
  RegExp? _accountBehindLabel;
  RegExp? _accountBehindDot;
  RegExp? _domainBeforeAccount;
  RegExp? _domainBehindLabel;
  Set<String> _ordinaryAccountNames = const {};
  Set<String> _ordinaryDomainNames = const {};

  /// Masks [text]; returns it unchanged when nothing matches.
  String redact(String text) {
    if (text.isEmpty) return text;
    var out = text;
    for (final secret in _secrets) {
      out = _replaceLiteral(out, secret, serialToken);
    }
    // Before the names: of a masked "alice@contoso.com" the rest would stay.
    out = out.replaceAll(_email, '[email]');
    out = out.replaceAllMapped(_profilePath, (m) {
      final name = m.group(2)!;
      if (_sharedProfiles.contains(name.toLowerCase())) return m.group(0)!;
      return '${m.group(1)}$userToken';
    });
    out = _replace(out, _accountBehindDomain, userToken);
    out = _replaceValue(out, _accountBehindLabel, userToken);
    out = _replace(out, _accountBehindDot, userToken);
    out = _replace(out, _users, userToken);
    out = _replace(out, _domainBeforeAccount, computerToken);
    out = _replaceValue(out, _domainBehindLabel, computerToken);
    out = _replace(out, _computers, computerToken);
    if (_ordinaryAccountNames.isNotEmpty || _ordinaryDomainNames.isNotEmpty) {
      out = EventAccountNames.replaceFields(
        out,
        (value, {required isDomain}) {
          if (isDomain) return _maskOrdinaryDomains(value);
          return _ordinaryAccountNames.contains(value.toLowerCase())
              ? userToken
              : null;
        },
      );
    }
    out = out.replaceAll(_accountSid, 'S-1-5-21-[sid]');
    out = out.replaceAll(_mac, '[mac]');
    out = out.replaceAllMapped(_ipv4, (m) {
      final octets = [for (var i = 1; i <= 4; i++) int.parse(m.group(i)!)];
      if (octets.any((o) => o > 255)) return m.group(0)!; // a version number
      if (octets[0] == 127 || octets.every((o) => o == 0)) return m.group(0)!;
      return '[ip]';
    });
    return out;
  }

  /// One computer or domain, `\\NAME`, or a list of them. Null: nothing masked.
  String? _maskOrdinaryDomains(String value) {
    final masked = value.split(',').map((part) {
      final name = part.replaceFirst(_leadingBackslashes, '');
      return _ordinaryDomainNames.contains(name.toLowerCase())
          ? part.substring(0, part.length - name.length) + computerToken
          : part;
    }).join(',');
    return masked == value ? null : masked;
  }

  /// Masks every string inside decoded JSON (maps, lists, strings).
  Object? redactJson(Object? value) {
    if (value is String) return redact(value);
    if (value is List) return [for (final v in value) redactJson(v)];
    if (value is Map) {
      return {
        for (final entry in value.entries)
          entry.key: redactJson(entry.value),
      };
    }
    return value;
  }

  static List<String> _usable(
    Iterable<String> values, {
    int minLength = _minNameLength,
  }) {
    final seen = <String>{};
    final out = <String>[];
    for (final raw in values) {
      final v = raw.trim();
      if (v.length < minLength) continue;
      if (seen.add(v.toLowerCase())) out.add(v);
    }
    // Longest first, so "SHOP-PC-2" is masked before "SHOP-PC".
    out.sort((a, b) => b.length.compareTo(a.length));
    return out;
  }

  static bool _isPlaceholder(String value) {
    final v = value.trim();
    return v.length < _minSecretLength ||
        _placeholders.contains(v.toLowerCase()) ||
        RegExp(r'^[0\s.-]+$').hasMatch(v);
  }

  static String _replaceLiteral(String text, String value, String token) =>
      text.replaceAll(
        RegExp(RegExp.escape(value), caseSensitive: false),
        token,
      );

  /// Matches [names] as the whole value behind a label, as in "Name: test".
  /// The first group is what stays in front of the name. A lookbehind would
  /// read a long run of spaces again at every position.
  static RegExp _behindLabel(String names, {String prefix = ''}) => RegExp(
        '([:=][ \\t]*$prefix)(?:$names)(?=[ \\t]*(?:[;"<\\r\\n]|\$))',
        caseSensitive: false,
      );

  static String _replaceValue(String text, RegExp? pattern, String token) =>
      pattern == null
          ? text
          : text.replaceAllMapped(pattern, (m) => '${m.group(1)}$token');

  static String _replace(String text, RegExp? pattern, String token) =>
      pattern == null ? text : text.replaceAll(pattern, token);

  /// What words are made of, with the letters of European languages. Not those
  /// of languages that write without spaces, where a name touches other words.
  static const _letters =
      r'A-Za-z0-9_\u00C0-\u00D6\u00D8-\u00F6\u00F8-\u024F';

  /// Matches any of [values] as a whole word, case-insensitive: "Sinan" is
  /// found in "sinan\" and "sinan," but not in "Sinanoglu". Neither is "Ali"
  /// in "çalıştı", nor "Tan" in "Windows'tan", where it is an ending.
  static RegExp? _anyWord(Iterable<String> values) {
    final words = _usable(values);
    if (words.isEmpty) return null;
    return RegExp(
      "(?<![$_letters])(?<![$_letters]{2}['’])"
      '(?:${anyNamePattern(words)})(?![$_letters])',
      caseSensitive: false,
    );
  }
}
