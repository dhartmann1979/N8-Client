import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/ptt/media_ptt.dart';

void main() {
  final t0 = DateTime(2026, 12, 17, 12);
  Duration ms(int v) => Duration(milliseconds: v);

  test('Headset-Taste (gedrückt+losgelassen sofort) schaltet Senden ein und wieder aus', () {
    final m = MediaPttLogic();
    expect(m.onKey(true, false, t0), MediaPttAction.start);
    expect(m.onKey(false, true, t0.add(ms(40))), MediaPttAction.none); // sofortiges Loslassen: weiter senden
    expect(m.onKey(true, true, t0.add(ms(5000))), MediaPttAction.stop);
    expect(m.onKey(false, false, t0.add(ms(5040))), MediaPttAction.none);
  });

  test('Echtes Halten: Senden endet beim Loslassen', () {
    final m = MediaPttLogic();
    expect(m.onKey(true, false, t0), MediaPttAction.start);
    expect(m.onKey(false, true, t0.add(ms(2500))), MediaPttAction.stop);
  });

  test('Kurz unter der Haltegrenze bleibt Umschalten', () {
    final m = MediaPttLogic();
    m.onKey(true, false, t0);
    expect(m.onKey(false, true, t0.add(MediaPttLogic.holdAfter - ms(1))), MediaPttAction.none);
  });

  test('Sendet schon (andere Quelle) → Druck beendet, Loslassen tut nichts', () {
    final m = MediaPttLogic();
    expect(m.onKey(true, true, t0), MediaPttAction.stop);
    expect(m.onKey(false, false, t0.add(ms(3000))), MediaPttAction.none);
  });

  test('Senden anderweitig beendet (z. B. Zeitlimit) → Loslassen startet nichts neu', () {
    final m = MediaPttLogic();
    m.onKey(true, false, t0);
    expect(m.onKey(false, false, t0.add(ms(3000))), MediaPttAction.none);
  });

  test('Namen der Medientasten', () {
    expect(mediaKeyName(79), 'Headset-Taste');
    expect(mediaKeyName(85), 'Play/Pause');
    expect(mediaKeyName(634), isNull);
    expect(mediaKeyCodes.contains(85), isTrue);
  });
}
