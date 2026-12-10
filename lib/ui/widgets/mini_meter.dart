// Pegelanzeige der Mini-Ansicht im Stil des N8-GD-88 (1.46.0):
//   Empfang  S-Meter aus dem Audiopegel – Skala 1 3 5 7 9 +20 +40, grün bis S9, darüber gelb/rot, Wert „S9+12“
//   Senden   MIC-Pegel – Skala −30 … 0 dB, blau = gut, gelb = laut, rot = übersteuert, Wert „−12 dB“
// Mit Spitzenwert-Marke (1 s halten, dann langsam fallen) und weichem Abfall wie ein Zeigerinstrument.

import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/mini_layout.dart';
import '../../theme/n8_theme.dart';

class MiniMeter extends StatefulWidget {
  /// Liefert den aktuellen Pegel in dBFS; null = [fixed] anzeigen (Vorführung).
  final double Function()? read;
  final double? fixed;
  final bool mic;
  final bool db; // Empfang in dBFS statt S-Stufen
  final bool peak;
  final double k;
  const MiniMeter({super.key, this.read, this.fixed, this.mic = false, this.db = false, this.peak = true, this.k = 1});
  @override
  State<MiniMeter> createState() => _MiniMeterState();
}

/// Farben wie im N8-GD-88-Display.
class GdColors {
  static const bg = Color(0xFF080C18);
  static const panel = Color(0xFF102441);
  static const blue = Color(0xFF5ACAFF);
  static const badge = Color(0xFF293852);
  static const green = Color(0xFF31CA62);
  static const dim = Color(0xFF9CAABD);
  static const amber = Color(0xFFFFB200);
  static const grey = Color(0xFF5A5D62);
  static const red = Color(0xFFFF4040);
  static const off = Color(0xFF1B2537);
}

class _MiniMeterState extends State<MiniMeter> with SingleTickerProviderStateMixin {
  late final Ticker _t;
  double _shown = -90, _peak = -90;
  Duration _last = Duration.zero, _peakAt = Duration.zero;

  @override
  void initState() {
    super.initState();
    if (widget.fixed != null) {
      _shown = widget.fixed!;
      _peak = widget.fixed! + (widget.mic ? 3 : 7);
    }
    _t = createTicker(_tick);
    if (widget.read != null && widget.fixed == null) _t.start();
  }

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    final v = (widget.read?.call() ?? -90).clamp(-90.0, 0.0);
    final before = (_shown, _peak);
    // 1.67.0 (Daniel: „dB-Pegel schneller“): Abfall 72 dB/s statt 24 dB/s – die Anzeige folgt der Sprache Silbe für
    // Silbe, Spitzenwert hält 0,6 s und fällt mit 48 dB/s. Neu gezeichnet erst ab 0,5 dB Änderung (schont PoC-CPU).
    _shown = v >= _shown ? v : math.max(v, _shown - 72 * dt);
    if (v >= _peak) {
      _peak = v;
      _peakAt = now;
    } else if (now - _peakAt > const Duration(milliseconds: 600)) {
      _peak = math.max(_shown, _peak - 48 * dt);
    }
    if ((before.$1 - _shown).abs() > .5 || (before.$2 - _peak).abs() > .5) setState(() {});
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.k;
    final mic = widget.mic;
    final String value;
    final Color vc;
    if (mic) {
      value = _shown <= -60 ? '—' : '${_shown.round()} dB';
      vc = switch (micZone(_shown)) {
        MicZone.clip => GdColors.red,
        MicZone.loud => GdColors.amber,
        _ => GdColors.blue,
      };
    } else if (widget.db) {
      value = _shown <= -60 ? '—' : '${_shown.round()} dB';
      vc = _shown > -18 ? GdColors.amber : GdColors.green;
    } else {
      value = vpLabel(_shown);
      vc = sUnits(_shown) > 9 ? GdColors.amber : GdColors.green;
    }
    final chip = mic ? 'MIC' : (widget.db ? 'dB' : 'VP'); // 1.49.1: Voice-Pegel statt S-Meter
    return SizedBox(
      height: 19 * k,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            width: 17 * k,
            height: 10 * k,
            alignment: Alignment.center,
            margin: EdgeInsets.only(bottom: .5 * k),
            decoration: BoxDecoration(color: mic ? GdColors.red : GdColors.blue, borderRadius: BorderRadius.circular(1.5 * k)),
            child: Text(
              chip,
              style: TextStyle(
                fontFamily: n8Mono,
                fontSize: (mic || !widget.db ? 6.5 : 8) * k,
                fontWeight: FontWeight.w900,
                height: 1,
                color: mic ? Colors.white : const Color(0xFF06101E),
              ),
            ),
          ),
          SizedBox(width: 3 * k),
          Expanded(
            child: SizedBox(
              height: 19 * k,
              child: CustomPaint(
                painter: _MeterPainter(_shown, widget.peak ? _peak : null, mic: mic, db: widget.db, k: k),
              ),
            ),
          ),
          SizedBox(width: 3 * k),
          SizedBox(
            width: 34 * k,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomRight,
              child: Text(
                value,
                style: TextStyle(fontFamily: n8Mono, fontSize: 11 * k, fontWeight: FontWeight.w900, color: vc, height: 1),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MeterPainter extends CustomPainter {
  final double v;
  final double? peak;
  final bool mic, db;
  final double k;
  _MeterPainter(this.v, this.peak, {required this.mic, required this.db, required this.k});

  /// Pegel → Anteil 0…1 der Balkenlänge.
  double _frac(double dbfs) {
    if (mic) return ((dbfs + 30) / 30).clamp(0.0, 1.0);
    if (db) return ((dbfs + 60) / 60).clamp(0.0, 1.0);
    return (sUnits(dbfs) / 13).clamp(0.0, 1.0);
  }

  Color _segColor(double f) {
    if (mic) {
      final d = -30 + f * 30;
      return switch (micZone(d)) {
        MicZone.clip => GdColors.red,
        MicZone.loud => GdColors.amber,
        _ => GdColors.blue,
      };
    }
    final s = db ? sUnits(-60 + f * 60) : f * 13;
    if (s <= 9) return GdColors.green;
    return s > 11.5 ? GdColors.red : GdColors.amber;
  }

  @override
  void paint(Canvas c, Size size) {
    final scaleH = 7 * k;
    final barTop = scaleH + 1.5 * k;
    final barH = size.height - barTop - .5 * k;
    final w = size.width;
    // Skala
    final List<(double, String)> marks = mic
        ? [
            for (final d in [-30, -20, -10, 0]) (_frac(d.toDouble()), '$d'),
          ]
        : db
        ? [
            for (final d in [-60, -40, -20, 0]) (_frac(d.toDouble()), '$d'),
          ]
        : [(1 / 13, '1'), (3 / 13, '3'), (5 / 13, '5'), (7 / 13, '7'), (9 / 13, '9'), (13 / 13, '+40')];
    for (final (f, t) in marks) {
      final hot = mic ? f > .7 : (db ? f > .7 : f > 9.01 / 13);
      final tp = TextPainter(
        text: TextSpan(
          text: t,
          style: TextStyle(fontFamily: n8Mono, fontSize: 6 * k, fontWeight: FontWeight.w700, color: hot ? GdColors.amber : GdColors.dim, height: 1),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = (f * w - tp.width / 2).clamp(0.0, w - tp.width);
      tp.paint(c, Offset(x, 0));
      c.drawRect(Rect.fromLTWH((f * w).clamp(0, w - .8 * k), scaleH - .2 * k, .8 * k, 1.4 * k), Paint()..color = GdColors.dim.withValues(alpha: .6));
    }
    // Segmente
    final n = mic ? 16 : 20;
    final gap = 1.0 * k;
    final sw = (w - gap * (n - 1)) / n;
    final on = _frac(v);
    for (var i = 0; i < n; i++) {
      final f0 = i / n, fm = (i + .5) / n;
      final lit = f0 < on - 1e-6;
      final col = _segColor(fm);
      final r = Rect.fromLTWH(i * (sw + gap), barTop, sw, barH);
      c.drawRect(r, Paint()..color = lit ? col : col.withValues(alpha: .16));
    }
    // Spitzenwert
    if (peak != null) {
      final pf = _frac(peak!);
      if (pf > .01) {
        final x = (pf * w).clamp(0.0, w - 1.6 * k);
        c.drawRect(Rect.fromLTWH(x, barTop - 1 * k, 1.6 * k, barH + 2 * k), Paint()..color = Colors.white);
      }
    }
  }

  @override
  bool shouldRepaint(_MeterPainter o) => o.v != v || o.peak != peak || o.mic != mic || o.db != db || o.k != k;
}
