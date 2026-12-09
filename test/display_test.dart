import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/cps_client.dart';
import 'package:n8_client/core/display_info.dart';
import 'package:n8_client/core/poc_device.dart';

DisplayInfo px(int w, int h, int dpi, {double? density}) =>
    DisplayInfo(widthPx: w, heightPx: h, densityDpi: dpi, density: density ?? dpi / 160, xdpi: dpi.toDouble(), ydpi: dpi.toDouble());

void main() {
  test('Displayklasse nach echten Pixeln', () {
    expect(px(160, 128, 120).screenClass, ScreenClass.mini); // ELINK YM-258
    expect(px(128, 160, 120).screenClass, ScreenClass.mini);
    expect(px(240, 320, 160).screenClass, ScreenClass.poc);
    expect(px(320, 480, 160).screenClass, ScreenClass.poc);
    expect(px(480, 854, 320).screenClass, ScreenClass.poc); // kleines PoC mit hoher Dichte (≈3″)
    expect(px(1080, 2400, 420).screenClass, ScreenClass.phone);
    expect(px(1200, 1920, 240).screenClass, ScreenClass.tablet);
    expect(DisplayInfo.fromMap({'widthPx': 160, 'heightPx': 128, 'density': .75, 'densityDpi': 120}).valid, isTrue);
    expect(DisplayInfo.fromMap(const {}).valid, isFalse);
  });

  test('Diagonale: unplausible dpi → aus der Dichte', () {
    final d = DisplayInfo(widthPx: 160, heightPx: 128, density: .75, densityDpi: 120, xdpi: 0, ydpi: 9999);
    expect(d.diagonalIn, closeTo(1.71, .05));
    expect(px(160, 128, 120).label, '160 × 128 px · 120 dpi · 1,7″');
  });

  test('Mini-Ansicht folgt den Pixeln, nicht der gemeldeten Dichte', () {
    // 160×128 mit Dichte 0,75 → 213×171 Punkte: früher knapp Mini, mit falscher Dichte 0,5 → 320×256 = keine Mini
    final ym = DisplayInfo(widthPx: 160, heightPx: 128, density: .5, densityDpi: 80);
    expect(useMiniView(320, 256, 'auto'), isFalse);
    expect(useMiniView(320, 256, 'auto', display: ym), isTrue);
    // 240×320 mit Dichte 1,5 → 160×213 Punkte: früher fälschlich Mini, jetzt PoC-Ansicht
    final poc = px(240, 320, 240);
    expect(useMiniView(160, 213, 'auto'), isTrue);
    expect(useMiniView(160, 213, 'auto', display: poc), isFalse);
    expect(isTinyScreen(160, 213, display: poc), isTrue);
    // als Mini-Gerät erkanntes Modell, aber großes Display → keine Mini-Ansicht
    expect(useMiniView(411, 891, 'auto', knownMini: true, display: px(1080, 2340, 420)), isFalse);
    expect(useMiniView(411, 891, 'on', display: px(1080, 2340, 420)), isTrue);
    expect(useMiniView(160, 128, 'off', display: ym), isFalse);
    // kleines PoC mit hoher Pixeldichte → trotzdem PoC-Layout
    expect(isTinyScreen(400, 711, display: px(480, 854, 320, density: 1.2)), isTrue);
    expect(isTinyScreen(411, 891, display: px(1080, 2340, 420)), isFalse);
  });

  test('Informationsgrad nach echten Pixeln bei PoC-Displays', () {
    final poc = px(240, 320, 240); // 160×213 Punkte
    expect(infoLevel(160, 213, 'auto', display: poc), 0);
    final mid = px(320, 480, 120); // Dichte 0,75 → 427×640 Punkte → ohne Pixel „ausführlich“
    expect(infoLevel(427, 640, 'auto'), 2);
    expect(infoLevel(427, 640, 'auto', display: mid), 1);
    expect(infoLevel(427, 640, 'high', display: mid), 2);
    expect(infoLevel(411, 891, 'auto', display: px(1080, 2340, 420)), 2);
  });

  test('CPS: Rechner wartet, bis der Client am Gerät gestartet ist', () async {
    final port = await (() async {
      final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final p = s.port;
      await s.close();
      return p;
    })();
    final ln = CpsLink('http://127.0.0.1:$port', usb: true, label: 'Test');
    HttpServer? srv;
    Future<void>.delayed(const Duration(milliseconds: 700), () async {
      srv = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
      srv!.listen((r) {
        r.response.headers.contentType = ContentType.json;
        r.response.write(jsonEncode({'app': 'N8 Client', 'version': '1.44.0'}));
        r.response.close();
      });
    });
    final info = await ln.waitInfo(max: const Duration(seconds: 5), every: const Duration(milliseconds: 200));
    expect(info['version'], '1.44.0');
    await expectLater(
        CpsLink('http://127.0.0.1:${port + 1 > 65535 ? 1 : port + 1}', usb: true, label: 'x')
            .waitInfo(max: const Duration(milliseconds: 600), every: const Duration(milliseconds: 200)),
        throwsA(isA<CpsException>()));
    await srv?.close(force: true);
  });
}
