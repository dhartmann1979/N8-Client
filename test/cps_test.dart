import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/codeplug.dart';
import 'package:n8_client/core/cps_client.dart';
import 'package:n8_client/core/key_actions.dart';
import 'package:n8_client/core/settings.dart';

class _Host implements KeyHost {
  @override
  final AppSettings settings = AppSettings();
  @override
  List<String> rooms = ['Lobby', 'Technik', 'Test'];
  @override
  String currentRoom = 'Lobby';
  @override
  bool transmitting = false;
  final tuned = <String>[];
  final nav = <String>[];
  final notes = <String>[];
  double vol = 0;
  int status = 0;
  @override
  Future<void> tuneChannel(int server, String room) async {
    tuned.add('$server/$room');
    settings.serverIndex = server;
    currentRoom = room;
  }

  @override
  void navKey(String key) => nav.add(key);
  @override
  void notice(String text, {bool warn = false}) => notes.add(text);
  @override
  void changeVolume(double delta) => vol += delta;
  @override
  void toggleMute() {}
  @override
  void cycleStatus() => status++;
  @override
  void toggleConnect() {}
  @override
  Future<void> toggleTorch() async {}
  @override
  Future<bool> launchApp(String pkg) async => true;
}

void main() {
  test('Codeplug: Hin und zurück, nur erlaubte Schlüssel, Kennwort nur auf Wunsch', () {
    final s = AppSettings()
      ..account.callsign = 'DL1ABC'
      ..account.password = 'geheim'
      ..keyMap = [KeySlot(230, 'Seite 1', 'status', long: 'lock')]
      ..channels = [Channel('Lobby', 0, 'Lobby')]
      ..encoder = EncoderCfg(enabled: true, cw: 131, ccw: 132);
    final cp = Codeplug.fromSettingsJson(s.toJson(), password: s.account.password);
    expect(cp.settings.containsKey('layouts'), isFalse); // Anordnung gehört nicht in den Codeplug
    expect(cp.encode(withPassword: false), isNot(contains('geheim')));
    final back = Codeplug.decode(cp.encode());
    expect(back.password, 'geheim');
    expect(back.keys.single.long, 'lock');
    expect(back.encoder.cw, 131);
    expect(back.channels.single.room, 'Lobby');
    expect(() => Codeplug.decode('{"x":1}'), throwsFormatException);
  });

  test('applyCodeplug ändert nur Codeplug-Werte und behält das Kennwort', () {
    final dev = AppSettings()
      ..account.password = 'alt'
      ..layoutGap = 20
      ..rxVolume = .5;
    final pc = AppSettings()
      ..account.callsign = 'DL1ABC'
      ..rxVolume = 1.4
      ..keyMap = [KeySlot(301, 'Seite 2', 'torch')];
    dev.applyCodeplug(Codeplug.fromSettingsJson(pc.toJson()).settings);
    expect(dev.account.callsign, 'DL1ABC');
    expect(dev.account.password, 'alt');
    expect(dev.rxVolume, 1.4);
    expect(dev.layoutGap, 20);
    expect(dev.keyMap.single.short, 'torch');
    dev.applyCodeplug({}, password: 'neu');
    expect(dev.account.password, 'neu');
  });

  test('Unterschiede vor dem Schreiben', () {
    final a = Codeplug.fromSettingsJson(AppSettings().toJson());
    final b = Codeplug.decode(a.encode());
    expect(a.diff(b), isEmpty);
    b.channels = [Channel('X', 0, 'X')];
    b.settings['rogerBeep'] = true;
    final d = b.diff(a);
    expect(d.keys, containsAll(['Kanäle', 'System']));
  });

  test('Kanal weiterschalten: sofort, mit Umlauf, Überspringen', () {
    final h = _Host();
    h.settings.encoder = EncoderCfg(confirm: 'instant');
    final k = KeyActions(h);
    expect(k.channelNumber, 1); // ohne eigene Kanäle: Räume des Servers
    k.run('chDown');
    expect(h.tuned.last, '0/Test'); // Umlauf nach hinten
    h.settings.channels = [Channel('A', 0, 'Lobby'), Channel('B', 0, 'Technik', skip: true), Channel('C', 1, 'Hessen')];
    h.currentRoom = 'Lobby';
    h.settings.serverIndex = 0;
    k.run('chUp');
    expect(h.tuned.last, '1/Hessen'); // B wird übersprungen, Serverwechsel
    k.run('chHome');
    expect(h.tuned.last, '0/Lobby');
  });

  test('Kanalwechsel nach Pause und mit OK', () {
    fakeAsync((fa) {
      final h = _Host();
      h.settings.encoder = EncoderCfg(confirm: 'delay', delayMs: 1000);
      final k = KeyActions(h);
      k.run('enc:+1');
      k.run('enc:+1');
      expect(k.preselect, 2);
      expect(h.tuned, isEmpty);
      fa.elapse(const Duration(milliseconds: 1100));
      expect(h.tuned.single, '0/Test');
      h.settings.encoder = EncoderCfg(confirm: 'ok');
      k.run('chDown');
      expect(k.preselect, 1);
      fa.elapse(const Duration(seconds: 7)); // ohne OK verworfen
      expect(k.preselect, isNull);
      k.run('chDown');
      expect(k.commitPreselect(), isTrue);
      expect(h.tuned.last, '0/Technik');
    });
  });

  test('Tastensperre, Lautstärke per Drehknopf, Seitenfunktionen', () {
    final h = _Host();
    h.settings.encoder = EncoderCfg(mode: 'volume');
    final k = KeyActions(h);
    k.run('enc:+1');
    expect(h.vol, closeTo(.1, 1e-9));
    h.transmitting = true;
    expect(k.run('enc:+1'), isFalse); // beim Senden gesperrt
    h.transmitting = false;
    k.run('lock');
    expect(k.locked, isTrue);
    expect(k.run('status'), isFalse);
    expect(k.blocksNav(), isTrue);
    k.run('lock');
    expect(k.run('status'), isTrue);
    expect(h.status, 1);
    k.run('lastHeard');
    k.run('pageNext');
    expect(h.nav, ['d2', 'right']);
    expect(k.run('gibtsnicht'), isFalse);
  });

  test('adb devices -l auswerten', () {
    final l = parseAdbDevices('List of devices attached\n'
        '0A41C7         device usb:1-2 product:ym258 model:YM_258 device:ym258 transport_id:3\n'
        'R58M31XY       unauthorized usb:1-3 transport_id:4\n'
        '* daemon started successfully\n');
    expect(l.length, 2);
    expect(l[0].model, 'YM 258');
    expect(l[0].ready, isTrue);
    expect(l[1].ready, isFalse);
    expect(l[1].stateText, contains('erlauben'));
  });

  test('Tastenvorschlag für bekannte Geräte', () {
    expect(defaultKeysFor('YM-258').first.short, 'ptt');
    expect(defaultKeysFor('PNC380').first.code, 634);
    expect(defaultKeysFor('Pixel 7'), isEmpty);
  });
}
