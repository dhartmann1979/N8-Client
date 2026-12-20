// Durchgangsende ohne Stottern (1.86.0).
//
// Senden: Das Mikrofon liefert seine Daten in Blöcken von 2048 Abtastwerten (bei 8 kHz 256 ms, fest im
// flutter_recorder). Bis 1.85 wurde beim Loslassen der PTT sofort gestoppt – der angefangene Block (bis 256 ms)
// und die Eingangslatenz des Geräts (unter Android 50–150 ms, mit Sprach-Preset mehr) gingen verloren, das letzte
// Wort brach mitten in der Silbe ab. Jetzt läuft das Mikrofon kurz nach, bis ein Block da ist, der hinter dem
// Loslassen liegt; erst dann geht das letzte Paket raus und „RX0“ an den Server.
//
// Empfang: Der Wiedergabepuffer (flutter_soloud) hält an, sobald er leer läuft, und spielt erst weiter, wenn wieder
// 250 ms vorrätig sind. Kam kurz vor Schluss ein Paket zu spät (Mobilfunk, Android-Takt 256 ms gegen 200-ms-Pakete),
// blieb das letzte Paket (200 ms < 250 ms) liegen, bis das Ende erkannt war (bis 900 ms) – man hörte „…Wor – – – t“.
// Jetzt wird ein angehaltener Puffer ausgespielt, sobald der Server „niemand spricht“ meldet oder 300 ms nichts kam.

/// Nachlauf des Mikrofons nach dem Loslassen der PTT.
class TxTail {
  /// Ein Block, der mindestens so lange nach dem Loslassen ankommt, enthält auch das zuletzt Gesprochene
  /// (Eingangslatenz des Geräts abgedeckt).
  static const Duration minAfter = Duration(milliseconds: 150);

  /// Spätestens dann ist Schluss, auch wenn kein Block mehr kam (Mikrofon hängt, Route gewechselt).
  static const Duration maxWait = Duration(milliseconds: 450);

  final DateTime releasedAt;
  TxTail(this.releasedAt);

  /// Nach einem Mikrofon-Block: genügt das bisher Gesendete, um den Durchgang zu beenden?
  bool doneAfterChunk(DateTime now) => now.difference(releasedAt) >= minAfter;
}

/// Empfang: Wann ein angehaltener (leer gelaufener) Wiedergabepuffer ohne weitere Daten ausgespielt wird.
class RxDrain {
  /// Pakettakt ist 200 ms – kommt 300 ms lang nichts, ist der Rest besser jetzt hörbar als nach dem Ende.
  static const Duration after = Duration(milliseconds: 300);

  static bool shouldPlay({required bool paused, required Duration sinceData, required bool endHint}) =>
      paused && (endHint || sinceData >= after);
}

/// Letzte Abtastwerte vor dem Auffüllen mit Stille sanft ausblenden (kein Knacks am Ende des letzten Pakets).
void fadeOutTail(List<int> pcm, {int samples = 64}) {
  final n = pcm.length < samples ? pcm.length : samples;
  final start = pcm.length - n;
  for (var i = 0; i < n; i++) {
    pcm[start + i] = (pcm[start + i] * (n - i) / (n + 1)).round();
  }
}
