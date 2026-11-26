// Schnelle Pegelmessung: Pegel je 20 ms (160 Samples bei 8 kHz), für den Empfang zeitlich passend zur Wiedergabe
// eingeplant (FRN liefert 200-ms-Pakete, die erst nach dem Jitter-Puffer hörbar sind). Die Anzeige liest den Pegel
// mit 60 Bildern pro Sekunde (Ticker) – schneller Anstieg, ruhiger Abfall, Spitzenwert hält 1,2 s.

import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

const int levelFrameSamples = 160; // 20 ms

double frameDb(Int16List pcm, int start, int len) {
  if (len <= 0) return -90;
  var sum = 0.0;
  for (var i = start; i < start + len; i++) {
    final s = pcm[i];
    sum += s * s;
  }
  final rms = math.sqrt(sum / len) / 32768.0;
  if (rms <= 0.00003) return -90;
  return 20 * math.log(rms) / math.ln10;
}

/// Spitzenwert (Sample) in dBFS.
double peakDb(Int16List pcm) {
  var m = 0;
  for (final s in pcm) {
    final a = s < 0 ? -s : s;
    if (a > m) m = a;
  }
  if (m == 0) return -90;
  return 20 * math.log(m / 32768.0) / math.ln10;
}

class LevelSource {
  final Queue<(int, double)> _due = Queue(); // (Zeitpunkt µs, dB)
  double _instant = -90;
  int _instantAt = 0;
  int _lastDue = 0;

  int get _now => DateTime.now().microsecondsSinceEpoch;

  /// Sofortiger Pegel (Mikrofon): Block in 20-ms-Rahmen zerlegen, gleichmäßig über die Blockdauer verteilen.
  void pushLive(Int16List pcm) => _schedule(pcm, Duration.zero);

  /// Empfang: Pegel erst anzeigen, wenn der Ton hörbar ist ([delay] = Puffer der Wiedergabe).
  void pushDelayed(Int16List pcm, Duration delay) => _schedule(pcm, delay);

  void _schedule(Int16List pcm, Duration delay) {
    final now = _now;
    var t = math.max(now + delay.inMicroseconds, _lastDue);
    for (var i = 0; i + levelFrameSamples <= pcm.length; i += levelFrameSamples) {
      _due.add((t, frameDb(pcm, i, levelFrameSamples)));
      t += 20000;
    }
    final rest = pcm.length % levelFrameSamples;
    if (rest > 40) {
      _due.add((t, frameDb(pcm, pcm.length - rest, rest)));
      t += rest * 125;
    }
    _lastDue = t;
    while (_due.length > 600) {
      _due.removeFirst();
    }
  }

  /// Bereits hörbare Rahmen der letzten Sekunden (für die Wellenform): (Zeitpunkt µs, dB).
  final List<(int, double)> history = [];

  void _advance() {
    final now = _now;
    while (_due.isNotEmpty && _due.first.$1 <= now) {
      final f = _due.removeFirst();
      _instant = f.$2;
      _instantAt = f.$1;
      history.add(f);
    }
    if (history.length > 1200) history.removeRange(0, history.length - 1000);
  }

  /// Aktueller Pegel (dBFS) – fällt auf −90, wenn 120 ms nichts kam.
  double current() {
    _advance();
    if (_now - _instantAt > 120000) return -90;
    return _instant;
  }

  /// Rahmen seit [window] (älteste zuerst).
  List<(int, double)> recent(Duration window) {
    _advance();
    final cut = _now - window.inMicroseconds;
    var i = history.length;
    while (i > 0 && history[i - 1].$1 >= cut) {
      i--;
    }
    return history.sublist(i);
  }

  /// Neuer Durchgang: Warteschlange leeren, die Wellenform läuft weiter aus.
  void reset() {
    _due.clear();
    _instant = -90;
    _instantAt = 0;
    _lastDue = 0;
  }
}
