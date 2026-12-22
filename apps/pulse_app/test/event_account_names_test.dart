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

  group('computer fields', () {
    Set<String> computersOf(TimelineEvent e) =>
        EventAccountNames.of([e]).domains;

    test('name the other computer', () {
      const wmi = 'Microsoft-Windows-WMI-Activity';
      for (final e in [
        event(data: {'WorkstationName': 'OTHERPC'}),
        event(id: 4648, data: {'TargetServerName': 'OTHERPC'}),
        event(id: 4776, data: {'Workstation': r'\\OTHERPC'}),
        event(id: 4778, data: {'ClientName': 'OTHERPC'}),
        event(id: 4779, data: {'ClientName': 'OTHERPC'}),
        event(provider: wmi, id: 5858, data: {'ClientMachine': 'OTHERPC'}),
        event(
          provider: 'Microsoft-Windows-NTLM',
          id: 4022,
          data: {'RemoteClientMachine': 'OTHERPC', 'ClientNetworkName': 'Null'},
        ),
        event(
          provider: 'Microsoft-Windows-SMBClient',
          id: 30803,
          data: {'ServerName': r'\OTHERPC'},
        ),
        event(
          provider: 'Microsoft-Windows-SMBServer',
          id: 1006,
          data: {'ClientName': r'\\OTHERPC'},
        ),
        event(
          provider: 'Microsoft-Windows-TerminalServices-ClientActiveXCore',
          id: 1024,
          data: {'Name': 'ServerAddress', 'Value': 'OTHERPC'},
        ),
        event(
          provider: 'Microsoft-Windows-DistributedCOM',
          id: 10028,
          data: {'param1': 'OTHERPC', 'param2': '1a2c'},
        ),
      ]) {
        expect(
          computersOf(e),
          {'OTHERPC'},
          reason: '${e.providerName} ${e.winEventId}',
        );
      }
    });

    test('hold a full name, a computer account or a list', () {
      expect(
        computersOf(event(
          id: 4742,
          data: {'DnsHostName': 'reception-desk-left.contoso.local'},
        )),
        {
          'reception-desk-left.contoso.local',
          'reception-desk-left',
          'reception-desk-',
        },
      );
      final npsLogon = EventAccountNames.of([
        event(id: 6272, data: {'SubjectMachineName': r'CONTOSO\OTHERPC$'}),
      ]);
      expect(npsLogon.domains, {'CONTOSO', 'OTHERPC'});
      expect(npsLogon.users, isEmpty);
      expect(
        computersOf(event(
          id: 4738,
          data: {'UserWorkstations': 'FRONTDESK,OTHERPC'},
        )),
        {'FRONTDESK', 'OTHERPC'},
      );
    });

    test('lead to accounts of that computer in other events', () {
      expect(
        EventAccountNames.of([
          event(data: {'WorkstationName': 'OTHERPC'}),
          event(message: r'on behalf of user OTHERPC\bob for a reason'),
        ]).users,
        {'bob'},
      );
    });

    test('hold values that name no computer', () {
      for (final value in [
        '-',
        'Unknown',
        'LOCAL',
        'localhost',
        'Null',
        '%%1793',
        '192.0.2.7',
        '2001:db8::7',
        'host/files',
      ]) {
        expect(
          computersOf(event(data: {'WorkstationName': value})),
          isEmpty,
          reason: value,
        );
      }
    });

    test('and account fields can say that there is no name', () {
      final names = EventAccountNames.of([
        event(
          provider: 'Microsoft-Windows-NTLM',
          id: 4023,
          data: {
            'Username': 'Null',
            'DomainName': 'Null',
            'RemoteClientMachine': 'OTHERPC',
            'ClientNetworkName': 'Null',
          },
        ),
        event(data: {'TargetUserName': 'bob', 'TargetDomainName': 'CONTOSO'}),
      ]);
      expect(names.users, {'bob'});
      expect(names.domains, {'OTHERPC', 'CONTOSO'});
    });

    test('of the same name hold something else in other events', () {
      for (final e in [
        // The user of an application, and a RADIUS client.
        event(id: 4665, data: {'ClientName': 'something'}),
        event(id: 6272, data: {'ClientName': 'something'}),
        event(
          provider: 'Microsoft-Windows-PDC',
          id: 1,
          data: {'ClientName': 'something'},
        ),
        event(
          provider: 'Microsoft-Windows-AppXDeployment-Server',
          id: 6209,
          data: {'ServerName': 'something'},
        ),
        event(
          provider: 'Microsoft-Windows-DistributedCOM',
          id: 10010,
          data: {'param1': 'something'},
        ),
        event(
          provider: 'Some Service',
          id: 1024,
          data: {'Value': 'something'},
        ),
      ]) {
        expect(
          computersOf(e),
          isEmpty,
          reason: '${e.providerName} ${e.winEventId}',
        );
      }
    });
  });

  group('service accounts', () {
    EventAccountNames namesOf(String account) =>
        EventAccountNames.of(const [], serviceAccounts: [account]);

    test('name a user, with or without a domain', () {
      for (final (account, user, domains) in [
        (r'.\alice', 'alice', <String>{}),
        (r'.\John Smith', 'John Smith', <String>{}),
        (r'OTHERPC\alice', 'alice', {'OTHERPC'}),
        (r'CONTOSO\alice', 'alice', {'CONTOSO'}),
        ('alice@contoso.local', 'alice', <String>{}),
        // A managed service account, not a computer.
        (r'CONTOSO\svc-orders$', 'svc-orders', {'CONTOSO'}),
      ]) {
        final names = namesOf(account);
        expect(names.users, {user}, reason: account);
        expect(names.domains, domains, reason: account);
      }
    });

    test('that are built in stay', () {
      for (final account in [
        '',
        'LocalSystem',
        r'NT AUTHORITY\LocalService',
        r'NT Authority\NetworkService',
        r'NT AUTHORITY\SYSTEM',
        r'NT AUTHORITY\SERVIZIO DI RETE',
        r'NT-AUTORITÄT\NETZWERKDIENST',
        r'AUTORITE NT\SERVICE RÉSEAU',
        r'NT SERVICE\MSSQL$PAYROLL',
        r'.\Administrator',
        r'\Driver\Xns',
      ]) {
        final names = namesOf(account);
        expect(names.users, isEmpty, reason: account);
        expect(names.domains, isEmpty, reason: account);
      }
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
