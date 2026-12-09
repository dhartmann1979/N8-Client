// 1.44.0: Echte Displayauflösung des Geräts (Android liefert Pixel, Dichte und dpi) und die passende Ansicht dazu.
//
// Flutter rechnet in logischen Punkten (Pixel ÷ Dichte). Billige PoC-Geräte melden oft eine unpassende Dichte – ein
// 160×128-Display mit Dichte 0,75 wäre dann 213×171 Punkte groß und bekäme nicht die Mini-Ansicht, ein 240×320-Display mit
// Dichte 1,5 dagegen fälschlich doch. Darum entscheidet unter Android die echte Pixelzahl (und die Diagonale), welche
// Ansicht passt: Mini (Tastenbedienung), PoC (kleines Display), Handy oder Tablet.

import 'dart:math' as math;

enum ScreenClass { mini, poc, phone, tablet }

class DisplayInfo {
  final int widthPx, heightPx; // so, wie das Gerät gerade gehalten wird
  final double density; // Android: 1.0 = 160 dpi
  final double xdpi, ydpi; // vom Hersteller gemeldet (bei billigen Geräten oft ungenau)
  final int densityDpi;
  const DisplayInfo({
    required this.widthPx,
    required this.heightPx,
    this.density = 1,
    this.xdpi = 0,
    this.ydpi = 0,
    this.densityDpi = 160,
  });

  factory DisplayInfo.fromMap(Map<dynamic, dynamic> m) => DisplayInfo(
        widthPx: (m['widthPx'] as num?)?.toInt() ?? 0,
        heightPx: (m['heightPx'] as num?)?.toInt() ?? 0,
        density: (m['density'] as num?)?.toDouble() ?? 1,
        xdpi: (m['xdpi'] as num?)?.toDouble() ?? 0,
        ydpi: (m['ydpi'] as num?)?.toDouble() ?? 0,
        densityDpi: (m['densityDpi'] as num?)?.toInt() ?? 160,
      );

  bool get valid => widthPx > 0 && heightPx > 0;
  int get shortPx => math.min(widthPx, heightPx);
  int get longPx => math.max(widthPx, heightPx);

  /// Diagonale in Zoll; unplausible dpi-Angaben (unter 60 oder über 800) → aus der Dichte geschätzt.
  double get diagonalIn {
    double ok(double d) => d >= 60 && d <= 800 ? d : densityDpi.toDouble();
    final w = widthPx / ok(xdpi), h = heightPx / ok(ydpi);
    return math.sqrt(w * w + h * h);
  }

  /// Welche Ansicht passt – nach Pixeln, die Diagonale entscheidet nur zwischen Handy und Tablet bzw. bei Grenzfällen.
  ScreenClass get screenClass {
    if (shortPx <= 176 && longPx <= 240) return ScreenClass.mini; // 160×128, 128×160, 176×220
    if (shortPx <= 480 && longPx <= 640) return ScreenClass.poc; // 240×320, 320×480, 480×640
    if (shortPx <= 540 && longPx <= 960 && diagonalIn < 3.6) return ScreenClass.poc; // kleine PoC mit hoher Auflösung
    final shortDp = shortPx / (density <= 0 ? 1 : density);
    if (shortDp >= 600 || diagonalIn >= 7.0) return ScreenClass.tablet;
    return ScreenClass.phone;
  }

  String get classLabel => switch (screenClass) {
        ScreenClass.mini => 'Mini-Display (Tastenbedienung)',
        ScreenClass.poc => 'PoC-Display',
        ScreenClass.phone => 'Handy',
        ScreenClass.tablet => 'Tablet',
      };

  /// z. B. „160 × 128 px · 120 dpi · 1,8″“
  String get label => '$widthPx × $heightPx px · $densityDpi dpi · ${diagonalIn.toStringAsFixed(1).replaceAll('.', ',')}″';

  /// Pixelmaße in der Lage der Oberfläche (Hoch-/Querformat wie [logicalW]×[logicalH]).
  (double, double) oriented(double logicalW, double logicalH) =>
      logicalW >= logicalH ? (longPx.toDouble(), shortPx.toDouble()) : (shortPx.toDouble(), longPx.toDouble());

  Map<String, dynamic> toJson() =>
      {'widthPx': widthPx, 'heightPx': heightPx, 'density': density, 'xdpi': xdpi, 'ydpi': ydpi, 'densityDpi': densityDpi};
}
