// Android Auto (1.83.0): Brücke zwischen dem laufenden Client und dem Android-Dienst N8CarService.
//
// • Hin zum Auto: Bei jeder sichtbaren Änderung (Sprecher, Kanal, Senden, Betriebsart …) zeichnet der Client das Bild
//   neu (ui/widgets/car_art.dart) und schickt es mit Titel, Knöpfen und Listen über „carState“ an den Dienst. Pegel und
//   Sekunden laufen höchstens zweimal pro Sekunde mit – nur solange Android Auto wirklich verbunden ist.
// • Zurück vom Auto: Knöpfe, Lenkradtasten und Listeneinträge kommen als Ereignis {type: car, cmd, wheel} an und
//   werden über carActionFor (car_auto.dart) in Aktionen übersetzt.
// • Sicherheit: Senden per Knopf/Lenkrad endet spätestens nach CarConfig.txLimit Sekunden.

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' show Colors;

import '../frn/frn_client.dart';
import '../ui/widgets/car_art.dart';
import 'app_controller.dart';
import 'car_auto.dart';

const MethodChannel _sys = MethodChannel('de.dien8schicht.n8/system');

class CarBridge {
  final AppController app;
  CarBridge(this.app);

  /// Android Auto ist gerade mit dem Handy verbunden (der Dienst wurde vom Auto gebunden).
  bool connected = false;
  String host = '';

  String _lastKey = '';
  String _lastConfig = '';
  bool _sending = false;
  bool _again = false;
  Timer? _tick, _txLimit;
  bool _txByCar = false;
  int _seq = 0;

  static bool get supported => Platform.isAndroid;

  Future<void> start() async {
    if (!supported || app.demo) return;
    await loadLogo();
    app.addListener(_changed);
    await applyConfig();
    try {
      final st = await _sys.invokeMethod<Map>('carStatus');
      _setConnected(st?['connected'] == true, '${st?['host'] ?? ''}');
    } catch (_) {}
  }

  CarConfig get cfg => app.settings.carAuto;

  /// N8-Logo fürs Bild (Stil „N8-Karte“), einmal geladen – auch für die Vorschau.
  static ui.Image? logo;
  static Future<ui.Image?> loadLogo() async {
    if (logo != null) return logo;
    try {
      final d = await rootBundle.load('assets/brand/n8-client-256.png');
      final codec = await ui.instantiateImageCodec(d.buffer.asUint8List(), targetWidth: 96);
      logo = (await codec.getNextFrame()).image;
    } catch (_) {}
    return logo;
  }

  /// Einstellungen geändert: Dienst ein-/ausschalten, Bild sofort neu.
  Future<void> applyConfig() async {
    if (!supported || app.demo) return;
    final c = cfg;
    final key = '${c.enabled}|${c.skipKeys}|${c.playKey}|${c.tabs.join(',')}';
    if (key != _lastConfig) {
      _lastConfig = key;
      try {
        await _sys.invokeMethod('carConfig', {'enabled': c.enabled, 'skip': c.skipKeys == 'channel', 'play': c.playKey != 'off', 'tabs': c.tabs});
      } catch (_) {}
    }
    _lastKey = '';
    _changed();
  }

  /// Ereignis vom Android-Dienst.
  void onEvent(Map<dynamic, dynamic> e) {
    switch (e['type']) {
      case 'carConn':
        _setConnected(e['connected'] == true, '${e['host'] ?? ''}');
      case 'car':
        command('${e['cmd'] ?? ''}', wheel: e['wheel'] == true);
    }
  }

  void _setConnected(bool on, String h) {
    if (on == connected) return;
    connected = on;
    host = h;
    app.log.info(on ? 'Android Auto verbunden${h.isEmpty ? '' : ' ($h)'}' : 'Android Auto getrennt');
    _tick?.cancel();
    _tick = null;
    if (on) {
      _tick = Timer.periodic(const Duration(milliseconds: 500), (_) => _changed());
      if (cfg.enabled && cfg.autoConnect && app.frn.state == FrnState.offline && app.settings.account.callsign.isNotEmpty) {
        unawaited(app.connect());
      }
    } else if (_txByCar && app.pttActive) {
      _stopTx('Android Auto getrennt'); // Stecker gezogen, während gesendet wurde
    }
    _lastKey = '';
    _changed();
  }

  // ------------------------------------------------------------ Befehle aus dem Auto
  void command(String cmd, {bool wheel = false}) {
    final c = cfg;
    final online = app.frn.state == FrnState.online;
    final a = carActionFor(cmd, c, transmitting: app.pttActive, muted: app.keyMuted, online: online, wheel: wheel);
    app.log.info('Android Auto: $cmd${wheel ? ' (Lenkrad)' : ''} → ${a.name}');
    switch (a) {
      case CarAction.pttOn:
        app.pttDown('auto');
        if (app.pttActive) {
          _txByCar = true;
          _txLimit?.cancel();
          _txLimit = Timer(Duration(seconds: c.txLimit), () => _stopTx('Sendezeit ${c.txLimit} s erreicht'));
        }
      case CarAction.pttOff:
        _stopTx('');
      case CarAction.mute:
        if (!app.keyMuted) app.toggleMute();
      case CarAction.unmute:
        if (app.keyMuted) app.toggleMute();
      case CarAction.channelNext:
        _stepChannel(1);
      case CarAction.channelPrev:
        _stepChannel(-1);
      case CarAction.status:
        app.cycleStatus();
      case CarAction.home:
        app.keys.select(app.settings.homeChannel, instant: true);
      case CarAction.connect:
        unawaited(app.connect());
      case CarAction.disconnect:
        unawaited(app.disconnect());
      case CarAction.aprs:
        unawaited(app.aprs.sendNow(reason: 'Android Auto'));
      case CarAction.tune:
        _tune(cmd);
      case CarAction.none:
        break;
    }
    _lastKey = '';
    _changed();
  }

  void _stopTx(String why) {
    _txLimit?.cancel();
    _txLimit = null;
    _txByCar = false;
    if (!app.pttActive) return;
    if (why.isNotEmpty) app.log.info('Android Auto: Senden beendet – $why');
    app.pttUp(app.pttSource.isEmpty ? 'auto' : app.pttSource, force: true);
  }

  void _stepChannel(int d) {
    final l = app.keys.channels;
    if (l.isEmpty) return;
    final cur = app.keys.current;
    var n = (cur < 0 ? (d > 0 ? 0 : l.length - 1) : cur + d) % l.length;
    if (n < 0) n += l.length;
    app.keys.select(n, instant: true);
  }

  void _tune(String id) {
    if (id.startsWith('ch:')) {
      final n = int.tryParse(id.substring(3)) ?? -1;
      if (n >= 0) app.keys.select(n, instant: true);
    } else if (id.startsWith('room:')) {
      unawaited(app.tuneChannel(app.settings.serverIndex, id.substring(5)));
    }
    if (app.frn.state == FrnState.offline) unawaited(app.connect());
  }

  // ------------------------------------------------------------ Zustand ins Auto
  /// Momentaufnahme des Clients fürs Auto (auch für die Vorschau in den Einstellungen).
  static CarSnapshot snapshotOf(AppController app) {
    final now = DateTime.now();
    final st = app.frn.state;
    final radio = switch (st) {
      FrnState.offline || FrnState.error => CarRadio.offline,
      FrnState.connecting || FrnState.loggingIn => CarRadio.connecting,
      FrnState.online => app.pttActive ? CarRadio.tx : (app.talker != null ? CarRadio.rx : CarRadio.idle),
    };
    final chans = app.keys.channels;
    final cur = app.keys.current;
    final label = cur >= 0 ? chans[cur].label : app.currentRoom;
    String call = '', name = '';
    var elapsed = Duration.zero;
    if (radio == CarRadio.tx) {
      call = app.settings.account.callsign;
      elapsed = app.txStart == null ? Duration.zero : now.difference(app.txStart!);
    } else if (radio == CarRadio.rx) {
      final t = app.talker!;
      call = t.callsign;
      name = [t.name, t.station?.city ?? ''].where((x) => x.trim().isNotEmpty).join(' · ');
      elapsed = now.difference(t.start);
    }
    var db = radio == CarRadio.tx ? app.audio.mic.current() : (radio == CarRadio.rx ? app.audio.rx.current() : -90.0);
    if (app.demo && (radio == CarRadio.tx || radio == CarRadio.rx)) db = -14 - 10 * (now.millisecond / 1000); // Vorführung: Pegel bewegt sich
    final h = app.heard.where((e) => radio != CarRadio.rx || e.start != app.talker?.start).firstOrNull;
    String hhmm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    return CarSnapshot(
      radio: radio,
      channelLabel: label,
      channelNo: cur + 1,
      channelCount: chans.length,
      server: app.settings.server.label,
      call: call,
      name: name,
      elapsed: elapsed,
      level: ((db + 60) / 60).clamp(0.0, 1.0),
      last: h == null ? '' : '${h.callsign} · ${hhmm(h.start)}',
      qcode: app.qCode,
      stations: radio == CarRadio.offline ? 0 : app.stations.length,
      muted: app.keyMuted || app.qrt,
      now: now,
      own: app.settings.account.callsign,
    );
  }

  /// Listen fürs Auto-Menü.
  static Map<String, List<CarItem>> listsOf(AppController app) {
    final out = <String, List<CarItem>>{};
    final cfg = app.settings.carAuto;
    final chans = app.keys.channels;
    final cur = app.keys.current;
    for (final tab in cfg.tabs) {
      switch (tab) {
        case 'channels':
          out[tab] = [
            for (var i = 0; i < chans.length; i++)
              CarItem('ch:$i', '${i + 1} · ${chans[i].label}', _roomSub(app, chans[i].room, i == cur), i == cur ? 'channel_on' : 'channel'),
          ];
        case 'rooms':
          if (app.settings.channels.isEmpty) continue; // ohne eigene Kanalliste ist „Kanäle“ schon die Raumliste
          out[tab] = [
            for (final r in app.rooms) CarItem('room:$r', r, _roomSub(app, r, r == app.currentRoom), r == app.currentRoom ? 'channel_on' : 'room'),
          ];
        case 'stations':
          out[tab] = [
            for (final s in app.stations)
              CarItem('st:${s.id}', s.callsign, [s.name, s.city].where((x) => x.trim().isNotEmpty).join(' · '),
                  app.talker?.station?.id == s.id ? 'station_talk' : 'station',
                  playable: false),
          ];
        case 'heard':
          out[tab] = [
            for (final (i, h) in app.heard.take(30).indexed)
              CarItem('heard:$i', h.callsign,
                  ['${h.start.hour.toString().padLeft(2, '0')}:${h.start.minute.toString().padLeft(2, '0')}', if (h.name.isNotEmpty) h.name, if (h.duration.inSeconds > 0) '${h.duration.inSeconds} s'].join(' · '),
                  'heard',
                  playable: false),
          ];
      }
    }
    return out;
  }

  static String _roomSub(AppController app, String room, bool active) {
    final n = app.roomInfo[room]?.clients;
    return [if (active) 'aktiv', if (n != null) n == 1 ? '1 Station' : '$n Stationen'].join(' · ');
  }

  void _changed() {
    if (!supported || app.demo || !cfg.enabled) return;
    if (!connected && _lastKey.isNotEmpty) return; // ohne Auto nur das erste Bild (für den schnellen Start im Auto)
    if (_sending) {
      _again = true;
      return;
    }
    final s = snapshotOf(app);
    final lists = listsOf(app);
    final key = '${s.keyFor(cfg)}#${lists.values.map((l) => l.length).join(',')}#${app.rooms.length}';
    if (key == _lastKey) return;
    _lastKey = key;
    unawaited(_send(s, lists));
  }

  Future<void> _send(CarSnapshot s, Map<String, List<CarItem>> lists) async {
    _sending = true;
    try {
      final c = cfg;
      final theme = CarArtTheme.of(c, profileAccent: app.look.accent, font: app.look.family, logo: logo);
      final png = await renderCarArt(s, c, theme);
      await _sys.invokeMethod('carState', {
        'seq': ++_seq,
        'title': s.title,
        'subtitle': s.subtitle,
        'album': s.server,
        'state': switch (s.radio) {
          CarRadio.offline => 'offline',
          CarRadio.connecting => 'connecting',
          _ => 'online',
        },
        'muted': s.muted,
        'transmitting': s.radio == CarRadio.tx,
        'art': png,
        'buttons': carButtonList(c, s, aprsOn: app.settings.aprsOn),
        'lists': {for (final e in lists.entries) e.key: [for (final i in e.value) i.toMap()]},
        'tabNames': {for (final t in c.tabs) t: carTabs[t]!.$1},
        'accent': theme.accent.toARGB32(),
        'txColor': Colors.red.toARGB32(),
      });
    } catch (e) {
      app.log.info('Android Auto: Zustand nicht übertragen – $e');
    } finally {
      _sending = false;
      if (_again) {
        _again = false;
        _changed();
      }
    }
  }

  void dispose() {
    _tick?.cancel();
    _txLimit?.cancel();
    app.removeListener(_changed);
  }
}
