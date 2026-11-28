// Designs des Funkgeräts (Gehäuse, Display, Schrift) – angelehnt an echte Hand- und Mobilfunkgeräte.
// Die Signalfarben bleiben überall gleich: Empfang blau, Senden magenta, Grün/Gelb/Rot nur für Zustände.

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class RadioSkin {
  final String id, name, note;

  // Gehäuse
  final List<Color> body; // Verlauf oben → unten
  final Color bodyBorder;
  final Color label; // Beschriftung auf dem Gehäuse („CLIENT · FRN“)
  final List<Color> badge; // Plakette „N8“
  final Color badgeText;
  final double radius;
  final BodyTexture texture;
  final Color screw;

  // Display
  final List<Color> lcd; // Hintergrund oben → unten
  final Color lcdBase; // ungefähre Mittelfarbe (für vorgemischte Verläufe)
  final Color lcdBorder;
  final Color text, bright, accent;
  final Color glow; // Lichthof oben links
  final double scan; // Deckkraft der Rasterzeilen (0 = aus)
  final bool segment; // 7-/14-Segment-Schrift für Uhr, Laufzeit, Rufzeichen
  final bool lightLcd; // helles Display mit dunkler Schrift
  final bool lightBody; // helles Gehäuse: dunkle Beschriftung

  const RadioSkin({
    required this.id,
    required this.name,
    required this.note,
    required this.body,
    required this.bodyBorder,
    required this.label,
    required this.badge,
    required this.badgeText,
    this.radius = 22,
    this.texture = BodyTexture.none,
    this.screw = const Color(0xFF8A919C),
    required this.lcd,
    required this.lcdBase,
    required this.lcdBorder,
    required this.text,
    required this.bright,
    required this.accent,
    required this.glow,
    this.scan = .025,
    this.segment = false,
    this.lightLcd = false,
    this.lightBody = false,
  });

  static RadioSkin byId(String id) => radioSkins.firstWhere((s) => s.id == id, orElse: () => radioSkins.first);
}

enum BodyTexture { none, brushed, rubber, wood }

const radioSkins = <RadioSkin>[
  RadioSkin(
    id: 'n8',
    name: 'N8 Nacht',
    note: 'Glas-Optik der N8-Portale, cyanfarbenes Display',
    body: [Color(0xEB2A3042), Color(0xF5141824)],
    bodyBorder: Color(0x1AFFFFFF),
    label: Color(0x9EFFFFFF),
    badge: [Color(0xFF5AC8FA), Color(0xFF2A8BD8)],
    badgeText: Color(0xFF0B1224),
    lcd: [Color(0xFF0A1A24), Color(0xFF07121B)],
    lcdBase: Color(0xFF09171F),
    lcdBorder: Color(0x405AC8FA),
    text: Color(0xFFCFEFFF),
    bright: Color(0xFFF4FBFF),
    accent: Color(0xFF8FDCFF),
    glow: Color(0x295AC8FA),
  ),
  RadioSkin(
    id: 'amber',
    name: 'Bernstein-LCD',
    note: 'Klassisches Funkgerät mit orange beleuchtetem Display und Segment-Ziffern',
    body: [Color(0xFF2E2F33), Color(0xFF151618)],
    bodyBorder: Color(0x22FFFFFF),
    label: Color(0xFFB9BCC2),
    badge: [Color(0xFFFFB74D), Color(0xFFE68A1E)],
    badgeText: Color(0xFF231200),
    texture: BodyTexture.rubber,
    lcd: [Color(0xFFFFB955), Color(0xFFF29A2E)],
    lcdBase: Color(0xFFF8A940),
    lcdBorder: Color(0xFF1A1206),
    text: Color(0xFF3A1F00),
    bright: Color(0xFF1C0E00),
    accent: Color(0xFF5A3000),
    glow: Color(0x55FFF3D6),
    scan: 0,
    segment: true,
    lightLcd: true,
  ),
  RadioSkin(
    id: 'green',
    name: 'Grün-LCD',
    note: 'Handfunkgerät mit grün hinterleuchtetem Display – wie aus den 90ern',
    body: [Color(0xFF26282A), Color(0xFF101112)],
    bodyBorder: Color(0x1FFFFFFF),
    label: Color(0xFFA9AFB6),
    badge: [Color(0xFF9CCC65), Color(0xFF689F38)],
    badgeText: Color(0xFF0E1E05),
    texture: BodyTexture.rubber,
    lcd: [Color(0xFFCDE7A8), Color(0xFF9FCB69)],
    lcdBase: Color(0xFFB6D98A),
    lcdBorder: Color(0xFF151A10),
    text: Color(0xFF1F3B0C),
    bright: Color(0xFF0F2405),
    accent: Color(0xFF2F5E14),
    glow: Color(0x44F4FFE6),
    scan: 0,
    segment: true,
    lightLcd: true,
  ),
  RadioSkin(
    id: 'oled',
    name: 'OLED Schwarz',
    note: 'Modernes Digitalfunkgerät: tiefschwarzes Display, gestochen scharfe Schrift',
    body: [Color(0xFF1D1E21), Color(0xFF0B0B0D)],
    bodyBorder: Color(0x26FFFFFF),
    label: Color(0xFF9EA4AD),
    badge: [Color(0xFFE6E9EE), Color(0xFFAEB4BD)],
    badgeText: Color(0xFF0B0B0D),
    texture: BodyTexture.brushed,
    radius: 18,
    lcd: [Color(0xFF000000), Color(0xFF040507)],
    lcdBase: Color(0xFF020304),
    lcdBorder: Color(0x33FFFFFF),
    text: Color(0xFFDCE3EA),
    bright: Color(0xFFFFFFFF),
    accent: Color(0xFF7FD3FF),
    glow: Color(0x00000000),
    scan: 0,
  ),
  RadioSkin(
    id: 'field',
    name: 'Feldfunk Oliv',
    note: 'Robustes Feldfunkgerät: olivgrünes Gehäuse, Phosphor-Display mit Rasterzeilen',
    body: [Color(0xFF4E5624), Color(0xFF2D3313)],
    bodyBorder: Color(0xFF6E7836),
    label: Color(0xFFDDE2C2),
    badge: [Color(0xFFC8CFA0), Color(0xFF8E9862)],
    badgeText: Color(0xFF1E230B),
    texture: BodyTexture.rubber,
    screw: Color(0xFFB8BE9C),
    radius: 14,
    lcd: [Color(0xFF071A0C), Color(0xFF031106)],
    lcdBase: Color(0xFF051609),
    lcdBorder: Color(0xFF1C2A12),
    text: Color(0xFF7CFC8E),
    bright: Color(0xFFC0FFC8),
    accent: Color(0xFF4FE07D),
    glow: Color(0x2E4FE07D),
    scan: .07,
    segment: true,
  ),
  RadioSkin(
    id: 'arctic',
    name: 'Arktis Weiß',
    note: 'Helles Gehäuse und blau-graues Display – wie aktuelle Mobilgeräte in Weiß',
    body: [Color(0xFFEDF1F5), Color(0xFFC7D0DA)],
    bodyBorder: Color(0xFFAEB8C4),
    label: Color(0xFF3D4958),
    badge: [Color(0xFF2E7DD1), Color(0xFF1B5FA8)],
    badgeText: Color(0xFFFFFFFF),
    texture: BodyTexture.brushed,
    screw: Color(0xFF8C97A5),
    lcd: [Color(0xFFE3EDF4), Color(0xFFC9DAE6)],
    lcdBase: Color(0xFFD6E4EE),
    lcdBorder: Color(0xFF7E8C9C),
    text: Color(0xFF223344),
    bright: Color(0xFF0B1826),
    accent: Color(0xFF1E6FB8),
    glow: Color(0x66FFFFFF),
    scan: 0,
    lightLcd: true,
    lightBody: true,
  ),
  RadioSkin(
    id: 'nixie',
    name: 'Röhre & Holz',
    note: 'Nostalgie: Nussbaum-Gehäuse und orange glühende Anzeige wie bei alten Röhrengeräten',
    body: [Color(0xFF6B4329), Color(0xFF3B2414)],
    bodyBorder: Color(0xFF8A5D3B),
    label: Color(0xFFF1D9B5),
    badge: [Color(0xFFD9B26C), Color(0xFF9C7433)],
    badgeText: Color(0xFF2A1A08),
    texture: BodyTexture.wood,
    screw: Color(0xFFD2B48C),
    radius: 16,
    lcd: [Color(0xFF140905), Color(0xFF0A0402)],
    lcdBase: Color(0xFF0F0603),
    lcdBorder: Color(0xFF4A2E1A),
    text: Color(0xFFFFA455),
    bright: Color(0xFFFFCB94),
    accent: Color(0xFFFF8A2A),
    glow: Color(0x33FF8A2A),
    scan: .03,
    segment: true,
  ),
];

/// Aktuelles Design (aus den Einstellungen; der App-Controller setzt es beim Laden und bei jeder Änderung).
RadioSkin radioSkin = radioSkins.first;

// ------------------------------------------------------------------ Kontrast auf dem Display
double _lin(double v) => v <= .03928 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
double _lum(Color c) => .2126 * _lin(c.r) + .7152 * _lin(c.g) + .0722 * _lin(c.b);

/// Kontrastverhältnis nach WCAG (1 … 21).
double contrastRatio(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

final _inkCache = <int, Color>{};

/// Farbe [c] so weit abdunkeln (helles Display) bzw. aufhellen (dunkles Display), dass sie auf beiden Farben des
/// Display-Verlaufs mindestens [min]:1 Kontrast hat – Farbton bleibt, Empfang bleibt blau, Senden magenta.
/// Text: 4,5 (WCAG AA); Grafik und Linien: 3.
Color lcdInk(Color c, {double min = 4.5}) {
  final k = radioSkin;
  final key = Object.hash(k.id, c.toARGB32(), min);
  final hit = _inkCache[key];
  if (hit != null) return hit;
  double worst(Color x) => k.lcd.map((b) => contrastRatio(x, b)).reduce(math.min);
  var h = HSLColor.fromColor(c.withValues(alpha: 1));
  var out = h.toColor();
  for (var i = 0; i < 60 && worst(out) < min; i++) {
    h = k.lightLcd
        ? h.withLightness((h.lightness - .02).clamp(0.0, 1.0)).withSaturation((h.saturation + .01).clamp(0.0, 1.0))
        : h.withLightness((h.lightness + .02).clamp(0.0, 1.0));
    out = h.toColor();
  }
  out = out.withValues(alpha: c.a);
  return _inkCache[key] = out;
}

/// Farbe [c] auf einem beliebigen Hintergrund [bg] lesbar machen (mindestens [min]:1), Farbton bleibt.
Color inkOn(Color c, Color bg, {double min = 4.5}) {
  final light = _lum(bg) > .35;
  var h = HSLColor.fromColor(c.withValues(alpha: 1));
  var out = h.toColor();
  for (var i = 0; i < 60 && contrastRatio(out, bg) < min; i++) {
    h = h.withLightness((h.lightness + (light ? -.02 : .02)).clamp(0.0, 1.0));
    out = h.toColor();
  }
  return out.withValues(alpha: c.a);
}

/// Signalfarben auf dem Display (Grafik): Empfang, Senden, gut, Achtung, schlecht.
Color get lcdRx => lcdInk(const Color(0xFF3D9BFF), min: 3);
Color get lcdTx => lcdInk(const Color(0xFFFF2DD1), min: 3);
