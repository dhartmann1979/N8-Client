// Kuando Busylight steuern (1.79.0) – Protokoll und Gerätezugriff in busylight.dart.
//
// - Sucht alle 5 s nach einem Busylight (auch nach Abziehen/Anstecken), solange keins offen ist.
// - Zeigt den Zustand als Farbe/Muster (Senden, Empfang, Bereit, ungelesene Nachricht, Verbindet, Getrennt).
// - Spielt bei Ereignissen einen Klingelton für ein paar Sekunden (private Nachricht, Verbindung verloren …).
// - Keep-alive alle 10 s (Gerätelimit 15 s): Beendet sich der Client unerwartet, geht das Licht von selbst aus.
//
// Vorführung (N8_DEMO=1): Gerät „Busylight Omega“ wird vorgetäuscht. N8_BUSYLIGHT=none (keins angeschlossen),
// =denied (gefunden, aber kein Zugriff), =<Zustand> (angezeigter Zustand, z. B. rx), N8_BL_PLAY=<Ereignis> (Ton läuft).

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'busylight.dart';
import 'device_led.dart';
import 'settings.dart';

class BusylightController extends ChangeNotifier {
  final AppSettings Function() _settings;
  final bool Function() _demo;
  final void Function(String msg)? onLog;

  /// Zum Testen: eigenes Gerät statt USB (bekommt jeden Bericht).
  @visibleForTesting
  BusylightPort Function(String id)? openPort;
  @visibleForTesting
  Future<List<BusylightDevice>> Function()? lister;

  BusylightController(this._settings, {bool Function()? demo, this.onLog}) : _demo = demo ?? (() => false);

  bool get demo => _demo();
  AppSettings get _s => _settings();

  /// Gefundene Busylights und solche ohne Schreibrecht (Linux: udev-Regel fehlt).
  List<BusylightDevice> devices = const [];
  List<String> denied = const [];
  BusylightPort? _port;
  String? _portName;
  String? error;

  /// Angezeigter Zustand und Licht (auch ohne Gerät – für die Vorschau in den Einstellungen).
  String state = 'offline';
  LedSpec shown = LedSpec.off;

  /// Läuft gerade ein Test bzw. ein Ton? (Bezeichnung für die Anzeige)
  String? testing, playing;
  String lastDesc = '';
  DateTime? lastWrite;
  int frames = 0;

  Timer? _scan, _keep, _soundEnd, _testEnd;
  bool _started = false, _scanning = false;
  String _lastKey = '';
  bool _wasOnline = false;
  final Map<String, DateTime> _lastSound = {};

  bool get supported => busylightSupported || demo;
  bool get enabled => _s.busylight && supported;
  bool get connected => _port != null || (demo && _demoMode == '');
  String get deviceName => _portName ?? (demo ? 'Busylight Omega' : '');
  String get _demoMode {
    final d = Platform.environment['N8_BUSYLIGHT'] ?? '';
    return d == 'none' || d == 'denied' ? d : '';
  }

  /// Suche starten (einmal beim Start des Clients).
  void start() {
    if (!supported) return;
    if (demo) {
      final m = _demoMode;
      devices = m == 'none' ? const [] : const [BusylightDevice('/dev/hidraw3', 'Busylight Omega (/dev/hidraw3)')];
      denied = m == 'denied' ? const ['/dev/hidraw3'] : const [];
      _portName = m == '' ? 'Busylight Omega (/dev/hidraw3)' : null;
      final p = Platform.environment['N8_BL_PLAY'] ?? '';
      if (p.isNotEmpty) playing = busylightEvents.firstWhere((e) => e.$1 == p, orElse: () => busylightEvents.first).$2;
      notifyListeners();
      return;
    }
    if (_started) return;
    _started = true;
    _scan = Timer.periodic(const Duration(seconds: 5), (_) => unawaited(rescan()));
    _keep = Timer.periodic(const Duration(seconds: 10), (_) => _keepAlive());
    unawaited(rescan());
  }

  /// Nach Geräten suchen und das erste beschreibbare öffnen. [force] sucht auch bei offenem Gerät neu.
  Future<void> rescan({bool force = false}) async {
    if (demo || _scanning) return;
    if (!enabled) {
      if (_port != null) _release();
      return;
    }
    if (_port != null && !force) {
      // Linux: abgezogen? (Datei verschwindet) – Windows merkt es beim nächsten Schreiben
      if (Platform.isLinux && !File(_port!.id).existsSync()) _lost('abgezogen');
      return;
    }
    _scanning = true;
    try {
      final den = <String>[];
      final list = await (lister?.call() ?? listBusylights(denied: den));
      if (demo) return; // Vorführung wurde währenddessen gestartet
      final changed = list.length != devices.length || den.length != denied.length;
      devices = list;
      denied = den;
      if (_port == null) {
        for (final d in list) {
          if (den.contains(d.id)) continue;
          try {
            _port = (openPort ?? BusylightPort.open)(d.id);
            _portName = d.name;
            error = null;
            onLog?.call('Busylight verbunden: ${d.name}');
            _lastKey = '';
            _send(busylightFrame(LedSpec.off, sound: true)); // ein evtl. noch laufender Ton aus
            _apply(force: true);
            notifyListeners();
            break;
          } catch (e) {
            if (error != '$e') onLog?.call('Busylight: $e');
            error = '$e';
          }
        }
        if (_port == null && list.isNotEmpty && den.length == list.length) {
          error = 'Kein Zugriff auf ${den.join(', ')} – udev-Regel fehlt (System → Berechtigungen)';
        } else if (list.isEmpty) {
          error = null;
        }
      }
      if (changed) notifyListeners();
    } finally {
      _scanning = false;
    }
  }

  bool _send(Uint8List f) {
    final p = _port;
    if (p == null) return false;
    if (!p.send(f)) {
      _lost('Schreiben fehlgeschlagen');
      return false;
    }
    frames++;
    lastWrite = DateTime.now();
    if (f[0] & 0xF0 != 0x80) lastDesc = busylightDescribe(f);
    return true;
  }

  void _lost(String why) {
    onLog?.call('Busylight getrennt ($why)');
    _port?.close();
    _port = null;
    _portName = null;
    _soundEnd?.cancel();
    playing = null;
    notifyListeners();
  }

  /// Licht und Ton aus, Gerät freigeben (Busylight abgeschaltet oder Client beendet).
  void _release() {
    _soundEnd?.cancel();
    _testEnd?.cancel();
    playing = null;
    testing = null;
    _send(busylightFrame(LedSpec.off, sound: true));
    _port?.close();
    _port = null;
    _portName = null;
    _lastKey = '';
    notifyListeners();
  }

  void _keepAlive() {
    if (_port != null) _send(busylightKeepAlive());
  }

  /// Zustand übernehmen (vom AppController bei jeder Änderung). Erkennt dabei „Verbunden“ und „Verbindung verloren“.
  void update({required bool tx, required bool rx, required bool online, required bool connecting, int unread = 0}) {
    final st = busylightStateOf(tx: tx, rx: rx, online: online, connecting: connecting, unread: unread);
    if (online && !_wasOnline) event('online');
    // vorher verbunden, jetzt Neuaufbau bzw. Fehler (nicht: selbst getrennt oder Raumwechsel → erst „getrennt“)
    if (_wasOnline && !online && connecting) event('lost');
    _wasOnline = online;
    final d = demo ? Platform.environment['N8_BUSYLIGHT'] ?? '' : '';
    state = busylightStates.any((e) => e.$1 == d) ? d : st;
    if (!enabled) {
      if (_port != null) _release();
      return;
    }
    if (_port == null && !demo && _started) {
      // nach dem Einschalten in den Einstellungen nicht erst auf den nächsten Suchlauf warten
      if (devices.isEmpty && !_scanning) unawaited(rescan());
    }
    _apply();
  }

  LedSpec specOf(String st) => LedSpec.parse(_s.blSpec(busylightKeyOf(st)));

  void _apply({bool force = false}) {
    if (testing != null) return;
    final spec = specOf(state);
    final key = '$state|$spec|${_s.blBright}';
    if (!force && key == _lastKey && shown == spec) return;
    _lastKey = key;
    final changed = shown != spec;
    shown = spec;
    _send(busylightFrame(spec, brightness: _s.blBright));
    if (changed) notifyListeners();
  }

  /// Nach einer Änderung in den Einstellungen (Farbe, Helligkeit, Ein/Aus) sofort anwenden.
  void reapply() {
    if (!enabled) {
      if (_port != null) _release();
      notifyListeners();
      return;
    }
    if (_port == null) unawaited(rescan());
    _lastKey = '';
    _apply(force: true);
    notifyListeners();
  }

  /// Ereignis mit Ton (pm, chat, rx, lost, online). Gleiche Ereignisse höchstens alle 4 s.
  void event(String id) {
    if (!enabled || !_s.blSound) return;
    final key = busylightEvents.firstWhere((e) => e.$1 == id, orElse: () => ('', '', '')).$3;
    if (key.isEmpty) return;
    final snd = BusylightSound.parse(_s.blSpec(key));
    if (snd.isOff) return;
    final now = DateTime.now();
    final last = _lastSound[id];
    if (last != null && now.difference(last) < const Duration(seconds: 4)) return;
    _lastSound[id] = now;
    play(snd, label: busylightEvents.firstWhere((e) => e.$1 == id).$2);
  }

  /// Ton [snd] spielen (Licht bleibt), nach [BusylightSound.seconds] wieder aus.
  void play(BusylightSound snd, {String label = 'Test', int? volume}) {
    if (snd.isOff || (_port == null && !demo)) return;
    _soundEnd?.cancel();
    playing = label;
    final spec = testing != null ? shown : specOf(state);
    _send(busylightFrame(spec, brightness: _s.blBright, sound: true, tone: snd.number, volume: volume ?? _s.blVolume));
    notifyListeners();
    _soundEnd = Timer(Duration(seconds: snd.seconds), stopSound);
  }

  void stopSound() {
    _soundEnd?.cancel();
    if (playing == null) return;
    playing = null;
    _send(busylightFrame(testing != null ? shown : specOf(state), brightness: _s.blBright, sound: true));
    notifyListeners();
  }

  /// Farbe [spec] für [seconds] zeigen, danach wieder den Zustand.
  void test(LedSpec spec, {int seconds = 3, String label = 'Test'}) {
    _testEnd?.cancel();
    testing = label;
    shown = spec;
    _send(busylightFrame(spec, brightness: _s.blBright));
    notifyListeners();
    _testEnd = Timer(Duration(seconds: seconds), endTest);
  }

  void endTest() {
    _testEnd?.cancel();
    if (testing == null) return;
    testing = null;
    _lastKey = '';
    _apply(force: true);
    notifyListeners();
  }

  /// Alle Farben nacheinander (je 1,2 s).
  Future<void> cycle() async {
    for (final c in ledColors.skip(1)) {
      if (!enabled) break;
      test(LedSpec(c.$1, 'on'), seconds: 2, label: c.$2);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
    }
    endTest();
  }

  /// Kurzbeschreibung für Diagnose und Protokoll.
  String describe() {
    if (!supported) return 'Busylight wird hier nicht unterstützt (nur Linux und Windows).';
    if (!_s.busylight) return 'Busylight ausgeschaltet.';
    if (connected) {
      return '$deviceName · zeigt ${busylightStates.firstWhere((e) => e.$1 == state, orElse: () => busylightStates.last).$2} '
          '(${shown.label})${lastDesc.isEmpty ? '' : ' · zuletzt $lastDesc'} · $frames Berichte';
    }
    if (denied.isNotEmpty) return 'Gefunden, aber kein Zugriff: ${denied.join(', ')} – udev-Regel fehlt.';
    return error ?? 'Kein Busylight angeschlossen – wird automatisch erkannt, sobald es eingesteckt ist.';
  }

  /// Beim Beenden: Licht und Ton sofort aus.
  void shutdown() {
    _scan?.cancel();
    _keep?.cancel();
    if (_port != null) _release();
  }

  @override
  void dispose() {
    shutdown();
    _soundEnd?.cancel();
    _testEnd?.cancel();
    super.dispose();
  }
}
