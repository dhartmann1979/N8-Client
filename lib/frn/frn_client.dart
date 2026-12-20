// FreeRadioNetwork-Client – Protokoll wie SvxLink QsoFrn, N8 Crosslink (frn.py) und der Java-FRN-Server
// von freeradionetwork.de (FRN_Server 4.x).
//
// Anmeldung:  CT:<VX>2014003</VX><EA>…</EA><PW>…</PW><ON>Rufzeichen, Name</ON><CL>2</CL><BC>PC Only</BC>
//             <DS>…</DS><NN>Land</NN><CT>Ort - Ortsteil</CT><NT>Raum</NT>\r\n
// Server:     Protokollversion, dann <MT>…</MT><SV>…</SV><AL>OK|ADMIN|OWNER|NETOWNER|WRONG|BLOCK</AL><BN>…</BN><BP>…</BP><ID>…</ID>…
// Danach fragt der Client mit „P“ ab; der Server antwortet mit einem Typ-Byte:
//   0 nichts · 1 Sendefreigabe (+2 Byte) · 2 Sprache (+2 Byte Sprecher-Index +325 Byte GSM)
//   3 Client-Liste (+2 Byte, Zähler, Zeilen) · 4 Textnachricht (3 Zeilen: Absender-ID, Text, A|P)
//   5 Räume · 6 Admins · 7 Zugangsliste · 8 Sperrliste · 9 Stummliste · 10 Zugangsmodus · 11 Senderechte-Modus (Server 2022)
// Senden:     TX0 → Freigabe (Typ 1) → je 200 ms „TX1\r\n“ + 325 Byte GSM → RX0
// Text:       TM:<ID>Client-ID oder leer</ID><MS>Text</MS>
// Moderation (freeradionetwork.eu/frnprotocol.htm, 2.2.1): MC/UM (stumm/aufheben), BC/UC (sperren/entsperren),
//             AA/DA (Admin +/-, nur Server-Owner) mit der Client-ID aus der Client-Liste in <IP>…</IP> (so liest der
//             Java-Server sie) und zusätzlich <ID>…</ID>, MC/BC mit <CMNT></CMNT>;
//             AT/DT (Zugangsliste) mit <EA>E-Mail</EA><NI>Raum-Index, -1 = aktueller Raum</NI>,
//             ETX/RTX (Senderecht +/-) mit <EA>…</EA><NI>…</NI>, ENA:0|1 (Zugangskontrolle), TXR:0|1 (Senderechte-Kontrolle),
//             ST:n (eigener Status)

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../audio/tx_tail.dart';
import 'byte_reader.dart';
import 'gsm610.dart';
import 'models.dart';

enum FrnState { offline, connecting, loggingIn, online, error }

enum TxState { idle, waiting, tx }

class FrnLogin {
  final String host;
  final int port;
  final String email, password, on, band, description, country, city, room;
  final int clientType;
  final String version;
  const FrnLogin({
    required this.host,
    required this.port,
    required this.email,
    required this.password,
    required this.on,
    required this.band,
    required this.description,
    required this.country,
    required this.city,
    required this.room,
    this.clientType = 2,
    this.version = '2014003',
  });
}

/// Ereignisse vom Server an die Oberfläche.
sealed class FrnEvent {}

class FrnStateEvent extends FrnEvent {
  final FrnState state;
  final String detail;
  FrnStateEvent(this.state, this.detail);
}

class FrnClientsEvent extends FrnEvent {
  final List<FrnStation> stations;
  FrnClientsEvent(this.stations);
}

class FrnRoomsEvent extends FrnEvent {
  final List<String> rooms;
  FrnRoomsEvent(this.rooms);
}

class FrnTextEvent extends FrnEvent {
  final String fromId, text;
  final bool private;
  FrnTextEvent(this.fromId, this.text, this.private);
}

class FrnListEvent extends FrnEvent {
  final String kind; // admins, access, blocks, mutes, access_mode
  final List<FrnListEntry> entries;
  FrnListEvent(this.kind, this.entries);
}

class FrnRxStartEvent extends FrnEvent {
  final int index;
  FrnRxStartEvent(this.index);
}

class FrnRxAudioEvent extends FrnEvent {
  final int index;
  final Int16List pcm; // 1600 Samples, 8 kHz
  FrnRxAudioEvent(this.index, this.pcm);
}

class FrnRxEndEvent extends FrnEvent {}

class FrnTxEvent extends FrnEvent {
  final TxState state;
  final String reason;
  FrnTxEvent(this.state, [this.reason = '']);
}

class FrnInfoEvent extends FrnEvent {
  final String level; // info | warn | error
  final String text;
  FrnInfoEvent(this.level, this.text);
}

class FrnClient {
  final _events = StreamController<FrnEvent>.broadcast();
  Stream<FrnEvent> get events => _events.stream;

  Socket? _sock;
  ByteReader? _reader;
  FrnLogin? _login;
  bool _wantOnline = false;
  int _session = 0;
  Timer? _keepAlive;
  Timer? _rxWatch;
  DateTime _lastRx = DateTime.now(); // Takt der Abfrage („P“), wird auch beim Senden von „P“ gesetzt
  DateTime _lastIn = DateTime.now(); // letztes Byte vom Server
  DateTime _lastTxOut = DateTime.fromMillisecondsSinceEpoch(0); // letztes eigenes Sprachpaket (TX1)

  /// Verbindung gilt als tot, wenn so lange weder etwas vom Server kam noch eigene Sprache hinausging. 1.36.0: Der
  /// FRN-Server schickt dem Sprecher während seines Durchgangs nichts (auch keine Antwort auf „P“) – bis 1.35.0 hat der
  /// Client deshalb nach 30 s Senden „Zeitüberschreitung“ erkannt und neu verbunden. Wie SvxLink (QsoFrn,
  /// CON_TIMEOUT_TIME) zählt jetzt auch gesendete Sprache als Lebenszeichen.
  Duration conTimeout = const Duration(seconds: 30);

  FrnState state = FrnState.offline;
  String stateDetail = '';
  String access = '';
  String serverVersion = '';
  String netInfo = '';
  String ownId = '';
  String backupHost = '';
  int backupPort = 0;
  String connectedHost = '';
  int connectedPort = 0;
  List<FrnStation> stations = [];
  List<String> rooms = [];
  final Map<String, List<FrnListEntry>> lists = {};
  /// Wann jede Liste zuletzt vom Server kam (1.35.0: die jüngere Quelle der Admin-Rolle gilt).
  final Map<String, DateTime> listsAt = {};
  int talkerFromList = 0;

  // Netzwerk-Messwerte
  DateTime? connectedAt;
  DateTime sessionStart = DateTime(2000);
  int connects = 0; // erfolgreiche Anmeldungen seit Programmstart (>1 = Neuverbindungen)
  double rttMs = 0; // geglättete Antwortzeit auf „P“
  final List<double> rttHistory = []; // je Messung (max. 300)
  int bytesIn = 0, bytesOut = 0;
  int _pSent = 0;
  int get bytesReceived => bytesIn + (_reader?.received ?? 0);

  // Empfang
  GsmDecoder? _rxDec;
  int rxIndex = 0;
  bool rxActive = false;
  DateTime _rxLast = DateTime.fromMillisecondsSinceEpoch(0);
  Duration rxTimeout = const Duration(milliseconds: 900);

  // Senden
  TxState tx = TxState.idle;
  GsmEncoder? _txEnc;
  final List<int> _txBuf = [];
  final List<Uint8List> _txPending = [];
  bool _txLateEnd = false;
  int _txGen = 0;
  int txPackets = 0;

  bool get isAdmin => access == 'ADMIN' || access == 'OWNER' || access == 'NETOWNER';

  /// Admin-Rechte vergeben/entziehen (AA/DA). Bis 1.31.0 nur mit Zugang OWNER – laut Protokoll „Server Owner only“.
  /// Praxis (Daniel, 03.12.2026): Raum-Owner (NETOWNER) und Admins vergeben am Java-Server ebenfalls Admin-Rechte; die
  /// Sperre im Client nahm ihnen das. Jetzt entscheidet der Server – lehnt er ab, steht das im Ereignisprotokoll.
  bool get canGrantAdmin => isAdmin;
  bool get online => state == FrnState.online;

  void _emit(FrnEvent e) {
    if (!_events.isClosed) _events.add(e);
  }

  void _setState(FrnState s, [String d = '']) {
    state = s;
    stateDetail = d;
    _emit(FrnStateEvent(s, d));
  }

  void _info(String level, String text) => _emit(FrnInfoEvent(level, text));

  /// Verbindet sich und hält die Verbindung (automatischer Neuaufbau, Wechsel auf den Backup-Server).
  Future<void> connect(FrnLogin login, {String fallbackHost = '', int fallbackPort = 0}) async {
    await disconnect(silent: true);
    _login = login;
    _wantOnline = true;
    final session = ++_session;
    var delay = 3;
    var useBackup = false;
    while (_wantOnline && session == _session) {
      final bh = backupHost.isNotEmpty ? backupHost : fallbackHost;
      final bp = backupPort > 0 ? backupPort : (fallbackPort > 0 ? fallbackPort : login.port);
      final host = useBackup && bh.isNotEmpty ? bh : login.host;
      final port = useBackup && bh.isNotEmpty ? bp : login.port;
      _reachedOnline = false;
      try {
        _setState(FrnState.connecting, '$host:$port');
        final s = await Socket.connect(host, port, timeout: const Duration(seconds: 15));
        if (session != _session) {
          s.destroy();
          return;
        }
        try {
          s.setOption(SocketOption.tcpNoDelay, true);
        } catch (_) {}
        _sock = s;
        // 1.37.0: Schreibfehler eines toten Sockets (z. B. errno 103 „Software caused connection abort“, wenn Android
        // das Netz bei Display aus gekappt hat) landen in `done`. Unbeobachtet meldete die App sie als „Absturz“ –
        // die Verbindung wird ohnehin über Zeitüberschreitung/Lesefehler neu aufgebaut.
        unawaited(s.done.then<void>((_) {}, onError: (Object _) {}));
        _reader = ByteReader(s);
        connectedHost = host;
        connectedPort = port;
        sessionStart = DateTime.now();
        await _session0(session);
      } on _LoginRejected catch (e) {
        _info('error', e.message);
        _setState(FrnState.error, e.message);
        await _close();
        if (!e.retry) {
          _wantOnline = false;
          return;
        }
        delay = 25;
      } catch (e) {
        if (session != _session) return;
        _modLost(e);
        _info('warn', 'Verbindung zu $host:$port: ${_errText(e)}');
      }
      await _close();
      if (!_wantOnline || session != _session) break;
      // Bei Fehlschlag abwechselnd Haupt- und Backup-Server
      // nach längerer Verbindung schnell wieder verbinden; wirft der Server sofort wieder hinaus (z. B. Konto doppelt
      // angemeldet), wächst die Wartezeit weiter – kein Neuverbinden im 3-s-Takt
      if (_reachedOnline && DateTime.now().difference(sessionStart) > const Duration(seconds: 30)) delay = 3;
      if (!_reachedOnline && (backupHost.isNotEmpty || fallbackHost.isNotEmpty)) useBackup = !useBackup;
      _setState(FrnState.connecting, 'neuer Versuch in $delay s');
      await Future<void>.delayed(Duration(seconds: delay));
      delay = (delay * 2).clamp(3, 60);
    }
    if (session == _session) _setState(FrnState.offline);
  }

  String _errText(Object e) => errorText(e);

  /// Fehlertext für das Ereignisprotokoll (öffentlich für Tests).
  static String errorText(Object e) {
    if (e is SocketException) return e.osError?.message ?? e.message;
    if (e is TimeoutException) return e.message == null ? 'Zeitüberschreitung' : 'Zeitüberschreitung (${e.message})';
    return e.toString();
  }

  bool _reachedOnline = false;

  Future<void> _session0(int session) async {
    final l = _login!;
    final r = _reader!;
    String clean(String s) => s.replaceAll(RegExp(r'[<>\r\n]'), '');
    _setState(FrnState.loggingIn, l.room);
    _cmd('CT:<VX>${l.version}</VX><EA>${clean(l.email)}</EA><PW>${clean(l.password)}</PW><ON>${clean(l.on)}</ON>'
        '<CL>${l.clientType}</CL><BC>${clean(l.band)}</BC><DS>${clean(l.description)}</DS><NN>${clean(l.country)}</NN>'
        '<CT>${clean(l.city)}</CT><NT>${clean(l.room)}</NT>');
    final ver = await r.readLine();
    final resp = await r.readLine();
    final t = parseTags(resp);
    // 1.35.0: Listen gelten für den Raum dieser Anmeldung – alte (anderer Raum, anderer Zugang) nicht weiterverwenden
    lists.clear();
    listsAt.clear();
    access = t['AL'] ?? '';
    serverVersion = t['SV'] ?? ver;
    netInfo = stripHtml(t['MT'] ?? '');
    ownId = t['ID'] ?? '';
    backupHost = t['BN'] ?? '';
    backupPort = int.tryParse(t['BP'] ?? '') ?? 0;
    if (access == 'WRONG') {
      throw const _LoginRejected('FRN-Anmeldung abgelehnt: E-Mail oder Passwort falsch (oder Konto noch nicht freigeschaltet).', false);
    }
    if (access == 'BLOCK') {
      throw const _LoginRejected('FRN-Anmeldung abgelehnt: dieses Konto ist auf dem Server gesperrt.', false);
    }
    if (access.isEmpty) {
      throw _LoginRejected('Unerwartete Antwort des Servers: ${resp.length > 80 ? resp.substring(0, 80) : resp}', true);
    }
    _reachedOnline = true;
    connectedAt = DateTime.now();
    connects++;
    _setState(FrnState.online, '${l.room} · $access');
    _info('info', 'Verbunden mit ${l.room} auf $connectedHost:$connectedPort ($access, Server $serverVersion)');
    _cmd('RX0');
    _cmd('P');
    _lastRx = DateTime.now();
    _lastIn = _lastRx;
    _keepAlive?.cancel();
    _keepAlive = Timer.periodic(const Duration(milliseconds: 500), (_) {
      // Während des eigenen Durchgangs nicht abfragen (wie SvxLink): der Server beantwortet „P“ dann nicht, die
      // Abfragen stauten sich und verfälschten danach Antwortzeit und Takt.
      if (tx == TxState.tx) return;
      if (DateTime.now().difference(_lastRx) > const Duration(seconds: 1)) {
        _cmd('P');
        _lastRx = DateTime.now();
      }
    });
    _rxWatch?.cancel();
    _rxWatch = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (rxActive && DateTime.now().difference(_rxLast) > rxTimeout) _rxStop();
    });
    try {
      await _readLoop(r, session);
    } finally {
      _keepAlive?.cancel();
      _rxWatch?.cancel();
    }
  }

  Future<void> _readLoop(ByteReader r, int session) async {
    while (session == _session) {
      final dt = await _nextPacketType(r, session);
      if (dt < 0) return;
      _lastRx = DateTime.now();
      _lastIn = _lastRx;
      if (_pSent != 0) {
        final ms = (DateTime.now().microsecondsSinceEpoch - _pSent) / 1000;
        _pSent = 0;
        rttMs = rttMs == 0 ? ms : rttMs * .9 + ms * .1;
        rttHistory.add(ms);
        if (rttHistory.length > 300) rttHistory.removeAt(0);
      }
      if (dt < 6 || dt > 10) _modPacket(dt);
      switch (dt) {
        case 0:
          // nichts – kurz darauf wieder abfragen
          Future<void>.delayed(const Duration(milliseconds: 20), () {
            if (session == _session && tx != TxState.tx) _cmd('P');
          });
        case 1:
          await r.readExactly(2);
          _onDoTx();
        case 2:
          final head = await r.readExactly(2);
          final data = await r.readExactly(frnPacketBytes);
          _onVoice((head[0] << 8) | head[1], data);
          _cmd('P');
        case 3:
          final head = await r.readExactly(2);
          talkerFromList = (head[0] << 8) | head[1];
          // Server meldet „niemand spricht“, aber der Durchgang läuft hier noch: beenden, wenn seit 400 ms nichts kam
          if (talkerFromList == 0 && rxActive && DateTime.now().difference(_rxLast) > const Duration(milliseconds: 400)) _rxStop();
          final lines = (await _readList(r))!;
          stations = [for (var i = 0; i < lines.length; i++) FrnStation.parse(i + 1, lines[i])];
          _emit(FrnClientsEvent(stations));
          _cmd('P');
        case 4:
          final lines = (await _readList(r))!;
          if (lines.length >= 2) {
            _emit(FrnTextEvent(lines[0], lines[1], lines.length > 2 && lines[2].trim().toUpperCase() == 'P'));
          }
          _cmd('P');
        case 5:
          rooms = (await _readList(r))!.map(stripHtml).where((e) => e.isNotEmpty).toList();
          _emit(FrnRoomsEvent(rooms));
          _cmd('P');
        case 13:
          // übrig gebliebenes Zeilenende („\n\r“) einer Liste – kein eigenes Paket
          continue;
        case 6 || 7 || 8 || 9 || 10 || 11:
          // Verwaltungslisten bekommen nur ADMIN/OWNER – ein abweichendes Format darf nicht zum Trennen führen
          final List<String>? lines;
          try {
            lines = await _readList(r, lenient: dt >= 10, timeout: const Duration(seconds: 3));
          } on Exception catch (e) {
            await _resync(r, session, 'Liste $dt nicht lesbar ($e)');
            continue;
          }
          if (lines == null) continue; // nur ein verirrtes Zeilenende (\n) – kein Paket
          const kinds = {6: 'admins', 7: 'access', 8: 'blocks', 9: 'mutes', 10: 'access_mode', 11: 'tx_mode'};
          final kind = kinds[dt]!;
          lists[kind] = lines.map((l) => FrnListEntry(parseTags(l), l)).toList();
          listsAt[kind] = DateTime.now();
          if (_modRecent) {
            final raw = lines.join(' | ');
            _modPacket(dt, '$kind: ${lines.length} Einträge');
            _info('info', 'FRN-Liste $kind nach „$lastModCommand“: ${raw.length > 300 ? '${raw.substring(0, 300)}…' : raw}');
          }
          _emit(FrnListEvent(kind, lists[kind]!));
          _cmd('P');
        default:
          await _resync(r, session, 'unbekannter Pakettyp $dt');
      }
    }
  }

  /// Wartet auf das nächste Typ-Byte. Zeitüberschreitung nur, wenn seit [conTimeout] weder der Server etwas geschickt
  /// hat noch eigene Sprache hinausging – lange Durchgänge trennen die Verbindung nicht mehr. -1 = Sitzung beendet.
  Future<int> _nextPacketType(ByteReader r, int session) async {
    var loopAt = DateTime.now();
    while (true) {
      try {
        return await r.readByte(timeout: const Duration(seconds: 1));
      } on TimeoutException {
        if (session != _session) return -1;
        final now = DateTime.now();
        // 1.37.0: Kam die 1-s-Prüfung viel zu spät, war die App eingefroren (Android bei Display aus ohne
        // Vordergrunddienst). Der Server hat uns dann längst getrennt – sofort neu verbinden, Ursache klar benennen.
        final paused = now.difference(loopAt);
        loopAt = now;
        if (paused > const Duration(seconds: 10) && now.difference(_lastIn) > conTimeout) {
          throw TimeoutException('App war ${paused.inSeconds} s von Android angehalten', conTimeout);
        }
        final quiet = now.difference(_lastIn);
        final txQuiet = now.difference(_lastTxOut);
        if (quiet > conTimeout && txQuiet > conTimeout) {
          throw TimeoutException('seit ${quiet.inSeconds} s keine Daten vom Server', conTimeout);
        }
      }
    }
  }

  final List<DateTime> _resyncs = [];

  /// Unverständliches Paket (z. B. Listen, die nur OWNER/ADMIN bekommen, in einem anderen Format): nicht gleich
  /// trennen, sondern alles Gepufferte verwerfen und neu abfragen – der Server antwortet auf jedes „P“ mit genau
  /// einem Paket, danach ist der Datenstrom wieder im Takt. Erst bei vielen Fehlern in kurzer Zeit neu verbinden.
  Future<void> _resync(ByteReader r, int session, String why) async {
    _modPacket(-1, why);
    final now = DateTime.now();
    _resyncs
      ..add(now)
      ..removeWhere((t) => now.difference(t) > const Duration(minutes: 1));
    final junk = await r.drain();
    final hex = junk.take(48).map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
    _info('warn', 'FRN: $why – Datenstrom neu synchronisiert (${junk.length} Byte verworfen${junk.isEmpty ? '' : ': $hex'})');
    if (_resyncs.length > 6) {
      _info('warn', 'FRN: zu viele Protokollfehler – Verbindung wird neu aufgebaut');
      throw const FormatException('Protokollfehler');
    }
    if (session == _session) _cmd('P');
  }

  /// Liste: erste Zeile Anzahl, dann so viele Zeilen. [lenient] (Zugangsmodus): ist die erste Zeile leer, war es
  /// nur ein verirrtes Zeilenende → null; ist sie keine Zahl, ist sie selbst der Wert.
  Future<List<String>?> _readList(ByteReader r, {bool lenient = false, Duration timeout = const Duration(seconds: 10)}) async {
    final raw = await r.readLine(timeout: timeout);
    final first = raw.trim();
    if (lenient && first.isEmpty) return null;
    final n = int.tryParse(first);
    if (n == null) return lenient ? [first] : [];
    if (n < 0 || n > 5000) throw FormatException('Listenlänge $n');
    final out = <String>[];
    for (var i = 0; i < n; i++) {
      out.add(await r.readLine(timeout: timeout));
    }
    return out;
  }

  void _send(List<int> data) {
    final s = _sock;
    if (s == null) return;
    try {
      s.add(data);
      bytesOut += data.length;
    } catch (_) {}
  }

  void _cmd(String text) {
    if (text == 'P' && _pSent == 0) _pSent = DateTime.now().microsecondsSinceEpoch;
    // jeder Befehl ist genau eine Zeile: Zeilenumbrüche und Steuerzeichen aus Feldern können keinen zweiten Befehl
    // einschleusen (z. B. über Stations-IDs vom Server oder Text aus der Zwischenablage)
    final line = text.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ').replaceAll(RegExp(r'[^\x00-\xff]'), '?');
    _send(latin1.encode(line) + const [13, 10]);
  }

  Future<void> _close() async {
    _keepAlive?.cancel();
    _rxWatch?.cancel();
    if (rxActive) _rxStop();
    if (tx != TxState.idle) {
      tx = TxState.idle;
      _emit(FrnTxEvent(TxState.idle, 'Verbindung getrennt'));
    }
    final s = _sock;
    _sock = null;
    try {
      bytesIn += _reader?.received ?? 0;
      await _reader?.cancel();
    } catch (_) {}
    _reader = null;
    try {
      s?.destroy();
    } catch (_) {}
    stations = [];
    connectedAt = null;
    _pSent = 0;
    _emit(FrnClientsEvent(stations));
  }

  Future<void> disconnect({bool silent = false}) async {
    _wantOnline = false;
    _session++;
    await _close();
    _setState(FrnState.offline, silent ? '' : 'getrennt');
  }

  // ------------------------------------------------------------ Empfang
  void _onVoice(int index, Uint8List data) {
    if (rxActive && index != rxIndex) _rxStop();
    if (!rxActive) {
      rxActive = true;
      rxIndex = index;
      _rxDec = GsmDecoder();
      _emit(FrnRxStartEvent(index));
    }
    _rxLast = DateTime.now();
    final pcm = _rxDec!.decodePacket(data);
    _emit(FrnRxAudioEvent(index, pcm));
  }

  void _rxStop() {
    rxActive = false;
    _rxDec = null;
    _emit(FrnRxEndEvent());
  }

  // ------------------------------------------------------------ Senden
  /// Sendewunsch: der Server antwortet mit Freigabe (Typ 1), wenn der Raum frei ist.
  void txBegin() {
    if (!online) return;
    _txGen++;
    _txEnc = GsmEncoder();
    _txBuf.clear();
    _txPending.clear();
    _txLateEnd = false;
    txPackets = 0;
    tx = TxState.waiting;
    _emit(FrnTxEvent(TxState.waiting));
    _cmd('TX0');
    final gen = _txGen;
    final asked = DateTime.now();
    Timer(txGrantTimeout, () {
      if (tx == TxState.waiting && gen == _txGen) {
        _info('warn', txDeniedReason(DateTime.now().difference(asked)));
        _txClose('keine Freigabe');
      }
    });
  }

  /// So lange wartet der Client nach „TX0“ auf die Freigabe (Typ 1).
  Duration txGrantTimeout = const Duration(seconds: 3);

  /// 1.37.0: Grund für fehlende Sendefreigabe genauer benennen – bis 1.36.0 hieß es immer „Raum belegt oder stumm
  /// geschaltet“, auch wenn der Raum frei war und nur die App eingefroren oder die Verbindung schon tot war.
  String txDeniedReason(Duration waited) {
    if (rxActive || talkerFromList != 0) {
      final st = stations.where((s) => s.index == (rxActive ? rxIndex : talkerFromList)).firstOrNull;
      return 'Keine Sendefreigabe: Raum belegt${st != null ? ' – ${st.callsign} spricht' : ''}';
    }
    if (waited > txGrantTimeout + const Duration(seconds: 3)) {
      return 'Keine Sendefreigabe: App war ${waited.inSeconds} s angehalten (Energiesparen bei Display aus)';
    }
    if (ownId.isNotEmpty && stations.any((s) => s.id == ownId && s.muted)) {
      return 'Keine Sendefreigabe: diese Station ist im Raum stumm geschaltet';
    }
    final quiet = DateTime.now().difference(_lastIn);
    if (quiet > const Duration(seconds: 5)) {
      return 'Keine Sendefreigabe: Server antwortet seit ${quiet.inSeconds} s nicht (Verbindung gestört)';
    }
    return 'Keine Sendefreigabe vom Server innerhalb ${txGrantTimeout.inSeconds} s (stumm geschaltet, gesperrt oder Senden nur auf Freigabe)';
  }

  void _onDoTx() {
    if (tx == TxState.waiting) {
      tx = TxState.tx;
      _emit(FrnTxEvent(TxState.tx));
      for (final p in _txPending) {
        _sendVoice(p);
      }
      _txPending.clear();
      if (_txLateEnd) _txClose();
    } else if (tx == TxState.idle) {
      _cmd('RX0'); // verspätete Freigabe – sofort wieder abgeben
    }
  }

  /// PCM 8 kHz mono (beliebige Länge) zum Senden.
  void txAudio(Int16List pcm) {
    if (tx == TxState.idle || _txEnc == null) return;
    _txBuf.addAll(pcm);
    while (_txBuf.length >= frnPacketSamples) {
      final chunk = Int16List.fromList(_txBuf.sublist(0, frnPacketSamples));
      _txBuf.removeRange(0, frnPacketSamples);
      final pkt = _txEnc!.encodePacket(chunk);
      if (tx == TxState.tx) {
        _sendVoice(pkt);
      } else if (_txPending.length < 50) {
        _txPending.add(pkt);
      }
    }
  }

  void _sendVoice(Uint8List pkt) {
    final b = BytesBuilder(copy: false)
      ..add(const [0x54, 0x58, 0x31, 13, 10]) // "TX1\r\n"
      ..add(pkt);
    _send(b.takeBytes());
    _lastTxOut = DateTime.now();
    txPackets++;
  }

  void txEnd() {
    if (tx == TxState.idle) return;
    if (_txBuf.isNotEmpty && _txEnc != null) {
      fadeOutTail(_txBuf); // 1.86.0: kein Knacks, wo die Stille des letzten Pakets beginnt
      final chunk = Int16List(frnPacketSamples)..setRange(0, _txBuf.length, _txBuf);
      _txBuf.clear();
      final pkt = _txEnc!.encodePacket(chunk);
      if (tx == TxState.tx) {
        _sendVoice(pkt);
      } else {
        _txPending.add(pkt);
      }
    }
    if (tx == TxState.waiting) {
      _txLateEnd = true; // Freigabe kommt evtl. noch – dann Vorrat senden und beenden
      return;
    }
    _txClose();
  }

  void _txClose([String reason = '']) {
    _cmd('RX0');
    final wasTx = tx == TxState.tx;
    tx = TxState.idle;
    if (wasTx) {
      // Abfrage sofort wieder aufnehmen (während des Durchgangs ruhte sie); alte Messung verwerfen
      _pSent = 0;
      _cmd('P');
      _lastRx = DateTime.now();
    }
    _txLateEnd = false;
    _txPending.clear();
    _txEnc = null;
    _emit(FrnTxEvent(TxState.idle, reason));
  }

  // ------------------------------------------------------------ Text & Status
  void sendText(String msg, {String toId = ''}) {
    final m = msg.replaceAll(RegExp(r'[<>\r\n]'), ' ').trim();
    if (m.isEmpty) return;
    _cmd('TM:<ID>${_c(toId)}</ID><MS>${m.length > 400 ? m.substring(0, 400) : m}</MS>');
  }

  void setStatus(int s) => _cmd('ST:$s');

  // ------------------------------------------------------------ Moderation (nur ADMIN/OWNER/NETOWNER)
  // 1.29.0: Der Java-FRN-Server (2022001) liest die Ziel-Station NICHT aus <ID>: auf „MC:<ID>…</ID>“ antwortet er mit
  // „main loop, Exception msg='Cannot invoke "String.equalsIgnoreCase(String)" because "clientId" is null'“ und trennt
  // den Absender (Server-Log vom 03.12.2026). Das Feld heißt im Server-Protokoll noch <IP> (aus der Zeit, als Stationen
  // über ihre IP angesprochen wurden), der Wert ist aber die Client-ID aus der Stationsliste. Deshalb geht die Kennung in
  // <IP> und zusätzlich in <ID> hinaus – der Server sucht seine Felder über den Namen, ein Feld mehr stört nicht.
  // MC/BC tragen wie beim Original-Client einen (leeren) Kommentar <CMNT>.
  String _target(String cmd, String id, {bool comment = false}) {
    final v = _c(id);
    if (v.isEmpty) return '$cmd:<ID></ID>';
    return '$cmd:<IP>$v</IP><ID>$v</ID>${comment ? '<CMNT></CMNT>' : ''}';
  }

  void mute(String id) => _mod(_target('MC', id, comment: true));
  void unmute(String id) => _mod(_target('UM', id));
  void block(String id) => _mod(_target('BC', id, comment: true));
  void unblock(String id) => _mod(_target('UC', id));

  /// Admin-Rechte vergeben/entziehen – für OWNER, NETOWNER und ADMIN ([canGrantAdmin]); der Server entscheidet.
  void addAdmin(String id) => _mod(_target('AA', id));
  void removeAdmin(String id) => _mod(_target('DA', id));

  /// Zugangsliste: [netIndex] -1 = aktueller Raum.
  void addAccess(String email, {int netIndex = -1}) => _mod('AT:<EA>${_c(email)}</EA><NI>$netIndex</NI>');
  void removeAccess(String email) => _mod('DT:<EA>${_c(email)}</EA>');

  /// Senderecht für eine E-Mail-Adresse geben/entziehen ([netIndex] -1 = aktueller Raum).
  void grantTx(String email, {int netIndex = -1}) => _mod('ETX:<EA>${_c(email)}</EA><NI>$netIndex</NI>');
  void revokeTx(String email, {int netIndex = -1}) => _mod('RTX:<EA>${_c(email)}</EA><NI>$netIndex</NI>');

  /// Zugangskontrolle: nur Einträge der Zugangsliste dürfen sich verbinden.
  void setAccessControl(bool on) => _mod('ENA:${on ? 1 : 0}');

  /// Senderechte-Kontrolle: nur Stationen mit Senderecht dürfen senden.
  void setTxControl(bool on) => _mod('TXR:${on ? 1 : 0}');

  String _c(String s) => s.replaceAll(RegExp(r'[<>\r\n]'), ' ').trim();

  // ------------------------------------------------------------ Moderations-Diagnose (1.29.0)
  // Wirkt ein Befehl nicht und trennt der Server danach, soll das Ereignisprotokoll sagen, was genau hinausging, wer die
  // Verbindung beendet hat und welche Pakete danach kamen – statt nur „Verbindung neu aufgebaut“.
  static const modWindow = Duration(seconds: 10);
  String lastModCommand = '';
  DateTime? lastModAt;
  final List<String> _modSeen = [];

  bool get _modRecent => lastModAt != null && DateTime.now().difference(lastModAt!) < modWindow;

  void _mod(String line) {
    if (!online) {
      _info('warn', 'Moderation nicht gesendet – keine Verbindung zum FRN-Server ($line)');
      return;
    }
    if (RegExp(r'<(ID|EA)></\1>').hasMatch(line)) {
      _info('warn', 'Moderation nicht gesendet – die Station hat keine Kennung ($line)');
      return;
    }
    lastModCommand = line;
    lastModAt = DateTime.now();
    _modSeen.clear();
    _info('info', 'FRN-Befehl gesendet: $line (Zugang $access)');
    _cmd(line);
  }

  void _modPacket(int type, [String detail = '']) {
    if (!_modRecent || type == 0 || type == 2 || _modSeen.length >= 20) return;
    _modSeen.add(detail.isEmpty ? '$type' : '$type ($detail)');
  }

  /// Verbindung endete kurz nach einem Moderationsbefehl → genaue Meldung (wer hat getrennt, was kam danach).
  void _modLost(Object e) {
    if (!_modRecent) return;
    final ms = DateTime.now().difference(lastModAt!).inMilliseconds;
    final seen = _modSeen.isEmpty ? 'keine' : _modSeen.join(', ');
    final byServer = e is SocketClosed || e is SocketException;
    _info(
        'error',
        byServer
            ? 'Der FRN-Server hat die Verbindung $ms ms nach „$lastModCommand“ beendet – er hat den Befehl nicht '
                'angenommen (Zugang $access, Pakete danach: $seen). Ursache steht im Log des FRN-Servers '
                '(N8-Portal: /api/admin/moderation).'
            : 'Nach „$lastModCommand“ kam ein unverständliches Paket (${_errText(e)}, Pakete danach: $seen) – '
                'Verbindung wurde neu aufgebaut.');
    lastModAt = null;
  }

  Future<void> dispose() async {
    await disconnect(silent: true);
    await _events.close();
  }
}

class _LoginRejected implements Exception {
  final String message;
  final bool retry;
  const _LoginRejected(this.message, this.retry);
}
