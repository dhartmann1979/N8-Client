import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/codeplug.dart';
import 'package:n8_client/core/device_led.dart';
import 'package:n8_client/core/settings.dart';

void main() {
  test('LedSpec: lesen, Farbe, Muster, ungültige Werte', () {
    final s = LedSpec.parse('red:blink');
    expect(s.argb, 0xFFFF0000);
    expect((s.onMs, s.offMs), (500, 500));
    expect(LedSpec.parse('yellow').pattern, 'on');
    expect(LedSpec.parse('lila:xyz'), LedSpec.off);
    expect(LedSpec.parse('off:blink').argb, 0);
    expect(LedSpec.parse('green:flash').label, 'Grün · Kurz aufblitzen (alle 3 s)');
  });

  test('Zustand: TX vor RX vor Verbindung', () {
    expect(ledStateOf(tx: true, rx: true, online: true, connecting: false), 'tx');
    expect(ledStateOf(tx: false, rx: true, online: true, connecting: false), 'rx');
    expect(ledStateOf(tx: false, rx: false, online: true, connecting: false), 'idle');
    expect(ledStateOf(tx: false, rx: false, online: false, connecting: true), 'connecting');
    expect(ledStateOf(tx: false, rx: false, online: false, connecting: false), 'offline');
    for (final (_, _, key) in ledStates) {
      expect(ledDefaults.containsKey(key), isTrue);
    }
  });

  test('sysfs: Farbkanal aus dem Namen, Hintergrundbeleuchtung ausgenommen', () {
    expect(ledChannelOf('red'), 'r');
    expect(ledChannelOf('led_g'), 'g');
    expect(ledChannelOf('indicator-blue'), 'b');
    expect(ledChannelOf('white'), 'w');
    expect(ledChannelOf('lcd-backlight'), '');
    expect(ledChannelOf('button-backlight'), '');
    expect(ledChannelOf('flashlight'), '');
    expect(ledChannelOf('torch-light0'), '');
  });

  test('sysfs: Gelb = Rot + Grün, skaliert auf max_brightness, nicht schaltbare bleiben weg', () {
    const nodes = [
      LedNode('red', '/l/red', max: 255, writable: true),
      LedNode('green', '/l/green', max: 1, writable: true),
      LedNode('blue', '/l/blue', max: 255, writable: false),
      LedNode('lcd-backlight', '/l/lcd', max: 255, writable: true),
    ];
    expect(sysfsLevels(nodes, LedSpec.parse('yellow:on')), {'/l/red': 255, '/l/green': 1});
    expect(sysfsLevels(nodes, LedSpec.parse('red:on')), {'/l/red': 255, '/l/green': 0});
    expect(sysfsLevels(nodes, LedSpec.off), {'/l/red': 0, '/l/green': 0});
  });

  test('Wege: automatisch sysfs → Eingabe-LED → Benachrichtigungs-LED, Nachrichten zusätzlich', () {
    final sys = LedProbe.fromJson({
      'sysfs': [
        {'name': 'red', 'path': '/l/red', 'max': 255, 'write': true},
      ],
      'notifyLed': true,
    });
    expect(ledBackends('auto', sys, hasIntents: false), ['sysfs']);
    expect(ledBackends('auto', sys, hasIntents: true), ['sysfs', 'broadcast']);
    final input = LedProbe.fromJson({'input': ['Tastenfeld: led'], 'notifyLed': false});
    expect(ledBackends('auto', input, hasIntents: false), ['input']);
    final none = LedProbe.fromJson({'notifyLed': false});
    expect(ledBackends('auto', none, hasIntents: false), isEmpty);
    expect(ledBackends('auto', LedProbe.fromJson({}), hasIntents: false), ['notify']); // unbekannt → versuchen
    expect(ledBackends('notify', none, hasIntents: false), ['notify']);
    expect(ledBackends('off', sys, hasIntents: true), isEmpty);
  });

  test('Hersteller-Vorlagen: lesen, Platzhalter, Typen, Paket', () {
    final l = LedIntent.parseAll('com.x.LED color={color} on={on} r={r} mode=fest @com.x.svc ; # Kommentar\n kein-punkt a=b\ncom.y.SET argb={argb} ok=true');
    expect(l.length, 2);
    final m = l.first.resolve('tx', LedSpec.parse('red:blink'));
    expect(m['action'], 'com.x.LED');
    expect(m['package'], 'com.x.svc');
    expect(m['extras'], {'color': 'red', 'on': 1, 'r': 255, 'mode': 'fest'});
    final y = l[1].resolve('idle', LedSpec.parse('green:on'));
    expect(y['extras'], {'argb': 0xFF00FF00.toSigned(32), 'ok': true});
    final off = l.first.resolve('offline', LedSpec.off);
    expect((off['extras'] as Map)['on'], 0);
  });

  test('ADB-Suche: LED-Empfänger aus dumpsys package r', () {
    final r = parseLedReceivers(demoLedDump);
    expect(r, [
      ('com.beispiel.poc.action.LED_CONTROL', 'com.beispiel.poc/.LedReceiver'),
      ('com.beispiel.indicator.SET', 'com.beispiel.sysui/.IndicatorReceiver'),
    ]);
    expect(LedIntent.tryParse(ledIntentSuggestion(r.first.$1))!.action, r.first.$1);
    expect(parseLedLs(demoLedLs).map((e) => e.$1), ['red', 'green', 'lcd-backlight']);
  });

  test('Einstellungen und Codeplug enthalten die LED-Werte', () {
    final s = AppSettings()
      ..ledTx = 'blue:fast'
      ..ledIntents = 'com.x.LED on={on}';
    final back = AppSettings()..applyCodeplug(Codeplug.fromSettingsJson(s.toJson()).settings);
    expect(back.ledTx, 'blue:fast');
    expect(back.ledIntents, 'com.x.LED on={on}');
    expect(back.ledSpec('ledTx'), 'blue:fast');
    for (final k in ['ledMode', 'ledOnlyPoc', 'ledTx', 'ledRx', 'ledIdle', 'ledConnect', 'ledOffline', 'ledIntents']) {
      expect(codeplugKeys, contains(k));
    }
  });

  test('Zuordnung von Hand: vertauschte LEDs, unbenannte LED, nie Display-Beleuchtung', () {
    expect(parseLedMap('red=g, green=r; led1=b, x=q, lcd-backlight=-'), {'red': 'g', 'green': 'r', 'led1': 'b', 'lcd-backlight': '-'});
    final p = LedProbe.fromJson({
      'sysfs': [
        {'name': 'red', 'path': '/l/red', 'max': 255, 'write': true},
        {'name': 'green', 'path': '/l/green', 'max': 255, 'write': true},
        {'name': 'led1', 'path': '/l/led1', 'max': 1, 'write': true},
        {'name': 'lcd-backlight', 'path': '/l/lcd', 'max': 255, 'write': true, 'value': 120},
      ],
    });
    // Empfang = Grün: ohne Zuordnung leuchtet „green“
    expect(sysfsLevels(p.nodes, LedSpec.parse('green:on')), {'/l/red': 0, '/l/green': 255});
    // vertauscht verdrahtet: „red“ ist in Wahrheit grün
    final m = p.mapped(parseLedMap('red=g, green=r, led1=b'));
    expect(sysfsLevels(m.nodes, LedSpec.parse('green:on')), {'/l/red': 255, '/l/green': 0, '/l/led1': 0});
    expect(sysfsLevels(m.nodes, LedSpec.parse('red:on')), {'/l/red': 0, '/l/green': 255, '/l/led1': 0});
    expect(m.usable.length, 3);
    expect(p.mapped({'green': '-'}).usable.map((n) => n.name), ['red']);
    // Display-Beleuchtung lässt sich nie zuordnen oder einzeln testen
    final lcd = p.nodes.last;
    expect(lcd.assignable, isFalse);
    expect(lcd.value, 120);
    expect(p.mapped({'lcd-backlight': 'g'}).usable.map((n) => n.name), isNot(contains('lcd-backlight')));
    expect(formatLedMap({'red': 'g', 'green': 'r'}), 'red=g, green=r');
  });

  test('1.69.0: Kernel-Trigger und Laden werden als Hinweis erklärt', () {
    final p = LedProbe.fromJson({
      'sysfs': [
        {'name': 'red', 'path': '/sys/class/leds/red', 'write': true, 'trigger': 'battery-charging', 'trigWrite': false},
        {'name': 'green', 'path': '/sys/class/leds/green', 'write': true, 'trigger': 'none', 'trigWrite': true},
        {'name': 'lcd-backlight', 'path': '/sys/class/leds/lcd-backlight', 'trigger': 'backlight'},
      ],
      'charging': true,
    });
    expect(p.charging, isTrue);
    expect(p.nodes.first.kernelDriven, isTrue);
    expect(p.nodes[1].kernelDriven, isFalse);
    // Zuordnung von Hand behält Trigger und Laden
    final m = p.mapped({'red': 'g'});
    expect(m.nodes.first.trigger, 'battery-charging');
    expect(m.charging, isTrue);
    final h = ledHints(p, const ['sysfs']);
    expect(h, hasLength(1)); // nur „red“ (Display-Beleuchtung zählt nicht), Laden stört sysfs nicht
    expect(h.first, contains('battery-charging'));
    expect(h.first, contains('Status-LED freigeben'));
    final n = ledHints(LedProbe.fromJson({'charging': true}), const ['notify']);
    expect(n.any((x) => x.contains('lädt')), isTrue);
    expect(n.any((x) => x.contains('dunklem Display')), isTrue);
    expect(ledHints(LedProbe.fromJson({'charging': false}), const ['sysfs']), isEmpty);
  });

  test('1.69.0: ELINK-Firmware schaltet die LED über PTT-Nachrichten', () {
    expect(ledFirmwareOf('ELINK', 'YM-258 ym_258'), 'elink');
    expect(ledFirmwareOf('alps', 'ym_258'), 'elink');
    expect(ledFirmwareOf('Hytera', 'PNC380'), '');
    final p = LedProbe.fromJson({
      'maker': 'ELINK', 'model': 'YM-258 ym_258',
      'sysfs': [{'name': 'red', 'path': '/sys/class/leds/red', 'write': true}],
    });
    expect(ledBackends('auto', p, hasIntents: false), ['firmware']); // nicht gegen die Firmware per sysfs anschreiben
    expect(ledBackends('sysfs', p, hasIntents: false), ['sysfs']);
    expect(ledHints(p, const ['firmware']).first, contains('ELINK'));
    expect(elinkTransition('', 'rx'), ['android.ptt.recv.start']);
    expect(elinkTransition('rx', 'tx'), ['android.ptt.recv.over', 'android.ptt.send.start']);
    expect(elinkTransition('tx', 'idle'), ['android.ptt.send.over', 'android.ptt.online']);
    expect(elinkTransition('idle', 'idle'), isEmpty);
    expect(elinkTransition('idle', 'offline'), ['android.ptt.offline']);
    expect(ledFirmwareKind('connecting', LedSpec.off), 'offline');
    expect(ledFirmwareKind('test', const LedSpec('green', 'on')), 'rx');
    expect(ledFirmwareKind('test', const LedSpec('red', 'blink')), 'tx');
  });
}
