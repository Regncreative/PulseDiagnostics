import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/features/privacy/event_account_names.dart';
import 'package:pulse_protocol/pulse_wire.dart';

/// Field names and message layouts are those of the event templates Windows
/// ships. All names are made up.
void main() {
  TimelineEvent event({
    String provider = 'Microsoft-Windows-Security-Auditing',
    int id = 4624,
    String computer = '',
    String message = '',
    Map<String, String> data = const {},
    String xml = '',
  }) =>
      TimelineEvent(
        providerName: provider,
        winEventId: id,
        computerName: computer,
        message: message,
        rawXml: data.isEmpty
            ? xml
            : '<Event><EventData>${[
                for (final MapEntry(:key, :value) in data.entries)
                  "<Data Name='$key'>$value</Data>",
              ].join()}</EventData></Event>',
      );

  Set<String> usersOf(TimelineEvent e, {List<String> known = const []}) =>
      EventAccountNames.of([e], knownDomains: known).users;

  group('Event XML', () {
    test('holds names in the documented account fields', () {
      final names = EventAccountNames.of([
        event(data: {
          'SubjectUserSid': 'S-1-5-21-1-2-3-1104',
          'SubjectUserName': 'dora',
          'SubjectDomainName': 'CONTOSO',
          'TargetUserName': 'alice',
          'TargetDomainName': 'contoso.local',
          'TargetOutboundUserName': '-',
          'TargetOutboundDomainName': '-',
        }),
        event(id: 4720, data: {
          'SamAccountName': 'ksmith',
          'DisplayName': 'Ken Smith',
          'UserPrincipalName': 'ken.smith@contoso.local',
        }),
        event(id: 4732, data: {
          'MemberName': r'CN=Doe\, Jane,CN=Users,DC=contoso,DC=local',
          'TargetUserName': 'Administrators',
          'TargetDomainName': 'Builtin',
        }),
        event(id: 4778, data: {
          'AccountName': 'erin',
          'AccountDomain': 'FABRIKAM',
        }),
      ]);
      expect(names.users, {
        'dora',
        'alice',
        'ksmith',
        'Ken Smith',
        'ken.smith',
        'Doe, Jane',
        'erin',
      });
      expect(names.domains, {'CONTOSO', 'contoso.local', 'contoso', 'FABRIKAM'});
    });

    test('a display name counts only next to an account', () {
      expect(usersOf(event(data: {'DisplayName': 'Print Spooler'})), isEmpty);
    });

    test('UserData elements are fields too', () {
      expect(
        usersOf(event(
          provider: 'Microsoft-Windows-TerminalServices-LocalSessionManager',
          id: 21,
          xml: "<Event><UserData><EventXML xmlns='Event_NS'>"
              r'<User>OTHERPC\John Smith</User><SessionID>2</SessionID>'
              '</EventXML></UserData></Event>',
        )),
        {'John Smith', 'John'},
      );
    });

    test('a value can be a sentence', () {
      expect(
        usersOf(event(
          provider: 'Some Service',
          id: 1,
          computer: 'OTHERPC',
          xml: r'<Event><EventData><Data>Login: OTHERPC\bob signed in</Data>'
              '</EventData></Event>',
        )),
        contains('bob'),
      );
    });

    test('built-in accounts stay, by name and by SID', () {
      expect(
        usersOf(event(data: {
          'SubjectUserSid': 'S-1-5-19',
          'SubjectUserName': 'Lokaler Dienst',
          'SubjectDomainName': 'NT-AUTORITÄT',
          'TargetUserName': 'NETWORK SERVICE',
          'TargetDomainName': 'NT AUTHORITY',
        })),
        isEmpty,
      );
      for (final name in ['SYSTEM', 'LocalSystem', 'Administrator', 'Guest']) {
        expect(usersOf(event(data: {'TargetUserName': name})), isEmpty);
      }
    });

    test('a failed logon names a real account next to the empty SID', () {
      expect(
        usersOf(event(id: 4625, data: {
          'TargetUserSid': 'S-1-0-0',
          'TargetUserName': 'alice',
        })),
        {'alice'},
      );
    });

    test('a computer account is a computer', () {
      final names = EventAccountNames.of([
        event(data: {
          'SubjectUserSid': 'S-1-5-18',
          'SubjectUserName': r'WIN81$',
          'SubjectDomainName': 'CONTOSO',
        }),
      ]);
      expect(names.users, isEmpty);
      expect(names.domains, {'WIN81', 'CONTOSO'});
    });

    test('numbered fields count where Windows puts an account in them', () {
      const data = {'param1': 'explorer.exe', 'param7': r'OLDNAME\bob'};
      expect(
        usersOf(event(provider: 'User32', id: 1074, data: data)),
        {'bob'},
      );
      expect(usersOf(event(provider: 'disk', id: 7, data: data)), isEmpty);
    });

    test('identifiers are not names', () {
      for (final value in [
        'S-1-5-21-1-2-3-1001',
        '0xffffe001',
        '{21ad19da-bdd5-4321-9fcc-9a9dc0846f03}',
        '%%1842',
        '-',
      ]) {
        expect(usersOf(event(data: {'User': value})), isEmpty, reason: value);
      }
    });

    test('escaped characters are read', () {
      expect(
        usersOf(event(data: {'TargetUserName': 'Tom &amp; Ann O&apos;Hara'})),
        {"Tom & Ann O'Hara"},
      );
    });
  });

  group('messages', () {
    test('name accounts behind a known computer', () {
      expect(
        usersOf(event(
          computer: 'otherpc.contoso.local',
          message: 'The process Explorer.exe has initiated the restart on '
              r'behalf of user OTHERPC\bob for the following reason: Other',
        )),
        {'bob'},
      );
      expect(
        usersOf(event(message: r'Owner: thispc\bob.'), known: ['THISPC']),
        {'bob'},
      );
    });

    test('name accounts behind the 15 characters of a NetBIOS name', () {
      expect(
        usersOf(event(
          computer: 'RECEPTION-DESK-LEFT',
          message: r'User: RECEPTION-DESK-\bob',
        )),
        {'bob'},
      );
    });

    test('names with spaces end with the line or the list item', () {
      for (final message in [
        'Kullanıcı: OTHERPC\\John Smith\r\nOturum Kimliği: 2',
        r'Kullanıcı: OTHERPC\John Smith, iş: Updater',
        r'User = OTHERPC\John Smith; ClientProcessId = 1',
        r'to the user OTHERPC\John Smith SID (S-1-5-21-1-2-3-1001) from',
      ]) {
        expect(
          usersOf(event(computer: 'OTHERPC', message: message)),
          {'John Smith', 'John'},
          reason: message,
        );
      }
    });

    test('an account SID reveals an unknown domain, in any language', () {
      // Windows Türkçe, DistributedCOM 10016: the SID stands before the name.
      final names = EventAccountNames.of([
        event(
          provider: 'Microsoft-Windows-DistributedCOM',
          id: 10016,
          computer: 'NEWNAME',
          message: 'LocalHost (LRPC Kullanan) adresindeki SID değeri '
              r'(S-1-5-21-1-2-3-1001) olan OLDNAME\bob kullanıcısına Yerel '
              'Etkinleştirme izni vermiyor.',
        ),
        event(message: r'User: OLDNAME\carol'),
      ]);
      expect(names.users, {'bob', 'carol'});
      expect(names.domains, {'NEWNAME', 'OLDNAME'});
    });

    test('a remote logon names the account without its domain', () {
      expect(
        usersOf(event(
          provider: 'Microsoft-Windows-TerminalServices-RemoteConnectionManager',
          id: 1149,
          message: 'Uzak Masaüstü Hizmetleri: Kullanıcı kimlik doğrulaması '
              'gerçekleştirildi:\r\n\r\nKullanıcı: bob\r\nEtki Alanı: \r\n'
              'Kaynak Ağ Adresi: 192.0.2.7',
        )),
        {'bob'},
      );
    });

    test('a service account of this PC starts with a dot', () {
      expect(
        usersOf(event(message: 'Service Account:  .\\svc-sql\r\n')),
        {'svc-sql'},
      );
    });

    test('paths, shares and other names with a backslash are no accounts', () {
      for (final message in [
        r'\\OTHERPC\projects\plan.docx',
        r'C:\logs\OTHERPC\app.log',
        r'OTHERPC\share\file.txt',
        r'NT AUTHORITY\SYSTEM SID (S-1-5-18), S-1-5-21-1-2-3-1001',
        r'ExecQuery - ROOT\CIMV2 for S-1-5-21-1-2-3-1001',
        r"Server name is 'OTHERPC\SQLEXPRESS'.",
        r'NT SERVICE\TrustedInstaller',
      ]) {
        expect(
          usersOf(event(computer: 'OTHERPC', message: message)),
          isEmpty,
          reason: message,
        );
      }
    });
  });
}
