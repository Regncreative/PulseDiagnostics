import 'dart:math';

import 'package:pulse_protocol/pulse_wire.dart';

import 'name_pattern.dart';

/// Account names found in events, so exports can mask the accounts of other
/// people and other PCs, not only the user who runs Pulse.
///
/// Where they are looked for:
/// - Event XML fields that hold an account, such as `TargetUserName`. The
///   names come from the event templates Windows ships
///   (`Get-WinEvent -ListProvider`) and the Security event reference:
///   https://learn.microsoft.com/previous-versions/windows/it-pro/windows-10/security/threat-protection/auditing/event-4624
/// - Event XML fields that hold only a computer, such as `WorkstationName`.
///   Their names come from the same event templates.
/// - `COMPUTER\name` and `DOMAIN\name` in messages and XML values. Labels are
///   not used, because Windows translates them ("Account Name:").
///
/// Limits: live events carry no XML until their details are opened. There, a
/// name is found only behind its computer or domain, and only the first word
/// of a name with spaces when text follows it on the same line. A computer
/// that stands alone in such a message is not found.
class EventAccountNames {
  const EventAccountNames._(this.users, this.domains);

  /// [knownDomains] are computers and domains whose accounts to look for, next
  /// to the ones the events name themselves. [serviceAccounts] are the accounts
  /// Windows services log on with, see [_AccountSearch.addServiceAccount].
  factory EventAccountNames.of(
    Iterable<TimelineEvent> events, {
    Iterable<String> knownDomains = const [],
    Iterable<String> serviceAccounts = const [],
  }) {
    final search = _AccountSearch(knownDomains);
    serviceAccounts.forEach(search.addServiceAccount);
    events.forEach(search.readFields);
    search.readQualifiedNames();
    return EventAccountNames._(search.users, search.domains);
  }

  final Set<String> users;

  /// Computers and Windows domains the accounts belong to.
  final Set<String> domains;

  /// Prefixes of cloud accounts (`AzureAD\name`). They name no one.
  static const sharedDomains = {'azuread', 'microsoftaccount', 'workgroup'};

  /// One XML element with text: its name, attributes and value.
  static final _element = RegExp(r'<([\w:.-]+)((?:\s[^<>]*)?)>([^<]*)</');
  static final _nameAttribute = RegExp('Name=(?:\'([^\']*)\'|"([^"]*)")');
  static final _numberedField = RegExp(r'^param\d+$');

  /// Replaces the account, computer and domain values in Event [xml] for which
  /// [replacement] returns a text. A computer counts as a domain. A numbered
  /// field can hold either, so it is tried as both.
  static String replaceFields(
    String xml,
    String? Function(String value, {required bool isDomain}) replacement,
  ) =>
      xml.replaceAllMapped(_element, (m) {
        final field = _fieldName(m);
        final isNumbered = _numberedField.hasMatch(field);
        final isDomain = _isDomainField(field) ||
            _computerFields.contains(field) ||
            _sharedComputerFields.containsKey(field);
        if (!isDomain && !isNumbered && !_isAccountField(field)) {
          return m.group(0)!;
        }
        final value = m.group(3)!;
        final name = _unescape(value).trim();
        final text = replacement(name, isDomain: isDomain) ??
            (isNumbered ? replacement(name, isDomain: true) : null);
        if (text == null) return m.group(0)!;
        final start = m.group(0)!.length - '</'.length - value.length;
        return '${m.group(0)!.substring(0, start)}$text</';
      });

  /// `Data` elements are named by their attribute, others by their tag.
  static String _fieldName(Match element) {
    final attribute = _nameAttribute.firstMatch(element.group(2)!);
    return (attribute?.group(1) ?? attribute?.group(2) ?? element.group(1)!)
        .toLowerCase();
  }

  static const _accountFields = {
    'account',
    'accountname',
    'detection user',
    'jobowner',
    'membername',
    'owner',
    'principalsamname',
    'remediation user',
    'samaccountname',
    'serviceaccount',
    'user',
    'usercontext',
    'userdisplayname',
    'userprincipalname',
  };

  /// `username` covers SubjectUserName, TargetUserName, ClientUserName, …
  static bool _isAccountField(String name) =>
      name.endsWith('username') || _accountFields.contains(name);

  static const _domainFields = {
    'accountdomain',
    'clientdomain',
    'domain',
    'targetdomain',
    'userdomain',
  };

  static bool _isDomainField(String name) =>
      _domainFields.contains(name) ||
      (name.endsWith('domainname') && name != 'appdomainname');

  /// Fields that hold a computer in every event template that has them.
  static const _computerFields = {
    'accountmachine',
    'clientcomputername',
    'clientmachine',
    'clientmachinefqdn',
    'clientmachinename',
    'clientnetbiosname',
    'computer name',
    'computername',
    'dcdnsname',
    'dcname',
    'dnshostname',
    'machinename',
    'recoveryserver',
    'remoteclientmachine',
    'remotehost',
    'subjectmachinename',
    'targetmachine',
    'targetservername',
    'userworkstations',
    'workstation',
    'workstationname',
  };

  /// Fields that hold a computer only in some events, by provider and Event
  /// ID (null: all of the provider). Elsewhere a `ClientName` is the user of
  /// an application or a Windows component, and a `ServerName` a COM server.
  static const _sharedComputerFields = <String, Map<String, Set<int>?>>{
    'clientname': {
      'microsoft-windows-security-auditing': {4778, 4779},
      'microsoft-windows-smbserver': null,
    },
    'servername': {
      'microsoft-windows-security-netlogon': null,
      'microsoft-windows-smbclient': null,
    },
    // "RDP ClientActiveX is trying to connect to the server (%2)".
    'value': {
      'microsoft-windows-terminalservices-clientactivexcore': {1024, 1102},
    },
  };

  static bool _isComputerField(String name, String provider, int eventId) {
    if (_computerFields.contains(name)) return true;
    final providers = _sharedComputerFields[name];
    if (providers == null || !providers.containsKey(provider)) return false;
    return providers[provider]?.contains(eventId) ?? true;
  }

  static final _entity = RegExp('&(lt|gt|quot|apos|amp|#[0-9]+|#x[0-9a-f]+);',
      caseSensitive: false);

  static String _unescape(String xml) => xml.contains('&')
      ? xml.replaceAllMapped(_entity, (m) {
          final name = m.group(1)!.toLowerCase();
          final code = switch (name) {
            'lt' => 0x3C,
            'gt' => 0x3E,
            'quot' => 0x22,
            'apos' => 0x27,
            'amp' => 0x26,
            _ => name.startsWith('#x')
                ? int.tryParse(name.substring(2), radix: 16)
                : int.tryParse(name.substring(1)),
          };
          return code == null || code > 0x10FFFF
              ? m.group(0)!
              : String.fromCharCode(code);
        })
      : xml;
}

/// Account fields that Windows only numbers. Their meaning comes from the
/// message template of the event, for example "%6\%7 SID (%8)" in 10016.
const _numberedAccountFields = <String, Map<int, ({String user, String? domain})>>{
  'microsoft-windows-distributedcom': {
    10002: (user: 'param3', domain: 'param2'),
    10003: (user: 'param3', domain: 'param2'),
    10004: (user: 'param3', domain: 'param2'),
    10015: (user: 'param6', domain: 'param5'),
    10016: (user: 'param7', domain: 'param6'),
    10017: (user: 'param6', domain: 'param5'),
    10018: (user: 'param5', domain: 'param4'),
    10019: (user: 'param5', domain: 'param4'),
    10027: (user: 'param4', domain: 'param3'),
  },
  'microsoft-windows-terminalservices-remoteconnectionmanager': {
    _rdpAuthenticated: (user: 'param1', domain: 'param2'),
    1150: (user: 'param1', domain: 'param2'),
  },
  'microsoft-windows-printservice': {
    307: (user: 'param3', domain: null),
    308: (user: 'param3', domain: null),
    309: (user: 'param3', domain: null),
    310: (user: 'param3', domain: null),
  },
  'service control manager': {
    7041: (user: 'param2', domain: null),
  },
  'user32': {
    1073: (user: 'param2', domain: null),
    1074: (user: 'param7', domain: null),
    1075: (user: 'param2', domain: null),
    1076: (user: 'param6', domain: null),
    1077: (user: 'param2', domain: null),
  },
};

/// Computer fields that Windows only numbers, for example "DCOM was unable to
/// communicate with the computer %1" in 10028. For PrintService 307 see
/// pMachineName in https://learn.microsoft.com/openspecs/windows_protocols/ms-rprn/b4a22048-7837-460e-b1bd-8d34f4270f29
const _numberedComputerFields = <String, Map<int, String>>{
  'microsoft-windows-distributedcom': {
    10006: 'param2',
    10008: 'param2',
    10009: 'param1',
    10028: 'param1',
  },
  'microsoft-windows-printservice': {
    307: 'param4',
    372: 'param9',
  },
};

/// "User authentication succeeded": its message lists the user, the domain
/// and the address, each on its own line behind a label.
const _rdpAuthenticated = 1149;

/// Collects the names of [EventAccountNames].
class _AccountSearch {
  _AccountSearch(Iterable<String> knownDomains) {
    for (final domain in knownDomains) {
      _authorities.add(domain.trim().toLowerCase());
    }
  }

  final users = <String>{};
  final domains = <String>{};

  /// Lower-case computers and domains in front of whose `\` an account is
  /// expected. More than [domains]: also shared prefixes like AzureAD.
  final _authorities = <String>{...EventAccountNames.sharedDomains};

  /// Texts with a backslash. They are read last, when all domains are known.
  final _texts = <({String text, bool isValue})>[];

  static const _maxAccountLength = 104;
  static const _maxNetBiosLength = 15;

  /// How far to read behind `DOMAIN\`: a name and the start of its SID.
  static const _lookAhead = _maxAccountLength + 24;

  /// How far to look back for the label in front of `DOMAIN\`.
  static const _lookBehind = 16;

  /// Built-in accounts and groups. They are the same on every PC.
  static const _builtInAccounts = {
    'administrator',
    'administrators',
    'anonymous logon',
    'authenticated users',
    'defaultaccount',
    'everyone',
    'guest',
    'guests',
    'interactive',
    'iusr',
    'krbtgt',
    'local service',
    'local system',
    'localservice',
    'localsystem',
    'network service',
    'networkservice',
    'none',
    'system',
    'users',
    'wdagutilityaccount',
    // Not an account: the default instance name of SQL Server Express, which
    // its events write as COMPUTER\SQLEXPRESS.
    'sqlexpress',
    // What NTLM events write when there is no user name.
    'null',
  };

  /// Authorities whose accounts are built in, and roots of registry, WMI and
  /// file paths, which also stand in front of a backslash.
  static const _otherAuthorities = {
    'builtin',
    'font driver host',
    'iis apppool',
    'nt authority',
    'nt service',
    'nt virtual machine',
    'window manager',
    // NT AUTHORITY and BUILTIN of a German and a French Windows:
    // https://learn.microsoft.com/sql/database-engine/configure-windows/configure-windows-service-accounts-and-permissions
    'autorite nt',
    'nt-autorität',
    'vordefiniert',
    'hkcr',
    'hkcu',
    'hklm',
    'hku',
    'registry',
    'root',
    'software',
    'system32',
    'windows',
  };

  /// Characters Windows does not allow in a logon name, and values that are
  /// an identifier or "nothing" instead of a name.
  static final _notAnAccount = RegExp(
    r'[\\/\[\]:;|=,+*?<>"\r\n\t]|^(?:-+|0x[0-9a-f]+|\{.*\}|S-1-[\d-]+|%.*)$',
    caseSensitive: false,
  );

  /// What Windows writes into a computer or domain field when there is none, or
  /// only an IP address, which is masked as one.
  static final _noDomainName = RegExp(
    r'^(?:local|localhost|none|null|unknown|[\d.]+)$',
    caseSensitive: false,
  );

  static final _leadingBackslashes = RegExp(r'^\\+');

  static final _notADomain = RegExp(r'[\\/\s:;,*?"<>|]');

  /// SYSTEM, services, virtual accounts and built-in groups. A failed logon
  /// has S-1-0-0 next to a real name, so that one does not count.
  static final _builtInSid = RegExp(r'^S-1-5-(?!21-)');

  /// Local and domain accounts, and Microsoft Entra ID accounts.
  static final _personalSid = RegExp(r'S-1-(?:5-21|12-1)-\d');

  static final _commonName = RegExp(r'^CN=((?:\\.|[^,\\])+)',
      caseSensitive: false);

  /// `DOMAIN\` in front of one more name, not part of a longer path.
  static final _anyAuthority =
      RegExp(r'''(?<![\w\\/:.-])([^\\\s/:*?"<>|.,;()\[\]=']{2,15})\\(?=[^\s\\])''');

  /// The name ends where the line or the list item ends.
  static final _wholeValue =
      RegExp(r'^([^\\/\[\]:;|=,+*?<>"\r\n\t]+?)[ \t]*(?:[\r\n;,]|$)');
  static final _beforeSid = RegExp(
      r'^([^\s\\/\[\]:;|=,+*?<>"()]+(?: [^\s\\/\[\]:;|=,+*?<>"()]+){0,3}?)'
      r'\s*\(?\s*(?:SID)?[\s:(]*S-1-(?:5-21|12-1)-');
  static final _firstWord = RegExp(r'^[^\s\\/\[\]:;|=,+*?<>"()@]+');
  static final _trailingPunctuation = RegExp(r"[.'!…]+$");

  static final _afterLabel = RegExp(r'[:=][ \t]*$');
  static final _localAccount =
      RegExp(r'(?<=[:=][ \t]*)\.\\([^\\/\[\]:;|=,+*?<>"\r\n\t]+)$',
          multiLine: true);
  static final _labelledValue =
      RegExp(r'^[^:\r\n]+:[ \t]*([^\s:][^:\r\n]*)$', multiLine: true);

  /// Adds the account a Windows service logs on with: `.\name`, `DOMAIN\name`
  /// or `name@domain`. Built-in ones (LocalSystem, `NT SERVICE\name`) stay.
  /// https://learn.microsoft.com/windows/win32/api/winsvc/ns-winsvc-query_service_configw
  void addServiceAccount(String account) {
    final value = account.trim();
    // A driver has an object name instead: "\Driver\Xns".
    if (value.startsWith(r'\')) return;
    // A computer cannot be a service account, so "DOMAIN\name$" is a managed
    // service account here.
    _addAccount(
      value.endsWith(r'$') ? value.substring(0, value.length - 1) : value,
    );
  }

  /// Reads the XML of [event] and remembers its texts.
  void readFields(TimelineEvent event) {
    _addComputer(event.computerName);

    final fields = <(String, String)>[];
    for (final m in EventAccountNames._element.allMatches(event.rawXml)) {
      final value = EventAccountNames._unescape(m.group(3)!).trim();
      if (value.isEmpty) continue;
      fields.add((EventAccountNames._fieldName(m), value));
      _addText(value, isValue: true);
    }
    final provider = event.providerName.toLowerCase();
    final values = {for (final (field, value) in fields) field: value};
    for (final (field, value) in fields) {
      if (EventAccountNames._isComputerField(
        field,
        provider,
        event.winEventId,
      )) {
        _addComputerValue(value);
      }
      if (EventAccountNames._isAccountField(field) ||
          // Applications and services have a display name too.
          (field == 'displayname' && values.containsKey('samaccountname'))) {
        final (:domain, :sid) = _companions(field, values);
        _addAccount(value, domain: domain, sid: sid);
      }
    }

    _addComputerValue(
      values[_numberedComputerFields[provider]?[event.winEventId]] ?? '',
    );
    final numbered = _numberedAccountFields[provider]?[event.winEventId];
    if (numbered != null) {
      _addAccount(
        values[numbered.user] ?? '',
        domain: values[numbered.domain] ?? '',
      );
      if (event.winEventId == _rdpAuthenticated) {
        _addAccount(_labelledValue.firstMatch(event.message)?.group(1) ?? '');
      }
    }

    _addText(event.message, isValue: false);
    _addText(event.summary, isValue: false);
  }

  /// Finds `DOMAIN\name` in the remembered texts.
  void readQualifiedNames() {
    // An account SID in the same text tells that an unknown DOMAIN\name is an
    // account, for example of a PC that was renamed since.
    for (final (:text, isValue: _) in _texts) {
      if (!_personalSid.hasMatch(text)) continue;
      for (final m in _anyAuthority.allMatches(text)) {
        // "NT AUTHORITY\" is found as "AUTHORITY\".
        final before = ' ${text.substring(0, m.end - 1)}'.toLowerCase();
        if (_otherAuthorities.any((a) => before.endsWith(' $a')) ||
            _accountAfter(text, m, isValue: false) == null) {
          continue;
        }
        _addDomain(m.group(1)!);
      }
    }

    final authorities =
        anyNamePattern(_authorities.where((name) => name.isNotEmpty));
    final qualified = RegExp(
      '(?<![\\w\\\\/.-])(?:$authorities)\\\\',
      caseSensitive: false,
    );
    for (final (:text, :isValue) in _texts) {
      for (final m in qualified.allMatches(text)) {
        final name = _accountAfter(text, m, isValue: isValue);
        if (name == null) continue;
        _addAccount(name);
        // "User: PC\bob logged on" and "User: PC\John Smith" look the same.
        final space = name.indexOf(' ');
        if (space > 0) _addAccount(name.substring(0, space));
      }
      for (final m in _localAccount.allMatches(text)) {
        _addAccount(m.group(1)!);
      }
    }
  }

  /// The account behind [authority], a match that ends with the backslash.
  /// Null when a longer path starts there.
  static String? _accountAfter(
    String text,
    Match authority, {
    required bool isValue,
  }) {
    final rest = text.substring(
      authority.end,
      min(text.length, authority.end + _lookAhead),
    );
    final bounded = (isValue && authority.start == 0) ||
        _afterLabel.hasMatch(
          text.substring(
            max(0, authority.start - _lookBehind),
            authority.start,
          ),
        );
    final exact = (bounded ? _wholeValue.firstMatch(rest) : null) ??
        _beforeSid.firstMatch(rest);
    final name = exact?.group(1) ?? _firstWord.stringMatch(rest);
    if (name == null || rest.startsWith(r'\', name.length)) return null;
    return name.replaceFirst(_trailingPunctuation, '');
  }

  /// The domain and SID fields that belong to an account field, for example
  /// SubjectDomainName and SubjectUserSid to SubjectUserName.
  static ({String domain, String sid}) _companions(
    String field,
    Map<String, String> values,
  ) {
    final prefix =
        field.replaceFirst(RegExp(r'(?:username|user|accountname|account)$'), '');
    String first(List<String> endings) => endings
        .map((ending) => values['$prefix$ending'])
        .firstWhere((value) => value != null, orElse: () => null) ?? '';
    return (
      domain: first(const [
        'domainname',
        'userdomainname',
        'accountdomain',
        'userdomain',
        'domain',
      ]),
      sid: first(const ['usersid', 'accountsid', 'sid']),
    );
  }

  void _addText(String text, {required bool isValue}) {
    if (text.contains(r'\')) _texts.add((text: text, isValue: isValue));
  }

  /// Accepts `name`, `DOMAIN\name`, `name@domain` and `CN=name,DC=…`.
  void _addAccount(String value, {String domain = '', String sid = ''}) {
    var name = value.trim();
    final commonName = _commonName.firstMatch(name)?.group(1);
    if (commonName != null) {
      // Escaped characters, such as the comma in "CN=Doe\, Jane".
      users.add(
        commonName.replaceAllMapped(RegExp(r'\\(.)'), (m) => m.group(1)!),
      );
      return;
    }
    final backslash = name.lastIndexOf(r'\');
    if (backslash >= 0) {
      domain = name.substring(0, backslash);
      name = name.substring(backslash + 1);
    }
    final at = name.indexOf('@');
    if (at > 0) name = name.substring(0, at);

    final isBuiltInAuthority = _isOtherAuthority(domain);
    if (name.endsWith(r'$')) {
      // The account of a computer: its name and a dollar sign.
      _addComputer(name.substring(0, name.length - 1));
      if (!isBuiltInAuthority) _addDomain(domain);
      return;
    }
    if (isBuiltInAuthority || _builtInSid.hasMatch(sid)) return;
    _addDomain(domain);
    if (name.isEmpty ||
        name.length > _maxAccountLength ||
        _notAnAccount.hasMatch(name) ||
        _builtInAccounts.contains(name.toLowerCase())) {
      return;
    }
    users.add(name);
  }

  static bool _isOtherAuthority(String domain) =>
      _otherAuthorities.contains(domain.trim().toLowerCase());

  /// Adds what a computer field holds: `NAME`, `\\NAME`, a full DNS name, the
  /// account `DOMAIN\NAME$` or, for UserWorkstations, a list of names.
  void _addComputerValue(String value) {
    for (final part in value.split(',')) {
      final name = part.trim().replaceFirst(_leadingBackslashes, '');
      if (name.endsWith(r'$')) {
        _addAccount(name);
      } else if (!_notAnAccount.hasMatch(name)) {
        _addComputer(name);
      }
    }
  }

  /// Adds a computer by its full, host and NetBIOS name. Windows cuts the
  /// last one, which stands in front of account names, to 15 characters.
  void _addComputer(String name) {
    _addDomain(name);
    final host = name.trim().split('.').first;
    if (host.length > _maxNetBiosLength) {
      _addDomain(host.substring(0, _maxNetBiosLength));
    }
  }

  /// Adds a domain, and `CONTOSO` for `contoso.local`.
  void _addDomain(String value) {
    final domain = value.trim();
    if (domain.length < 2 ||
        domain.startsWith('-') ||
        _noDomainName.hasMatch(domain) ||
        _notADomain.hasMatch(domain) ||
        _isOtherAuthority(domain)) {
      return;
    }
    final lower = domain.toLowerCase();
    if (!EventAccountNames.sharedDomains.contains(lower)) {
      domains.add(domain);
    }
    _authorities.add(lower);
    final dot = domain.indexOf('.');
    if (dot > 0) _addDomain(domain.substring(0, dot));
  }
}
