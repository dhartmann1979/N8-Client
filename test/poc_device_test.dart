import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/poc_device.dart';

void main() {
  test('Hytera über Hersteller und Modell erkannt, mit Hytera-Profil', () {
    final d = detectPoc({'manufacturer': 'Hytera', 'brand': 'Hytera', 'model': 'PNC380'});
    expect(d.isPoc, isTrue);
    expect(d.hytera, isTrue);
    expect(d.label, 'Hytera PNC380');
    expect(d.keys(), contains(634));
    expect(d.profile!.down, contains('com.hytera.ptt.down'));
    expect(d.reasons.join(' '), contains('Modell PNC380'));
  });

  test('Hytera-Modell auch mit ODM-Hersteller (PDC550, P60)', () {
    expect(detectPoc({'manufacturer': 'alps', 'brand': 'alps', 'model': 'PDC550'}).hytera, isTrue);
    expect(detectPoc({'manufacturer': 'MeigLink', 'brand': 'MeigLink', 'model': 'P60'}).hytera, isTrue);
    expect(detectPoc({'manufacturer': 'x', 'model': 'MNC360'}).hytera, isTrue);
  });

  test('normale Handys sind keine PoC-Geräte', () {
    for (final m in [
      {'manufacturer': 'Google', 'brand': 'google', 'model': 'Pixel 8'},
      {'manufacturer': 'samsung', 'brand': 'samsung', 'model': 'SM-S918B'},
      {'manufacturer': 'Xiaomi', 'brand': 'Redmi', 'model': '23129RAA4G'},
      {'manufacturer': 'motorola', 'brand': 'motorola', 'model': 'moto g54 5G'},
    ]) {
      expect(detectPoc(m).isPoc, isFalse, reason: '$m');
    }
  });

  test('andere Hersteller, PTT-Taste, Eingabegerät und PoC-App', () {
    expect(detectPoc({'manufacturer': 'Inrico', 'model': 'T320'}).vendor, 'Inrico');
    expect(detectPoc({'manufacturer': 'Sonim', 'model': 'XP8800'}).profile!.down, contains('com.sonim.intent.action.PTT_KEY_DOWN'));
    expect(detectPoc({'manufacturer': 'Foo', 'model': 'Bar', 'pttKeys': [230]}).isPoc, isTrue);
    expect(detectPoc({'manufacturer': 'Foo', 'model': 'Bar', 'inputs': ['gpio-keys', 'mtk-ptt-key']}).isPoc, isTrue);
    final app = detectPoc({'manufacturer': 'Foo', 'model': 'Bar', 'apps': ['com.hytera.ocean']});
    expect(app.isPoc, isTrue);
    expect(app.hytera, isTrue);
    expect(detectPoc({'manufacturer': 'Foo', 'model': 'Bar', 'apps': ['com.whatsapp']}).isPoc, isFalse);
  });

  test('eigene Tastencodes kommen dazu, ohne Doppelte', () {
    final d = detectPoc({'manufacturer': 'Hytera', 'model': 'PNC550'});
    final k = d.keys([634, 999]);
    expect(k.where((e) => e == 634).length, 1);
    expect(k, contains(999));
    expect(PocDetection.none.keys([42]), contains(42));
  });

  test('Informationsgrad folgt der Displaygröße, Einstellung übersteuert', () {
    expect(infoLevel(240, 320, 'auto'), 0);
    expect(infoLevel(320, 240, 'auto'), 0);
    expect(infoLevel(320, 480, 'auto'), 1);
    expect(infoLevel(480, 320, 'auto'), 1);
    expect(infoLevel(360, 640, 'auto'), 2);
    expect(infoLevel(412, 892, 'auto'), 2);
    expect(infoLevel(240, 320, 'high'), 2);
    expect(infoLevel(412, 892, 'low'), 0);
    expect(infoLevel(412, 892, 'mid'), 1);
  });

  test('ELINK YM-258 wird als Mini-Gerät erkannt (auch ODM-Hersteller und Schreibweisen)', () {
    for (final m in [
      {'manufacturer': 'ELINK', 'brand': 'ELINK', 'model': 'YM-258'},
      {'manufacturer': 'alps', 'brand': 'alps', 'model': 'ym_258'},
      {'manufacturer': 'MTK', 'model': 'X', 'device': 'YM258'},
      {'manufacturer': 'MTK', 'model': 'X', 'product': 'ym_258_eea'},
    ]) {
      final d = detectPoc(m);
      expect(d.isPoc, isTrue, reason: '$m');
      expect(d.mini, isTrue, reason: '$m');
    }
    final e = detectPoc({'manufacturer': 'alps', 'model': 'YM-258'});
    expect(e.vendor, 'ELINK');
    expect(e.keys(), containsAll([228, 230]));
    expect(e.reasons.join(' '), contains('160×128'));
    // andere Modelle sind kein Mini-Gerät
    expect(detectPoc({'manufacturer': 'Hytera', 'model': 'PNC380'}).mini, isFalse);
    expect(detectPoc({'manufacturer': 'Foo', 'model': 'YM-2580X'}).mini, isFalse);
  });

  test('Mini-Ansicht nach Displaygröße und Einstellung', () {
    expect(isMiniScreen(160, 128), isTrue);
    expect(isMiniScreen(128, 160), isTrue);
    expect(isMiniScreen(213, 171), isTrue); // 160×128 bei niedriger Pixeldichte
    expect(isMiniScreen(240, 320), isFalse);
    expect(isMiniScreen(320, 240), isFalse);
    expect(useMiniView(412, 892, 'auto'), isFalse);
    expect(useMiniView(412, 892, 'auto', knownMini: true), isTrue);
    expect(useMiniView(160, 128, 'off'), isFalse);
    expect(useMiniView(1440, 900, 'on'), isTrue);
  });
}
