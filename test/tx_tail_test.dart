// Durchgangsende ohne Stottern (1.86.0): Nachlauf beim Senden, angehaltener Puffer beim Empfang, Ausblenden.

import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/audio/tx_tail.dart';

void main() {
  test('Nachlauf: erst ein Block, der hinter dem Loslassen liegt, beendet den Durchgang', () {
    final t0 = DateTime(2026, 12, 21, 0, 22);
    final tail = TxTail(t0);
    // Block direkt nach dem Loslassen enthält das zuletzt Gesprochene noch nicht (Eingangslatenz)
    expect(tail.doneAfterChunk(t0.add(const Duration(milliseconds: 10))), isFalse);
    expect(tail.doneAfterChunk(t0.add(const Duration(milliseconds: 149))), isFalse);
    // nächster 256-ms-Block
    expect(tail.doneAfterChunk(t0.add(const Duration(milliseconds: 266))), isTrue);
    // der Notausgang liegt hinter dem nächsten 256-ms-Block
    expect(TxTail.maxWait > TxTail.minAfter + const Duration(milliseconds: 256), isTrue);
  });

  test('Empfang: angehaltener Rest wird ausgespielt, wenn der Server das Ende meldet oder 300 ms nichts kam', () {
    // Puffer läuft (nicht angehalten): nie eingreifen
    expect(RxDrain.shouldPlay(paused: false, sinceData: const Duration(seconds: 2), endHint: true), isFalse);
    // angehalten, Pakete kommen im 200-ms-Takt: normal nachpuffern lassen
    expect(RxDrain.shouldPlay(paused: true, sinceData: const Duration(milliseconds: 200), endHint: false), isFalse);
    // angehalten, Server meldet „niemand spricht“: sofort
    expect(RxDrain.shouldPlay(paused: true, sinceData: const Duration(milliseconds: 20), endHint: true), isTrue);
    // angehalten und 300 ms nichts mehr: Rest jetzt statt nach Ende-Erkennung (bis 900 ms)
    expect(RxDrain.shouldPlay(paused: true, sinceData: const Duration(milliseconds: 300), endHint: false), isTrue);
  });

  test('Letztes Paket: Ende wird sanft ausgeblendet, davor bleibt alles unverändert', () {
    final pcm = List<int>.filled(200, 10000);
    fadeOutTail(pcm);
    expect(pcm.sublist(0, 136).every((x) => x == 10000), isTrue);
    expect(pcm[136], lessThan(10000));
    expect(pcm.last.abs(), lessThan(300));
    for (var i = 137; i < 200; i++) {
      expect(pcm[i], lessThanOrEqualTo(pcm[i - 1]));
    }
    // kürzer als die Blende: alles wird ausgeblendet, kein Fehler
    final short = List<int>.filled(5, -8000);
    fadeOutTail(short);
    expect(short.last.abs(), lessThan(8000 ~/ 5 + 1));
    fadeOutTail(<int>[]);
  });
}
