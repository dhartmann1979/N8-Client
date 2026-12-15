import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/busylight.dart';
import 'package:n8_client/core/busylight_controller.dart';
import 'package:n8_client/core/device_led.dart';
import 'package:n8_client/core/settings.dart';
import 'package:n8_client/core/settings_reset.dart';

class _FakePort implements BusylightPort {
  @override
  final String id;
  final frames = <Uint8List>[];
  bool fail = false, closed = false;
  _FakePort(this.id);
  @override
  bool send(Uint8List frame) {
    if (fail) return false;
    frames.add(frame);
    return true;
  }

  @override
  void close() => closed = true;
}

int _sum(Uint8List f) => f.sublist(0, 62).fold(0, (a, b) => a + b);

(BusylightController, _FakePort, AppSettings) _setup() {
  final s = AppSettings();
  final port = _FakePort('/dev/hidraw9');
  final c = BusylightController(() => s)
    ..lister = (() async => const [BusylightDevice('/dev/hidraw9', 'Busylight Omega (/dev/hidraw9)')])
    ..openPort = ((_) => port);
  return (c, port, s);
}

void main() {
  test('Bericht: Dauerlicht Rot, Fuß und Prüfsumme', () {
    final f = busylightFrame(const LedSpec('red', 'on'));
    expect(f.length, 64);
    expect(f.sublist(0, 8), [0x10, 0, 100, 0, 0, 0, 0, 0]);
    expect(f.sublist(59, 62), [0xFF, 0xFF, 0xFF]);
    expect((f[62] << 8) | f[63], _sum(f));
  });

  test('Bericht: Blinken, Helligkeit, Gelb', () {
    final f = busylightFrame(const LedSpec('yellow', 'blink'), brightness: 50);
    expect(f[2], 50); // 255 → 100 %, halbe Helligkeit
    expect(f[3], 35); // 0xB0 = 176 → 69 % → 34,5
    expect(f[4], 0);
    expect([f[5], f[6]], [5, 5]); // 500 ms an / aus in 0,1 s
    final fl = busylightFrame(const LedSpec('green', 'flash'));
    expect([fl[5], fl[6]], [1, 29]);
    expect(busylightFrame(LedSpec.off).sublist(2, 8), [0, 0, 0, 0, 0, 0]);
  });

  test('Ton-Byte wie im Gerät (Quiet = 144, Buzz = 216) mit Lautstärke', () {
    expect(busylightFrame(LedSpec.off, sound: true, tone: busylightToneNo('quiet'), volume: 4)[7], 144 + 4);
    expect(busylightFrame(LedSpec.off, sound: true, tone: busylightToneNo('buzz'), volume: 0)[7], 216);
    expect(busylightFrame(LedSpec.off, sound: true)[7], 0x80); // Ton aus
    expect(busylightFrame(LedSpec.off)[7], 0); // Ton bleibt, wie er ist
    expect(busylightFrame(LedSpec.off, sound: true, tone: 1, volume: 99)[7] & 7, 7);
  });

  test('Keep-alive', () {
    final k = busylightKeepAlive();
    expect(k[0], 0x8F);
    expect(k.sublist(1, 8), everyElement(0));
    expect((k[62] << 8) | k[63], _sum(k));
    expect(busylightDescribe(k), 'Keep-alive 15 s');
  });

  test('Modelle und Zustände', () {
    expect(busylightModel(0x27BB, 0x3BCD), 'Busylight Omega');
    expect(busylightModel(0x27BB, 0x3BCA), 'Busylight Alpha');
    expect(busylightModel(0x0D8C, 0x0012), isNull);
    expect(busylightStateOf(tx: true, rx: true, online: true, connecting: false), 'tx');
    expect(busylightStateOf(tx: false, rx: false, online: true, connecting: false, unread: 2), 'unread');
    expect(busylightStateOf(tx: false, rx: false, online: false, connecting: true), 'connecting');
    expect(BusylightSound.parse('buzz:99').seconds, 10);
    expect(BusylightSound.parse('quatsch').isOff, isTrue);
  });

  test('Einstellungen: speichern, laden, zurücksetzen', () {
    final s = AppSettings()
      ..busylight = false
      ..blBright = 40
      ..blVolume = 7;
    s.bl['blTx'] = 'magenta:fast';
    final j = s.toJson();
    expect(j['blTx'], 'magenta:fast');
    s.resetKeys(resetSections['busylight']!);
    expect(s.busylight, isTrue);
    expect(s.blBright, 100);
    expect(s.blSpec('blTx'), 'red:on');
    expect(resetPage('ptt'), contains('blSndPm'));
  });

  test('Steuerung: Gerät öffnen, Zustand zeigen, nur bei Änderung schreiben', () async {
    final (c, port, _) = _setup();
    await c.rescan();
    expect(c.connected, isTrue);
    port.frames.clear();
    c.update(tx: false, rx: false, online: true, connecting: false);
    c.update(tx: false, rx: false, online: true, connecting: false);
    expect(port.frames.length, 1);
    expect(port.frames.last.sublist(2, 5), [0, 100, 0]); // Bereit = Grün
    c.update(tx: true, rx: false, online: true, connecting: false);
    expect(port.frames.last.sublist(2, 5), [100, 0, 0]); // Senden = Rot
  });

  test('Steuerung: Ton bei privater Nachricht, danach aus; „Verbindung verloren“ nur bei Abbruch', () async {
    final (c, port, s) = _setup();
    s.bl['blSndPm'] = 'quiet:1';
    s.bl['blSndLost'] = 'buzz:1';
    await c.rescan();
    c.update(tx: false, rx: false, online: true, connecting: false);
    port.frames.clear();
    c.event('pm');
    expect(port.frames.last[7], 144 + s.blVolume);
    expect(c.playing, 'Private Nachricht');
    c.event('pm'); // gleich danach: kein zweiter Ton
    expect(port.frames.length, 1);
    await Future<void>.delayed(const Duration(milliseconds: 1150));
    expect(port.frames.last[7], 0x80);
    expect(c.playing, isNull);
    // selbst getrennt (online → offline): kein Ton
    port.frames.clear();
    c.update(tx: false, rx: false, online: false, connecting: false);
    expect(port.frames.where((f) => f[7] != 0), isEmpty);
    // Abbruch (online → Neuaufbau): Summer
    c.update(tx: false, rx: false, online: true, connecting: false);
    c.update(tx: false, rx: false, online: false, connecting: true);
    expect(port.frames.any((f) => f[7] == 216 + s.blVolume), isTrue);
    c.stopSound();
    c.dispose();
  });

  test('Steuerung: Gerät weg → getrennt; ausgeschaltet → Licht und Ton aus', () async {
    final (c, port, s) = _setup();
    await c.rescan();
    port.fail = true;
    c.update(tx: true, rx: false, online: true, connecting: false);
    expect(c.connected, isFalse);
    expect(port.closed, isTrue);
    port
      ..fail = false
      ..closed = false;
    await c.rescan();
    expect(c.connected, isTrue);
    port.frames.clear();
    s.busylight = false;
    c.reapply();
    expect(c.connected, isFalse);
    expect(port.frames.single.sublist(2, 8), [0, 0, 0, 0, 0, 0x80]);
  });
}
