import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/features/privacy/personal_data_redactor.dart';
import 'package:pulse_protocol/pulse_wire.dart';

void main() {
  final redactor = PersonalDataRedactor(
    userNames: ['ozsin', 'Sinan'],
    computerNames: ['DESKTOP-ABC123', 'SHOP-PC'],
    secrets: ['WD-WX12A3456789', 'To Be Filled By O.E.M.', '0'],
  );

  test('masks the user part of profile paths, even for other users', () {
    expect(
      redactor.redact(r'Faulting module C:\Users\jane.doe\AppData\x.dll'),
      r'Faulting module C:\Users\[user]\AppData\x.dll',
    );
    // JSON-escaped paths keep their double backslashes.
    expect(
      redactor.redact(r'"path": "C:\\Users\\ozsin\\Downloads"'),
      r'"path": "C:\\Users\\[user]\\Downloads"',
    );
  });

  test('keeps shared profile folders', () {
    expect(
      redactor.redact(r'C:\Users\Public\Documents'),
      r'C:\Users\Public\Documents',
    );
  });

  test('masks user and computer names as whole words only', () {
    expect(
      redactor.redact('Logon by SINAN on desktop-abc123.'),
      'Logon by [user] on [computer].',
    );
    expect(redactor.redact('Sinanoglu Holding'), 'Sinanoglu Holding');
  });

  group('in a Turkish text', () {
    test('a name inside a word stays', () {
      final names = PersonalDataRedactor(userNames: ['ali', 'Tan', 'er']);
      const text = "Windows'tan gelen uygulama çalıştı, değerler kalıcı değil.";
      expect(names.redact(text), text);
      expect(
        names.redact("Ali'nin oturumu, 'Tan' ve \"er\""),
        "[user]'nin oturumu, '[user]' ve \"[user]\"",
      );
      // A language without spaces, where the name touches the next word.
      expect(names.redact('用户ali登录'), '用户[user]登录');
    });

    test('accounts that are ordinary words stay in ordinary text', () {
      final accounts = PersonalDataRedactor(
        accountNames: ['yönetici', 'KULLANICI', 'Yedek', 'deneme', 'Metin'],
        accountDomains: ['SUNUCU'],
      );
      const text = 'Yönetici sunucu için yedek aldı, kullanıcı deneme yaptı.';
      expect(accounts.redact(text), text);
      expect(
        accounts.redact(r'SUNUCU\yönetici, Metin'),
        r'[computer]\[user], [user]',
      );
    });
  });

  test('in a French text, accounts that are ordinary words stay', () {
    final accounts = PersonalDataRedactor(
      accountNames: ['Invité', 'SAUVEGARDE', 'famille', 'Pierre'],
      accountDomains: ['SERVEUR'],
    );
    const text = "La sauvegarde du serveur a échoué pour un invité.";
    expect(accounts.redact(text), text);
    expect(
      accounts.redact(r"SERVEUR\famille, compte d'Élise et de Pierre"),
      r"[computer]\[user], compte d'Élise et de [user]",
    );
  });

  test('masks account SIDs, keeps well-known ones', () {
    expect(
      redactor.redact('User S-1-5-21-1004336348-1177238915-682003330-1001'),
      'User S-1-5-21-[sid]',
    );
    expect(redactor.redact('SYSTEM S-1-5-18'), 'SYSTEM S-1-5-18');
  });

  test('masks e-mail, IPv4 and MAC addresses', () {
    expect(
      redactor.redact('me@example.com 192.168.1.20 AA:BB:CC:DD:EE:FF'),
      '[email] [ip] [mac]',
    );
  });

  test('long encoded text without an address is read quickly', () {
    final watch = Stopwatch()..start();
    final encoded = 'QWxhZGRpbg' * 3000;
    expect(redactor.redact('powershell -enc $encoded'), endsWith(encoded));
    expect(redactor.redact('$encoded me@example.com'), endsWith(' [email]'));
    // Used to take more than ten seconds.
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
  });

  test('keeps loopback IPs and version numbers', () {
    expect(redactor.redact('127.0.0.1 0.0.0.0'), '127.0.0.1 0.0.0.0');
    expect(redactor.redact('Windows 10.0.26200.9711'), 'Windows 10.0.26200.9711');
    expect(redactor.redact('Driver 31.0.101.5445'), 'Driver 31.0.101.5445');
  });

  test('masks real serial numbers, not firmware placeholders', () {
    expect(
      redactor.redact('Disk WD-WX12A3456789, board To Be Filled By O.E.M.'),
      'Disk [serial], board To Be Filled By O.E.M.',
    );
  });

  test('redacts strings anywhere in JSON, keeps other values', () {
    final out = redactor.redactJson({
      'computer': 'SHOP-PC',
      'count': 3,
      'events': [
        {'message': r'C:\Users\Sinan\x.txt', 'ok': true},
      ],
    });
    expect(out, {
      'computer': '[computer]',
      'count': 3,
      'events': [
        {'message': r'C:\Users\[user]\x.txt', 'ok': true},
      ],
    });
  });

  test('ignores names too short to mask safely', () {
    final short = PersonalDataRedactor(userNames: ['a'], computerNames: ['']);
    expect(short.redact('a cat'), 'a cat');
  });

  group('account names from events', () {
    final accounts = PersonalDataRedactor(
      accountNames: ['alice', "Tom & Ann O'Hara", 'test', 'IT', 'Will'],
      accountDomains: ['OTHERPC', 'SERVER'],
    );

    test('are masked everywhere, with their domain', () {
      expect(
        accounts.redact(r'User OTHERPC\alice logged on. Alice, alicent.'),
        r'User [computer]\[user] logged on. [user], alicent.',
      );
    });

    test('are masked in escaped XML and HTML', () {
      expect(
        accounts.redact('<User>Tom &amp; Ann O&apos;Hara</User>'
            '<td>Tom &amp; Ann O\'Hara</td>'),
        '<User>[user]</User><td>[user]</td>',
      );
    });

    test('that are ordinary words stay in ordinary text', () {
      const text = 'The test will run on the server. IT can wait: it is a '
          r'test of \\server\test and C:\test\it.log';
      expect(accounts.redact(text), text);
    });

    test('that are ordinary words are masked where an account stands', () {
      expect(
        accounts.redact(r'on behalf of SERVER\test for a test'),
        r'on behalf of [computer]\[user] for a test',
      );
      expect(
        accounts.redact('Account Name:\t\tWill\r\nA new user will log on.'),
        'Account Name:\t\t[user]\r\nA new user will log on.',
      );
      expect(
        accounts.redact("<Data Name='TargetUserName'>test</Data>"
            "<Data Name='TargetDomainName'>SERVER</Data>"
            "<Data Name='TaskName'>test</Data>"),
        "<Data Name='TargetUserName'>[user]</Data>"
        "<Data Name='TargetDomainName'>[computer]</Data>"
        "<Data Name='TaskName'>test</Data>",
      );
    });

    test('leave no part of an e-mail address behind', () {
      expect(accounts.redact('alice@contoso.com'), '[email]');
    });

    test('can be thousands, and the longest one wins', () {
      final many = PersonalDataRedactor(
        accountNames: [for (var i = 0; i < 5000; i++) 'user$i', 'user1 smith'],
      );
      final watch = Stopwatch()..start();
      expect(
        many.redact('user1 user1 smith user4999 user5000 ' * 2000),
        '[user] [user] [user] user5000 ' * 2000,
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('that are ordinary words are masked behind the dot of this PC', () {
      expect(accounts.redact(r'.\test'), r'.\[user]');
      expect(accounts.redact(r'a,.\test,b'), r'a,.\[user],b');
      expect(accounts.redact(r'<td>.\Will</td>'), r'<td>.\[user]</td>');
      // A relative path is no account.
      const command = r'cmd /c .\test\run.cmd & .\test.exe & .\test';
      expect(accounts.redact(command), command);
    });

    test('and computers that are ordinary words are masked behind a label', () {
      expect(
        accounts.redact('Source Workstation:\tSERVER\r\nThe server stopped.'),
        'Source Workstation:\t[computer]\r\nThe server stopped.',
      );
      expect(
        accounts.redact(r'ClientMachine = SERVER; Path = \\server\share'),
        r'ClientMachine = [computer]; Path = \\server\share',
      );
      expect(
        accounts.redact('Server name: \\\\SERVER\r\nPath: C:\\server'),
        'Server name: \\\\[computer]\r\nPath: C:\\server',
      );
      expect(
        accounts.redact("<Data Name='Workstation'>\\\\SERVER</Data>"
            "<Data Name='UserWorkstations'>SERVER,OTHERPC</Data>"
            "<Data Name='TaskName'>server</Data>"),
        "<Data Name='Workstation'>\\\\[computer]</Data>"
        "<Data Name='UserWorkstations'>[computer],[computer]</Data>"
        "<Data Name='TaskName'>server</Data>",
      );
    });

    test('are looked for in linear time', () {
      final watch = Stopwatch()..start();
      for (final text in [
        'a' * 30000,
        ' ' * 30000,
        ':${' ' * 30000}x',
        r'\' * 30000,
        r'.\' * 15000,
        ':=' * 15000,
        "<Data Name='Workstation'>${'SERVER,' * 5000}x y</Data>",
      ]) {
        accounts.redact(text);
      }
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('stay apart from the "Null" Windows writes for no name', () {
      // The message of NTLM 4023 is not translated.
      const message = 'Remote Client Information:\r\n\tUsername: Null\r\n'
          '\tDomain: Null\r\n\tClient Machine: OTHERPC\r\n'
          '\tClient Network Name: Null\r\n';
      const xml = "<Event><EventData><Data Name='Username'>Null</Data>"
          "<Data Name='DomainName'>Null</Data>"
          "<Data Name='RemoteClientMachine'>OTHERPC</Data>"
          "<Data Name='ClientNetworkName'>Null</Data></EventData></Event>";
      const logon = "<Event><EventData><Data Name='TargetUserName'>bob</Data>"
          "<Data Name='TargetDomainName'>SERVER</Data></EventData></Event>";
      final redactor = PersonalDataRedactor.forThisPc(
        events: [
          TimelineEvent(
            providerName: 'Microsoft-Windows-NTLM',
            winEventId: 4023,
            message: message,
            rawXml: xml,
          ),
          TimelineEvent(
            providerName: 'Microsoft-Windows-Security-Auditing',
            winEventId: 4624,
            rawXml: logon,
          ),
        ],
      );
      expect(redactor.redact(message), message.replaceAll('OTHERPC', '[computer]'));
      expect(redactor.redact(xml), xml.replaceAll('OTHERPC', '[computer]'));
      // A real domain of the same export, here one that is an ordinary word.
      expect(
        redactor.redact('Account Domain:\t\tSERVER\r\n'),
        'Account Domain:\t\t[computer]\r\n',
      );
      expect(
        redactor.redact(logon),
        logon.replaceAll('bob', '[user]').replaceAll('SERVER', '[computer]'),
      );
    });

    test('are collected by forThisPc', () {
      final redactor = PersonalDataRedactor.forThisPc(
        events: [
          TimelineEvent(
            computerName: 'OTHERPC',
            message: r'User: OTHERPC\alice',
          ),
        ],
      );
      expect(
        redactor.redact(r'alice, OTHERPC\alice, SYSTEM'),
        r'[user], [computer]\[user], SYSTEM',
      );
    });
  });
}
