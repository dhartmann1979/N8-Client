// Anzeigen für „Pegel live“ im Funkdisplay: Wellenform, Spektrum-Analyzer, Wasserfall, VU-Meter und Oszilloskop.
// Alle laufen mit 60 Bildern/s synchron zum hörbaren Ton (Empfang) bzw. zum Mikrofon (Senden);
// Empfang blau, Senden magenta – passend zum gewählten Funkgerät-Design.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../theme/n8_theme.dart';
import '../../theme/radio_skins.dart';
import 'radio_panel.dart' show LiveWave;

class VizStyle {
  final String id, name, title, note;
  final IconData icon;
  const VizStyle(this.id, this.name, this.title, this.note, this.icon);
}

const vizStyles = <VizStyle>[
  VizStyle('wave', 'Wellenform', 'PEGEL LIVE', 'Lautstärke als laufende Wellenform (20 ms je Balken)', Icons.graphic_eq),
  VizStyle('spectrum', 'Spektrum-Analyzer', 'SPEKTRUM', 'Frequenzbänder als LED-Säulen mit Spitzenwert', Icons.equalizer),
  VizStyle('waterfall', 'Wasserfall', 'WASSERFALL', 'Frequenzverlauf von oben nach unten – wie am SDR', Icons.water),
  VizStyle('vu', 'VU-Meter', 'VU-METER', 'Analoges Zeigerinstrument mit roter Zone und Spitzen-LED', Icons.speed),
  VizStyle('scope', 'Oszilloskop', 'OSZILLOSKOP', 'Schwingung der Stimme mit Nachleuchten', Icons.show_chart),
];

VizStyle vizById(String id) => vizStyles.firstWhere((v) => v.id == id, orElse: () => vizStyles.first);

/// Anzeige im gewählten Stil.
class LiveViz extends StatefulWidget {
  final AppController app;
  final String style;
  final bool stage; // groß hinter der PTT-Taste: VU-Zeiger mit Drehpunkt in der Mitte
  const LiveViz(this.app, {super.key, required this.style, this.stage = false});
  @override
  State<LiveViz> createState() => _LiveVizState();
}

class _LiveVizState extends State<LiveViz> with SingleTickerProviderStateMixin {
  late final Ticker _t = createTicker(_tick)..start();

  @override
  void initState() {
    super.initState();
    _t; // Ticker sofort starten (late-Feld würde sonst nie angelegt)
    widget.app.addListener(_wake);
  }

  Duration _last = Duration.zero;
  // Nachlauf nach dem Ende des Tons (Wiedergabe-Verzögerung, Ausklingen), danach steht die Anzeige still
  DateTime _hang = DateTime.fromMillisecondsSinceEpoch(0);
  static const _hangTime = Duration(milliseconds: 1500);

  bool get _active => widget.app.audioActive || DateTime.now().isBefore(_hang);

  /// Ton beginnt: angehaltene Anzeige wieder starten.
  void _wake() {
    if (!mounted || _t.isActive || !widget.app.audioActive) return;
    _last = Duration.zero;
    _t.start();
  }

  /// Alles ausgeklungen (Balken, Spitzen, Zeiger in Ruhe)?
  bool get _settled => _vu <= -39.5 && _peakHold <= 0 && !_bars.any((v) => v > .002) && !_peaks.any((v) => v > .002);

  // Spektrum: geglättete Balken und Spitzen
  Float64List _bars = Float64List(0), _peaks = Float64List(0);
  // Wasserfall: Zeilen (neueste zuerst)
  final List<Float32List> _rows = [];
  int _lastRow = 0;
  // VU: Zeiger und Spitzen-LED
  double _vu = -40, _peakHold = 0;

  @override
  void dispose() {
    widget.app.removeListener(_wake);
    _t.dispose();
    super.dispose();
  }

  void _tick(Duration e) {
    final dt = _last == Duration.zero ? 1 / 60 : (e - _last).inMicroseconds / 1e6;
    _last = e;
    final app = widget.app;
    final tx = app.pttActive;
    if (app.audioActive) _hang = DateTime.now().add(_hangTime);
    final active = _active;
    // ohne Ton: nur noch ausklingen lassen, dann anhalten – nichts läuft weiter, kein unnötiges Neuzeichnen
    if (!active && (widget.style == 'waterfall' || widget.style == 'scope' || _settled)) {
      _t.stop();
      if (mounted) setState(() {});
      return;
    }
    switch (widget.style) {
      case 'spectrum':
        final mags = _spectrum(_samples(512), 512);
        final n = _bars.isEmpty ? 32 : _bars.length;
        final target = _bands(mags, n, 80, 3800, log: true);
        if (_bars.length != n) {
          _bars = Float64List(n);
          _peaks = Float64List(n);
        }
        for (var i = 0; i < n; i++) {
          final v = target[i];
          // schneller Anstieg, ruhiger Abfall; Spitzen halten und fallen langsam
          _bars[i] = v > _bars[i] ? _bars[i] + (v - _bars[i]) * .7 : math.max(v, _bars[i] - dt * 1.4);
          _peaks[i] = _bars[i] > _peaks[i] ? _bars[i] : math.max(0, _peaks[i] - dt * .35);
        }
      case 'waterfall':
        final now = DateTime.now().millisecondsSinceEpoch;
        if (active && now - _lastRow >= 40) {
          _lastRow = now;
          final mags = _spectrum(_samples(512), 512);
          final row = Float32List.fromList(_bands(mags, 96, 60, 3900, log: false, floor: -100, top: -22).map((e) => e.toDouble()).toList());
          _rows.insert(0, row);
          if (_rows.length > 240) _rows.removeLast();
        }
      case 'vu':
        final s = _samples(400);
        var sum = 0.0;
        for (final x in s) {
          sum += x * x;
        }
        final rms = math.sqrt(sum / s.length);
        final db = rms <= 1e-5 ? -60.0 : 20 * math.log(rms) / math.ln10 + 18; // 0 VU = −18 dBFS
        // Ballistik eines VU-Meters: ~300 ms bis 99 %
        final k = 1 - math.exp(-dt / .065);
        _vu += (db.clamp(-40.0, 6.0) - _vu) * k;
        if (_vu > 0) _peakHold = 1.0;
        _peakHold = math.max(0, _peakHold - dt * .8);
    }
    if (tx != _txWas) {
      _txWas = tx;
    }
    if (mounted) setState(() {});
  }

  bool _txWas = false;

  Float64List _samples(int n) {
    final app = widget.app;
    if (!_active) return Float64List(n);
    if (app.demo) return _demoSamples(n, app.pttActive);
    final src = app.vizFromMic ? app.audio.mic : app.audio.rx;
    return src.samples(n);
  }

  @override
  Widget build(BuildContext context) {
    final col = widget.app.pttActive ? lcdTx : lcdRx;
    return switch (widget.style) {
      'spectrum' => CustomPaint(painter: _SpectrumPainter(_bars, _peaks, col), size: Size.infinite),
      'waterfall' => CustomPaint(painter: _WaterfallPainter(_rows, widget.app.pttActive), size: Size.infinite),
      'vu' => CustomPaint(painter: _VuPainter(_vu, _peakHold, col, hub: widget.stage), size: Size.infinite),
      'scope' => CustomPaint(painter: _ScopePainter(_samples(480), col), size: Size.infinite),
      _ => LiveWave(widget.app),
    };
  }
}

// ------------------------------------------------------------------ Signalverarbeitung
/// Betragsspektrum (dBFS) eines Blocks mit Hann-Fenster; [n] Zweierpotenz.
Float64List _spectrum(Float64List x, int n) {
  final re = Float64List(n), im = Float64List(n);
  for (var i = 0; i < n && i < x.length; i++) {
    re[i] = x[i] * (.5 - .5 * math.cos(2 * math.pi * i / (n - 1)));
  }
  // iterative Radix-2-FFT
  for (var i = 1, j = 0; i < n; i++) {
    var bit = n >> 1;
    for (; j & bit != 0; bit >>= 1) {
      j ^= bit;
    }
    j ^= bit;
    if (i < j) {
      final t = re[i];
      re[i] = re[j];
      re[j] = t;
    }
  }
  for (var len = 2; len <= n; len <<= 1) {
    final ang = -2 * math.pi / len;
    final wr = math.cos(ang), wi = math.sin(ang);
    for (var i = 0; i < n; i += len) {
      var cr = 1.0, ci = 0.0;
      for (var k = 0; k < len ~/ 2; k++) {
        final ar = re[i + k], ai = im[i + k];
        final br = re[i + k + len ~/ 2] * cr - im[i + k + len ~/ 2] * ci;
        final bi = re[i + k + len ~/ 2] * ci + im[i + k + len ~/ 2] * cr;
        re[i + k] = ar + br;
        im[i + k] = ai + bi;
        re[i + k + len ~/ 2] = ar - br;
        im[i + k + len ~/ 2] = ai - bi;
        final nr = cr * wr - ci * wi;
        ci = cr * wi + ci * wr;
        cr = nr;
      }
    }
  }
  final out = Float64List(n ~/ 2);
  for (var i = 0; i < n ~/ 2; i++) {
    final m = math.sqrt(re[i] * re[i] + im[i] * im[i]) * 4 / n;
    out[i] = m <= 1e-7 ? -140 : 20 * math.log(m) / math.ln10;
  }
  return out;
}

/// Spektrum in [count] Bänder zwischen [lo] und [hi] Hz zusammenfassen, auf 0..1 normiert (−75 … −10 dBFS).
Float64List _bands(Float64List mags, int count, double lo, double hi, {required bool log, double floor = -75, double top = -10}) {
  const rate = 8000.0;
  final binHz = rate / (mags.length * 2);
  final out = Float64List(count);
  for (var b = 0; b < count; b++) {
    final f0 = log ? lo * math.pow(hi / lo, b / count) : lo + (hi - lo) * b / count;
    final f1 = log ? lo * math.pow(hi / lo, (b + 1) / count) : lo + (hi - lo) * (b + 1) / count;
    var i0 = (f0 / binHz).floor(), i1 = math.max(i0 + 1, (f1 / binHz).ceil());
    i0 = i0.clamp(1, mags.length - 1);
    i1 = i1.clamp(i0 + 1, mags.length);
    var m = -140.0;
    for (var i = i0; i < i1; i++) {
      if (mags[i] > m) m = mags[i];
    }
    out[b] = ((m - floor) / (top - floor)).clamp(0.0, 1.0);
  }
  return out;
}

/// Vorführmodus: stimmähnliches Signal (Grundton mit Obertönen, wandernde Formanten, Silben und Pausen).
Float64List _demoSamples(int n, bool tx) {
  final out = Float64List(n);
  final t0 = DateTime.now().microsecondsSinceEpoch / 1e6;
  final x = t0;
  final syll = (math.sin(x * 9.3) * .5 + .5) * (math.sin(x * 2.1 + 1) * .5 + .5);
  final pause = math.sin(x * .9) > -.85 ? 1.0 : .15;
  final env = (.04 + .5 * syll) * pause * (tx ? 1.2 : 1);
  final f0 = (tx ? 115.0 : 165.0) + 25 * math.sin(x * .7);
  final f1 = 550 + 220 * math.sin(x * 1.3), f2 = 1600 + 500 * math.sin(x * .9 + 2);
  for (var i = 0; i < n; i++) {
    final t = t0 - (n - i) / 8000.0;
    var v = 0.0;
    for (var h = 1; h <= 22; h++) {
      final f = f0 * h;
      if (f > 3900) break;
      final a = math.exp(-math.pow((f - f1) / 260, 2)) + .7 * math.exp(-math.pow((f - f2) / 380, 2)) + .08;
      v += a * math.sin(2 * math.pi * f * t + h);
    }
    out[i] = v * env * .18;
  }
  return out;
}

// ------------------------------------------------------------------ Zeichnen
Color get _grid => (radioSkin.lightLcd ? Colors.black : Colors.white).withValues(alpha: .09);
Color get _label => lcdInk(Color.alphaBlend(radioSkin.text.withValues(alpha: .55), radioSkin.lcdBase), min: 3.8);

void _label2(Canvas c, String t, Offset o, {double size = 9}) {
  final tp = TextPainter(
    text: TextSpan(text: t, style: TextStyle(fontFamily: n8Mono, fontSize: size, color: _label)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(c, o);
}

class _SpectrumPainter extends CustomPainter {
  final Float64List bars, peaks;
  final Color col;
  _SpectrumPainter(this.bars, this.peaks, this.col);
  @override
  void paint(Canvas c, Size s) {
    final n = bars.length;
    if (n == 0) return;
    const segH = 4.0, segGap = 1.5;
    final h = s.height - 12;
    final w = s.width / n;
    final segs = (h / (segH + segGap)).floor();
    final hot = Color.lerp(col, Colors.white, .55)!;
    for (var i = 0; i < n; i++) {
      final lit = (bars[i] * segs).round();
      final x = i * w + 1;
      for (var k = 0; k < segs; k++) {
        final y = h - (k + 1) * (segH + segGap);
        final on = k < lit;
        // oberstes Drittel heller (wie LED-Analyzer am Hi-Fi-Gerät)
        final c0 = k > segs * .72 ? hot : col;
        c.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w - 2, segH), const Radius.circular(1)),
          Paint()..color = on ? c0 : c0.withValues(alpha: radioSkin.lightLcd ? .10 : .07),
        );
      }
      // Spitzenwert
      final py = h - (peaks[i] * segs).round() * (segH + segGap) - segH;
      if (peaks[i] > .03) c.drawRect(Rect.fromLTWH(x, py, w - 2, 2), Paint()..color = hot);
    }
    for (final (f, lab) in const [(300.0, '300'), (1000.0, '1k'), (3000.0, '3k')]) {
      final x = math.log(f / 80) / math.log(3800 / 80) * s.width;
      _label2(c, lab, Offset(x - 6, s.height - 10));
    }
  }

  @override
  bool shouldRepaint(_SpectrumPainter o) => true;
}

class _WaterfallPainter extends CustomPainter {
  final List<Float32List> rows;
  final bool tx;
  _WaterfallPainter(this.rows, this.tx);

  // Farbskala: dunkel → Signalfarbe (RX blau / TX magenta) → hell
  static Color _pal(double v, bool tx) {
    // helle Displays: vom Display-Hintergrund zur dunklen Signalfarbe (wie Tinte auf LCD)
    final ink = tx ? lcdTx : lcdRx, bg = radioSkin.lcdBase;
    final stops = radioSkin.lightLcd
        ? [bg, Color.lerp(bg, ink, .45)!, ink, Color.lerp(ink, Colors.black, .45)!, Color.lerp(ink, Colors.black, .8)!]
        : tx
            ? const [Color(0xFF050309), Color(0xFF3A0B45), Color(0xFFB0189A), Color(0xFFFF5FDF), Color(0xFFFFE6FA)]
            : const [Color(0xFF02060C), Color(0xFF0B2A5C), Color(0xFF1F6FD6), Color(0xFF5AC8FA), Color(0xFFEAF8FF)];
    final p = v.clamp(0.0, 1.0) * (stops.length - 1);
    final i = p.floor().clamp(0, stops.length - 2);
    return Color.lerp(stops[i], stops[i + 1], p - i)!;
  }

  @override
  void paint(Canvas c, Size s) {
    if (rows.isEmpty) return;
    final h = s.height - 11;
    const rowH = 2.0;
    final bins = rows.first.length;
    final w = s.width / bins;
    final p = Paint();
    for (var r = 0; r < rows.length; r++) {
      final y = r * rowH;
      if (y > h) break;
      final row = rows[r];
      for (var b = 0; b < bins; b++) {
        final v = row[b];
        if (v < .02) continue;
        p.color = _pal(v, tx);
        c.drawRect(Rect.fromLTWH(b * w, y, w + .5, rowH + .3), p);
      }
    }
    for (final (f, lab) in const [(500.0, '500'), (1000.0, '1k'), (2000.0, '2k'), (3000.0, '3k')]) {
      final x = (f - 60) / (3900 - 60) * s.width;
      c.drawLine(Offset(x, 0), Offset(x, h), Paint()..color = _grid);
      _label2(c, lab, Offset(x - 6, s.height - 10));
    }
  }

  @override
  bool shouldRepaint(_WaterfallPainter o) => true;
}

class _VuPainter extends CustomPainter {
  final double vu, peak;
  final Color col;
  final bool hub;
  _VuPainter(this.vu, this.peak, this.col, {this.hub = false});

  @override
  void paint(Canvas c, Size s) {
    // Skala −20 … +3 VU auf einem Bogen von 100° – als Bühne (hub) um die Mitte mit 130°, die PTT-Taste ist die Nabe
    final cx = s.width / 2, cy = hub ? s.height / 2 : s.height * 1.18;
    final r = hub ? math.min(s.width / 2 - 14, s.height / 2 - 10) : math.min(s.width * .62, s.height * 1.02);
    final a0 = (hub ? -155.0 : -140.0) * math.pi / 180, a1 = (hub ? -25.0 : -40.0) * math.pi / 180;
    double ang(double v) => a0 + (a1 - a0) * ((v + 20) / 23).clamp(0.0, 1.0);
    final face = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    // Skalenbogen: normal und rote Zone ab 0 VU
    face.color = lcdInk(Color.alphaBlend(radioSkin.text.withValues(alpha: .55), radioSkin.lcdBase), min: 3);
    c.drawArc(Rect.fromCircle(center: Offset(cx, cy), radius: r), ang(-20), ang(0) - ang(-20), false, face);
    face
      ..color = lcdInk(N8Colors.red, min: 3)
      ..strokeWidth = 5;
    c.drawArc(Rect.fromCircle(center: Offset(cx, cy), radius: r - 2), ang(0), ang(3) - ang(0), false, face);
    for (final v in const <double>[-20, -10, -7, -5, -3, -2, -1, 0, 1, 2, 3]) {
      final a = ang(v);
      final o = Offset(cx + math.cos(a) * r, cy + math.sin(a) * r);
      final i = Offset(cx + math.cos(a) * (r - (v % 5 == 0 || v >= -3 ? 9 : 5)), cy + math.sin(a) * (r - (v % 5 == 0 || v >= -3 ? 9 : 5)));
      c.drawLine(i, o, Paint()
        ..color = v > 0 ? lcdInk(N8Colors.red, min: 3) : _label
        ..strokeWidth = 1.4);
      if (v == -20 || v == -10 || v == -5 || v == -3 || v == 0 || v == 3) {
        final lp = Offset(cx + math.cos(a) * (r - 20), cy + math.sin(a) * (r - 20));
        _label2(c, v > 0 ? '+${v.toInt()}' : '${v.toInt()}', lp - const Offset(7, 5), size: 9);
      }
    }
    if (!hub) _label2(c, 'VU', Offset(cx - 7, cy - r * .55), size: 11);
    // Zeiger mit Schatten
    final a = ang(vu);
    final tip = Offset(cx + math.cos(a) * (r + 2), cy + math.sin(a) * (r + 2));
    c.drawLine(Offset(cx + 1.5, cy), tip + const Offset(1.5, 1.5), Paint()
      ..color = Colors.black.withValues(alpha: .35)
      ..strokeWidth = 2.2);
    c.drawLine(Offset(cx, cy), tip, Paint()
      ..color = col
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round);
    // Spitzen-LED oben rechts
    final led = Offset(s.width - 10, 10);
    c.drawCircle(led, 4.5, Paint()..color = N8Colors.red.withValues(alpha: .15 + .85 * peak));
    if (peak > .1) c.drawCircle(led, 9, Paint()..color = N8Colors.red.withValues(alpha: .35 * peak)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    _label2(c, 'PEAK', Offset(s.width - 40, 5), size: 8);
  }

  @override
  bool shouldRepaint(_VuPainter o) => true;
}

class _ScopePainter extends CustomPainter {
  final Float64List x;
  final Color col;
  _ScopePainter(this.x, this.col);
  @override
  void paint(Canvas c, Size s) {
    final g = Paint()..color = _grid;
    for (var i = 1; i < 8; i++) {
      c.drawLine(Offset(s.width * i / 8, 0), Offset(s.width * i / 8, s.height), g);
    }
    for (var i = 1; i < 4; i++) {
      c.drawLine(Offset(0, s.height * i / 4), Offset(s.width, s.height * i / 4), g);
    }
    final mid = s.height / 2;
    // Triggern auf steigenden Nulldurchgang, damit die Kurve ruhig steht
    var start = 0;
    for (var i = 1; i < x.length ~/ 3; i++) {
      if (x[i - 1] < 0 && x[i] >= 0) {
        start = i;
        break;
      }
    }
    final n = math.min(x.length - start, 320);
    if (n < 2) return;
    var peak = 1e-4;
    for (var i = start; i < start + n; i++) {
      peak = math.max(peak, x[i].abs());
    }
    final gain = math.min(1 / peak, 18.0) * .85; // automatische Verstärkung, leises Rauschen bleibt flach
    final path = Path();
    for (var i = 0; i < n; i++) {
      final px = s.width * i / (n - 1);
      final py = mid - x[start + i] * gain * (mid - 2);
      i == 0 ? path.moveTo(px, py) : path.lineTo(px, py);
    }
    // Nachleuchten (Phosphor) und Strahl
    c.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = col.withValues(alpha: .22)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    c.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = Color.lerp(col, Colors.white, .25)!);
  }

  @override
  bool shouldRepaint(_ScopePainter o) => true;
}
