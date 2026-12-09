// APRS-Positionsmeldung (1.56.0): GPS lesen und die Position „smart“ (SmartBeaconing) an APRS-IS melden –
// mit Rufzeichen, aktuellem FRN-Raum, Gerätetyp und Version. Standard: aus (Datenschutz), Server einstellbar,
// voreingestellt aprs.die-n8schicht.de:14580.
//
// GPS-Quellen: gpsd (Linux/macOS, 127.0.0.1:2947 – echte GPS-Empfänger, NMEA-Mäuse, Navi-Module), sonst der
// Standortdienst des Systems (Android: direkt der GPS-Empfänger über den LocationManager – auch ohne Google-Dienste,
// iOS/macOS: CoreLocation, Windows: Standortdienst, Linux: GeoClue). Positionen ungenauer als die eingestellte
// Grenze (z. B. aus WLAN/IP-Ortung) werden nicht gemeldet.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:geolocator/geolocator.dart';

import 'aprs.dart';
import 'log.dart';
import 'settings.dart';

/// Woher die App die Angaben für die Meldung holt.
abstract class AprsHost {
  AppSettings get settings;
  String get version;
  bool get frnOnline;
  String get frnRoom;
  String get frnServer;
  String get deviceLabel; // „Android · Hytera PNC380“, „Windows“ …
  bool get mobileDevice;
  void aprsChanged();
}

class AprsService {
  final AppLog log = AppLog.instance;
  final AprsHost host;
  AprsService(this.host);

  // ---- Zustand für die Anzeige
  String gpsState = 'aus';
  bool gpsOk = false;
  String gpsSource = '';
  AprsFix? fix;
  String linkState = 'nicht verbunden';
  bool linkOk = false;
  bool verified = false;
  AprsFix? lastSentFix;
  DateTime? lastSentAt;
  String lastReason = '';
  String lastPacket = '';
  int sent = 0;

  bool _running = false;
  bool demo = false;
  StreamSubscription<Position>? _geoSub;
  Socket? _gpsd;
  Socket? _sock;
  StreamSubscription<String>? _sockSub;
  DateTime? _retryAt;
  int _fails = 0;
  Timer? _idle, _tick;
  String _lastStatusText = '';
  DateTime? _lastStatusAt;
  bool _sending = false;

  AppSettings get _s => host.settings;

  /// Rufzeichen mit SSID, leer wenn kein gültiges Amateurfunk-Rufzeichen eingetragen ist.
  String get source {
    final base = aprsBaseCall(host.settings.account.callsign);
    if (base.isEmpty) return '';
    final ssid = _s.aprsSsid < 0 ? aprsAutoSsid(mobile: host.mobileDevice) : _s.aprsSsid;
    return aprsCallWithSsid(base, ssid);
  }

  int get passcode {
    final p = int.tryParse(_s.aprsPasscode.trim());
    return p ?? aprsPasscode(source);
  }

  SmartBeacon get beacon => SmartBeacon(
        slowRateSec: _s.aprsSlowMin * 60,
        fastRateSec: _s.aprsFastSec,
        lowKmh: _s.aprsLowKmh.toDouble(),
        highKmh: _s.aprsHighKmh.toDouble(),
        turnMinDeg: _s.aprsTurnDeg.toDouble(),
        turnSlope: _s.aprsTurnSlope.toDouble(),
        turnTimeSec: _s.aprsTurnSec,
      );

  /// Soll gerade gemeldet werden?
  bool get wanted => _s.aprsOn && (!_s.aprsOnlyOnline || host.frnOnline);

  /// Nach Änderung von Einstellungen, Verbindung oder Raum aufrufen.
  void update() {
    if (demo) return;
    if (wanted && !_running) {
      unawaited(_start());
    } else if (!wanted && _running) {
      unawaited(stop());
    } else if (_running) {
      _maybeStatus();
    }
  }

  /// FRN-Raum gewechselt: Status (und Position) zeitnah melden.
  void roomChanged() {
    if (!_running || demo) return;
    _maybeStatus(force: true);
  }

  Future<void> _start() async {
    _running = true;
    gpsState = 'Suche GPS …';
    host.aprsChanged();
    if (source.isEmpty) {
      gpsState = 'Kein gültiges Amateurfunk-Rufzeichen im FRN-Konto – APRS meldet nichts';
      gpsOk = false;
      host.aprsChanged();
      return;
    }
    _tick = Timer.periodic(const Duration(seconds: 5), (_) => _check());
    if ((Platform.isLinux || Platform.isMacOS) && await _startGpsd()) return;
    await _startGeo();
  }

  Future<void> stop() async {
    _running = false;
    _tick?.cancel();
    _tick = null;
    await _geoSub?.cancel();
    _geoSub = null;
    try {
      _gpsd?.destroy();
    } catch (_) {}
    _gpsd = null;
    await _closeLink();
    gpsState = 'aus';
    gpsOk = false;
    gpsSource = '';
    host.aprsChanged();
  }

  // ---------------------------------------------------------------- GPS
  Future<bool> _startGpsd() async {
    try {
      final s = await Socket.connect('127.0.0.1', 2947, timeout: const Duration(seconds: 2));
      _gpsd = s;
      gpsSource = 'gpsd';
      gpsState = 'gpsd verbunden – warte auf GPS-Empfang …';
      host.aprsChanged();
      s.write('?WATCH={"enable":true,"json":true};\n');
      s.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
        try {
          final j = jsonDecode(line);
          if (j is! Map || j['class'] != 'TPV') return;
          final mode = (j['mode'] as num?)?.toInt() ?? 0;
          if (mode < 2 || j['lat'] == null || j['lon'] == null) {
            gpsState = 'gpsd: noch keine Position (kein Satellitenempfang)';
            gpsOk = false;
            host.aprsChanged();
            return;
          }
          final eph = (j['eph'] ?? j['epx'] ?? 10) as num;
          _onFix(AprsFix(
            lat: (j['lat'] as num).toDouble(),
            lon: (j['lon'] as num).toDouble(),
            altM: mode >= 3 ? ((j['altMSL'] ?? j['alt']) as num?)?.toDouble() : null,
            speedKmh: ((j['speed'] as num?)?.toDouble() ?? 0) * 3.6,
            course: (j['track'] as num?)?.toDouble(),
            accuracyM: eph.toDouble(),
            time: DateTime.now(),
          ));
        } catch (_) {}
      }, onDone: () {
        if (!_running) return;
        log.warn('APRS: gpsd hat die Verbindung beendet – nehme den Standortdienst des Systems');
        _gpsd = null;
        unawaited(_startGeo());
      }, onError: (_) {});
      log.info('APRS: GPS über gpsd (127.0.0.1:2947)');
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _startGeo() async {
    gpsSource = 'System';
    if (Platform.isLinux) {
      // Linux: GPS-Empfänger laufen über gpsd (GeoClue ortet meist nur per WLAN/IP)
      gpsSource = '';
      gpsState = 'Kein GPS gefunden – gpsd läuft nicht (127.0.0.1:2947). Mit GPS-Empfänger: gpsd installieren und starten';
      gpsOk = false;
      host.aprsChanged();
      return;
    }
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        gpsState = Platform.isAndroid || Platform.isIOS
            ? 'Standort (GPS) ist am Gerät ausgeschaltet'
            : 'Kein GPS bzw. Standortdienst gefunden';
        gpsOk = false;
        host.aprsChanged();
        return;
      }
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
        gpsState = 'Standort-Freigabe fehlt – in den Systemeinstellungen für den N8 Client erlauben';
        gpsOk = false;
        host.aprsChanged();
        return;
      }
      final LocationSettings ls;
      if (Platform.isAndroid) {
        // direkt der GPS-Empfänger (LocationManager) – PoC-Funkgeräte haben oft keine Google-Dienste
        ls = AndroidSettings(accuracy: LocationAccuracy.high, distanceFilter: 0, forceLocationManager: true, intervalDuration: const Duration(seconds: 5));
      } else if (Platform.isIOS || Platform.isMacOS) {
        ls = AppleSettings(
          accuracy: LocationAccuracy.best,
          activityType: ActivityType.otherNavigation,
          distanceFilter: 0,
          pauseLocationUpdatesAutomatically: true,
          allowBackgroundLocationUpdates: Platform.isIOS,
          showBackgroundLocationIndicator: true,
        );
      } else {
        ls = const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 0);
      }
      gpsState = 'Warte auf GPS-Empfang …';
      host.aprsChanged();
      _geoSub = Geolocator.getPositionStream(locationSettings: ls).listen((pos) {
        _onFix(AprsFix(
          lat: pos.latitude,
          lon: pos.longitude,
          altM: pos.altitudeAccuracy > 0 || pos.altitude != 0 ? pos.altitude : null,
          speedKmh: pos.speed < 0 ? 0 : pos.speed * 3.6,
          course: pos.heading < 0 ? null : pos.heading,
          accuracyM: pos.accuracy,
          time: DateTime.now(),
        ));
      }, onError: (Object e) {
        gpsState = 'GPS-Fehler: $e';
        gpsOk = false;
        host.aprsChanged();
      });
      log.info('APRS: GPS über den Standortdienst des Systems');
    } catch (e) {
      gpsState = 'Kein GPS verfügbar ($e)';
      gpsOk = false;
      host.aprsChanged();
    }
  }

  void _onFix(AprsFix f) {
    if (!_running) return;
    fix = f;
    final good = f.accuracyM <= _s.aprsMaxAccM;
    gpsOk = good;
    gpsState = good
        ? 'GPS ok · ±${f.accuracyM.round()} m · ${f.speedKmh.round()} km/h'
        : 'Position zu ungenau (±${f.accuracyM.round()} m, Grenze ${_s.aprsMaxAccM} m) – wird nicht gemeldet';
    host.aprsChanged();
    _check();
  }

  // ---------------------------------------------------------------- Melden
  void _check() {
    final f = fix;
    if (!_running || f == null || !gpsOk || !wanted) return;
    if (DateTime.now().difference(f.time).inSeconds > 60) return; // veraltete Position
    final why = beacon.due(f, lastSentFix, lastSentAt);
    if (why != null) unawaited(sendNow(reason: why));
  }

  void _maybeStatus({bool force = false}) {
    final t = _statusText();
    if (t == _lastStatusText && !force) return;
    final last = lastSentAt;
    if (last != null && DateTime.now().difference(last).inSeconds < 20) return; // nicht bei jedem Hin- und Herschalten
    if (fix != null && gpsOk) unawaited(sendNow(reason: 'Raum'));
  }

  String _statusText() {
    final room = host.frnRoom.trim();
    final srv = host.frnServer.trim();
    final frn = _s.aprsRoom && host.frnOnline && room.isNotEmpty ? 'FRN $room${srv.isEmpty ? '' : ' @ $srv'} - ' : '';
    return '${frn}N8-Client ${host.version} ${host.deviceLabel}';
  }

  String _comment() {
    final own = _s.aprsComment.trim();
    if (own.isNotEmpty) return own;
    final room = host.frnRoom.trim();
    return _s.aprsRoom && host.frnOnline && room.isNotEmpty ? 'N8-Client FRN $room' : 'N8-Client ${host.version}';
  }

  /// Position jetzt melden (auch über „Jetzt senden“). true = gesendet.
  Future<bool> sendNow({String reason = 'manuell'}) async {
    final f = fix;
    if (_sending || f == null || source.isEmpty) return false;
    final retry = _retryAt;
    if (reason != 'manuell' && retry != null && DateTime.now().isBefore(retry)) return false; // Server war nicht erreichbar
    _sending = true;
    try {
      if (!await _ensureLink()) return false;
      final pos = aprsPositionPacket(source: source, fix: f, symbolChoice: _s.aprsSymbol, comment: _comment(), ambiguity: _s.aprsAmbiguity);
      _write(pos);
      final st = _statusText();
      final now = DateTime.now();
      if (st != _lastStatusText || _lastStatusAt == null || now.difference(_lastStatusAt!).inMinutes >= 30) {
        _write(aprsStatusPacket(source: source, text: st));
        _lastStatusText = st;
        _lastStatusAt = now;
      }
      lastSentFix = f;
      lastSentAt = now;
      lastReason = reason;
      lastPacket = pos;
      sent++;
      host.aprsChanged();
      _armIdle();
      return true;
    } catch (e) {
      linkOk = false;
      linkState = 'Senden fehlgeschlagen: $e';
      host.aprsChanged();
      await _closeLink();
      return false;
    } finally {
      _sending = false;
    }
  }

  void _write(String line) => _sock?.write('$line\r\n');

  /// Verbindung zum APRS-IS-Server öffnen und anmelden (bleibt bis 10 min nach der letzten Meldung offen).
  Future<bool> _ensureLink() async {
    if (_sock != null && linkOk) return verified;
    final server = _s.aprsServer.trim().isEmpty ? aprsDefaultServer : _s.aprsServer.trim();
    final port = _s.aprsPort <= 0 ? aprsDefaultPort : _s.aprsPort;
    linkState = 'Verbinde mit $server:$port …';
    host.aprsChanged();
    try {
      final s = await Socket.connect(server, port, timeout: const Duration(seconds: 15));
      _sock = s;
      final login = Completer<bool>();
      _sockSub = s.cast<List<int>>().transform(const Utf8Decoder(allowMalformed: true)).transform(const LineSplitter()).listen((line) {
        if (line.startsWith('# logresp')) {
          verified = line.contains(' verified');
          if (!login.isCompleted) login.complete(true);
        }
      }, onDone: () {
        linkOk = false;
        linkState = 'Server hat die Verbindung beendet';
        _sock = null;
        if (!login.isCompleted) login.complete(false);
        host.aprsChanged();
      }, onError: (_) {});
      _write(aprsLogin(call: source, passcode: passcode, version: host.version));
      final ok = await login.future.timeout(const Duration(seconds: 15), onTimeout: () => false);
      if (!ok) throw 'keine Anmeldebestätigung';
      linkOk = true;
      _fails = 0;
      _retryAt = null;
      linkState = verified ? 'Angemeldet bei $server (bestätigt)' : 'Angemeldet bei $server – Passcode NICHT bestätigt, Meldungen werden verworfen';
      if (!verified) log.warn('APRS: $server bestätigt den Passcode für $source nicht');
      host.aprsChanged();
      return verified;
    } catch (e) {
      linkOk = false;
      _fails++;
      final wait = Duration(minutes: _fails >= 4 ? 10 : _fails * 2);
      _retryAt = DateTime.now().add(wait);
      linkState = 'Keine Verbindung zu $server:$port ($e) – neuer Versuch in ${wait.inMinutes} min';
      log.warn('APRS: $linkState');
      host.aprsChanged();
      await _closeLink(keepState: true);
      return false;
    }
  }

  void _armIdle() {
    _idle?.cancel();
    _idle = Timer(const Duration(minutes: 10), () => unawaited(_closeLink()));
  }

  Future<void> _closeLink({bool keepState = false}) async {
    _idle?.cancel();
    await _sockSub?.cancel();
    _sockSub = null;
    try {
      _sock?.destroy();
    } catch (_) {}
    _sock = null;
    linkOk = false;
    if (!keepState) linkState = 'nicht verbunden (öffnet bei der nächsten Meldung)';
  }

  /// Vorführung/Screenshots: feste Werte ohne GPS und Netz.
  void loadDemo() {
    demo = true;
    _running = true;
    gpsSource = 'System';
    fix = AprsFix(lat: 52.2896, lon: 8.9144, altM: 46, speedKmh: 38, course: 92, accuracyM: 4, time: DateTime.now());
    gpsOk = true;
    gpsState = 'GPS ok · ±4 m · 38 km/h';
    linkOk = true;
    verified = true;
    linkState = 'Angemeldet bei ${_s.aprsServer.isEmpty ? aprsDefaultServer : _s.aprsServer} (bestätigt)';
    lastSentFix = fix;
    lastSentAt = DateTime.now().subtract(const Duration(seconds: 42));
    lastReason = 'Kurve';
    sent = 17;
    lastPacket = aprsPositionPacket(source: source.isEmpty ? 'DO1ADN-9' : source, fix: fix!, symbolChoice: _s.aprsSymbol, comment: _comment(), ambiguity: _s.aprsAmbiguity);
  }

  void dispose() => unawaited(stop());
}
