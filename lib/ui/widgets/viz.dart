// Anzeigen für „Pegel live“ im Funkdisplay: Wellenform, Spektrum-Analyzer, Wasserfall, VU-Meter und Oszilloskop.
// Alle laufen mit 60 Bildern/s synchron zum hörbaren Ton (Empfang) bzw. zum Mikrofon (Senden);
// Empfang blau, Senden magenta – passend zum gewählten Funkgerät-Design.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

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
    _lastRow = 0;
    _t.start();
  }

  /// Alles ausgeklungen (Balken, Spitzen, Zeiger in Ruhe)?
  bool get _settled => _vu <= -39.5 && _peakHold <= 0 && !_bars.any((v) => v > .002) && !_peaks.any((v) => v > .002);

  // Spektrum: geglättete Balken und Spitzen
  Float64List _bars = Float64List(0), _peaks = Float64List(0);
  // Wasserfall: Zeilen (neueste zuerst)
  final _Waterfall _wf = _Waterfall();
  int _lastRow = 0;
  // VU: Zeiger und Spitzen-LED
  double _vu = -40, _peakHold = 0;

  @override
  void dispose() {
    _wf.dispose();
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
    // der Wasserfall läuft wie bei OpenWebRX auch ohne Ton weiter – dann mit ruhigen, dunklen Zeilen
    if (!active && (widget.style == 'scope' || widget.style != 'waterfall' && _settled)) {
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
        if (now - _lastRow >= 33) {
          // Zeilen nach Zeit: auch bei wenigen Bildern pro Sekunde läuft der Wasserfall gleich schnell
          final n = _lastRow == 0 ? 1 : ((now - _lastRow) / 33).floor().clamp(1, 4);
          _lastRow = now;
          final live = widget.app.demo ? null : _spectrum(_samples(1024), 1024);
          for (var k = n - 1; k >= 0; k--) {
            // Vorführung: jede nachgeholte Zeile mit eigenem Zeitpunkt, sonst dieselbe aktuelle Messung
            final mags = live ?? _spectrum(_samples(1024, ago: k * 33000), 1024);
            _wf.push(mags, onImage: () {
              if (mounted) setState(() {});
            });
          }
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
    // Wasserfall zeichnet nur neu, wenn ein neues Bild fertig ist
    if (mounted && widget.style != 'waterfall') setState(() {});
  }

  bool _txWas = false;

  Float64List _samples(int n, {int ago = 0}) {
    final app = widget.app;
    if (!_active) return Float64List(n);
    if (app.demo) return _demoSamples(n, app.pttActive, ago: ago);
    final src = app.vizFromMic ? app.audio.mic : app.audio.rx;
    return src.samples(n);
  }

  @override
  Widget build(BuildContext context) {
    final col = widget.app.pttActive ? lcdTx : lcdRx;
    return switch (widget.style) {
      'spectrum' => CustomPaint(painter: _SpectrumPainter(_bars, _peaks, col), size: Size.infinite),
      'waterfall' => LayoutBuilder(builder: (context, c) {
          if (c.maxWidth.isFinite) _wf.fit(c.maxWidth * MediaQuery.devicePixelRatioOf(context));
          return CustomPaint(painter: _WaterfallPainter(_wf, widget.app.pttActive), size: Size.infinite);
        }),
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
final _rnd = math.Random();

Float64List _demoSamples(int n, bool tx, {int ago = 0}) {
  final out = Float64List(n);
  final t0 = (DateTime.now().microsecondsSinceEpoch - ago) / 1e6;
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
    out[i] = v * env * .18 + (_rnd.nextDouble() - .5) * .004; // leichtes Rauschen wie ein echtes Mikrofon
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

/// Wasserfall wie bei OpenWebRX+: die Mitte ist die Trägerfrequenz (0 Hz), die Achse reicht außen bis ±8 kHz; der Ton
/// (FRN: bis 4 kHz) schlägt als Band symmetrisch nach links und rechts aus, außen liegt Rauschen. Skala oben, gelbe Klammer für den Sprachbereich, Farbverlauf Blau → Cyan → Grün →
/// Gelb → Rot, Pegelbereich passt sich selbst an, neueste Zeile oben.
class _Waterfall {
  static const bins = 512; // 1024er-FFT bei 8 kHz: 7,8 Hz je Band, 0–4 kHz – Obertöne der Stimme einzeln sichtbar
  // Spalten im Bild = Pixel der Anzeige (gespiegelt −4 … 0 … +4 kHz); bei schmalen Anzeigen Spitzenwert je Spalte,
  // so bleiben feine Linien sichtbar statt verwaschen
  int cols = bins * 2;
  static const height = 300; // Zeilen ≈ 10 s Verlauf
  ui.Image? image;
  bool _busy = false, _dirty = false;
  double _floor = -95, _top = -35;

  // Farbtabelle wie OpenWebRX+: Rauschen dunkel- bis hellblau, darüber Cyan, Grün, Gelb, Orange, Rot
  static final Uint32List _lut = () {
    const stops = [0x0a1478, 0x1736c8, 0x1f6ff0, 0x18b4f0, 0x22e0c8, 0x58ec5a, 0xc8f028, 0xffd21e, 0xff8214, 0xe8141e, 0x9a0a14];
    final out = Uint32List(256);
    for (var i = 0; i < 256; i++) {
      final p = i / 255 * (stops.length - 1);
      final k = math.min(p.floor(), stops.length - 2);
      final f = p - k;
      int ch(int c, int sh) => (((c >> sh) & 0xff) * (1 - f) + ((stops[k + 1] >> sh) & 0xff) * f).round();
      final a = stops[k];
      // RGBA im Speicher (little endian: 0xAABBGGRR)
      out[i] = 0xff000000 | (ch(a, 0) << 16) | (ch(a, 8) << 8) | ch(a, 16);
    }
    return out;
  }();

  // zu Beginn mit ruhigem Grundrauschen gefüllt – kein schwarzer Block, bis der Verlauf voll ist
  Uint32List _px = Uint32List.fromList(List.generate(bins * 2 * height, (_) => _noise()));

  /// Spaltenzahl an die Anzeige anpassen (physische Pixel, gerade Zahl, 128 … 1024).
  void fit(double physicalWidth) {
    final c = (physicalWidth.round().clamp(128, bins * 2) ~/ 2) * 2;
    if (c == cols) return;
    cols = c;
    _px = Uint32List.fromList(List.generate(cols * height, (_) => _noise()));
    _dirty = true;
  }

  /// Ruhiges Grundrauschen wie beim leeren Band: überwiegend Blau, vereinzelt Cyan und Grün.
  static int _noise() => _lut[_noiseIdx()];
  static int _noiseIdx() {
    final g = (_rnd.nextDouble() + _rnd.nextDouble() + _rnd.nextDouble()) / 3; // grob normalverteilt
    return (18 + g * 84).round().clamp(0, 255);
  }

  /// Spalte im Bild für Spalte [j] (ab der Mitte) auf der Seite [right].
  int _col(int j, bool right) => right ? cols ~/ 2 + j : cols ~/ 2 - 1 - j;

  void push(Float64List mags, {required VoidCallback onImage}) {
    final row = Float64List(bins);
    for (var b = 0; b < bins; b++) {
      row[b] = b < mags.length ? mags[b] : -140;
    }
    final sorted = Float64List.fromList(row)..sort();
    // eine Zeile nach unten schieben
    _px.setRange(cols, _px.length, _px, 0);
    // Stille (kein Ton): ruhige Rauschzeile, Pegelbereich bleibt für den nächsten Durchgang erhalten
    if (sorted[bins - 1] < -120) {
      for (var c = 0; c < cols; c++) {
        _px[c] = _noise();
      }
    } else {
      // automatische Pegelanpassung wie „Auto-Adjust“ bei OpenWebRX: Rauschboden aus dem Median, Spitze = Maximum
      final lo = math.max(-130.0, sorted[bins ~/ 2]), hi = sorted[bins - 1];
      _floor += (lo - 2 - _floor) * .05; // Rauschen zwischen den Obertönen geht im Rauschteppich auf
      final topT = math.max(hi + 2, _floor + 45);
      _top += (topT - _top) * (topT > _top ? .25 : .02);
      final span = math.max(10.0, _top - _floor);
      final half = cols ~/ 2;
      // Achse bis ±8 kHz: der Ton (bis 4 kHz, FRN tastet mit 8 kHz ab) liegt als Band in der Mitte, außen Rauschen
      final inner = half ~/ 2;
      for (var j = inner; j < half; j++) {
        _px[_col(j, false)] = _noise();
        _px[_col(j, true)] = _noise();
      }
      for (var j = 0; j < inner; j++) {
        // Spitzenwert der Bänder, die in diese Spalte fallen
        final b0 = j * bins ~/ inner, b1 = math.max(b0 + 1, (j + 1) * bins ~/ inner);
        var m = -140.0;
        for (var b = b0; b < b1; b++) {
          if (row[b] > m) m = row[b];
        }
        // je Seite etwas eigenes Rauschen, damit das Bild nicht künstlich gespiegelt wirkt
        for (final right in const [false, true]) {
          // über dem Rauschteppich: Signal hebt sich ab, darunter bleibt das Rauschen – keine Kante am Bandrand
          final v = ((m - _floor) / span).clamp(0.0, 1.0);
          final n = _noiseIdx();
          _px[_col(j, right)] = _lut[math.max(n, (v * 255).round())];
        }
      }
    }
    _dirty = true;
    _render(onImage);
  }

  void _render(VoidCallback onImage) {
    if (_busy || !_dirty) return;
    _busy = true;
    _dirty = false;
    final w = cols;
    ui.decodeImageFromPixels(Uint8List.view(_px.buffer), w, height, ui.PixelFormat.rgba8888, (img) {
      image?.dispose();
      image = img;
      _busy = false;
      onImage();
      if (_dirty) _render(onImage);
    });
  }

  void dispose() {
    image?.dispose();
    image = null;
  }
}

class _WaterfallPainter extends CustomPainter {
  final _Waterfall wf;
  final bool tx;
  _WaterfallPainter(this.wf, this.tx);

  static const _maxHz = 8000.0; // Mitte 0 Hz, außen ±8 kHz

  @override
  void paint(Canvas c, Size s) {
    // Skala oben wie bei OpenWebRX: grauer Balken, oben die gelbe Klammer, darunter Beschriftung und Striche
    final scaleH = math.min(24.0, math.max(17.0, s.height * .15));
    final scale = Rect.fromLTWH(0, 0, s.width, scaleH);
    c.drawRect(
      scale,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3C3C3C), Color(0xFF6A6A6A)],
        ).createShader(scale),
    );
    final area = Rect.fromLTWH(0, scaleH, s.width, s.height - scaleH);
    c.drawRect(area, Paint()..color = const Color(0xFF0A1478));
    final img = wf.image;
    if (img != null) {
      // eine Bildzeile je Pixel (auf hochauflösenden Displays je physischem Pixel bis zur Pufferhöhe)
      final rows = math.min(_Waterfall.height.toDouble(), area.height);
      c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), rows), area, Paint()..filterQuality = FilterQuality.low);
    }
    final mid = s.width / 2;
    double x(double hz) => mid + hz / _maxHz * mid; // 0 Hz in der Mitte, negativ links
    final tick = Paint()
      ..color = Colors.white.withValues(alpha: .85)
      ..strokeWidth = 1;
    final fs = math.min(9.5, scaleH * .42);
    final every = s.width > 560 ? 1000.0 : (s.width > 180 ? 2000.0 : 4000.0); // Beschriftung ohne Überlappen
    for (var f = -_maxHz + 200; f < _maxHz; f += 200) {
      final major = f % 1000 == 0;
      c.drawLine(Offset(x(f), scaleH - (major ? 5 : 2.5)), Offset(x(f), scaleH), tick);
      if (f % every == 0) {
        final a = f.abs();
        final t = f == 0 ? '0' : '${f < 0 ? '−' : ''}${a >= 1000 ? '${(a / 1000).toStringAsFixed(a % 1000 == 0 ? 0 : 1)}k' : a.toInt()}';
        final tp = TextPainter(
          text: TextSpan(text: t, style: TextStyle(fontFamily: n8Mono, fontSize: fs, color: Colors.white)),
          textDirection: TextDirection.ltr,
        )..layout();
        final lx = (x(f) - tp.width / 2).clamp(1.0, s.width - tp.width - 1);
        tp.paint(c, Offset(lx, scaleH - 5 - tp.height));
      }
    }
    // Mitte (Träger) etwas kräftiger
    c.drawLine(Offset(mid, scaleH - 7), Offset(mid, scaleH), tick..strokeWidth = 1.5);
    // Durchlassbereich der Sprache als gelbe Klammer oben (±3 kHz, Lücke ±300 Hz wie beim Sprachfilter)
    final pb = Paint()
      ..color = const Color(0xFFFFE600)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    const y = 1.6;
    c.drawPath(
      Path()
        ..moveTo(x(-3000), y + 4)
        ..lineTo(x(-3000), y)
        ..lineTo(x(3000), y)
        ..lineTo(x(3000), y + 4)
        ..moveTo(mid, y)
        ..lineTo(mid, y + 3),
      pb,
    );
    // Senden: dünner Rahmen in Magenta, damit man RX/TX unterscheidet
    if (tx) {
      c.drawRect(area.deflate(.75), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = lcdTx.withValues(alpha: .8));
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
