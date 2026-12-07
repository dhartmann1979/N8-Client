// FRN-Protokoll gegen einen kleinen Test-Server (Verhalten wie der Java-FRN-Server bzw. adn-frn-server/tests/frnclient.py).

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/frn/frn_client.dart';
import 'package:n8_client/frn/gsm610.dart';
import 'package:n8_client/frn/models.dart';

/// Minimaler FRN-Server: antwortet auf „P“ mit dem nächsten Paket aus der Warteschlange oder 0 (nichts).
class MockFrnServer {
  late ServerSocket server;
  Socket? client;
  final List<List<int>> queue = [];
  final List<String> commands = [];
  final List<Uint8List> voice = [];
  String access = 'OK';

  /// Wie der Java-FRN-Server: dem Sprecher während seines Durchgangs nichts schicken, auch keine Antwort auf „P“.
  bool silentWhileTalking = false;
  bool talking = false;
  int pWhileTalking = 0;

  /// Server antwortet gar nicht mehr (tote Verbindung).
  bool mute = false;

  /// Sendewunsch (TX0) nicht freigeben.
  bool denyTx = false;
  int logins = 0;

  /// Wie der Java-Server, wenn er einen Befehl nicht verarbeiten kann: Verbindung des Absenders schließen.
  bool Function(String line)? dropOn;
  final _buf = <int>[];

  int get port => server.port;

  Future<void> start() async {
    server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((s) {
      client = s;
      s.listen(_onData);
    });
  }

  void _onData(Uint8List d) {
    _buf.addAll(d);
    while (true) {
      final nl = _buf.indexOf(10);
      if (nl < 0) return;
      final line = latin1.decode(_buf.sublist(0, nl)).replaceAll('\r', '');
      if (line == 'TX1') {
        if (_buf.length < nl + 1 + 325) return; // auf das ganze Sprachpaket warten
        voice.add(Uint8List.fromList(_buf.sublist(nl + 1, nl + 1 + 325)));
        _buf.removeRange(0, nl + 1 + 325);
        continue;
      }
      _buf.removeRange(0, nl + 1);
      _onLine(line);
    }
  }

  void _onLine(String line) {
    final c = client!;
    if (line.startsWith('CT:')) {
      commands.add(line);
      logins++;
      c.add(latin1.encode('2014003\r\n'));
      c.add(latin1.encode('<MT>Willkommen</MT><SV>4.15.0</SV><AL>$access</AL><BN>backup.example</BN><BP>10025</BP><ID>me1</ID><NT>Test</NT>\r\n'));
      if (access == 'OK' || access == 'ADMIN' || access == 'OWNER' || access == 'NETOWNER') {
        queueList(5, ['Test', 'Nachtschicht']);
        queueClients(0, [
          '<S>0</S><M>0</M><NN>Germany</NN><CT>Minden - JO42</CT><BC>PC Only</BC><CL>2</CL><ON>DO1ADN, Daniel</ON><ID>me1</ID><DS>N8</DS><IP>ip1</IP>',
          '<S>2</S><M>1</M><NN>Germany</NN><CT>Bielefeld - Mitte</CT><BC>446.00625FM CTC88.5</BC><CL>1</CL><ON>DL2XYZ, Anke</ON><ID>c2</ID><DS></DS><IP>ip2</IP>',
        ]);
      }
      return;
    }
    if (line == 'P') {
      if (mute) return;
      if (silentWhileTalking && talking) {
        pWhileTalking++;
        return;
      }
      if (queue.isEmpty) {
        c.add([0]);
      } else {
        c.add(queue.removeAt(0));
      }
      return;
    }
    commands.add(line);
    if (dropOn?.call(line) ?? false) {
      c.destroy();
      return;
    }
    if (line == 'TX0' && silentWhileTalking) {
      talking = true;
      c.add([1, 0, 1]); // Freigabe kommt ungefragt
      return;
    }
    if (line == 'RX0') talking = false;
    if (line == 'TX0' && !denyTx) queue.add([1, 0, 1]);
  }

  void queueList(int type, List<String> lines) {
    queue.add([type, ...latin1.encode('${lines.length}\r\n${lines.map((l) => '$l\r\n').join()}')]);
  }

  void queueClients(int talker, List<String> lines) {
    queue.add([3, talker >> 8, talker & 255, ...latin1.encode('${lines.length}\r\n${lines.map((l) => '$l\r\n').join()}')]);
  }

  void queueVoice(int index, Uint8List gsm) => queue.add([2, index >> 8, index & 255, ...gsm]);

  Future<void> close() async {
    client?.destroy();
    await server.close();
  }
}

FrnLogin login(int port) => FrnLogin(
      host: '127.0.0.1',
      port: port,
      email: 'daniel@example.org',
      password: 'geheim',
      on: 'DO1ADN, Daniel',
      band: 'PC Only',
      description: 'N8 Client',
      country: 'Germany',
      city: 'Minden - JO42',
      room: 'Test',
    );

Future<T> waitFor<T>(Stream<FrnEvent> s, bool Function(FrnEvent) f) async =>
    (await s.firstWhere(f).timeout(const Duration(seconds: 5))) as T;

void main() {
  late MockFrnServer srv;
  late FrnClient c;

  setUp(() async {
    srv = MockFrnServer();
    await srv.start();
    c = FrnClient();
  });

  tearDown(() async {
    await c.dispose();
    await srv.close();
  });

  test('Anmeldung, Räume und Stationsliste', () async {
    final events = c.events.asBroadcastStream();
    final rooms = waitFor<FrnRoomsEvent>(events, (e) => e is FrnRoomsEvent);
    final clients = waitFor<FrnClientsEvent>(events, (e) => e is FrnClientsEvent && e.stations.isNotEmpty);
    unawaited(c.connect(login(srv.port)));
    expect((await rooms).rooms, ['Test', 'Nachtschicht']);
    final st = (await clients).stations;
    expect(c.state, FrnState.online);
    expect(c.access, 'OK');
    expect(c.ownId, 'me1');
    expect(c.backupHost, 'backup.example');
    expect(c.backupPort, 10025);
    expect(st.length, 2);
    expect(st[1].callsign, 'DL2XYZ');
    expect(st[1].name, 'Anke');
    expect(st[1].muted, isTrue);
    expect(st[1].status, '2');
    expect(st[1].type, 'Gateway');
    expect(st[1].modId, 'c2');
    final ct = srv.commands.first;
    expect(ct, startsWith('CT:<VX>2014003</VX><EA>daniel@example.org</EA><PW>geheim</PW><ON>DO1ADN, Daniel</ON><CL>2</CL>'));
    expect(ct, contains('<NT>Test</NT>'));
    expect(srv.commands, contains('RX0'));
  });

  test('Falsches Passwort wird erkannt und nicht endlos wiederholt', () async {
    srv.access = 'WRONG';
    final ev = waitFor<FrnInfoEvent>(c.events, (e) => e is FrnInfoEvent && e.level == 'error');
    unawaited(c.connect(login(srv.port)));
    expect((await ev).text, contains('Passwort'));
  });

  test('Empfang: Sprache wird dekodiert, Sprecher erkannt, Ende per Zeitüberschreitung', () async {
    final events = c.events.asBroadcastStream();
    unawaited(c.connect(login(srv.port)));
    await waitFor<FrnClientsEvent>(events, (e) => e is FrnClientsEvent && e.stations.isNotEmpty);
    final enc = GsmEncoder();
    final tone = Int16List(1600);
    for (var i = 0; i < 1600; i++) {
      tone[i] = ((i % 16) < 8 ? 6000 : -6000);
    }
    final start = waitFor<FrnRxStartEvent>(events, (e) => e is FrnRxStartEvent);
    final audio = waitFor<FrnRxAudioEvent>(events, (e) => e is FrnRxAudioEvent);
    final end = waitFor<FrnRxEndEvent>(events, (e) => e is FrnRxEndEvent);
    srv.queueVoice(2, enc.encodePacket(tone));
    srv.queueVoice(2, enc.encodePacket(tone));
    expect((await start).index, 2);
    expect((await audio).pcm.length, 1600);
    await end;
  });

  test('Senden: TX0, Freigabe, TX1 + 325 Byte, RX0', () async {
    final events = c.events.asBroadcastStream();
    unawaited(c.connect(login(srv.port)));
    await waitFor<FrnClientsEvent>(events, (e) => e is FrnClientsEvent && e.stations.isNotEmpty);
    final granted = waitFor<FrnTxEvent>(events, (e) => e is FrnTxEvent && e.state == TxState.tx);
    c.txBegin();
    c.txAudio(Int16List(800)); // vor der Freigabe: wird vorgehalten
    await granted;
    c.txAudio(Int16List(2500));
    c.txEnd();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(srv.commands, containsAllInOrder(['TX0', 'RX0']));
    expect(srv.voice.length, 3); // 800 + 2500 = 3300 Samples = 2 volle Pakete + aufgefüllter Rest
    expect(c.tx, TxState.idle);
  });

  test('Langer Durchgang: Server schweigt beim Senden – keine Zeitüberschreitung, keine Neuverbindung (1.36.0)', () async {
    srv.silentWhileTalking = true;
    c.conTimeout = const Duration(milliseconds: 1500);
    final events = c.events.asBroadcastStream();
    unawaited(c.connect(login(srv.port)));
    await waitFor<FrnClientsEvent>(events, (e) => e is FrnClientsEvent && e.stations.isNotEmpty);
    final granted = waitFor<FrnTxEvent>(events, (e) => e is FrnTxEvent && e.state == TxState.tx);
    c.txBegin();
    await granted;
    // 4 s senden (fast dreimal so lang wie die Zeitüberschreitung), alle 200 ms ein Paket wie vom Mikrofon
    for (var i = 0; i < 20; i++) {
      c.txAudio(Int16List(1600));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    expect(c.tx, TxState.tx, reason: 'Durchgang darf nicht abbrechen');
    c.txEnd();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(srv.logins, 1, reason: 'keine Neuverbindung');
    expect(c.online, isTrue);
    expect(srv.pWhileTalking, lessThanOrEqualTo(1), reason: 'während des Durchgangs keine Abfragen (höchstens eine, die schon unterwegs war)');
    expect(srv.voice.length, greaterThanOrEqualTo(20));
    expect(srv.commands.last, 'RX0');
  });

  test('Keine Sendefreigabe: Grund wird genannt – Raum belegt mit Sprecher oder ohne Antwort (1.37.0)', () async {
    srv.denyTx = true;
    c.txGrantTimeout = const Duration(milliseconds: 400);
    final events = c.events.asBroadcastStream();
    unawaited(c.connect(login(srv.port)));
    await waitFor<FrnClientsEvent>(events, (e) => e is FrnClientsEvent && e.stations.isNotEmpty);
    // Raum frei: kein „Raum belegt“ mehr behaupten
    var warn = waitFor<FrnInfoEvent>(events, (e) => e is FrnInfoEvent && e.text.startsWith('Keine Sendefreigabe'));
    c.txBegin();
    var w = await warn;
    expect(w.text, isNot(contains('Raum belegt')));
    expect(w.text, contains('innerhalb'));
    expect(c.tx, TxState.idle);
    // DL2XYZ spricht (Stationsliste meldet Sprecher 2)
    srv.queueClients(2, [
      '<S>0</S><M>0</M><NN>Germany</NN><CT>Minden - JO42</CT><BC>PC Only</BC><CL>2</CL><ON>DO1ADN, Daniel</ON><ID>me1</ID><DS>N8</DS><IP>ip1</IP>',
      '<S>2</S><M>1</M><NN>Germany</NN><CT>Bielefeld - Mitte</CT><BC>446.00625FM CTC88.5</BC><CL>1</CL><ON>DL2XYZ, Anke</ON><ID>c2</ID><DS></DS><IP>ip2</IP>',
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(c.talkerFromList, 2);
    warn = waitFor<FrnInfoEvent>(events, (e) => e is FrnInfoEvent && e.text.startsWith('Keine Sendefreigabe'));
    c.txBegin();
    w = await warn;
    expect(w.text, 'Keine Sendefreigabe: Raum belegt – DL2XYZ spricht');
  });

  test('Eingefrorene App: lange Pause im Lesetakt führt sofort zum Neuaufbau mit klarer Ursache (1.37.0)', () {
    final e = TimeoutException('App war 290 s von Android angehalten');
    expect(FrnClient.errorText(e), 'Zeitüberschreitung (App war 290 s von Android angehalten)');
    expect(FrnClient.errorText(TimeoutException(null)), 'Zeitüberschreitung');
    expect(FrnClient.errorText(const SocketException('x', osError: OSError('Software caused connection abort', 103))),
        'Software caused connection abort');
  });

  test('Tote Verbindung ohne eigenen Durchgang wird weiterhin erkannt', () async {
    c.conTimeout = const Duration(milliseconds: 1200);
    final events = c.events.asBroadcastStream();
    unawaited(c.connect(login(srv.port)));
    await waitFor<FrnClientsEvent>(events, (e) => e is FrnClientsEvent && e.stations.isNotEmpty);
    srv.mute = true;
    await waitFor<FrnStateEvent>(events, (e) => e is FrnStateEvent && e.state != FrnState.online);
    expect(c.online, isFalse);
  });

  test('Text, Status und Moderation werden im FRN-Format gesendet', () async {
    final events = c.events.asBroadcastStream();
    unawaited(c.connect(login(srv.port)));
    await waitFor<FrnClientsEvent>(events, (e) => e is FrnClientsEvent && e.stations.isNotEmpty);
    final txt = waitFor<FrnTextEvent>(events, (e) => e is FrnTextEvent);
    srv.queueList(4, ['c2', 'Hallo <b>Runde</b>', 'A']);
    final t = await txt;
    expect(t.fromId, 'c2');
    expect(stripHtml(t.text), 'Hallo Runde');
    expect(t.private, isFalse);
    c.sendText('Moin <alle>');
    c.sendText('Nur für dich', toId: 'c2');
    c.setStatus(2);
    c.mute('c2');
    c.unmute('c2');
    c.block('c2');
    c.unblock('c2');
    c.addAdmin('c2');
    c.removeAdmin('c2');
    c.addAccess('a@b.de');
    c.removeAccess('a@b.de');
    c.grantTx('a@b.de');
    c.revokeTx('a@b.de', netIndex: 2);
    c.setAccessControl(true);
    c.setTxControl(false);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(srv.commands, containsAll([
      'TM:<ID></ID><MS>Moin  alle</MS>',
      'TM:<ID>c2</ID><MS>Nur für dich</MS>',
      'ST:2',
      // Java-FRN-Server: Client-ID im Feld <IP> (sonst „clientId is null“ und Trennung), zusätzlich <ID>; -1 = aktueller Raum
      'MC:<IP>c2</IP><ID>c2</ID><CMNT></CMNT>',
      'UM:<IP>c2</IP><ID>c2</ID>',
      'BC:<IP>c2</IP><ID>c2</ID><CMNT></CMNT>',
      'UC:<IP>c2</IP><ID>c2</ID>',
      'AA:<IP>c2</IP><ID>c2</ID>',
      'DA:<IP>c2</IP><ID>c2</ID>',
      'AT:<EA>a@b.de</EA><NI>-1</NI>',
      'DT:<EA>a@b.de</EA>',
      'ETX:<EA>a@b.de</EA><NI>-1</NI>',
      'RTX:<EA>a@b.de</EA><NI>2</NI>',
      'ENA:1',
      'TXR:0',
    ]));
  });

  test('Moderationslisten werden gelesen', () async {
    final events = c.events.asBroadcastStream();
    unawaited(c.connect(login(srv.port)));
    await waitFor<FrnClientsEvent>(events, (e) => e is FrnClientsEvent && e.stations.isNotEmpty);
    final l = waitFor<FrnListEvent>(events, (e) => e is FrnListEvent);
    srv.queueList(9, ['<ON>DL2XYZ, Anke</ON><CT>Bielefeld</CT><ID>c2</ID><IP>ip2</IP>']);
    final r = await l;
    expect(r.kind, 'mutes');
    expect(r.entries.single.title, 'DL2XYZ, Anke');
    expect(r.entries.single.id, 'c2', reason: 'Aufheben (UM) braucht die <ID>, nicht die <IP>');
    expect(c.stations[1].modId, 'c2');
  });

  test('OWNER: Verwaltungslisten in abweichendem Format trennen die Verbindung nicht', () async {
    srv.access = 'OWNER';
    final events = c.events.asBroadcastStream();
    final infos = <String>[];
    events.listen((e) {
      if (e is FrnInfoEvent) infos.add(e.text);
    });
    unawaited(c.connect(login(srv.port)));
    await waitFor<FrnClientsEvent>(events, (e) => e is FrnClientsEvent && e.stations.isNotEmpty);
    // Zugangsliste mit Zeilenenden „\n\r“, Zugangsmodus, verirrtes \r, ein unbekannter Pakettyp, danach Text
    srv.queue.add([7, ...latin1.encode('1\n\r<EA>a@example.org</EA><ON>DL1AAA, Anna</ON>\n\r')]);
    srv.queueList(10, ['1']);
    srv.queue.add([11, ...latin1.encode('1\r\n\r\n')]); // Server 2022001 schickt nach dem Anmelden Typ 11 (wörtlich)
    srv.queue.add([13]); // verirrtes \r
    srv.queue.add([42, 1, 2, 3]);
    srv.queueList(4, ['c2', 'Hallo Owner', 'A']);
    final t = await waitFor<FrnTextEvent>(events, (e) => e is FrnTextEvent);
    expect(t.text, 'Hallo Owner');
    expect(c.lists['access']!.single.title, 'DL1AAA, Anna');
    expect(c.state, FrnState.online);
    expect(infos.any((i) => i.contains('neu synchronisiert')), isTrue);
    expect(c.lists['tx_mode'], isNotNull, reason: 'Typ 11 ist ein bekanntes Paket, kein Protokollfehler');
    expect(infos.where((i) => i.contains('Pakettyp 11')), isEmpty);
  });

  test('Jede Verbindung meldet sich sofort an – auch nach einem Neuaufbau (kein „no input“ am Java-Server)', () async {
    // Der Java-FRN-Server trennt Verbindungen, die nichts senden, und protokolliert „not FRN protocol compliant (no input)“.
    final raw = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final firstLines = <String>[];
    final delays = <int>[];
    raw.listen((s) {
      final sw = Stopwatch()..start();
      var got = false;
      s.listen((d) {
        if (got) return;
        got = true;
        delays.add(sw.elapsedMilliseconds);
        firstLines.add(latin1.decode(d).split('\r\n').first);
        s.destroy(); // Server wirft hinaus → Client baut neu auf
      }, onError: (_) {});
    });
    unawaited(c.connect(login(raw.port)));
    final until = DateTime.now().add(const Duration(seconds: 12));
    while (firstLines.length < 2 && DateTime.now().isBefore(until)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await c.disconnect(silent: true);
    await raw.close();
    expect(firstLines.length, greaterThanOrEqualTo(2));
    expect(firstLines.every((l) => l.startsWith('CT:<VX>')), isTrue);
    expect(delays.every((ms) => ms < 1000), isTrue);
  }, timeout: const Timeout(Duration(seconds: 20)));

  test('Moderation: genau eine Zeile im Protokollformat, Kennung aus der Stationsliste', () async {
    final events = c.events.asBroadcastStream();
    unawaited(c.connect(login(srv.port)));
    await waitFor<FrnClientsEvent>(events, (e) => e is FrnClientsEvent && e.stations.isNotEmpty);
    final anke = c.stations.firstWhere((s) => s.callsign == 'DL2XYZ');
    c.mute(anke.modId);
    c.unmute(' c2 ');
    c.block('');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final mod = srv.commands.where((l) => RegExp(r'^(MC|UM|BC|UC|AA|DA):').hasMatch(l)).toList();
    // ohne Leerzeichen um die Kennung, und ein leeres <ID> geht gar nicht erst hinaus
    expect(mod, ['MC:<IP>c2</IP><ID>c2</ID><CMNT></CMNT>', 'UM:<IP>c2</IP><ID>c2</ID>']);
    expect(c.lastModCommand, 'UM:<IP>c2</IP><ID>c2</ID>');
  });

  test('Trennt der Server nach einem Moderationsbefehl, steht im Protokoll, wer getrennt hat und was gesendet wurde', () async {
    srv.access = 'ADMIN';
    srv.dropOn = (l) => l.startsWith('MC:');
    final events = c.events.asBroadcastStream();
    final infos = <String>[];
    events.listen((e) {
      if (e is FrnInfoEvent) infos.add('${e.level}: ${e.text}');
    });
    unawaited(c.connect(login(srv.port)));
    await waitFor<FrnClientsEvent>(events, (e) => e is FrnClientsEvent && e.stations.isNotEmpty);
    c.mute('c2');
    final until = DateTime.now().add(const Duration(seconds: 5));
    while (!infos.any((i) => i.startsWith('error:')) && DateTime.now().isBefore(until)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(infos, contains(startsWith('info: FRN-Befehl gesendet: MC:<IP>c2</IP><ID>c2</ID><CMNT></CMNT> (Zugang ADMIN)')));
    final err = infos.firstWhere((i) => i.startsWith('error:'));
    expect(err, contains('Der FRN-Server hat die Verbindung'));
    expect(err, contains('„MC:<IP>c2</IP><ID>c2</ID><CMNT></CMNT>“'));
  });

  test('Java-Server 2022001: Moderation ohne <IP> führt zu „clientId is null“ und Trennung – mit <IP> bleibt die Verbindung', () async {
    srv.access = 'OWNER';
    // wie der echte Server: liest die Ziel-Station aus <IP>, fehlt das Feld → Exception → Absender wird getrennt
    srv.dropOn = (l) => RegExp(r'^(MC|UM|BC|UC|AA|DA):').hasMatch(l) && !RegExp(r'<IP>[^<]+</IP>').hasMatch(l);
    final events = c.events.asBroadcastStream();
    unawaited(c.connect(login(srv.port)));
    await waitFor<FrnClientsEvent>(events, (e) => e is FrnClientsEvent && e.stations.isNotEmpty);
    for (final f in [c.mute, c.unmute, c.block, c.unblock]) {
      f('c2');
    }
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(c.state, FrnState.online);
    expect(srv.commands.where((l) => l.contains('<IP>c2</IP>')).length, 4);
  });

  for (final al in ['NETOWNER', 'ADMIN', 'OWNER']) {
    test('Admin vergeben/entziehen auch mit Zugang $al (AA/DA mit <IP>)', () async {
      srv.access = al;
      final events = c.events.asBroadcastStream();
      unawaited(c.connect(login(srv.port)));
      await waitFor<FrnClientsEvent>(events, (e) => e is FrnClientsEvent && e.stations.isNotEmpty);
      expect(c.canGrantAdmin, isTrue);
      c.addAdmin('c2');
      c.removeAdmin('c2');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(srv.commands, containsAll(['AA:<IP>c2</IP><ID>c2</ID>', 'DA:<IP>c2</IP><ID>c2</ID>']));
    });
  }

  test('Mit Zugang OK keine Admin-Vergabe', () async {
    final events = c.events.asBroadcastStream();
    unawaited(c.connect(login(srv.port)));
    await waitFor<FrnClientsEvent>(events, (e) => e is FrnClientsEvent && e.stations.isNotEmpty);
    expect(c.canGrantAdmin, isFalse);
  });
}
