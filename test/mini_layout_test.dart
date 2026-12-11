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
    expect(l.options['meterScale'], 'db');
  });

  test('1.63.0: Pegel standardmäßig dB, alte Layouts (v1) werden umgestellt, v2 behält die Wahl', () {
    expect(MiniLayout.defaults().options['meterScale'], 'db');
    expect(MiniLayout.fromJson({'v': 1, 'options': {'meterScale': 's'}}).options['meterScale'], 'db');
    expect(MiniLayout.fromJson({'options': {'meterScale': 's'}}).options['meterScale'], 'db');
    expect(MiniLayout.fromJson({'v': 2, 'options': {'meterScale': 's'}}).options['meterScale'], 's');
    expect(MiniLayout.defaults().toJson()['v'], 2);
  });

  test('1.76.0: Display aus – Standard System, Stufen, ungültige Werte, Schoner-Warnung', () {
    expect(MiniLayout.defaults().options['screenOff'], 0);
    expect(MiniLayout.fromJson({'options': {'screenOff': 45}}).options['screenOff'], 0);
    expect(MiniLayout.fromJson({'options': {'screenOff': -1}}).options['screenOff'], -1);
    expect(miniScreenOffLabel(0), 'System');
    expect(miniScreenOffLabel(-1), 'nie');
    expect(miniScreenOffLabel(30), '30 s');
    expect(miniScreenOffLabel(1800), '30 min');
    expect(miniNextStep(miniScreenOffSteps, 1800), -1);
    expect(miniNextStep(miniScreenOffSteps, -1), 0);
    expect(miniSaverTooLate(120, 60), isTrue);
    expect(miniSaverTooLate(120, 120), isTrue);
    expect(miniSaverTooLate(30, 60), isFalse);
    expect(miniSaverTooLate(120, 0), isFalse);
    expect(miniSaverTooLate(120, -1), isFalse);
    expect(miniSaverTooLate(0, 15), isFalse);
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
    // QRV nur einmal (1.63.0: als Kästchen im Funkdisplay)
    expect(find.text('QRV'), findsOneWidget);
    // ausgeschaltet: weder Mobilfunk noch WLAN
    lay.options['cell'] = false;
    lay.options['wifi'] = false;
    await t.pumpWidget(MaterialApp(home: Center(child: MiniFunkPreview(layout: lay.toJson(), state: MiniDemoState.idle))));
    expect(find.text('4G'), findsNothing);
    expect(t.widgetList<CustomPaint>(find.byType(CustomPaint)).where((c) => c.painter is SignalPainter), isEmpty);
  });

  testWidgets('1.63.0: FRN/QRV als Kästchen im Funkdisplay, ruhig zwischen zZz/RX/TX; Symbole rechts am Akku ausgerichtet', (t) async {
    final lay = MiniLayout.defaults();
    Offset? frnPos;
    for (final st in MiniDemoState.values) {
      await t.pumpWidget(MaterialApp(home: Center(child: MiniFunkPreview(layout: lay.toJson(), state: st))));
      await t.pump();
      expect(t.takeException(), isNull);
      final frn = find.text('FRN');
      expect(frn, findsOneWidget);
      // nicht in der Statuszeile, sondern im Funkdisplay
      expect(find.descendant(of: find.byType(MiniStatusBar), matching: frn), findsNothing);
      expect(find.descendant(of: find.byType(MiniFunkBody), matching: frn), findsOneWidget);
      expect(find.descendant(of: find.byType(MiniFunkBody), matching: find.text('QRV')), findsOneWidget);
      final p = t.getTopLeft(frn);
      frnPos ??= p;
      expect(p, frnPos, reason: 'FRN-Kästchen springt im Zustand $st');
    }
    // WLAN, Mobilfunk und Akku gleich hoch und auf derselben Mitte
    final bar = find.byType(MiniStatusBar);
    final painters = find.descendant(
      of: bar,
      matching: find.byWidgetPredicate((w) => w is CustomPaint && w.painter is SignalPainter),
    );
    final akku = find.descendant(of: bar, matching: find.byWidgetPredicate((w) => w is Container && w.constraints?.maxWidth == 13));
    final rects = [for (final e in painters.evaluate()) t.getRect(find.byWidget(e.widget)), t.getRect(akku.first)];
    for (final r in rects) {
      expect(r.height, closeTo(rects.last.height, .01));
      expect(r.center.dy, closeTo(rects.last.center.dy, .01));
    }
  });

  testWidgets('1.67.0: Standort und Bluetooth nur bei Benutzung, vor WLAN, abschaltbar', (t) async {
    final lay = MiniLayout.defaults();
    Future<List<GlyphPainter>> glyphs(MiniFunkData d) async {
      await t.pumpWidget(MaterialApp(home: Center(child: SizedBox(width: 160, child: MiniStatusBar(d, layout: lay)))));
      return [for (final c in t.widgetList<CustomPaint>(find.byType(CustomPaint))) if (c.painter is GlyphPainter) c.painter! as GlyphPainter];
    }
    final base = MiniFunkData.demo(MiniDemoState.idle);
    MiniFunkData with_(bool bt, int gps) => MiniFunkData(
      hdrState: base.hdrState, battery: base.battery, now: base.now, cell: base.cell, cellGen: base.cellGen, wifi: base.wifi,
      bt: bt, gps: gps, speaker: base.speaker, chLabel: base.chLabel,
    );
    expect(await glyphs(with_(false, 0)), isEmpty);
    final g = await glyphs(with_(true, 1));
    expect(g.map((p) => p.kind), ['gps', 'bt']);
    expect(g.first.fix, isFalse);
    expect((await glyphs(with_(false, 2))).single.fix, isTrue);
    lay.options['bt'] = false;
    lay.options['gps'] = false;
    expect(await glyphs(with_(true, 2)), isEmpty);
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
