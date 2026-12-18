// Android Auto (1.83.0): das große Bild der Wiedergabe-Seite – im N8-Design selbst gezeichnet.
//
// Android Auto lässt Apps keine eigenen Bedienelemente zeichnen, zeigt aber das „Cover“ groß an. Der Client malt
// dorthin seine Funkanzeige (Stil, Farbe und Inhalt einstellbar) und schickt das Bild bei jeder Änderung neu.
// Dieselbe Zeichnung nutzt die Vorschau in den Einstellungen – was man dort sieht, sieht man im Auto.
//
//   Funkdisplay                 Großes Rufzeichen          N8-Karte
//   ┌ FRN QRV ──── 14:05 ┐      ┌──────────────────┐      ┌ N8 ─────────────── ┐
//   │ [3] OV Rhein   3/12 │      │                  │      │ ╭──────────────╮   │
//   │ DL1ABC              │      │     DL1ABC       │      │ │ ● EMPFANG    │   │
//   │ Peter · Berlin      │      │   ● Empfang 0:14 │      │ │ DL1ABC       │   │
//   │ Empfang        0:14 │      │                  │      │ │ Peter …      │   │
//   │ ▮▮▮▮▮▮▮▮▮▯▯▯▯▯▯▯▯▯  │      │ 3 · OV Rhein     │      │ ╰──────────────╯   │
//   │ B DO2XYZ · 14:03    │      └──────────────────┘      └────────────────────┘
//   └─────────────────────┘

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/car_auto.dart';

/// Kantenlänge des Bildes für Android Auto (quadratisch; Android Auto skaliert selbst).
const carArtSize = 480.0;

/// Farben für ein Bild – aus Einstellungen und Farbprofil abgeleitet.
class CarArtTheme {
  final Color accent;
  final Color bg, bg2, text, dim, panel;
  final bool light;
  final String? font;
  final ui.Image? logo;
  const CarArtTheme({
    required this.accent,
    required this.bg,
    required this.bg2,
    required this.text,
    required this.dim,
    required this.panel,
    this.light = false,
    this.font,
    this.logo,
  });

  static const rx = Color(0xFF31CA62);
  static const tx = Color(0xFFFF4040);
  static const amber = Color(0xFFFFB200);

  factory CarArtTheme.of(CarConfig c, {required Color profileAccent, String? font, ui.Image? logo}) {
    final a = carAccents[c.accent];
    final accent = a == null || a.$2 == 0 ? profileAccent : Color(a.$2);
    switch (c.background) {
      case 'light':
        return CarArtTheme(
            accent: accent,
            bg: const Color(0xFFF2F5FA),
            bg2: const Color(0xFFDCE6F3),
            text: const Color(0xFF0B1730),
            dim: const Color(0xFF4A5A75),
            panel: Colors.white,
            light: true,
            font: font,
            logo: logo);
      case 'black':
        return CarArtTheme(
            accent: accent,
            bg: Colors.black,
            bg2: Colors.black,
            text: Colors.white,
            dim: const Color(0xFF9CAABD),
            panel: const Color(0xFF0E1420),
            font: font,
            logo: logo);
      default:
        return CarArtTheme(
            accent: accent,
            bg: const Color(0xFF080C18),
            bg2: const Color(0xFF112443),
            text: Colors.white,
            dim: const Color(0xFF9CAABD),
            panel: const Color(0xFF102441),
            font: font,
            logo: logo);
    }
  }

  Color stateColor(CarRadio r) => switch (r) {
        CarRadio.rx => rx,
        CarRadio.tx => tx,
        CarRadio.connecting => amber,
        CarRadio.offline => dim,
        CarRadio.idle => accent,
      };
}

class CarArtPainter extends CustomPainter {
  final CarSnapshot s;
  final CarConfig c;
  final CarArtTheme t;
  const CarArtPainter(this.s, this.c, this.t);

  @override
  bool shouldRepaint(covariant CarArtPainter o) => o.s != s || o.c != c || o.t != t;

  @override
  void paint(Canvas canvas, Size size) {
    // Alles in 480er-Koordinaten zeichnen, dann auf die echte Größe skalieren
    final k = size.shortestSide / carArtSize;
    canvas.save();
    canvas.scale(k);
    const r = Rect.fromLTWH(0, 0, carArtSize, carArtSize);
    canvas.clipRect(r);
    switch (c.style) {
      case 'gross':
        _big(canvas);
      case 'karte':
        _card(canvas);
      default:
        _funk(canvas);
    }
    if (c.txBorder && s.radio == CarRadio.tx) {
      canvas.drawRect(
          r.deflate(7),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 14
            ..color = CarArtTheme.tx);
    }
    canvas.restore();
  }

  // ------------------------------------------------------------ Bausteine
  bool get _active => s.radio == CarRadio.rx || s.radio == CarRadio.tx;

  /// Text zeichnen; [maxW] verkleinert die Schrift, bis er passt. Liefert die Breite.
  double _text(Canvas cv, String txt, Offset at, double size, Color color,
      {FontWeight w = FontWeight.w600, double? maxW, TextAlign align = TextAlign.left, double spacing = 0, double minSize = 14}) {
    if (txt.isEmpty) return 0;
    var fs = size;
    TextPainter tp;
    while (true) {
      tp = TextPainter(
        text: TextSpan(text: txt, style: TextStyle(fontSize: fs, color: color, fontWeight: w, fontFamily: t.font, letterSpacing: spacing, height: 1.0)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: maxW ?? double.infinity);
      if (maxW == null || !tp.didExceedMaxLines || fs <= minSize) break;
      fs = math.max(minSize, fs * .9);
    }
    final dx = switch (align) {
      TextAlign.center => at.dx - tp.width / 2,
      TextAlign.right => at.dx - tp.width,
      _ => at.dx,
    };
    tp.paint(cv, Offset(dx, at.dy));
    return tp.width;
  }

  void _bg(Canvas cv, {bool glow = false}) {
    const r = Rect.fromLTWH(0, 0, carArtSize, carArtSize);
    // Grund + weicher heller Schein oben links (Verläufe zeichnete die Grafik mit harter Kante)
    cv.drawRect(r, Paint()..color = t.bg);
    _glow(cv, Offset.zero, carArtSize * 1.1, t.bg2, 1);
    if (glow) {
      final g = s.radio == CarRadio.idle ? t.accent : t.stateColor(s.radio);
      _glow(cv, const Offset(carArtSize * .82, carArtSize * .12), carArtSize * .75, g, t.light ? .22 : .30);
    }
  }

  /// Weicher Schein: weichgezeichneter Kreis. (Ein Verlauf ins Durchsichtige zeichnete in der Linux-/Android-Grafik
  /// eine harte, dunkle Kante.)
  void _glow(Canvas cv, Offset c, double radius, Color col, double alpha) {
    cv.drawCircle(
        c,
        radius * .55,
        Paint()
          ..color = col.withValues(alpha: alpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * .35));
  }

  void _chip(Canvas cv, Rect r, String txt, Color fill, Color fg, {double fs = 20}) {
    cv.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 4)), Paint()..color = fill);
    _text(cv, txt, Offset(r.center.dx, r.top + (r.height - fs) / 2), fs, fg, w: FontWeight.w700, align: TextAlign.center, spacing: .5);
  }

  /// Segment-Pegel wie im Funkdisplay: grün → bernstein → rot.
  void _meter(Canvas cv, Rect r, {int segs = 24}) {
    const gap = 4.0;
    final w = (r.width - gap * (segs - 1)) / segs;
    final lit = (s.level.clamp(0, 1) * segs).round();
    final tx = s.radio == CarRadio.tx;
    for (var i = 0; i < segs; i++) {
      final on = _active && i < lit;
      final c = i >= segs * .85 ? CarArtTheme.tx : (i >= segs * .65 ? CarArtTheme.amber : (tx ? CarArtTheme.tx : CarArtTheme.rx));
      cv.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(r.left + i * (w + gap), r.top, w, r.height), const Radius.circular(3)),
          Paint()..color = on ? c : (t.light ? const Color(0x1A0B1730) : const Color(0xFF1B2537)));
    }
  }

  String get _clock => '${s.now.hour.toString().padLeft(2, '0')}:${s.now.minute.toString().padLeft(2, '0')}';

  String get _bigText => switch (s.radio) {
        CarRadio.rx || CarRadio.tx => s.call,
        CarRadio.idle => s.channelLabel.isEmpty ? 'BEREIT' : s.channelLabel,
        CarRadio.connecting => 'VERBINDE',
        CarRadio.offline => 'GETRENNT',
      };

  // ------------------------------------------------------------ Stil „Funkdisplay“
  void _funk(Canvas cv) {
    _bg(cv);
    const pad = 26.0;
    const w = carArtSize - 2 * pad;
    // Statuszeile
    cv.drawRect(const Rect.fromLTWH(0, 0, carArtSize, 58), Paint()..color = t.light ? const Color(0xFFD5E3F5) : const Color(0xFF0D1C36));
    var x = pad;
    _chip(cv, Rect.fromLTWH(x, 13, 70, 32), 'FRN', s.online ? CarArtTheme.rx : const Color(0xFF5A5D62), Colors.white);
    x += 80;
    if (c.shows('qcode')) {
      final qc = switch (s.qcode) { 'QRT' => CarArtTheme.tx, 'QRL' => CarArtTheme.amber, _ => t.accent };
      _chip(cv, Rect.fromLTWH(x, 13, 70, 32), s.qcode, qc, Colors.white);
      x += 80;
    }
    if (s.muted) _chip(cv, Rect.fromLTWH(x, 13, 92, 32), 'TON AUS', const Color(0xFF5A5D62), Colors.white, fs: 17);
    if (c.shows('clock')) _text(cv, _clock, const Offset(carArtSize - pad, 14), 30, t.text, align: TextAlign.right, w: FontWeight.w700);

    var y = 78.0;
    // Kanalzeile
    if (c.shows('channel')) {
      var cx = pad;
      if (s.channelNo > 0) {
        final nw = s.channelNo > 9 ? 64.0 : 46.0;
        _chip(cv, Rect.fromLTWH(cx, y, nw, 42), '${s.channelNo}', t.accent, Colors.white, fs: 28);
        cx += nw + 12;
      }
      final right = s.channelCount > 0 && s.channelNo > 0 ? '${s.channelNo}/${s.channelCount}' : '';
      final rw = right.isEmpty ? 0.0 : 80.0;
      // Bereit: der Kanal steht schon groß darunter – hier dann der Server
      final row = s.radio == CarRadio.idle && s.channelLabel.isNotEmpty ? s.server : (s.channelLabel.isEmpty ? s.server : s.channelLabel);
      _text(cv, row, Offset(cx, y + 6), 30, t.text, maxW: carArtSize - pad - cx - rw, w: FontWeight.w700);
      if (right.isNotEmpty) _text(cv, right, Offset(carArtSize - pad, y + 10), 24, t.dim, align: TextAlign.right);
      y += 64;
    }
    // Sprecher groß
    final bigCol = switch (s.radio) {
      CarRadio.tx => CarArtTheme.tx,
      CarRadio.offline || CarRadio.connecting => t.dim,
      _ => t.text,
    };
    final bigSize = c.bigCall ? 104.0 : 86.0;
    _text(cv, _bigText, Offset(pad, y), bigSize, bigCol, w: FontWeight.w700, maxW: w, minSize: 34);
    y += bigSize + 12;
    if (c.shows('name')) {
      final sub = _active ? s.name : (s.radio == CarRadio.idle ? s.own : (s.radio == CarRadio.offline ? 'Kanal wählen oder Verbinden' : s.server));
      _text(cv, sub, Offset(pad, y), 28, t.dim, maxW: w, w: FontWeight.w400);
      y += 44;
    }
    // Trennlinie + Zustand
    final lineY = math.max(y + 4, 330.0);
    if (c.shows('state')) {
      cv.drawRect(Rect.fromLTWH(pad, lineY - 14, w, 2), Paint()..color = t.dim.withValues(alpha: .35));
      final sc = t.stateColor(s.radio);
      cv.drawCircle(Offset(pad + 9, lineY + 15), 9, Paint()..color = sc);
      _text(cv, s.stateText + (s.radio == CarRadio.idle && c.shows('count') && s.stations > 0 ? ' · ${s.stations} Stationen' : ''),
          Offset(pad + 28, lineY), 30, sc, w: FontWeight.w700, maxW: w - 120);
      if (_active) _text(cv, s.elapsedText, Offset(carArtSize - pad, lineY), 30, t.text, align: TextAlign.right, w: FontWeight.w700);
    }
    var by = lineY + 50;
    if (c.shows('level')) {
      _meter(cv, Rect.fromLTWH(pad, by, w, 30));
      by += 46;
    }
    if (c.shows('last') && s.last.isNotEmpty && by < carArtSize - 36) {
      _chip(cv, Rect.fromLTWH(pad, by, 34, 30), 'B', t.light ? const Color(0xFFB8C7DC) : const Color(0xFF293852), t.text, fs: 19);
      _text(cv, s.last, Offset(pad + 46, by + 3), 24, t.dim, maxW: w - 46, w: FontWeight.w400);
    }
  }

  // ------------------------------------------------------------ Stil „Großes Rufzeichen“
  void _big(Canvas cv) {
    _bg(cv, glow: true);
    const pad = 28.0;
    const w = carArtSize - 2 * pad;
    if (c.shows('clock')) _text(cv, _clock, const Offset(carArtSize - pad, 24), 30, t.dim, align: TextAlign.right, w: FontWeight.w600);
    if (c.shows('qcode')) {
      final qc = switch (s.qcode) { 'QRT' => CarArtTheme.tx, 'QRL' => CarArtTheme.amber, _ => t.accent };
      _chip(cv, const Rect.fromLTWH(pad, 22, 70, 34), s.qcode, qc, Colors.white);
    }
    final bigCol = switch (s.radio) {
      CarRadio.tx => CarArtTheme.tx,
      CarRadio.offline || CarRadio.connecting => t.dim,
      _ => t.text,
    };
    final size = c.bigCall ? 150.0 : 128.0;
    // von unten nach oben: Kanalzeile, Pegel, Zustand, Name – das Rufzeichen steht mittig im Rest
    var bottom = carArtSize - (c.shows('channel') ? 80.0 : 28.0);
    if (c.shows('level')) bottom -= 34;
    double? chipY;
    if (c.shows('state')) {
      chipY = bottom - 54;
      bottom = chipY - 12;
    }
    double? nameY;
    if (c.shows('name') && _active && s.name.isNotEmpty) {
      nameY = bottom - 32;
      bottom = nameY - 14;
    }
    const top = 70.0;
    final callY = top + math.max(0.0, (bottom - top - size) / 2);
    _text(cv, _bigText, Offset(carArtSize / 2, callY), size, bigCol, w: FontWeight.w700, maxW: w, align: TextAlign.center, minSize: 40);
    if (nameY != null) _text(cv, s.name, Offset(carArtSize / 2, nameY), 30, t.dim, maxW: w, align: TextAlign.center, w: FontWeight.w400);
    if (chipY != null) {
      final sc = t.stateColor(s.radio);
      final label = s.stateText.toUpperCase() + (_active ? '  ${s.elapsedText}' : '');
      final tw = _measure(label, 26) + 64;
      final r = Rect.fromCenter(center: Offset(carArtSize / 2, chipY + 25), width: tw, height: 50);
      cv.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(25)), Paint()..color = sc.withValues(alpha: t.light ? .18 : .22));
      cv.drawCircle(Offset(r.left + 26, r.center.dy), 8, Paint()..color = sc);
      _text(cv, label, Offset(r.left + 44, r.top + 12), 26, sc, w: FontWeight.w700);
    }
    if (c.shows('level')) _meter(cv, Rect.fromLTWH(pad, carArtSize - (c.shows('channel') ? 80.0 : 28.0) - 22, w, 16), segs: 32);
    if (c.shows('channel')) {
      final ch = s.radio == CarRadio.idle ? s.server : [if (s.channelNo > 0) '${s.channelNo}', s.channelLabel.isEmpty ? s.server : s.channelLabel].join(' · ');
      final cnt = c.shows('count') && s.stations > 0 ? '${s.stations} Stationen' : '';
      _text(cv, ch, const Offset(pad, carArtSize - 66), 30, t.text, maxW: w - (cnt.isEmpty ? 0 : 160), w: FontWeight.w700);
      if (cnt.isNotEmpty) _text(cv, cnt, const Offset(carArtSize - pad, carArtSize - 62), 24, t.dim, align: TextAlign.right, w: FontWeight.w400);
    }
  }

  double _measure(String txt, double fs) {
    final tp = TextPainter(
      text: TextSpan(text: txt, style: TextStyle(fontSize: fs, fontWeight: FontWeight.w700, fontFamily: t.font)),
      textDirection: TextDirection.ltr,
    )..layout();
    return tp.width;
  }

  // ------------------------------------------------------------ Stil „N8-Karte“
  void _card(Canvas cv) {
    _bg(cv, glow: true);
    // zweiter Schein unten links
    _glow(cv, const Offset(carArtSize * .1, carArtSize * .95), carArtSize * .6, t.accent, t.light ? .14 : .2);
    const pad = 24.0;
    // Kopf: Logo + „N8 Client“ + Uhr
    var hx = pad;
    if (t.logo != null) {
      final l = t.logo!;
      paintImage(canvas: cv, rect: const Rect.fromLTWH(pad, 20, 44, 44), image: l, filterQuality: FilterQuality.medium);
      hx += 56;
    }
    _text(cv, 'N8 Client', Offset(hx, 28), 26, t.text, w: FontWeight.w700);
    if (c.shows('clock')) _text(cv, _clock, const Offset(carArtSize - pad, 28), 26, t.dim, align: TextAlign.right);
    // Glas-Karte
    const card = Rect.fromLTWH(pad, 82, carArtSize - 2 * pad, 272);
    final rr = RRect.fromRectAndRadius(card, const Radius.circular(28));
    cv.drawRRect(rr, Paint()..color = t.light ? Colors.white.withValues(alpha: .72) : Colors.white.withValues(alpha: .07));
    cv.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = t.light ? const Color(0x1F0B1730) : Colors.white.withValues(alpha: .14));
    final sc = t.stateColor(s.radio);
    const ix = pad + 26;
    const iw = carArtSize - 2 * pad - 52;
    var y = card.top + 24;
    if (c.shows('state')) {
      cv.drawCircle(Offset(ix + 8, y + 13), 8, Paint()..color = sc);
      _text(cv, s.stateText.toUpperCase(), Offset(ix + 26, y + 1), 24, sc, w: FontWeight.w700, spacing: 1.5);
      if (_active) _text(cv, s.elapsedText, Offset(ix + iw, y + 1), 24, t.text, align: TextAlign.right, w: FontWeight.w700);
      y += 46;
    }
    final bigCol = s.radio == CarRadio.tx ? CarArtTheme.tx : (s.online ? t.text : t.dim);
    final size = c.bigCall ? 92.0 : 78.0;
    _text(cv, _bigText, Offset(ix, y), size, bigCol, w: FontWeight.w700, maxW: iw, minSize: 30);
    y += size + 14;
    if (c.shows('name')) {
      _text(cv, _active ? s.name : (s.radio == CarRadio.idle ? s.own : s.server), Offset(ix, y), 26, t.dim, maxW: iw, w: FontWeight.w400);
      y += 42;
    }
    if (c.shows('level')) _meter(cv, Rect.fromLTWH(ix, card.bottom - 44, iw, 18), segs: 28);
    // Fuß: Kanal + Chips
    var fy = card.bottom + 22;
    if (c.shows('channel')) {
      var fx = pad;
      if (s.channelNo > 0) {
        _chip(cv, Rect.fromLTWH(fx, fy, 44, 40), '${s.channelNo}', t.accent, Colors.white, fs: 24);
        fx += 56;
      }
      _text(cv, s.radio == CarRadio.idle || s.channelLabel.isEmpty ? s.server : s.channelLabel, Offset(fx, fy + 6), 28, t.text, maxW: carArtSize - pad - fx, w: FontWeight.w700);
      fy += 52;
    }
    final chips = <(String, Color)>[
      if (c.shows('qcode')) (s.qcode, switch (s.qcode) { 'QRT' => CarArtTheme.tx, 'QRL' => CarArtTheme.amber, _ => t.accent }),
      if (c.shows('count') && s.stations > 0) ('${s.stations} Stationen', t.light ? const Color(0xFF4A5A75) : const Color(0xFF293852)),
      if (s.muted) ('Ton aus', const Color(0xFF5A5D62)),
    ];
    var cx = pad;
    for (final ch in chips) {
      final cw = _measure(ch.$1, 19) + 26;
      if (cx + cw > carArtSize - pad || fy > carArtSize - 30) break;
      _chip(cv, Rect.fromLTWH(cx, fy, cw, 30), ch.$1, ch.$2, Colors.white, fs: 19);
      cx += cw + 8;
    }
  }
}

/// Bild für Android Auto als PNG (480 × 480).
Future<Uint8List?> renderCarArt(CarSnapshot s, CarConfig c, CarArtTheme t) async {
  final rec = ui.PictureRecorder();
  final cv = Canvas(rec);
  CarArtPainter(s, c, t).paint(cv, const Size(carArtSize, carArtSize));
  final pic = rec.endRecording();
  final img = await pic.toImage(carArtSize.toInt(), carArtSize.toInt());
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  pic.dispose();
  return data?.buffer.asUint8List();
}

/// Das Bild als Widget (Vorschau in den Einstellungen).
class CarArt extends StatelessWidget {
  final CarSnapshot s;
  final CarConfig c;
  final CarArtTheme t;
  final double size;
  const CarArt(this.s, this.c, this.t, {super.key, this.size = 240});
  @override
  Widget build(BuildContext context) => SizedBox.square(dimension: size, child: CustomPaint(painter: CarArtPainter(s, c, t)));
}
