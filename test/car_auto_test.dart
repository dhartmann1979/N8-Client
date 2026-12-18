import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:n8_client/core/car_auto.dart';
import 'package:n8_client/core/codeplug.dart';
import 'package:n8_client/core/settings.dart';
import 'package:n8_client/core/settings_reset.dart';
import 'package:n8_client/ui/pages/car_settings.dart';
import 'package:n8_client/ui/widgets/car_art.dart';

void main() {
  group('CarConfig', () {
    test('Standard und Hin-/Rückweg über JSON', () {
      final c = CarConfig.defaults();
      expect(c.enabled, isTrue);
      expect(c.style, 'funk');
      expect(c.playKey, 'ptt');
      expect(c.buttons, carButtonsDefault);
      c
        ..style = 'karte'
        ..accent = 'amber'
        ..buttons = ['status', 'ptt']
        ..tabs = ['heard']
        ..txLimit = 60
        ..bigCall = true;
      final back = CarConfig.fromJson(jsonDecode(jsonEncode(c.toJson())) as Map<String, dynamic>);
      expect(back.toJson(), c.toJson());
    });

    test('unbekannte Werte fallen still auf den Standard zurück, Listen begrenzt', () {
      final c = CarConfig.fromJson({
        'style': 'neon',
        'accent': 'lila',
        'buttons': ['ptt', 'quatsch', 'ptt', 'status', 'home', 'connect', 'aprs'],
        'tabs': 'kein Array',
        'txLimit': 7,
        'playKey': 'hupe',
      });
      expect(c.style, 'funk');
      expect(c.accent, 'auto');
      expect(c.buttons, ['ptt', 'status', 'home', 'connect']); // doppelt/unbekannt raus, höchstens 4
      expect(c.tabs, carTabsDefault);
      expect(c.txLimit, 120);
      expect(c.playKey, 'ptt');
    });

    test('in AppSettings, Codeplug und Zurücksetzen', () {
      final s = AppSettings();
      s.carAuto.style = 'gross';
      final j = jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>;
      expect((j['carAuto'] as Map)['style'], 'gross');
      expect(codeplugKeys, contains('carAuto'));
      expect(resetPage('auto'), ['carAuto']);
      s.resetKeys(resetPage('auto'));
      expect(s.carAuto.style, 'funk');
    });
  });

  group('Tasten und Knöpfe', () {
    final c = CarConfig.defaults();
    CarAction act(String cmd, {bool tx = false, bool muted = false, bool online = true, bool wheel = false, CarConfig? cfg}) =>
        carActionFor(cmd, cfg ?? c, transmitting: tx, muted: muted, online: online, wheel: wheel);

    test('Lenkrad Play/Pause = Senden ein/aus (Standard)', () {
      expect(act('playpause', wheel: true), CarAction.pttOn);
      expect(act('playpause', wheel: true, tx: true), CarAction.pttOff);
      expect(act('pause', wheel: true, tx: true), CarAction.pttOff);
      expect(act('playpause', wheel: true, online: false), CarAction.connect);
    });

    test('Play/Pause auf dem Display = Ton', () {
      expect(act('pause'), CarAction.mute);
      expect(act('play', muted: true), CarAction.unmute);
      expect(act('play'), CarAction.none); // läuft schon
      expect(act('play', online: false), CarAction.connect);
    });

    test('Lenkrad auf „Ton“ bzw. „nichts“', () {
      expect(act('playpause', wheel: true, cfg: CarConfig(playKey: 'mute')), CarAction.mute);
      expect(act('playpause', wheel: true, cfg: CarConfig(playKey: 'off')), CarAction.none);
    });

    test('Kanal ± nur ohne Senden und nur wenn belegt', () {
      expect(act('next'), CarAction.channelNext);
      expect(act('prev'), CarAction.channelPrev);
      expect(act('next', tx: true), CarAction.none);
      expect(act('next', cfg: CarConfig(skipKeys: 'off')), CarAction.none);
      expect(act('ch:3'), CarAction.tune);
      expect(act('ch:3', tx: true), CarAction.none);
      expect(act('st:abc'), CarAction.none); // Station antippen tut nichts
    });

    test('eigene Knöpfe', () {
      expect(act('ptt'), CarAction.pttOn);
      expect(act('ptt', tx: true), CarAction.pttOff);
      expect(act('ptt', online: false), CarAction.connect);
      expect(act('connect'), CarAction.disconnect);
      expect(act('connect', online: false), CarAction.connect);
      expect(act('status'), CarAction.status);
      expect(act('home'), CarAction.home);
      expect(act('stop', tx: true), CarAction.pttOff);
    });

    test('Knopfleiste folgt Zustand und Reihenfolge, APRS nur wenn an', () {
      final cfg = CarConfig(buttons: ['status', 'ptt', 'aprs']);
      final tx = carSample('tx');
      final b = carButtonList(cfg, tx);
      expect(b.map((e) => e['id']), ['status', 'ptt']);
      expect(b[1]['icon'], 'ptt_on');
      expect(b[1]['label'], 'Senden beenden');
      expect(carButtonList(cfg, carSample('idle'), aprsOn: true).map((e) => e['id']), ['status', 'ptt', 'aprs']);
    });
  });

  group('Momentaufnahme', () {
    test('Titel und Untertitel je Zustand', () {
      expect(carSample('rx').title, 'DL1ABC');
      expect(carSample('rx').subtitle, 'Peter · Berlin · OV Rhein');
      expect(carSample('tx', own: 'DL0NAC').title, 'DL0NAC');
      expect(carSample('tx').subtitle, startsWith('Senden 0:09'));
      expect(carSample('idle').title, 'OV Rhein');
      expect(carSample('offline').title, 'Nicht verbunden');
    });

    test('Bild-Kennung ändert sich bei Pegel nur, wenn er gezeigt wird', () {
      final a = carSample('rx');
      final b = CarSnapshot(
          radio: a.radio, channelLabel: a.channelLabel, channelNo: a.channelNo, channelCount: a.channelCount, server: a.server, //
          call: a.call, name: a.name, elapsed: a.elapsed, level: .1, last: a.last, stations: a.stations, now: a.now, own: a.own);
      expect(a.keyFor(CarConfig()), isNot(b.keyFor(CarConfig())));
      expect(a.keyFor(CarConfig(show: ['channel'])), b.keyFor(CarConfig(show: ['channel'])));
    });
  });

  testWidgets('Funkbild zeichnet alle Stile, Hintergründe und Zustände ohne Fehler', (t) async {
    for (final style in carStyles.keys) {
      for (final bg in carBackgrounds.keys) {
        for (final st in ['idle', 'rx', 'tx', 'offline']) {
          final c = CarConfig(style: style, background: bg, bigCall: st == 'tx');
          await t.pumpWidget(Directionality(
            textDirection: TextDirection.ltr,
            child: Center(child: CarArt(carSample(st), c, CarArtTheme.of(c, profileAccent: const Color(0xFF3D9BFF)), size: 240)),
          ));
          expect(t.takeException(), isNull, reason: '$style/$bg/$st');
        }
      }
    }
  });
}
