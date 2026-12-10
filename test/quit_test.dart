// 1.66.0: Beenden auf PoC-Geräten und Rufzeichen nur in Großbuchstaben.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:n8_client/core/app_controller.dart';
import 'package:n8_client/theme/n8_theme.dart';
import 'package:n8_client/ui/pages/mini_shell.dart';
import 'package:n8_client/ui/widgets/n8_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Rufzeichen: Großbuchstaben, keine Leerzeichen, Cursor bleibt richtig', () {
    const f = CallsignFormatter();
    expect(CallsignFormatter.normalize(' do1abc/p '), 'DO1ABC/P');
    final r = f.formatEditUpdate(
      TextEditingValue.empty,
      const TextEditingValue(text: 'do 1a', selection: TextSelection.collapsed(offset: 5)),
    );
    expect(r.text, 'DO1A');
    expect(r.selection.baseOffset, 4);
    // schon korrekt: unverändert (keine Störung der Tastatur-Komposition)
    const ok = TextEditingValue(text: 'DL1X', selection: TextSelection.collapsed(offset: 2));
    expect(f.formatEditUpdate(TextEditingValue.empty, ok), same(ok));
  });

  test('Android: quitApp schließt Fenster, Benachrichtigung hat „Beenden“', () {
    final kt = File('android/app/src/main/kotlin/de/dien8schicht/n8_client/MainActivity.kt').readAsStringSync();
    expect(kt, contains('"quitApp" ->'));
    expect(kt, contains('finishAndRemoveTask()'));
    final bg = File('lib/core/background.dart').readAsStringSync();
    expect(bg, contains('notificationButtons: _buttons'));
    expect(bg, contains('onNotificationButtonPressed'));
  });

  testWidgets('Mini-Menü: Beenden mit zweitem OK', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(160, 128);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppController()
      ..loadDemo()
      ..showQuit = true;
    final key = GlobalKey<MiniShellState>();
    await t.pumpWidget(N8Scope(look: app.look, child: MaterialApp(home: MiniShell(app, key: key, onFullView: (_) {}))));
    await t.pump(const Duration(milliseconds: 50));
    final st = key.currentState!;
    st.key('menu');
    await t.pump();
    final i = st.menuLabels().indexOf('Beenden');
    expect(i, greaterThan(0));
    expect(st.menuLabels()[i + 1], 'Schließen');
    st.sel = i;
    st.key('ok');
    await t.pump();
    expect(st.menu, 'main');
    expect(st.toast, 'Nochmal OK = Beenden');
    st.key('ok');
    await t.pump(const Duration(milliseconds: 100));
    expect(st.menu, isNull);
    expect(st.toast, 'Beende …');
    await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
    await t.pump(const Duration(seconds: 5));
    expect(app.quitting, isFalse); // Demo: nichts wirklich beenden
    expect(t.takeException(), isNull);
  });
}
