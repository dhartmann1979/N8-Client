// Mini-Ansicht 160×128 (ELINK YM-258): passt ohne Überlauf aufs Display und ist mit Tasten bedienbar.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:n8_client/core/app_controller.dart';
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
    await t.pumpWidget(N8Scope(
      look: app.look,
      child: MaterialApp(
        home: MiniShell(app, key: key, onFullView: (tab) => full = tab),
      ),
    ));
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
}
