// Qualitätsstatistik je Durchgang – Gegenstück zu BER/Verlust/RSSI im N8-HotSpot:
// Empfang: Paketverlust (erwartete gegen empfangene 200-ms-Pakete), Jitter der Ankunftszeiten, Pegel, Spitze, Übersteuerung.
// Senden: gesendete Pakete, Pegel und Übersteuerung des Mikrofons.

import 'dart:math' as math;
import 'dart:typed_data';

import '../audio/level.dart';

enum Quality { good, mid, bad, none }

class CallRecord {
  final String callsign, name, city, band;
  final bool tx;
  final DateTime start;
  Duration duration;
  int packets;
  int expected;
  double lossPct;
  double jitterMs;
  double avgDb;
  double peakDb;
  double clipPct;
  final List<double> curve; // Pegel je 200 ms (dBFS)
  CallRecord({
    required this.callsign,
    this.name = '',
    this.city = '',
    this.band = '',
    required this.tx,
    required this.start,
    this.duration = Duration.zero,
    this.packets = 0,
    this.expected = 0,
    this.lossPct = 0,
    this.jitterMs = 0,
    this.avgDb = -90,
    this.peakDb = -90,
    this.clipPct = 0,
    List<double>? curve,
  }) : curve = curve ?? [];

  Quality get quality {
    if (packets == 0) return Quality.none;
    if (tx) {
      if (clipPct > 5 || avgDb < -42) return Quality.bad;
      if (clipPct > 1 || avgDb < -34 || avgDb > -6) return Quality.mid;
      return Quality.good;
    }
    if (lossPct >= 8 || jitterMs >= 220) return Quality.bad;
    if (lossPct >= 2 || jitterMs >= 90) return Quality.mid;
    return Quality.good;
  }
}

/// Laufender Durchgang.
class LiveCall {
  final CallRecord rec;
  final List<int> _arrivals = []; // µs
  double _sumPow = 0;
  int _samples = 0, _clipped = 0;
  LiveCall(this.rec);

  void addPcm(Int16List pcm, {int? atMicros}) {
    final t = atMicros ?? DateTime.now().microsecondsSinceEpoch;
    _arrivals.add(t);
    rec.packets++;
    var sum = 0.0;
    for (final s in pcm) {
      sum += s * s;
      if (s >= 32000 || s <= -32000) _clipped++;
    }
    _sumPow += sum;
    _samples += pcm.length;
    final db = pcm.isEmpty ? -90.0 : _toDb(math.sqrt(sum / pcm.length) / 32768);
    rec.curve.add(db);
    if (rec.curve.length > 3000) rec.curve.removeAt(0);
    rec.peakDb = math.max(rec.peakDb, peakDb(pcm));
    _update();
  }

  static double _toDb(double rms) => rms <= 0.00003 ? -90 : 20 * math.log(rms) / math.ln10;

  void _update() {
    rec.duration = DateTime.now().difference(rec.start);
    rec.avgDb = _samples == 0 ? -90 : _toDb(math.sqrt(_sumPow / _samples) / 32768);
    rec.clipPct = _samples == 0 ? 0 : _clipped * 100 / _samples;
    if (rec.tx || _arrivals.length < 2) {
      rec.expected = rec.packets;
      return;
    }
    // Jitter: mittlere Abweichung der Abstände vom Soll (200 ms), Verlust: Lücken über 1,5 Paketlängen
    var dev = 0.0;
    var missing = 0;
    for (var i = 1; i < _arrivals.length; i++) {
      final d = (_arrivals[i] - _arrivals[i - 1]) / 1000.0;
      dev += (d - 200).abs();
      if (d > 300) missing += ((d - 100) / 200).floor();
    }
    rec.jitterMs = dev / (_arrivals.length - 1);
    // Pakete kommen bei FRN gepollt teils gebündelt – Bündel gleichen frühere Lücken aus
    final span = (_arrivals.last - _arrivals.first) / 1000.0;
    final bySpan = (span / 200).round() + 1;
    final expected = math.max(rec.packets, math.min(rec.packets + missing, bySpan));
    rec.expected = expected;
    rec.lossPct = expected == 0 ? 0 : (expected - rec.packets) * 100 / expected;
  }

  void finish() {
    rec.duration = DateTime.now().difference(rec.start);
    _update();
  }
}

/// Statistik des Tages (seit Mitternacht bzw. Programmstart).
class DayStats {
  DateTime day = DateTime.now();
  final List<CallRecord> calls = []; // neueste zuletzt

  void add(CallRecord r) {
    final now = DateTime.now();
    if (now.day != day.day || now.month != day.month) {
      calls.clear();
      day = now;
    }
    calls.add(r);
    if (calls.length > 2000) calls.removeAt(0);
  }

  Iterable<CallRecord> get rx => calls.where((c) => !c.tx);
  Iterable<CallRecord> get txs => calls.where((c) => c.tx);
  int get count => calls.length;
  Duration get airtime => calls.fold(Duration.zero, (a, c) => a + c.duration);
  Duration get rxTime => rx.fold(Duration.zero, (a, c) => a + c.duration);
  Duration get txTime => txs.fold(Duration.zero, (a, c) => a + c.duration);

  double? _avg(Iterable<double> v) => v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
  double? get lossAvg => _avg(rx.where((c) => c.packets > 0).map((c) => c.lossPct));
  double? get lossMax => rx.isEmpty ? null : rx.map((c) => c.lossPct).reduce(math.max);
  double? get jitterAvg => _avg(rx.where((c) => c.packets > 1).map((c) => c.jitterMs));
  double? get rxLevelAvg => _avg(rx.where((c) => c.avgDb > -89).map((c) => c.avgDb));
  double? get txLevelAvg => _avg(txs.where((c) => c.avgDb > -89).map((c) => c.avgDb));
  int get packetsRx => rx.fold(0, (a, c) => a + c.packets);
  int get packetsTx => txs.fold(0, (a, c) => a + c.packets);
  int get packetsLost => rx.fold(0, (a, c) => a + (c.expected - c.packets));
  int qualityCount(Quality q) => rx.where((c) => c.quality == q).length;
}
