import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/settings.dart';
import 'package:n8_client/core/settings_reset.dart';

void main() {
  test('Zurücksetzen setzt nur die genannten Einstellungen auf den Standard', () {
    final s = AppSettings();
    s.gwVox = true;
    s.gwVoxDb = -20;
    s.rxVolume = .3;
    s.txGainDb = 9;
    s.account.callsign = 'DO1ADN';
    s.account.password = 'geheim';
    s.resetKeys(resetSections['gwvox']!);
    expect(s.gwVox, isFalse);
    expect(s.gwVoxDb, -38);
    expect(s.rxVolume, .3); // anderer Block bleibt
    expect(s.account.callsign, 'DO1ADN');
    expect(s.account.password, 'geheim');
    s.resetKeys(resetPage('audio'));
    expect(s.rxVolume, 1.0);
    expect(s.txGainDb, 0);
  });

  test('Jeder Schlüssel zum Zurücksetzen existiert in den Einstellungen', () {
    final known = AppSettings().toJson().keys.toSet();
    for (final e in resetSections.entries) {
      for (final k in e.value) {
        expect(known, contains(k), reason: '${e.key}: $k');
      }
    }
    for (final p in ['mode', 'update', 'cache', 'background']) {
      for (final k in resetPage(p)) {
        expect(known, contains(k), reason: '$p: $k');
      }
    }
  });
}
