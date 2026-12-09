// Anordnung der Mini-Ansicht (1.46.0): Format, Fehlertoleranz, S-Meter-Umrechnung, CPS-Vorschau und Seitenreihenfolge.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:n8_client/core/app_controller.dart';
import 'package:n8_client/core/mini_layout.dart';
import 'package:n8_client/core/settings.dart';
import 'package:n8_client/theme/n8_theme.dart';
import 'package:n8_client/ui/pages/mini_shell.dart';
import 'package:n8_client/ui/widgets/mini_funk.dart';

void main() {
  test('Standard und JSON hin und zurück', () {
    final d = MiniLayout.defaults();
    expect(d.visible.map((p) => p.id), ['funk', 'heard', 'channels', 'stations', 'info']);
    expect(d.funk, miniFunkDefault);
    final r = MiniLayout.fromJson(d.toJson());
    expect(r.toJson(), d.toJson());
    expect(MiniLayout.fromJson(null).toJson(), d.toJson());
  });

  test('Unbekanntes wird ignoriert, Funk bleibt vorn und an, fehlende Seiten kommen aus dazu', () {
    final l = MiniLayout.fromJson({
      'pages': [
        {'id': 'info', 'on': true},
        {'id': 'gibtsnicht'},
        {
          'id': 'funk',
          'on': false,
          'widgets': ['meter', 'quatsch', 'speaker', 'meter', 'info'],
        },
        {'id': 'info', 'on': false}, // doppelt
      ],
      'options': {'clock': false, 'meterScale': 'xyz', 'battery': 'ja'},
    });
    expect(l.pages.first.id, 'funk');
    expect(l.pages.first.on, isTrue);
    expect(l.funk, ['meter', 'speaker']);
    expect(l.visible.map((p) => p.id), ['funk', 'info']);
    expect(l.pages.length, 5);
    expect(l.opt('clock'), isFalse);
    expect(l.opt('battery'), isTrue); // falscher Typ → Standard
    expect(l.options['meterScale'], 's');
  });

  test('S-Meter aus dBFS: S1 = −66, 6 dB je Stufe, S9 = −18, darüber +dB', () {
    expect(sLabel(-90), 'S0');
    expect(sLabel(-66), 'S1');
    expect(sLabel(-42), 'S5');
    expect(sLabel(-18), 'S9');
    expect(sLabel(-8), 'S9+10');
    expect(sLabel(0), 'S9+18');
    expect(sUnits(-30), closeTo(7, .01));
    expect(micZone(-30), MicZone.low);
    expect(micZone(-12), MicZone.good);
    expect(micZone(-6), MicZone.loud);
    expect(micZone(-1), MicZone.clip);
  });

  test('Einstellung miniLayout steht im Codeplug-Format und lässt sich zurücksetzen', () {
    final s = AppSettings();
    s.miniLayout.pages[4].on = false;
    s.miniLayout.options['clock'] = false;
    final j = s.toJson();
    expect((j['miniLayout'] as Map)['options']['clock'], isFalse);
    s.resetKeys(['miniLayout']);
    expect(s.miniLayout.toJson(), MiniLayout.defaults().toJson());
  });

  testWidgets('CPS-Vorschau 160×128: Bereit, Empfang, Senden und alle Module ohne Überlauf', (t) async {
    final all = MiniLayout.defaults()..pages.first.widgets = miniWidgets.keys.where((w) => miniWidgets[w]!.$3.contains('funk')).toList();
    for (final lay in [MiniLayout.defaults(), all]) {
      for (final s in MiniDemoState.values) {
        await t.pumpWidget(
          MaterialApp(
            home: Center(
              child: MiniFunkPreview(layout: lay.toJson(), state: s),
            ),
          ),
        );
        await t.pump();
        expect(t.takeException(), isNull, reason: '$s');
      }
    }
    expect(find.text('SPRICHT'), findsOneWidget);
    expect(find.text('TX'), findsOneWidget);
  });

  testWidgets('Statuszeile 1.59.0: rechts WLAN, Mobilfunk, Akku, Uhr; keine QRV-/VOL-Kästchen mehr', (t) async {
    final lay = MiniLayout.defaults();
    await t.pumpWidget(MaterialApp(home: Center(child: MiniFunkPreview(layout: lay.toJson(), state: MiniDemoState.idle))));
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.textContaining('VOL'), findsNothing);
    final clock = t.getTopLeft(find.text('14:05')).dx;
    final akku = t.getTopLeft(find.text('78%')).dx;
    final gen = t.getTopLeft(find.text('4G')).dx;
    final painters = t.widgetList<CustomPaint>(find.byType(CustomPaint)).where((c) => c.painter is SignalPainter).toList();
    expect(painters.map((c) => (c.painter! as SignalPainter).isWifi), [true, false]);
    final wifiX = t.getTopLeft(find.byWidget(painters.first)).dx;
    expect(wifiX < gen && gen < akku && akku < clock, isTrue);
    // QRV nur noch einmal (Statuszeile), nicht mehr als Kästchen
    expect(find.text('QRV'), findsOneWidget);
    // ausgeschaltet: weder Mobilfunk noch WLAN
    lay.options['cell'] = false;
    lay.options['wifi'] = false;
    await t.pumpWidget(MaterialApp(home: Center(child: MiniFunkPreview(layout: lay.toJson(), state: MiniDemoState.idle))));
    expect(find.text('4G'), findsNothing);
    expect(t.widgetList<CustomPaint>(find.byType(CustomPaint)).where((c) => c.painter is SignalPainter), isEmpty);
  });

  testWidgets('Seiten in der Reihenfolge aus der CPS, ausgeblendete werden übersprungen', (t) async {
    t.view.physicalSize = const Size(160, 128);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppController()..loadDemo();
    app.settings.miniLayout = MiniLayout.fromJson({
      'pages': [
        {'id': 'funk'},
        {'id': 'info'},
        {'id': 'channels'},
        {'id': 'heard', 'on': false},
        {'id': 'stations', 'on': false},
      ],
    });
    final key = GlobalKey<MiniShellState>();
    await t.pumpWidget(
      N8Scope(
        look: app.look,
        child: MaterialApp(
          home: MiniShell(app, key: key, onFullView: (_) {}),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 50));
    final seen = <int>[];
    for (var i = 0; i < 3; i++) {
      key.currentState!.key('right');
      await t.pump();
      seen.add(key.currentState!.page);
    }
    expect(seen, [4, 2, 0]);
    key.currentState!.key('d2');
    await t.pump();
    expect(key.currentState!.page, 4);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });
}
