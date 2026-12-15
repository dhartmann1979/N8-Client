// Funkgerät-Anzeige: Display und Pegel nebeneinander (IntrinsicHeight) ohne Layout-Fehler.
// 1.78.0: Kopfzeilen von Display und Pegel nutzten dort einen LayoutBuilder, der keine Eigenmaße liefern kann – im
// Debug-Build kamen bei jedem Bild Dutzende Fehler („LayoutBuilder does not support returning intrinsic dimensions“).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:n8_client/core/app_controller.dart';
import 'package:n8_client/theme/n8_theme.dart';
import 'package:n8_client/ui/widgets/radio_panel.dart';

void main() {
  for (final w in [640.0, 760.0, 900.0, 1200.0]) {
    testWidgets('Display neben Pegel bei ${w.toInt()} px Breite ohne Fehler', (t) async {
      t.view.physicalSize = Size(w + 40, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final app = AppController()..loadDemo();
      await t.pumpWidget(N8Scope(
        look: app.look,
        child: MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(width: w, child: RadioPanel(app)),
            ),
          ),
        ),
      ));
      await t.pump(const Duration(milliseconds: 50));
      final ex = t.takeException();
      if (ex != null) debugPrint('$ex');
      expect(ex, isNull);
      expect(find.text('PEGEL LIVE'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }
}
