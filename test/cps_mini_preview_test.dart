import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:n8_client/ui/pages/cps_all_settings.dart';

void main() {
  testWidgets('Mini-Vorschau 160×128 ohne Überlauf – alle Seiten und Zustände', (t) async {
    final m = miniDefaults();
    final pages = (m['pages'] as List).cast<Map<String, dynamic>>();
    final opts = (m['options'] as Map).cast<String, dynamic>();
    for (final p in pages) {
      for (final st in ['idle', 'rx', 'tx']) {
        await t.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: SizedBox(width: 160, height: 128, child: MiniPreview(page: p, options: opts, state: st))),
        ));
        expect(t.takeException(), isNull, reason: '${p['id']} $st');
      }
    }
    // nur Sprecher, ohne Statusteile, dB-Skala
    await t.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox(
          width: 160,
          height: 128,
          child: MiniPreview(page: const {'id': 'funk', 'widgets': ['speaker', 'meter']}, options: const {'clock': false, 'meterScale': 'db'}),
        ),
      ),
    ));
    expect(t.takeException(), isNull);
  });

  test('Aufbau normalisieren: fehlende Seiten ergänzt, unbekannte IDs bleiben', () {
    final n = miniNormalize({
      'pages': [
        {'id': 'funk', 'widgets': ['speaker', 'neuesDing']},
      ],
      'options': {'clock': false},
    });
    final pages = (n['pages'] as List).cast<Map>();
    expect(pages.length, 5);
    expect(pages.first['widgets'], ['speaker', 'neuesDing']);
    expect((n['options'] as Map)['clock'], false);
    expect((n['options'] as Map)['battery'], true);
  });
}
