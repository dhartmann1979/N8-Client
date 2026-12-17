// Mini-Ansicht 160×128 (ELINK YM-258): passt ohne Überlauf aufs Display und ist mit Tasten bedienbar.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:n8_client/core/app_controller.dart';
import 'package:n8_client/core/mini_layout.dart';
import 'package:n8_client/core/settings.dart' show PttMode;
import 'package:n8_client/core/updater.dart';
import 'package:n8_client/ptt/ble_ptt.dart' show BleFound;
import 'package:n8_client/ui/widgets/mini_funk.dart';
import 'package:n8_client/theme/n8_theme.dart';
import 'package:n8_client/ui/pages/mini_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<(AppController, GlobalKey<MiniShellState>)> pump(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppController()..loadDemo();
    final key = GlobalKey<MiniShellState>();
    var full = '';
    await t.pumpWidget(
      N8Scope(
        look: app.look,
        child: MaterialApp(
          home: MiniShell(app, key: key, onFullView: (tab) => full = tab),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 50));
    expect(full, '');
    return (app, key);
  }

  testWidgets('160×128: alle Seiten und das Menü ohne Überlauf', (t) async {
    final (_, key) = await pump(t, const Size(160, 128));
    expect(find.text('RX'), findsOneWidget); // Statusleiste: Empfang läuft (Vorführung)
    for (var i = 0; i < miniPages.length; i++) {
      key.currentState!.key('right');
      await t.pump();
      expect(t.takeException(), isNull);
    }
    expect(key.currentState!.page, 0);
    key.currentState!.key('ok'); // Funk-Seite: OK öffnet das Menü
    await t.pump();
    expect(key.currentState!.menu, 'main');
    expect(find.text('Kanal wechseln'), findsOneWidget);
    for (var i = 0; i < 12; i++) {
      key.currentState!.key('down');
      await t.pump();
    }
    expect(t.takeException(), isNull);
    key.currentState!.key('back');
    await t.pump();
    expect(key.currentState!.menu, isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Raum mit Tasten wechseln, Pfeiltasten der Tastatur gehen auch', (t) async {
    final (app, key) = await pump(t, const Size(160, 128));
    await t.sendKeyEvent(LogicalKeyboardKey.digit3); // Seite Räume
    await t.pump();
    expect(key.currentState!.page, 2);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    final want = app.rooms[key.currentState!.sel];
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(app.currentRoom, want);
    expect(key.currentState!.page, 0);
    await t.pump(const Duration(seconds: 2)); // Raumwechsel im Vorführmodus
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('128×160 hochkant und 213×171 ohne Überlauf', (t) async {
    for (final s in const [Size(128, 160), Size(213, 171)]) {
      final (_, key) = await pump(t, s);
      for (var i = 0; i < miniPages.length; i++) {
        key.currentState!.key('right');
        await t.pump();
        expect(t.takeException(), isNull, reason: '$s Seite $i');
      }
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('FRN-Konto ohne Touch eintragen: Feld wählen, tippen, OK', (t) async {
    SharedPreferences.setMockInitialValues({});
    final (app, key) = await pump(t, const Size(160, 128));
    final st = key.currentState!;
    st.key('menu');
    await t.pump();
    // Verbinden/Trennen, Raum, Betriebsart, Lautstärke, Apps, Startbildschirm, FRN-Konto → 6× nach unten
    for (var i = 0; i < 6; i++) {
      st.key('down');
      await t.pump();
    }
    expect(find.text('FRN-Konto'), findsOneWidget);
    st.key('ok');
    await t.pump();
    expect(st.menu, 'konto');
    st.key('ok'); // Rufzeichen bearbeiten
    await t.pump();
    expect(st.edit, 'callsign');
    expect(t.takeException(), isNull);
    await t.enterText(find.byType(TextField), 'dl1abc');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    expect(st.edit, isNull);
    expect(app.settings.account.callsign, 'DL1ABC');
    expect(st.sel, 1); // weiter zum Namen
    await t.pump(const Duration(seconds: 1));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Kanal wie am Funkgerät: ▲ wählt vor, OK übernimmt, Zurück verwirft', (t) async {
    final (app, key) = await pump(t, const Size(160, 128));
    final st = key.currentState!;
    final start = app.currentRoom;
    st.key('down');
    await t.pump();
    expect(st.chPreview, isNotNull);
    expect(find.text('Kanal wechseln?'), findsOneWidget);
    st.key('back');
    await t.pump();
    expect(st.chPreview, isNull);
    expect(app.currentRoom, start);
    st.key('down');
    await t.pump();
    final want = app.rooms[st.chPreview!];
    st.key('ok');
    await t.pump(const Duration(seconds: 2));
    expect(app.currentRoom, want);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('WLAN (1.43.0): Menü zeigt Zustand und Netze, offenes Netz wählen, Kennwort-Netz verweist auf den PC', (t) async {
    final (app, key) = await pump(t, const Size(160, 128));
    final calls = <String>[];
    app.wifi.call = (m, a) async {
      calls.add('$m ${a['ssid'] ?? ''}'.trim());
      return switch (m) {
        'wifiState' => {
          'enabled': true,
          'ssid': 'Shack',
          'ip': '192.168.1.9',
          'freq': 2437,
          'saved': ['Shack'],
        },
        'wifiScan' => {
          'nets': [
            {'ssid': 'Shack', 'freq': 2437, 'rssi': -50, 'level': 4, 'saved': true},
            {'ssid': 'Nachbar', 'freq': 2412, 'rssi': -60, 'level': 3, 'security': 'wpa'},
            {'ssid': 'Gast', 'freq': 2462, 'rssi': -70, 'level': 2, 'security': 'open'},
            {'ssid': 'Nur5G', 'freq': 5180, 'rssi': -40, 'level': 4, 'security': 'wpa'},
          ],
        },
        'wifiConnect' => {'ok': true, 'way': 'config'},
        _ => null,
      };
    };
    final st = key.currentState!;
    st.key('menu');
    await t.pump();
    for (var i = 0; i < 10; i++) {
      st.key(
        'up',
      ); // Eintrag „WLAN“ steht unten im Menü, vor Berechtigungen, APRS, System, Vollbild, Schoner, Sperre, Volle Ansicht und Schließen
      await t.pump();
    }
    expect(find.text('WLAN'), findsOneWidget);
    st.openWifi();
    await t.pump();
    expect(st.menu, 'wlan');
    await t.pump(const Duration(milliseconds: 50));
    expect(t.takeException(), isNull);
    // 2,4-GHz-Netze zuerst, gespeicherte vor fremden; 5 GHz zuletzt
    expect(st.wifiNets.map((e) => e.ssid), ['Shack', 'Nachbar', 'Gast', 'Nur5G']);
    expect(find.text('Shack'), findsWidgets);
    // Kennwort-Netz: kein Verbindungsversuch
    st.sel = 4;
    st.key('ok');
    await t.pump();
    expect(calls.where((c) => c.startsWith('wifiConnect')), isEmpty);
    // offenes Netz: verbinden ohne Kennwort
    st.sel = 5;
    st.key('ok');
    await t.pump(const Duration(milliseconds: 50));
    expect(calls, contains('wifiConnect Gast'));
    // Zurück führt ins Hauptmenü
    st.key('back');
    await t.pump();
    expect(st.menu, 'main');
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(seconds: 1)); // Warten auf die Verbindung (bis 25 s) läuft ab
    }
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('1.49.0: Berechtigungen und System & Update im Mini-Menü, Update-Hinweis auf der Funk-Seite', (t) async {
    for (final size in const [Size(160, 128), Size(128, 160)]) {
      final (app, key) = await pump(t, size);
      final st = key.currentState!;
      app.talker = null; // Ruhe: Hinweise stehen nur in Ruhe
      app.latest = const ReleaseInfo('99.0.0', 'v99.0.0', '', '', {});
      st.key('right');
      st.key('left');
      await t.pump();
      expect(find.textContaining('Update 99.0.0'), findsOneWidget);
      expect(t.takeException(), isNull);
      st.key('menu');
      await t.pump();
      st.openPerm();
      await t.pump();
      expect(st.menu, 'perm');
      expect(find.text('Mikrofon'), findsOneWidget);
      expect(find.text('Alles beheben'), findsOneWidget);
      for (var i = 0; i < 14; i++) {
        st.key('down');
        await t.pump();
      }
      expect(t.takeException(), isNull);
      st.key('back');
      await t.pump();
      expect(st.menu, 'main');
      st.openSystem();
      await t.pump();
      expect(st.menu, 'system');
      expect(find.text('Update laden 99.0.0'), findsOneWidget);
      expect(find.text('v99.0.0'), findsOneWidget);
      for (var i = 0; i < 14; i++) {
        st.key('down');
        await t.pump();
      }
      expect(t.takeException(), isNull);
      st.key('left');
      await t.pump();
      expect(st.menu, 'main');
      // 1.62.0: APRS-Positionsmeldung im Mini-Menü
      expect(st.menuLabels().any((e) => e.startsWith('APRS')), isTrue);
      st.openAprs();
      await t.pump();
      expect(st.menu, 'aprs');
      expect(find.text('APRS melden'), findsOneWidget);
      expect(app.settings.aprsOn, isFalse);
      st.key('ok');
      await t.pump();
      expect(app.settings.aprsOn, isTrue);
      st.key('down');
      st.key('down');
      st.key('ok');
      await t.pump();
      expect(app.settings.aprsAmbiguity, 1);
      for (var i = 0; i < 12; i++) {
        st.key('down');
        await t.pump();
      }
      expect(t.takeException(), isNull);
      st.key('left');
      await t.pump();
      expect(st.menu, 'main');
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('1.49.1: Bildschirmschoner nach Wartezeit, Taste weckt ohne Wirkung, Stil im Menü', (t) async {
    for (final size in const [Size(160, 128), Size(240, 320)]) {
      final (app, key) = await pump(t, size);
      final st = key.currentState!;
      app.talker = null;
      app.settings.miniLayout.options['saver'] = 30;
      for (var i = 0; i < 32; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      expect(st.saver, isTrue);
      expect(find.byType(MiniSaver), findsOneWidget);
      expect(t.takeException(), isNull);
      st.key('ok'); // weckt nur – öffnet kein Menü
      await t.pump();
      expect(st.saver, isFalse);
      expect(st.menu, isNull);
      for (final style in miniSaverStyles.keys) {
        app.settings.miniLayout.options['saverStyle'] = style;
        st.saver = true;
        st.key('none');
        st.saver = true;
        await t.pump();
        expect(t.takeException(), isNull, reason: '$size $style');
      }
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('1.50.0: Sperrbildschirm – sperrt mit dem Schoner, OK lang bzw. PIN entsperrt', (t) async {
    for (final size in const [Size(160, 128), Size(240, 320)]) {
      final (app, key) = await pump(t, size);
      final st = key.currentState!;
      app.talker = null;
      final o = app.settings.miniLayout.options;
      o['saver'] = 30;
      o['lock'] = 'key';
      for (var i = 0; i < 32; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      expect(st.saver, isTrue);
      expect(st.locked, isTrue);
      st.key('ok'); // weckt: Sperrbildschirm statt Funk-Seite
      await t.pump();
      expect(st.saver, isFalse);
      expect(find.byType(MiniLock), findsOneWidget);
      expect(t.takeException(), isNull);
      st.key('menu'); // gesperrt: kein Menü
      await t.pump();
      expect(st.menu, isNull);
      expect(st.locked, isTrue);
      // OK halten (Wiederholungen über 1,2 s)
      st.key('ok');
      for (var i = 0; i < 14; i++) {
        await t.pump(const Duration(milliseconds: 100));
        st.key('ok', repeat: i + 1);
      }
      expect(st.locked, isFalse);
      await t.pump();
      expect(find.byType(MiniLock), findsNothing);

      // PIN: Display aus sperrt, falsche PIN bleibt gesperrt, richtige entsperrt
      o['lock'] = 'pin';
      o['lockPin'] = '2709';
      app.onScreen!(false);
      await t.pump();
      expect(st.locked, isTrue);
      st.key('ok'); // weckt
      st.key('ok'); // öffnet die PIN-Eingabe
      await t.pump();
      expect(st.pinDigits, isNotNull);
      expect(t.takeException(), isNull);
      for (final k in ['d1', 'd2', 'd3', 'd4']) {
        st.key(k);
      }
      await t.pump();
      expect(st.locked, isTrue);
      expect(st.lockHint, 'Falsche PIN');
      // Drehknopf/▲▼: 2 · 7 · 0 · 9 (nativer Weg über app.onLockedKey)
      void enc(int n) {
        for (var i = 0; i < n.abs(); i++) {
          expect(app.onLockedKey!('enc', n > 0 ? 'enc:-1' : 'enc:+1', 0), isTrue);
        }
      }

      enc(2);
      st.key('ok');
      enc(7);
      st.key('ok');
      st.key('ok');
      enc(-1);
      st.key('ok');
      await t.pump();
      expect(st.locked, isFalse);
      expect(app.onLockedKey!('enc', 'enc:+1', 0), isFalse); // entsperrt: Drehknopf wieder normal
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('1.50.0: PIN im Mini-Menü festlegen schaltet die Sperre auf PIN', (t) async {
    final (app, key) = await pump(t, const Size(160, 128));
    final st = key.currentState!;
    final o = app.settings.miniLayout.options;
    o['lock'] = 'key';
    st.key('menu');
    await t.pump();
    expect(st.menuLabels(), contains('Sperre: OK lang'));
    st.sel = st.menuLabels().indexOf('Sperre: OK lang');
    st.key('ok'); // nächste Art „PIN“ → erst PIN festlegen
    await t.pump();
    expect(st.pinSet, isNotNull);
    expect(find.byType(MiniLock), findsOneWidget);
    for (final k in ['d5', 'd5', 'd0', 'd1']) {
      st.key(k);
    }
    await t.pump();
    expect(st.pinSet, isNull);
    expect(o['lock'], 'pin');
    expect(o['lockPin'], '5501');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('1.82.0: Bluetooth-PTT im Mini-Menü – suchen, Knopf anlernen, Verhalten (Hytera P50)', (t) async {
    final (app, key) = await pump(t, const Size(160, 128));
    final st = key.currentState!;
    st.key('menu');
    await t.pump();
    final i = st.menuLabels().indexWhere((e) => e.startsWith('BT-PTT'));
    expect(i, greaterThanOrEqualTo(0));
    st.sel = i;
    st.key('ok');
    await t.pump();
    expect(st.menu, 'btptt');
    expect(find.text('Benutzen'), findsOneWidget);
    st.btFound = const [BleFound('AA:01', 'PTT-Z', -58, paired: true), BleFound('AA:02', 'BT-PTT', -71)];
    st.setState(() {});
    await t.pump();
    expect(find.text('PTT-Z'), findsOneWidget);
    expect(app.settings.blePttMode, PttMode.hold);
    st.sel = 3; // Verhalten
    st.key('ok');
    await t.pump();
    expect(app.settings.blePttMode, PttMode.toggle);
    st.sel = 6; // erster gefundener Knopf → anlernen
    st.key('ok');
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(st.btLearning, '');
    for (var n = 0; n < 10; n++) {
      st.key('down');
      await t.pump();
    }
    expect(t.takeException(), isNull);
    st.key('back');
    await t.pump();
    expect(st.menu, 'main');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('1.71.0: Display-Menü – Helligkeit, Schoner-Helligkeit, Tastenlicht, Hinweis-LED', (t) async {
    final (app, key) = await pump(t, const Size(160, 128));
    final st = key.currentState!;
    final o = app.settings.miniLayout.options;
    st.key('menu');
    await t.pump();
    final labels = st.menuLabels();
    expect(labels, contains('Display'));
    expect(labels.any((e) => e.startsWith('Schoner') || e.startsWith('Vollbild')), isFalse); // jetzt unter Display
    st.sel = labels.indexOf('Display');
    st.key('ok');
    await t.pump();
    expect(st.menu, 'display');
    Future<void> pick(int row) async {
      st.sel = row;
      st.key('ok');
      await t.pump();
    }

    await pick(0); // Helligkeit: System → 10 %
    expect(o['bright'], 10);
    await pick(1); // 1.76.0: Display aus System → 15 s
    expect(o['screenOff'], 15);
    await pick(1); // 15 → 30 s
    expect(o['screenOff'], 30);
    await pick(5); // Schoner-Helligkeit 10 → 20 % (Schoner 2 min ≥ Display aus 30 s → Warnzeile 3 davor)
    expect(st.displayLabels(), contains('Hinweis'));
    expect(o['saverBright'], 20);
    for (var i = 0; i < 7; i++) {
      await pick(1); // 30 s → … → nie → System
    }
    expect(o['screenOff'], 0);
    expect(st.displayLabels(), isNot(contains('Hinweis')));
    expect(o['keyLight'], isTrue);
    await pick(7); // Licht-Art Glimmen → Pulsieren (Zeile 6 = Tastenlicht, 5 = Vollbild)
    expect(o['keyStyle'], 'pulse');
    await pick(8); // Nachleuchten 5 → 10 s
    expect(o['keyAfter'], 10);
    await pick(6); // Tastenlicht aus
    expect(o['keyLight'], isFalse);
    await pick(7); // jetzt Hinweis-LED (Licht-Art/Nachleuchten ausgeblendet)
    expect(o['ledNotify'], isFalse);
    // 1.75.0: LED-Tests je Zustand
    final dl = st.displayLabels();
    for (final l in ['Test: Senden', 'Test: Empfang', 'Test: Hinweis', 'Test: Tastenlicht']) {
      expect(dl, contains(l));
      await pick(dl.indexOf(l));
    }
    expect(app.led.testing, isNotNull);
    await t.pump(const Duration(seconds: 5));
    st.key('back');
    await t.pump();
    expect(st.menu, 'main');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
