// Qualitätsstatistik: Verlust und Jitter aus den Ankunftszeiten der 200-ms-Pakete.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/stats.dart';
import 'package:n8_client/audio/level.dart';

void main() {
  CallRecord rec() => CallRecord(callsign: 'DL2XYZ', tx: false, start: DateTime.now());
  final pcm = Int16List(1600)..fillRange(0, 1600, 3000);

  test('gleichmäßige Pakete: kein Verlust, kaum Jitter', () {
    final c = LiveCall(rec());
    for (var i = 0; i < 20; i++) {
      c.addPcm(pcm, atMicros: i * 200000);
    }
    expect(c.rec.lossPct, 0);
    expect(c.rec.jitterMs, lessThan(1));
    expect(c.rec.quality, Quality.good);
    expect(c.rec.avgDb, closeTo(-20.8, .5));
  });

  test('Lücke von drei Paketen wird als Verlust erkannt', () {
    final c = LiveCall(rec());
    var t = 0;
    for (var i = 0; i < 20; i++) {
      if (i == 10) t += 600000; // 3 Pakete fehlen
      c.addPcm(pcm, atMicros: t);
      t += 200000;
    }
    expect(c.rec.expected, 23);
    expect(c.rec.lossPct, closeTo(13, 1));
    expect(c.rec.quality, Quality.bad);
  });

  test('Pegel je 20 ms', () {
    expect(frameDb(pcm, 0, 160), closeTo(-20.8, .5));
    expect(frameDb(Int16List(160), 0, 160), -90);
  });
}
