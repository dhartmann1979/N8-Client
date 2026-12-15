// N8 CPS (1.40.0): Programmier-Dienst am Gerät – „Gerät programmieren“ im Desktop-Client liest und schreibt hierüber
// den Codeplug.
//
// • Läuft nur auf Android (am Desktop für Tests/Vorführung mit N8_CPS_SERVE=1), Port 47800.
// • USB: Der Desktop-Client leitet per `adb forward` auf 127.0.0.1:47800 des Geräts weiter → Anfrage kommt von localhost.
// • WLAN: nur wenn „Programmieren über WLAN erlauben“ (cpsWlan) an ist; dann lauscht der Dienst auf allen Adressen.
// • Jede Sitzung muss am Gerät bestätigt werden (Dialog, „Ablehnen“ vorausgewählt). Über WLAN zusätzlich mit der
//   6-stelligen PIN, die der Dialog zeigt (3 Versuche). Das FRN-Kennwort geht nur über USB – nie über WLAN.
// • Vor dem Schreiben wird der alte Stand gesichert; POST /cps/undo stellt ihn wieder her.
// • WLAN einrichten (1.43.0): GET /cps/wifi[?scan=1] liefert Zustand (und Netze in Reichweite), POST /cps/wifi verbindet
//   mit SSID/Kennwort, DELETE /cps/wifi?ssid=… vergisst ein Netz. Ändern nur über USB – das WLAN-Kennwort geht wie das
//   FRN-Kennwort nie über WLAN, und über WLAN würde die Sitzung beim Netzwechsel ohnehin abreißen.
// • Im Netz finden (1.68.0): Ist WLAN erlaubt, antwortet das Gerät auf den UDP-Rundruf „N8CPS?1“ (Port 47800, UDP)
//   mit einer kurzen Beschreibung (cps_discovery.dart). Ist WLAN aus, schweigt es – und bleibt unsichtbar.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../audio/bt_audio.dart' show n8System;
import 'app_controller.dart';
import 'codeplug.dart';
import 'device_led.dart';

const cpsPort = 47800;

class _Session {
  final bool remote;
  DateTime used = DateTime.now();
  _Session(this.remote);
}

class CpsService {
  final AppController app;
  CpsService(this.app);

  HttpServer? _srv;
  RawDatagramSocket? _udp;
  bool _wlan = false;
  final _rnd = math.Random.secure();
  final _sessions = <String, _Session>{};
  final _pins = <String, (String pin, int tries)>{};
  bool _asking = false;
  Codeplug? _backup;

  /// Gelernte Tasten (Code, Quelle) für „Tasten lernen“.
  final List<(int, String)> learned = [];
  Completer<void>? _learnWait;

  /// Bestätigung am Gerät – auf Android ein nativer Dialog, in Tests ersetzbar.
  Future<bool> Function(String title, String text)? confirm;

  bool get running => _srv != null;
  static const idle = Duration(minutes: 10);

  Timer? _retry, _restart;

  /// Dienst (neu) starten – nach dem Start der App und wenn sich „über WLAN erlauben“ ändert.
  /// 1.45.0: Ist der Port (noch) belegt – etwa kurz nach einem Neustart der App –, wird alle 5 s neu versucht.
  /// Beim Umschalten USB ↔ WLAN bleiben USB-Sitzungen erhalten; nur WLAN-Sitzungen enden, wenn WLAN aus ist.
  Future<void> start() async {
    final serve = Platform.isAndroid || Platform.environment['N8_CPS_SERVE'] == '1';
    if (!serve || (app.demo && Platform.environment['N8_CPS_SERVE'] != '1')) return;
    if (app.demo && Platform.environment['N8_CPS_AUTOCONFIRM'] == '1') confirm = (_, _) async => true; // Prüfung am Rechner
    final wlan = app.settings.cpsWlan;
    if (_srv != null && wlan == _wlan) return;
    _retry?.cancel();
    final old = _srv;
    _srv = null;
    await old?.close(force: true);
    await _udpStop();
    if (!wlan) _sessions.removeWhere((_, v) => v.remote);
    try {
      _srv = await HttpServer.bind(wlan ? InternetAddress.anyIPv4 : InternetAddress.loopbackIPv4, cpsPort, shared: true);
      _wlan = wlan;
      _srv!.listen(_handle, onError: (_) {});
      if (wlan) await _udpStart();
      app.log.info('Gerät programmieren: bereit auf Port $cpsPort (${wlan ? 'USB und WLAN' : 'nur USB'})');
    } catch (e) {
      app.log.warn('Gerät programmieren: Port $cpsPort belegt ($e) – neuer Versuch in 5 s');
      _retry = Timer(const Duration(seconds: 5), () => unawaited(start()));
    }
  }

  /// Nach dem Schreiben: Neustart erst, wenn die Antwort beim Rechner ist (sonst bricht die Verbindung mitten im
  /// Schreiben ab und der Rechner meldet einen Fehler, obwohl alles übernommen wurde).
  void restartSoon() {
    _restart?.cancel();
    _restart = Timer(const Duration(milliseconds: 1500), () => unawaited(start()));
  }

  /// 1.68.0: Auf den Rundruf der Geräte-Suche antworten (nur, wenn „Programmieren über WLAN“ an ist).
  Future<void> _udpStart() async {
    try {
      final u = _udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, cpsPort, reuseAddress: true);
      u.broadcastEnabled = true;
      u.listen((ev) {
        if (ev != RawSocketEvent.read) return;
        final dg = u.receive();
        if (dg == null || dg.address.isLoopback) return;
        if (!probeMatches(dg.data)) return;
        try {
          u.send(utf8.encode(jsonEncode(announce())), dg.address, dg.port);
        } catch (_) {}
      });
      if (Platform.isAndroid) unawaited(n8System.invokeMethod('cpsMulticast', {'on': true}).catchError((_) => null));
    } catch (e) {
      app.log.warn('Gerät programmieren: Suche im Netz nicht möglich ($e)');
    }
  }

  Future<void> _udpStop() async {
    final u = _udp;
    _udp = null;
    if (u == null) return;
    u.close();
    if (Platform.isAndroid) unawaited(n8System.invokeMethod('cpsMulticast', {'on': false}).catchError((_) => null));
  }

  /// Ist das ein Rundruf der Geräte-Suche? (öffentlich für Tests)
  static bool probeMatches(List<int> data) => data.length <= 64 && String.fromCharCodes(data).trim().startsWith('N8CPS?');

  /// Antwort auf den Rundruf: nur, was zum Auswählen nötig ist (kein Konto, keine Einstellungen).
  Map<String, dynamic> announce() {
    final i = info();
    return {
      'n8cps': 1,
      'port': cpsPort,
      for (final k in ['app', 'version', 'vendor', 'model', 'label', 'poc', 'mini', 'alias', 'wlan']) k: i[k],
    };
  }

  Future<void> stop() async {
    await _udpStop();
    _retry?.cancel();
    _restart?.cancel();
    await _srv?.close(force: true);
    _srv = null;
    _sessions.clear();
  }

  String _token(int bytes) => base64Url.encode(List.generate(bytes, (_) => _rnd.nextInt(256))).replaceAll('=', '');

  Map<String, dynamic> info() {
    final d = app.deviceInfo;
    return {
      'app': 'N8 Client',
      'version': app.version,
      'vendor': '${d['manufacturer'] ?? ''}',
      'model': app.poc.model.isNotEmpty ? app.poc.model : '${d['model'] ?? Platform.operatingSystem}',
      'label': app.poc.label,
      'android': '${d['android'] ?? ''}',
      'poc': app.pocActive,
      'mini': app.poc.mini,
      'alias': app.settings.deviceAlias,
      'wlan': app.settings.cpsWlan,
      if (app.display case final d?) 'display': {...d.toJson(), 'label': d.label, 'class': d.screenClass.name},
    };
  }

  Codeplug readCodeplug({required bool withPassword}) => Codeplug.fromSettingsJson(
        app.settings.toJson(),
        password: withPassword ? app.settings.account.password : null,
        homeApp: app.homeDefault,
        device: info(),
      );

  void onRawKey(int code, String source) {
    learned.add((code, source));
    if (learned.length > 50) learned.removeAt(0);
    _learnWait?.complete();
    _learnWait = null;
  }

  Future<void> _learn(bool on) async {
    learned.clear();
    if (!Platform.isAndroid) return;
    try {
      await n8System.invokeMethod('cpsLearn', {'on': on});
    } catch (_) {}
  }

  /// PIN, die gerade auf dem Display steht (auch für die Mini-Ansicht/Info), leer = keine.
  String pinShown = '';

  /// PIN groß anzeigen (nativer Dialog über jeder Ansicht) bzw. mit '' schließen.
  void _showPin(String pin) {
    pinShown = pin;
    if (pin.isNotEmpty) app.notice('PIN für den Rechner: $pin');
    app.refresh();
    if (!Platform.isAndroid || app.demo) return;
    // 1.72.0 (Daniel: „PIN nicht lesbar auf dem Mini-Display“): Die Mini-Ansicht zeigt die PIN selbst bildschirmfüllend,
    // der Android-Dialog passt auf 160×128 nicht – nativ dann nur Display wecken und den Client nach vorn holen.
    unawaited(n8System.invokeMethod('cpsPin', {'pin': pin, 'dialog': !app.miniShellOpen}).catchError((_) => null));
  }

  Future<bool> _ask(String title, String text) async {
    final f = confirm;
    if (f != null) return f(title, text);
    if (!Platform.isAndroid) return false;
    try {
      return await n8System.invokeMethod<bool>('cpsConfirm', {'title': title, 'text': text}) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _handle(HttpRequest r) async {
    final res = r.response;
    void send(int code, Object body) {
      res.statusCode = code;
      res.headers.contentType = ContentType.json;
      res.headers.set('Cache-Control', 'no-store');
      res.write(jsonEncode(body));
    }

    try {
      final remote = !r.connectionInfo!.remoteAddress.isLoopback;
      if (remote && !app.settings.cpsWlan) return send(403, {'error': 'Programmieren über WLAN ist am Gerät aus'});
      final path = r.uri.path;
      Future<Map<String, dynamic>> body() async {
        // 1.78.0: Größe schon beim Lesen begrenzen – bis 1.77 las der Dienst erst alles in den Speicher
        final bytes = BytesBuilder(copy: false);
        await for (final c in r.timeout(const Duration(seconds: 20))) {
          bytes.add(c);
          if (bytes.length > 512 * 1024) throw const FormatException('zu groß');
        }
        final s = utf8.decode(bytes.takeBytes(), allowMalformed: true);
        return s.isEmpty ? {} : (jsonDecode(s) as Map).cast<String, dynamic>();
      }

      if (path == '/cps/info' && r.method == 'GET') return send(200, info());

      if (path == '/cps/session' && r.method == 'POST') {
        final b = await body();
        if (_asking) return send(409, {'error': 'Am Gerät wartet schon eine Anfrage'});
        final who = '${b['name'] ?? 'Ein Rechner'}'.replaceAll(RegExp(r'[^\w .\-äöüÄÖÜß]'), '');
        final pin = remote ? List.generate(6, (_) => _rnd.nextInt(10)).join() : null;
        _asking = true;
        final ok = await _ask(
          pin == null ? 'Gerät programmieren?' : 'PIN ${pin.substring(0, 3)} ${pin.substring(3)} – programmieren?',
          '${who.isEmpty ? 'Ein Rechner' : who} möchte dieses Gerät ${remote ? 'über WLAN' : 'über USB'} programmieren.'
              '${pin == null ? '' : ' Nach „Erlauben“ steht die PIN groß im Display.'}',
        ).timeout(const Duration(seconds: 65), onTimeout: () => false).whenComplete(() => _asking = false);
        if (!ok) return send(403, {'error': 'Am Gerät abgelehnt'});
        if (pin != null) {
          final ch = _token(12);
          _pins[ch] = (pin, 0);
          _showPin(pin);
          // 1.47.1: PIN läuft nach 3 Minuten ab (Anzeige schließt dann auch)
          Timer(const Duration(minutes: 3), () {
            if (_pins.remove(ch) != null) _showPin('');
          });
          return send(200, {'pin': true, 'challenge': ch});
        }
        final t = _token(24);
        _sessions[t] = _Session(false);
        app.log.info('Gerät programmieren: Sitzung über USB erlaubt');
        app.notice('Gerät programmieren: ${who.isEmpty ? 'Rechner' : who} verbunden (USB)');
        return send(200, {'token': t});
      }

      if (path == '/cps/pin' && r.method == 'POST') {
        final b = await body();
        final ch = '${b['challenge']}';
        final p = _pins[ch];
        if (p == null) return send(403, {'error': 'Anfrage abgelaufen – bitte neu verbinden'});
        if ('${b['pin']}' != p.$1) {
          if (p.$2 >= 2) {
            _pins.remove(ch);
            _showPin('');
            return send(403, {'error': 'PIN dreimal falsch – bitte neu verbinden'});
          }
          _pins[ch] = (p.$1, p.$2 + 1);
          return send(401, {'error': 'PIN falsch'});
        }
        _pins.remove(ch);
        _showPin('');
        final t = _token(24);
        _sessions[t] = _Session(true);
        app.log.info('Gerät programmieren: Sitzung über WLAN erlaubt');
        app.notice('Gerät programmieren: Rechner verbunden (WLAN)');
        return send(200, {'token': t});
      }

      // ab hier nur mit Sitzung
      final auth = r.headers.value('authorization') ?? '';
      final s = _sessions[auth.startsWith('Bearer ') ? auth.substring(7) : ''];
      _sessions.removeWhere((_, v) => DateTime.now().difference(v.used) > idle);
      if (s == null || !_sessions.containsValue(s)) return send(401, {'error': 'Keine Sitzung – bitte neu verbinden'});
      s.used = DateTime.now();

      switch ((r.method, path)) {
        case ('GET', '/cps/codeplug'):
          return send(200, readCodeplug(withPassword: !s.remote).toJson());
        case ('PUT', '/cps/codeplug'):
          final cp = Codeplug.decode(jsonEncode(await body()));
          _backup = readCodeplug(withPassword: true);
          unawaited(_saveBackup(_backup!));
          await app.applyCodeplug(cp, password: s.remote ? null : cp.password);
          app.notice('Einstellungen vom Rechner übernommen');
          return send(200, {'ok': true, 'password': !s.remote && (cp.password ?? '').isNotEmpty});
        case ('POST', '/cps/undo'):
          final b = _backup ?? await _loadBackup();
          if (b == null) return send(404, {'error': 'Kein gesicherter Stand'});
          await app.applyCodeplug(b, password: b.password);
          app.notice('Vorheriger Stand wiederhergestellt');
          return send(200, {'ok': true});
        case ('POST', '/cps/learn'):
          final b = await body();
          await _learn(b['on'] == true);
          return send(200, {'ok': true});
        case ('GET', '/cps/keys'):
          final after = int.tryParse(r.uri.queryParameters['n'] ?? '') ?? 0;
          if (learned.length <= after) {
            _learnWait ??= Completer<void>();
            await _learnWait!.future.timeout(const Duration(seconds: 15), onTimeout: () {});
          }
          return send(200, {
            'n': learned.length,
            'keys': [for (final k in learned.skip(math.min(after, learned.length))) {'code': k.$1, 'source': k.$2}],
          });
        case ('GET', '/cps/wifi'):
          final st = await app.wifi.state();
          final scan = r.uri.queryParameters['scan'] == '1';
          return send(200, {
            'state': st.toJson(),
            if (scan) 'nets': [for (final n in await app.wifi.scan()) n.toJson()],
          });
        case ('POST', '/cps/wifi'):
          if (s.remote) return send(403, {'error': 'WLAN einrichten geht nur über USB'});
          final b = await body();
          final ssid = '${b['ssid'] ?? ''}';
          app.log.info('Gerät programmieren: WLAN „$ssid“ einrichten');
          final res = await app.wifi.connect(ssid, '${b['password'] ?? ''}', security: '${b['security'] ?? 'wpa'}', hidden: b['hidden'] == true);
          app.log.info('Gerät programmieren: WLAN – ${res.message}');
          return send(200, res.toJson());
        case ('DELETE', '/cps/wifi'):
          if (s.remote) return send(403, {'error': 'WLAN ändern geht nur über USB'});
          final ok = await app.wifi.forget(r.uri.queryParameters['ssid'] ?? '');
          return send(200, {'ok': ok, 'state': (await app.wifi.state()).toJson()});
        case ('GET', '/cps/led'):
          await app.led.runProbe();
          return send(200, {
            'text': app.led.describe(),
            'sysfs': [
              for (final n in app.led.probe.nodes)
                {'name': n.name, 'path': n.path, 'max': n.max, 'write': n.writable, 'value': n.value, 'trigger': n.trigger, 'trigWrite': n.triggerWritable}
            ],
            'charging': app.led.probe.charging,
            'hints': app.led.hints, // 1.69.0
            'diagnose': app.led.diagnoseText(),
            'input': app.led.probe.inputLights,
            'notifyLed': app.led.probe.notifyKnown ? app.led.probe.notifyLed : null,
            'actions': app.led.probe.actions,
            'sdk': app.led.probe.sdk,
          });
        case ('POST', '/cps/led'):
          // LED am Gerät testen: {spec: "red:blink", mode: "auto"|"sysfs"|…, intents: "…" (ungespeicherte Vorlagen)}
          final b = await body();
          if (b['node'] is String) {
            // eine einzelne LED des Treibers testen (Farben zuordnen)
            final n = app.led.probe.nodes.where((x) => x.name == b['node']).firstOrNull;
            if (n == null || !n.assignable) return send(404, {'error': 'LED „${b['node']}“ nicht schaltbar'});
            await app.led.testNode(n);
            return send(200, {'ok': true, 'results': app.led.results});
          }
          final mode = '${b['mode'] ?? 'auto'}';
          final saved = app.settings.ledIntents;
          if (b['intents'] is String) app.settings.ledIntents = b['intents'] as String;
          try {
            await app.led.test(LedSpec.parse('${b['spec'] ?? 'red:on'}'), mode: mode == 'auto' ? null : mode, seconds: 4, label: 'CPS');
          } finally {
            app.settings.ledIntents = saved;
          }
          return send(200, {'ok': true, 'results': app.led.results, 'backends': app.led.backends});
        case ('POST', '/cps/end'):
          await _learn(false);
          _sessions.removeWhere((_, v) => v == s);
          app.notice('Gerät programmieren: Verbindung beendet');
          return send(200, {'ok': true});
      }
      send(404, {'error': 'unbekannt'});
    } catch (e) {
      try {
        send(400, {'error': '$e'});
      } catch (_) {}
    } finally {
      try {
        await res.close();
      } catch (_) {}
    }
  }

  Future<File> _backupFile() async => File('${(await getApplicationSupportDirectory()).path}/cps-vorher.n8cp');

  Future<void> _saveBackup(Codeplug c) async {
    try {
      final f = await _backupFile();
      await f.writeAsString(c.encode());
    } catch (_) {}
  }

  Future<Codeplug?> _loadBackup() async {
    try {
      return Codeplug.decode(await (await _backupFile()).readAsString());
    } catch (_) {
      return null;
    }
  }
}
