// Status-LED am Gerät steuern (1.44.0) – siehe device_led.dart für die Wege und Annahmen.
//
// Der AppController ruft [update] bei jeder Zustandsänderung auf (TX/RX/verbunden …). Geschrieben wird nur, wenn sich
// Zustand, Farbe oder Weg wirklich ändern. „LED testen“ zeigt eine Farbe für ein paar Sekunden und stellt dann den
// aktuellen Zustand wieder her.
//
// Vorführung/Screenshots (N8_DEMO=1): N8_LED=<Zustand> setzt den angezeigten Zustand, Prüfung wird simuliert.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../audio/bt_audio.dart' show n8System;
import 'device_led.dart';
import 'settings.dart';

class LedController extends ChangeNotifier {
  final AppSettings Function() _settings;
  final bool Function() _demo;
  final void Function(String msg)? onLog;

  LedController(this._settings, {bool Function()? demo, this.onLog}) : _demo = demo ?? (() => false);

  /// Vorführung (wird beim Start erst nach dem Anlegen gesetzt – daher abfragen statt merken).
  bool get demo => _demo();

  LedProbe probe = LedProbe.none;
  bool probed = false;

  /// Prüfergebnis mit der Zuordnung von Hand (Einstellung „ledMap“).
  LedProbe get eff => probe.mapped(parseLedMap(_settings().ledMap));

  /// Aktuell angezeigter Zustand und Farbe (auch, wenn kein Weg funktioniert – für die Anzeige im Client).
  String state = 'offline';
  LedSpec shown = LedSpec.off;

  /// Benutzte Wege und deren letzte Rückmeldung (Weg → „ok“ oder Fehlertext).
  List<String> backends = const [];
  Map<String, String> results = {};
  String? lastError;
  DateTime? lastWrite;

  /// Was zuletzt geschrieben wurde (für die Diagnose): Zustand, Farbe, Wege, sysfs-Werte.
  String lastDesc = '';

  /// Läuft gerade ein Test?
  String? testing;
  Timer? _testEnd;
  String _lastKey = '';
  bool _active = false;

  /// Nur auf Android (bzw. in der Vorführung) und – wenn eingestellt – nur auf PoC-Geräten.
  bool available(bool pocActive) => (Platform.isAndroid || demo) && (pocActive || !_settings().ledOnlyPoc);

  List<LedIntent> get intents => LedIntent.parseAll(_settings().ledIntents);

  LedSpec specOf(String st) {
    final s = _settings();
    final key = ledKeyOf(st);
    return LedSpec.parse(s.ledSpec(key));
  }

  /// Gerät prüfen: welche LEDs gibt es, welche sind beschreibbar, welche Hersteller-Nachrichten haben Empfänger.
  Future<LedProbe> runProbe() async {
    if (demo) {
      probe = LedProbe.fromJson({
        'sdk': 30,
        'sysfs': [
          {'name': 'red', 'path': '/sys/class/leds/red', 'max': 255, 'write': true},
          {'name': 'green', 'path': '/sys/class/leds/green', 'max': 255, 'write': true},
          {'name': 'lcd-backlight', 'path': '/sys/class/leds/lcd-backlight', 'max': 255, 'write': false},
        ],
        'notifyLed': true,
        'actions': const <String>[],
      });
    } else if (Platform.isAndroid) {
      try {
        final m = await n8System.invokeMethod<Map>('ledProbe', {'actions': ledActionCandidates});
        probe = LedProbe.fromJson(Map<String, dynamic>.from(m ?? {}));
        onLog?.call('LED-Prüfung: ${describe()}');
      } catch (e) {
        lastError = '$e';
        onLog?.call('LED-Prüfung fehlgeschlagen: $e');
      }
    }
    probed = true;
    _lastKey = '';
    notifyListeners();
    return probe;
  }

  /// Kurzbeschreibung des Prüfergebnisses (für Protokoll und Diagnose).
  String describe() {
    final p = eff;
    final parts = <String>[
      if (p.nodes.isEmpty) 'keine LED unter /sys/class/leds sichtbar'
      else '${p.nodes.length} LED(s) im Treiber, ${p.usable.length} für Apps schaltbar'
          '${p.usable.isEmpty ? '' : ' (${p.usable.map((n) => n.name).join(', ')})'}',
      if (p.inputLights.isNotEmpty) 'Eingabe-LEDs: ${p.inputLights.join(', ')}',
      if (p.notifyKnown) p.notifyLed ? 'Benachrichtigungs-LED vorhanden' : 'keine Benachrichtigungs-LED gemeldet',
      if (p.actions.isNotEmpty) 'Hersteller-Nachrichten mit Empfänger: ${p.actions.join(', ')}',
    ];
    return parts.join(' · ');
  }

  /// Zustand übernehmen (vom AppController bei jeder Änderung).
  void update({required bool tx, required bool rx, required bool online, required bool connecting, required bool pocActive}) {
    final st = ledStateOf(tx: tx, rx: rx, online: online, connecting: connecting);
    final on = available(pocActive) && _settings().ledMode != 'off';
    if (!on) {
      if (_active) {
        _active = false;
        state = st;
        shown = LedSpec.off;
        unawaited(_write(const ['sysfs', 'input', 'notify'], 'off', LedSpec.off, force: true));
      }
      state = st;
      return;
    }
    if (!probed) {
      probed = true; // nur einmal anstoßen
      unawaited(runProbe().then((_) => update(tx: tx, rx: rx, online: online, connecting: connecting, pocActive: pocActive)));
      return;
    }
    _active = true;
    final d = demo ? Platform.environment['N8_LED'] ?? '' : '';
    state = d.isNotEmpty ? d : st;
    if (testing != null) return;
    _show(state, specOf(state));
  }

  void _show(String st, LedSpec spec, {bool force = false}) {
    final s = _settings();
    final be = ledBackends(s.ledMode, eff, hasIntents: intents.isNotEmpty || probe.actions.isNotEmpty);
    final key = '$st|$spec|${be.join(',')}|${s.ledIntents.hashCode}|${s.ledMap}';
    if (!force && key == _lastKey) return;
    final dropped = backends.where((b) => !be.contains(b)).toList();
    _lastKey = key;
    shown = spec;
    backends = be;
    if (dropped.isNotEmpty) unawaited(_write(dropped, st, LedSpec.off, force: true));
    unawaited(_write(be, st, spec));
    notifyListeners();
  }

  Future<void> _write(List<String> be, String st, LedSpec spec, {bool force = false}) async {
    if (be.isEmpty) return;
    final list = [...intents, for (final a in probe.actions) if (!intents.any((i) => i.action == a)) LedIntent.tryParse(ledIntentSuggestion(a))!];
    final args = <String, dynamic>{
      'backends': be,
      'argb': spec.argb.toSigned(32),
      'onMs': spec.onMs,
      'offMs': spec.offMs,
      'sysfs': {
        for (final n in eff.usable) n.path: 0, // alle aus, dann die passenden an
        ...sysfsLevels(eff.nodes, spec),
      },
      'intents': [if (be.contains('broadcast')) for (final i in list) i.resolve(st, spec)],
    };
    lastWrite = DateTime.now();
    final sys = (args['sysfs'] as Map<String, int>).entries.map((e) => '${e.key.split('/').last}=${e.value}').join(' ');
    lastDesc = '$st → $spec über ${be.join('+')}${be.contains('sysfs') && sys.isNotEmpty ? ' ($sys)' : ''}';
    if (demo || !Platform.isAndroid) {
      results = {for (final b in be) b: 'ok'};
      return;
    }
    try {
      final r = await n8System.invokeMethod<Map>('ledSet', args);
      results = {for (final e in (r ?? const {}).entries) '${e.key}': '${e.value}'};
      final bad = results.entries.where((e) => e.value != 'ok').toList();
      if (bad.isNotEmpty) {
        final msg = bad.map((e) => '${e.key}: ${e.value}').join(' · ');
        if (msg != lastError) onLog?.call('LED: $msg');
        lastError = msg;
      } else {
        lastError = null;
      }
    } catch (e) {
      lastError = '$e';
    }
    notifyListeners();
  }

  /// „LED testen“: [spec] für [seconds] zeigen (über [mode] oder die eingestellten Wege), danach Zustand wiederherstellen.
  Future<void> test(LedSpec spec, {String? mode, int seconds = 3, String label = 'Test'}) async {
    if (!probed) await runProbe();
    _testEnd?.cancel();
    testing = label;
    final s = _settings();
    final be = mode == null ? ledBackends(s.ledMode == 'off' ? 'auto' : s.ledMode, eff, hasIntents: intents.isNotEmpty || probe.actions.isNotEmpty) : [mode];
    final prev = backends;
    backends = be;
    shown = spec;
    notifyListeners();
    await _write(be, 'test', spec);
    _testEnd = Timer(Duration(seconds: seconds), () async {
      await _write(be, state, LedSpec.off, force: true);
      testing = null;
      backends = prev;
      _lastKey = '';
      if (_active) _show(state, specOf(state), force: true);
      notifyListeners();
    });
  }

  /// Nach einer Änderung der Zuordnung den aktuellen Zustand neu schreiben.
  void reapply() {
    _lastKey = '';
    if (_active && testing == null) _show(state, specOf(state), force: true);
  }

  /// Eine einzelne LED des Treibers 3 s voll einschalten (alle anderen aus) – zum Zuordnen der Farben.
  Future<void> testNode(LedNode node, {int seconds = 3}) async {
    if (!node.assignable) return;
    if (!probed) await runProbe();
    _testEnd?.cancel();
    testing = node.name;
    notifyListeners();
    Future<void> put(bool on) async {
      final args = {
        'backends': ['sysfs'],
        'argb': on ? 0xFFFFFFFF.toSigned(32) : 0,
        'onMs': 1000,
        'offMs': 0,
        'sysfs': {
          for (final n in eff.usable) n.path: 0,
          node.path: on ? node.max : (eff.usable.any((n) => n.path == node.path) ? 0 : node.value),
        },
        'intents': const [],
      };
      if (demo || !Platform.isAndroid) return;
      try {
        final r = await n8System.invokeMethod<Map>('ledSet', args);
        results = {for (final e in (r ?? const {}).entries) '${e.key}': '${e.value}'};
      } catch (e) {
        results = {'sysfs': '$e'};
      }
      notifyListeners();
    }

    await put(true);
    _testEnd = Timer(Duration(seconds: seconds), () async {
      await put(false);
      testing = null;
      _lastKey = '';
      if (_active) _show(state, specOf(state), force: true);
      notifyListeners();
    });
  }

  /// Alle Farben nacheinander (je 1,5 s) – zum Prüfen, welche Kanäle es gibt.
  Future<void> cycle({String? mode}) async {
    for (final c in ledColors.skip(1)) {
      await test(LedSpec(c.$1, 'on'), mode: mode, seconds: 2, label: c.$2);
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    }
  }

  @override
  void dispose() {
    _testEnd?.cancel();
    super.dispose();
  }
}
