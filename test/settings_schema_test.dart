import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/codeplug.dart';
import 'package:n8_client/core/settings.dart';
import 'package:n8_client/core/settings_schema.dart';

void main() {
  test('Jede Einstellung der CPS-Seiten gibt es im Client', () {
    final j = AppSettings().toJson();
    for (final k in schemaKeys) {
      expect(j.containsKey(k), isTrue, reason: k);
    }
    expect(schemaKeys.toSet().length, schemaKeys.length, reason: 'doppelte Schlüssel');
  });

  test('Codeplug trägt alle Einstellungen und übernimmt sie', () {
    final src = AppSettings()
      ..uiScale = 1.2
      ..preset = 'ember'
      ..vox = true
      ..cacheDays = 30
      ..opMode = 'gateway';
    final cp = Codeplug.decode(Codeplug.fromSettingsJson(src.toJson()).encode());
    for (final k in schemaKeys) {
      expect(cp.settings.containsKey(k), isTrue, reason: k);
    }
    final dst = AppSettings()..applyCodeplug(cp.settings);
    expect(dst.uiScale, 1.2);
    expect(dst.preset, 'ember');
    expect(dst.vox, isTrue);
    expect(dst.cacheDays, 30);
    expect(dst.opMode, 'gateway');
    final diff = cp.diff(Codeplug.fromSettingsJson(AppSettings().toJson()));
    expect(diff.keys, containsAll(['Darstellung', 'PTT & Senden', 'System', 'Betriebsart']));
  });

  test('Werte passend zur Art', () {
    expect(coerce(schemaField('uiScale')!, 1), 1.0);
    expect(coerce(schemaField('uiScale')!, 9), 1.4);
    expect(coerce(schemaField('cacheDays')!, 12.6), 13);
    expect(coerce(schemaField('vox')!, null), false);
    for (final g in settingsSchema) {
      for (final s in g.sections) {
        for (final f in s.fields) {
          if (f.kind == SKind.choice) expect(f.options, isNotEmpty, reason: f.key);
        }
      }
    }
  });
}
