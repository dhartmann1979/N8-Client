// Funk-Seite der Mini-Ansicht im N8-GD-88-Stil (1.46.0) – reine Darstellung ohne AppController.
//
// MiniShell füllt [MiniFunkData] aus dem laufenden Client; „Gerät programmieren“ (N8 CPS) zeigt mit
// [MiniFunkPreview] dieselbe Darstellung als Vorschau der gewählten Anordnung (Bereit / Empfang / Senden).
//
//   ┌ zZz [FRN][QRV] ───── ◠ 4G▟ ▭ 78% 14:05 ┐  Statuszeile (blau): rechts WLAN, Mobilfunk, Akku, Uhr
//   │ Server bzw. 3 Kanalname              3/12 │  Kanalzeile
//   │ 3 DL1ABC                                  │  Sprecher groß
//   │ Peter · Berlin                            │
//   │ [Android] [2m] [DE]                       │  Kennzeichen
//   │ ───────────────────────────────────────── │
//   │ Empfang                              0:14 │  Zustand + Zeit
//   │ ───────────────────────────────────────── │
//   │ [S] ▮▮▮▮▮▮▮▮▮▮▮▮▮▮▯▯▯▯▯          S9+9    │  S-Meter / MIC
//   │ [B] DO2XYZ Anna                  vor 3 min │  zuletzt gehört
//   └ Menü         Funk 1/5            Zurück   ┘  Softkeys

import 'package:material_ui/material_ui.dart';

import '../../core/mini_layout.dart';
import '../../theme/n8_theme.dart';
import 'mini_meter.dart';

/// Zustände der Vorschau in der CPS.
enum MiniDemoState { idle, rx, tx }

class MiniBadge {
  final String text;
  final Color fg;
  const MiniBadge(this.text, {this.fg = Colors.white});
}

/// Inhalt des Sprecher-Blocks (schon fertig aufbereitet).
class MiniSpeaker {
  final String? prefix; // blaue Nummer vor dem großen Text (Kanal bzw. Stationsnummer)
  final String big;
  final Color bigColor;
  final String detail;
  final List<MiniBadge> badges;
  final String state;
  final Color stateColor;
  final String time;
  final String sub;
  const MiniSpeaker({
    this.prefix,
    required this.big,
    this.bigColor = Colors.white,
    this.detail = '',
    this.badges = const [],
    required this.state,
    this.stateColor = GdColors.green,
    this.time = '',
    this.sub = '',
  });
}

/// Alles, was Statuszeile und Funk-Seite zeigen.
class MiniFunkData {
  // Statuszeile
  final String hdrState; // RUHE, RX, TX, AUS, ···
  final String qCode;
  final int status; // 0 QRV, 1 QRL, 2 QRT
  final bool locked;
  final int battery; // −1 = unbekannt
  final bool charging;
  final DateTime now;
  // 1.57.0: Empfang Mobilfunk (−1 = keine SIM/unbekannt → ausgeblendet) mit Netzart (2G–5G, leer = unbekannt) und
  // WLAN (−2 = aus/nicht vorhanden → ausgeblendet, −1 = an, aber nicht verbunden, 0–4 = Stärke)
  final int cell;
  final String cellGen;
  final int wifi;
  final bool bt; // 1.67.0: Bluetooth in Benutzung (Headset, PTT-Taste, SPP)
  final int gps; // 1.67.0: 0 = Standort nicht in Benutzung, 1 = sucht, 2 = Position ok
  // Kanalzeile
  final String? chNum;
  final String chLabel;
  final bool chAmber;
  final String chPos;
  // Sprecher, Pegel
  final MiniSpeaker speaker;
  final bool tx, rx;
  final double Function()? level;
  final double? fixedLevel;
  // „B“ und „Heute“
  final String last, lastAgo, today;
  /// Hinweis in der Mitte (z. B. verfügbares Update), leer = keiner.
  final String notice;
  const MiniFunkData({
    required this.hdrState,
    this.qCode = 'QRV',
    this.status = 0,
    this.locked = false,
    this.battery = -1,
    this.charging = false,
    required this.now,
    this.cell = -1,
    this.cellGen = '',
    this.wifi = -2,
    this.bt = false,
    this.gps = 0,
    this.chNum,
    required this.chLabel,
    this.chAmber = false,
    this.chPos = '',
    required this.speaker,
    this.tx = false,
    this.rx = false,
    this.level,
    this.fixedLevel,
    this.last = '',
    this.lastAgo = '',
    this.today = '',
    this.notice = '',
  });

  /// Feste Vorführdaten (CPS-Vorschau, Tests).
  factory MiniFunkData.demo(MiniDemoState s, {DateTime? now}) {
    final t = now ?? DateTime(2026, 12, 9, 14, 5);
    return switch (s) {
      MiniDemoState.rx => MiniFunkData(
        hdrState: 'RX',
        battery: 78,
        now: t,
        cell: 3,
        cellGen: '4G',
        wifi: 3,
        bt: true,
        gps: 2,
        chNum: '3',
        chLabel: 'Allgemein',
        chPos: '3/12',
        rx: true,
        fixedLevel: -9,
        speaker: const MiniSpeaker(
          big: 'DL1ABC',
          detail: 'Peter · Berlin',
          badges: [
            MiniBadge('Android'),
            MiniBadge('2m'),
            MiniBadge('DE', fg: GdColors.dim),
          ],
          state: 'Empfang',
          time: '0:14',
          sub: 'zuletzt 13:42 · 3× heute',
        ),
        last: 'DO2XYZ Anna',
        lastAgo: 'vor 3 min',
        today: '12× · 8:31 · TX 1:05',
      ),
      MiniDemoState.tx => MiniFunkData(
        hdrState: 'TX',
        battery: 78,
        now: t,
        cell: 3,
        cellGen: '4G',
        wifi: 3,
        bt: true,
        gps: 2,
        chNum: '3',
        chLabel: 'Allgemein',
        chPos: '3/12',
        tx: true,
        fixedLevel: -12,
        speaker: const MiniSpeaker(
          big: 'DB0N8',
          detail: '→ Allgemein',
          badges: [
            MiniBadge('7 ●'),
          ],
          state: 'SPRICHT',
          stateColor: GdColors.red,
          time: '0:02',
          sub: '2:58 übrig von 3:00',
        ),
        last: 'DL1ABC Peter',
        lastAgo: 'jetzt',
        today: '12× · 8:31 · TX 1:05',
      ),
      MiniDemoState.idle => MiniFunkData(
        hdrState: 'RUHE',
        battery: 78,
        now: t,
        cell: 3,
        cellGen: '4G',
        wifi: 3,
        bt: true,
        gps: 2,
        chLabel: 'N8 FRN-Server',
        chPos: '3/12',
        fixedLevel: -80,
        speaker: const MiniSpeaker(
          prefix: '3',
          big: 'Allgemein',
          detail: '7 Stationen im Kanal',
          state: 'Bereit · PTT frei',
        ),
        last: 'DL1ABC Peter',
        lastAgo: 'vor 2 min',
        today: '12× · 8:31 · TX 1:05',
      ),
    };
  }
}

TextStyle _gd(double k, double size, {Color color = Colors.white, FontWeight weight = FontWeight.w600, bool mono = false}) =>
    TextStyle(fontFamily: mono ? n8Mono : null, fontSize: size * k, fontWeight: weight, color: color, height: 1.1);

const _ink = Color(0xFF06101E);

/// Höhe aller Symbole rechts in der Statuszeile (WLAN, Mobilfunk, Akku) – gleiche Ober- und Unterkante.
const double _iconH = 8; // gerade Zahl: in der 14 px hohen Zeile genau mittig auf ganzen Pixeln

/// Blaue Statuszeile wie am N8-GD-88.
class MiniStatusBar extends StatelessWidget {
  final MiniFunkData d;
  final MiniLayout layout;
  final double k;
  const MiniStatusBar(this.d, {super.key, required this.layout, this.k = 1});

  @override
  Widget build(BuildContext context) {
    final mono = TextStyle(fontFamily: n8Mono, fontSize: 9 * k, fontWeight: FontWeight.w800, color: _ink, height: 1);
    final (chipBg, chipFg) = switch (d.hdrState) {
      'TX' => (GdColors.red, Colors.white),
      'RX' => (GdColors.green, _ink),
      'RUHE' => (_ink, GdColors.blue),
      _ => (_ink, GdColors.dim),
    };
    final left = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1.61.0 (Daniel): Zustandschip mit fester Breite und Höhe – zZz, RX, TX, AUS und ··· gleich groß, nichts springt
        Container(
          width: 20 * k,
          height: 11 * k,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: chipBg, borderRadius: BorderRadius.circular(3 * k)),
          child: Text(
            d.hdrState == 'RUHE' ? 'zZz' : d.hdrState,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            style: mono.copyWith(color: chipFg, fontSize: 8.5 * k, fontWeight: FontWeight.w900),
          ),
        ),
        // 1.63.0 (Daniel): FRN und QRV stehen wieder als Kästchen im Funkdisplay (MiniFunkBody), nicht hier
        if (d.locked) ...[SizedBox(width: 3 * k), Icon(Icons.lock, size: 9 * k, color: _ink)],
      ],
    );
    // 1.59.0 (Daniel): links zZz/RX/TX · FRN · QRV (+ Schloss), dann Lücke, rechts WLAN · Mobilfunk · Akku · Uhrzeit
    // 1.64.0 (Daniel: „Statusleiste mehr aufräumen und Symbole ordentlicher anreihen“): rechts eine ruhige Reihe –
    // jedes Element ein eigener Block mit GLEICHEM Abstand, alle Symbole 7 px hoch auf einer Mitte, alle Texte in
    // derselben Schrift (Prozent und Uhr gleich groß), Zeichnungen auf ganze Pixel gerundet (scharf auf 160×128).
    final txt = mono.copyWith(fontSize: 8 * k, height: 1, fontWeight: FontWeight.w800);
    final items = <Widget>[
      // 1.67.0 (Daniel): Standort und Bluetooth nur, solange sie benutzt werden – vor WLAN
      if (layout.opt('gps') && d.gps > 0)
        SizedBox(width: 6 * k, height: _iconH * k, child: CustomPaint(painter: GlyphPainter.gps(d.gps == 2, _ink))),
      if (layout.opt('bt') && d.bt)
        SizedBox(width: 6 * k, height: _iconH * k, child: CustomPaint(painter: GlyphPainter.bt(_ink))),
      if (layout.opt('wifi') && d.wifi >= -1)
        SizedBox(width: 9 * k, height: _iconH * k, child: CustomPaint(painter: SignalPainter.wifi(d.wifi, _ink))),
      if (layout.opt('cell') && d.cell >= 0)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (d.cellGen.isNotEmpty) ...[
              _px(Text(d.cellGen, maxLines: 1, softWrap: false, style: txt.copyWith(fontSize: 7 * k, fontWeight: FontWeight.w900))),
              SizedBox(width: 1 * k),
            ],
            SizedBox(width: 8 * k, height: _iconH * k, child: CustomPaint(painter: SignalPainter.cell(d.cell, _ink))),
          ],
        ),
      if (layout.opt('battery') && d.battery >= 0)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _battery(),
            SizedBox(width: 2 * k),
            _px(Text('${d.battery}%', maxLines: 1, softWrap: false, style: txt)),
          ],
        ),
      if (layout.opt('clock')) _px(Text(_hhmm(d.now), maxLines: 1, softWrap: false, style: txt)),
    ];
    final right = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < items.length; i++) ...[if (i > 0) SizedBox(width: 4 * k), items[i]],
      ],
    );
    return Container(
      height: 14 * k,
      padding: EdgeInsets.symmetric(horizontal: 2 * k),
      color: GdColors.blue,
      // passt immer: bei breiter Schrift wird die Zeile verkleinert statt abgeschnitten
      child: LayoutBuilder(
        builder: (_, c) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: c.maxWidth),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                left,
                SizedBox(width: 4 * k),
                right,
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Breite auf ganze Pixel aufrunden, damit alles rechts davon scharf (nicht zwischen zwei Pixeln) gezeichnet wird.
  Widget _px(Widget w) => IntrinsicWidth(stepWidth: 1, child: w);

  Widget _battery() {
    final p = d.battery.clamp(0, 100);
    final c = d.charging ? const Color(0xFF0B7A33) : (p <= 15 ? const Color(0xFFB00000) : _ink);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 13 * k,
          height: _iconH * k,
          padding: EdgeInsets.all(1 * k),
          decoration: BoxDecoration(
            border: Border.all(color: _ink, width: (1 * k).roundToDouble()),
            borderRadius: BorderRadius.circular(1 * k),
          ),
          alignment: Alignment.centerLeft,
          // Füllung auf ganze Pixel (innen 13 − 2×Rand − 2×Abstand = 9 px)
          child: SizedBox(width: ((9 * k) * p / 100).roundToDouble().clamp(1 * k, 9 * k), height: double.infinity, child: ColoredBox(color: c)),
        ),
        Container(width: 1 * k, height: 4 * k, color: _ink),
      ],
    );
  }
}

/// 1.57.0: kleine Empfangsanzeigen der Statuszeile, gezeichnet statt Icons, damit sie bei 8 px noch scharf sind.
/// Mobilfunk: vier ansteigende Balken (Stufe 0–4). WLAN: Punkt und drei Bögen (Stufe 0–4); −1 = nicht verbunden
/// (alles blass mit Querstrich).
class SignalPainter extends CustomPainter {
  final bool isWifi;
  final int level;
  final Color color;
  const SignalPainter.cell(this.level, this.color) : isWifi = false;
  const SignalPainter.wifi(this.level, this.color) : isWifi = true;

  @override
  void paint(Canvas canvas, Size size) {
    final on = Paint()..color = color;
    final off = Paint()..color = color.withValues(alpha: .25);
    final w = size.width, h = size.height;
    if (!isWifi) {
      // vier Balken auf ganze Pixel: Breite und Lücke je ein Viertel, Höhen 2/7 … 7/7
      final step = (w / 4).floorToDouble().clamp(1.0, 100.0);
      final bw = (step * .6).roundToDouble().clamp(1.0, step);
      for (var i = 0; i < 4; i++) {
        final bh = (h * (i + 1.5) / 4.5).roundToDouble().clamp(1.0, h);
        canvas.drawRect(Rect.fromLTWH(i * step, h - bh, bw, bh), i < level ? on : off);
      }
      return;
    }
    // WLAN: Fächer von unten Mitte; lit = Anzahl leuchtender Teile (Punkt + 3 Bögen)
    final lit = level < 0 ? 0 : level.clamp(1, 4);
    final c = Offset(w / 2, h * .98);
    final sw = (h * .15).roundToDouble().clamp(1.0, 100.0); // ganze Pixel = scharf
    for (var i = 0; i < 4; i++) {
      final p = (i < lit ? on : off);
      if (i == 0) {
        canvas.drawCircle(c.translate(0, -sw * .6), sw * .85, p);
        continue;
      }
      final r = h * (.12 + i * .29);
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), -3.14159 * .78, 3.14159 * .56, false, p);
    }
    if (level < 0) {
      canvas.drawLine(Offset(w * .12, h * .1), Offset(w * .88, h * .95), Paint()
        ..color = color
        ..strokeWidth = sw * .8);
    }
  }

  @override
  bool shouldRepaint(SignalPainter old) => old.level != level || old.isWifi != isWifi || old.color != color;
}

/// 1.67.0: kleine Zeichen der Statuszeile – Bluetooth-Rune und Standort-Nadel (gefüllt = Position da, hohl = sucht),
/// auf ganze Pixel gezeichnet wie die Empfangsanzeigen.
class GlyphPainter extends CustomPainter {
  final String kind;
  final bool fix;
  final Color color;
  const GlyphPainter.bt(this.color) : kind = 'bt', fix = true;
  const GlyphPainter.gps(this.fix, this.color) : kind = 'gps';

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final sw = (h / 8).roundToDouble().clamp(1.0, 100.0);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeCap = StrokeCap.square
      ..strokeJoin = StrokeJoin.miter;
    if (kind == 'bt') {
      // ᛒ: senkrechter Strich, rechts zwei Spitzen, links die gekreuzten Schrägen
      final x = (w / 2).floorToDouble() + sw / 2, t = sw / 2, b = h - sw / 2, r = w - sw / 2, l = sw / 2;
      final q1 = h * .28, q3 = h * .72;
      canvas.drawPath(
        Path()
          ..moveTo(l, q1)
          ..lineTo(r, q3)
          ..lineTo(x, b)
          ..lineTo(x, t)
          ..lineTo(r, q1)
          ..lineTo(l, q3),
        p,
      );
      return;
    }
    // Standort-Nadel: Kopf als Kreis, Spitze unten
    final cx = w / 2, rr = w / 2 - sw / 2, cy = rr + sw / 2;
    final path = Path()
      ..addArc(Rect.fromCircle(center: Offset(cx, cy), radius: rr), 2.6, 4.2)
      ..lineTo(cx, h - sw / 2)
      ..close();
    if (fix) {
      canvas.drawPath(path, Paint()..color = color);
      canvas.drawCircle(Offset(cx, cy), (rr * .4).clamp(.5, 100), Paint()..color = GdColors.blue);
    } else {
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(GlyphPainter o) => o.kind != kind || o.fix != fix || o.color != color;
}

String _hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Inhalt der Funk-Seite im Stil des Display-Entwurfs (1.49.0): durchgehend Monospace, oben Kanalgruppe mit Position,
/// großer Kanal- bzw. Sprechername, Ziel-/Detailzeile und Kästchen, in der Mitte Zustand bzw. zuletzt gehört und
/// Hinweise (z. B. Update), unten fest das S-Meter in einem eigenen Feld.
class MiniFunkBody extends StatelessWidget {
  final MiniFunkData d;
  final MiniLayout layout;
  final double k;
  const MiniFunkBody(this.d, {super.key, required this.layout, this.k = 1});

  bool get _offline => d.hdrState == 'AUS' || d.hdrState == '···';

  Widget _sep() => Container(height: 1, margin: EdgeInsets.symmetric(vertical: 1.5 * k), color: GdColors.badge);

  Widget _line(String t, Color c, {double size = 7.5, FontWeight weight = FontWeight.w600}) => Text(
    t,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: _gd(k, size, color: c, weight: weight, mono: true),
  );

  /// Kästchen wie „TS1 CC1 1W“ im Entwurf.
  Widget _badge(MiniBadge b) => Container(
    margin: EdgeInsets.only(right: 2 * k),
    padding: EdgeInsets.symmetric(horizontal: 2 * k),
    height: 9.5 * k,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: GdColors.badge, borderRadius: BorderRadius.circular(1 * k)),
    child: Text(
      b.text,
      maxLines: 1,
      style: _gd(k, 7.5, color: b.fg, weight: FontWeight.w700, mono: true).copyWith(height: 1),
    ),
  );

  /// Kanalgruppe (in Ruhe der Server) und rechts die Position „3/16“.
  Widget _channel() => Row(
    children: [
      if (d.chNum != null)
        Text('${d.chNum} ', style: _gd(k, 8.5, color: d.chAmber ? GdColors.amber : GdColors.blue, weight: FontWeight.w700, mono: true)),
      Expanded(
        child: Text(
          d.chLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _gd(k, 8.5, color: d.chAmber ? GdColors.amber : Colors.white, weight: FontWeight.w600, mono: true),
        ),
      ),
      if (d.chPos.isNotEmpty) Text(d.chPos, style: _gd(k, 8.5, color: GdColors.dim, weight: FontWeight.w600, mono: true)),
    ],
  );

  /// Großer Name mit blauer Nummer, Detail- bzw. Zielzeile und Kästchen.
  List<Widget> _head() {
    final s = d.speaker;
    final bigStyle = _gd(k, 14, color: s.bigColor, weight: FontWeight.w700, mono: true).copyWith(height: 1.1, letterSpacing: -.3 * k);
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          if (s.prefix != null) Text('${s.prefix} ', style: _gd(k, 10, color: GdColors.blue, weight: FontWeight.w700, mono: true)),
          // 1.61.0 (Daniel): feste Schriftgröße in allen Zuständen (früher verkleinert bei langen Namen) – zu lange
          // Namen werden abgeschnitten statt kleiner
          Expanded(
            child: Text(s.big, maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: bigStyle),
          ),
        ],
      ),
      if (s.detail.isNotEmpty) _line(s.detail, Colors.white, size: 9, weight: FontWeight.w700),
      // 1.63.0 (Daniel): FRN und Betriebsart als Kästchen zurück ins Funkdisplay – immer vorn in der Kästchenzeile.
      // Die Zeile ist in Ruhe, Empfang und Senden immer da, damit sich die Seite beim Wechsel nicht verschiebt.
      SizedBox(height: 1 * k),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        child: Row(
          children: [
            // 1.71.0: ohne Verbindung grau – FRN/QRV gelten erst, wenn der Client verbunden ist
            _badge(MiniBadge('FRN', fg: _offline ? GdColors.grey : GdColors.blue)),
            if (layout.opt('qcode'))
              _badge(MiniBadge(d.qCode,
                  fg: _offline ? GdColors.grey : (d.status == 0 ? GdColors.green : (d.status == 2 ? GdColors.red : GdColors.amber)))),
            for (final b in s.badges) _badge(b),
          ],
        ),
      ),
    ];
  }

  /// Mitte: Zustand mit Zeit (Empfang, SPRICHT, PTT gesperrt …), darunter die Unterzeile.
  List<Widget> _state() {
    final s = d.speaker;
    // in Ruhe steht „Bereit“ schon im QRV-Kästchen – die Mitte bleibt für „zuletzt gehört“ und Hinweise frei
    if (s.state.isEmpty) return const [];
    return [
      Row(
        children: [
          Expanded(child: _line(s.state, s.stateColor, size: 9.5, weight: FontWeight.w800)),
          if (s.time.isNotEmpty) Text(s.time, style: _gd(k, 9.5, weight: FontWeight.w800, mono: true)),
        ],
      ),
      if (s.sub.isNotEmpty) _line(s.sub, GdColors.dim, size: 7.5),
    ];
  }

  Widget _meter() {
    final db = layout.options['meterScale'] == 'db';
    final peak = layout.opt('peak');
    final m = d.fixedLevel != null || d.level == null
        ? MiniMeter(key: ValueKey('m${d.tx}${d.rx}'), fixed: d.fixedLevel ?? -90, mic: d.tx, db: db, peak: peak && (d.tx || d.rx), k: k)
        : MiniMeter(key: ValueKey('m${d.tx}'), read: d.level, mic: d.tx, db: db, peak: peak, k: k);
    // eigenes Feld wie im Entwurf: dunkelblau mit heller Kante oben
    return Container(
      padding: EdgeInsets.fromLTRB(1.5 * k, 1 * k, 1.5 * k, 1.5 * k),
      decoration: BoxDecoration(
        color: GdColors.panel.withValues(alpha: .55),
        border: Border(top: BorderSide(color: GdColors.blue.withValues(alpha: .8), width: 1)),
      ),
      // 1.67.0: eigene Zeichenebene – der Pegel malt bis zu 60× je Sekunde nur sich selbst neu, nicht das ganze
      // Display (auf schwachen PoC-Geräten der Hauptgrund für eine träge Anzeige)
      child: RepaintBoundary(child: m),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = <Widget>[], mid = <Widget>[];
    Widget? meter;
    for (final w in layout.funk) {
      switch (w) {
        case 'channel':
          top.add(_channel());
        case 'speaker':
          top.addAll(_head());
          mid.addAll(_state());
        case 'meter':
          meter = _meter();
        case 'lastHeard':
          mid.add(
            d.last.isEmpty
                ? _line(d.tx || d.rx ? '' : 'Noch keine Rufe gehört', GdColors.dim, size: 8.5)
                : Row(
                    children: [
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: 'Zuletzt ', style: _gd(k, 8.5, color: GdColors.dim, mono: true)),
                              TextSpan(text: d.last, style: _gd(k, 8.5, weight: FontWeight.w700, mono: true)),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (d.lastAgo.isNotEmpty) Text(' ${d.lastAgo}', style: _gd(k, 7.5, color: GdColors.dim, mono: true)),
                    ],
                  ),
          );
        case 'today':
          mid.add(_line('Heute ${d.today}', GdColors.dim));
        case 'hints':
          mid.add(_line('▲▼ Kanal  OK Menü  ◀▶ Seite', GdColors.dim));
      }
    }
    if (d.notice.isNotEmpty) {
      // z. B. „Update 1.49.0 · Menü › System“ – fällt auf, ohne zu stören
      mid.insert(
        0,
        Container(
          padding: EdgeInsets.symmetric(horizontal: 2 * k),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: GdColors.amber, width: 2 * k)),
            color: GdColors.amber.withValues(alpha: .12),
          ),
          child: _line(d.notice, GdColors.amber, size: 8, weight: FontWeight.w700),
        ),
      );
    }
    if (top.isEmpty && mid.isEmpty && meter == null) top.add(_channel());
    final col = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: top),
        if (mid.isNotEmpty || top.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [if (top.isNotEmpty) _sep(), ...mid],
          ),
        ?meter,
      ],
    );
    return LayoutBuilder(
      builder: (_, c) => Align(
        alignment: Alignment.topLeft,
        child: FittedBox(
          // zu viele Module oder große Schrift: verkleinern statt überlaufen
          fit: BoxFit.scaleDown,
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: c.maxWidth, maxWidth: c.maxWidth, minHeight: c.maxHeight),
            child: col,
          ),
        ),
      ),
    );
  }
}

/// Softkey-Leiste wie im Entwurf: „OK Menü  * Status“ links, rechts Seite bzw. Zurück.
class MiniSoftkeys extends StatelessWidget {
  final String left, mid, right;
  final bool hot; // Mitte hervorgehoben (Hinweis, Kanalwahl)
  final double k;
  const MiniSoftkeys(this.left, this.mid, this.right, {super.key, this.hot = false, this.k = 1});

  @override
  Widget build(BuildContext context) {
    TextStyle st(Color c, {FontWeight w = FontWeight.w700}) =>
        TextStyle(fontFamily: n8Mono, fontSize: 8 * k, fontWeight: w, color: c, height: 1.1);
    return Container(
      height: 12 * k,
      padding: EdgeInsets.symmetric(horizontal: 3 * k),
      decoration: BoxDecoration(
        color: GdColors.panel.withValues(alpha: .35),
        border: Border(top: BorderSide(color: GdColors.badge)),
      ),
      child: Row(
        children: [
          if (left.isNotEmpty) Text(left, maxLines: 1, style: st(Colors.white)),
          SizedBox(width: 6 * k),
          Expanded(
            child: Text(
              mid,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: hot ? TextAlign.center : TextAlign.left,
              style: st(hot ? GdColors.amber : GdColors.dim, w: hot ? FontWeight.w800 : FontWeight.w600),
            ),
          ),
          if (right.isNotEmpty) Text(right, maxLines: 1, textAlign: TextAlign.right, style: st(right.contains('/') ? GdColors.dim : Colors.white)),
        ],
      ),
    );
  }
}

/// Vorschau der Funk-Seite für „Gerät programmieren“: 160×128 logische Punkte mit festen Vorführdaten.
/// Größer darstellen z. B. mit `Transform.scale` oder `FittedBox` um diese Vorschau.
class MiniFunkPreview extends StatelessWidget {
  final Map<String, dynamic> layout;
  final MiniDemoState state;
  final DateTime? now;
  const MiniFunkPreview({super.key, required this.layout, required this.state, this.now});

  @override
  Widget build(BuildContext context) {
    final lay = MiniLayout.fromJson(layout);
    final d = MiniFunkData.demo(state, now: now);
    final pages = lay.visible;
    return SizedBox(
      width: 160,
      height: 128,
      child: ColoredBox(
        color: GdColors.bg,
        child: DefaultTextStyle(
          style: const TextStyle(color: Colors.white, fontSize: 10, height: 1.15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MiniStatusBar(d, layout: lay),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(3, 2, 3, 2),
                  child: MiniFunkBody(d, layout: lay),
                ),
              ),
              MiniSoftkeys('OK Menü', '* Status', '1/${pages.length}'),
            ],
          ),
        ),
      ),
    );
  }
}

/// 1.49.1: Bildschirmschoner der Mini-Ansicht – nach einstellbarer Zeit ohne Taste in Ruhe. Schwarzer Grund, damit
/// das Display kaum leuchtet; Uhr und zZz wandern jede Minute ein Stück (kein Einbrennen). Jede Taste weckt.
class MiniSaver extends StatelessWidget {
  final String style; // clock, zzz, black
  final DateTime now;
  final String channel;
  final int battery;
  final double k;
  const MiniSaver({super.key, required this.style, required this.now, this.channel = '', this.battery = -1, this.k = 1});

  static const _days = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

  @override
  Widget build(BuildContext context) {
    if (style == 'black') return const ColoredBox(color: Colors.black, child: SizedBox.expand());
    final m = now.hour * 60 + now.minute;
    // jede Minute eine andere Stelle (Raster 5 × 3), im Stil zZz deutlicher
    final dx = ((m % 5) - 2) / (style == 'zzz' ? 2.6 : 6);
    final dy = (((m ~/ 5) % 3) - 1) / (style == 'zzz' ? 1.6 : 4);
    final Widget body;
    if (style == 'zzz') {
      body = Text('zZz', style: _gd(k, 22, color: GdColors.blue.withValues(alpha: .75), weight: FontWeight.w800, mono: true));
    } else {
      final dd = '${_days[now.weekday - 1]} ${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.';
      body = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_hhmm(now), style: _gd(k, 30, color: GdColors.blue.withValues(alpha: .85), weight: FontWeight.w700, mono: true).copyWith(height: 1)),
          SizedBox(height: 2 * k),
          Text(dd, style: _gd(k, 9, color: GdColors.dim, mono: true)),
          if (channel.isNotEmpty || battery >= 0) ...[
            SizedBox(height: 2 * k),
            Text(
              ['zZz', if (channel.isNotEmpty) channel, if (battery >= 0) '$battery%'].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _gd(k, 7.5, color: GdColors.dim.withValues(alpha: .7), mono: true),
            ),
          ],
        ],
      );
    }
    return ColoredBox(
      color: Colors.black,
      child: SizedBox.expand(
        child: Align(alignment: Alignment(dx, dy), child: Padding(padding: EdgeInsets.all(4 * k), child: body)),
      ),
    );
  }
}

/// 1.72.0 (Daniel: „PIN nicht lesbar auf dem Mini-Display“): PIN für „Gerät programmieren“ über WLAN
/// bildschirmfüllend – je Ziffer ein Kästchen in großer, kontrastreicher Schrift, in Dreiergruppen wie am Rechner.
class MiniPinScreen extends StatelessWidget {
  final String pin;
  final double k;
  const MiniPinScreen({super.key, required this.pin, this.k = 1});

  @override
  Widget build(BuildContext context) {
    final ds = pin.split('');
    Widget box(String d) => Container(
      width: 20 * k,
      height: 30 * k,
      margin: EdgeInsets.symmetric(horizontal: 1.5 * k),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFF0E2236),
        border: Border.all(color: GdColors.blue, width: k),
        borderRadius: BorderRadius.circular(2 * k),
      ),
      child: Text(d, style: _gd(k, 22, color: Colors.white, weight: FontWeight.w700, mono: true)),
    );
    return ColoredBox(
      color: Colors.black,
      child: SizedBox.expand(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('PROGRAMMIEREN', style: _gd(k, 9, color: GdColors.blue, weight: FontWeight.w700, mono: true)),
            SizedBox(height: 2 * k),
            Text('PIN am Rechner eingeben', style: _gd(k, 8, color: Colors.white, mono: true)),
            SizedBox(height: 8 * k),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < ds.length; i++) ...[
                  if (i > 0 && i % 3 == 0) SizedBox(width: 6 * k),
                  box(ds[i]),
                ],
              ],
            ),
            SizedBox(height: 8 * k),
            Text('Zurück: ausblenden', style: _gd(k, 7.5, color: GdColors.dim, mono: true)),
          ],
        ),
      ),
    );
  }
}

/// 1.50.0: Sperrbildschirm der Mini-Ansicht – erscheint beim Wecken, solange gesperrt. Oben Uhr und Datum, darunter
/// „GESPERRT“ und je nach Art der Sperre der Hinweis „OK lang drücken“ oder die PIN-Eingabe (4 Stellen, Drehknopf
/// bzw. ▲▼ stellt die Ziffer, OK geht weiter). PTT bleibt immer frei.
class MiniLock extends StatelessWidget {
  final DateTime now;
  final String mode; // key, pin
  final List<int>? digits; // PIN-Eingabe läuft (sonst null)
  final int pos; // aktuelle Stelle der PIN-Eingabe
  final String hint; // z. B. „Falsche PIN“
  final double hold; // 0…1 Fortschritt „OK lang“
  final double k;
  final String title;
  final bool reveal; // PIN festlegen: eingegebene Ziffern offen zeigen
  const MiniLock({
    super.key,
    this.reveal = false,
    this.title = 'GESPERRT',
    required this.now,
    this.mode = 'key',
    this.digits,
    this.pos = 0,
    this.hint = '',
    this.hold = 0,
    this.k = 1,
  });

  static const _days = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

  @override
  Widget build(BuildContext context) {
    final dd =
        '${_days[now.weekday - 1]} ${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.';
    final ds = digits;
    final Widget bottom;
    if (ds != null) {
      bottom = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < ds.length; i++)
                Container(
                  width: 18 * k,
                  height: 20 * k,
                  margin: EdgeInsets.symmetric(horizontal: 2 * k),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == pos ? GdColors.blue.withValues(alpha: .25) : Colors.transparent,
                    border: Border.all(color: i == pos ? GdColors.blue : GdColors.dim, width: k),
                    borderRadius: BorderRadius.circular(2 * k),
                  ),
                  // eingegebene Stellen verdeckt, nur die aktuelle sichtbar
                  child: Text(
                    i < pos ? (reveal ? '${ds[i]}' : '●') : (i == pos ? '${ds[i]}' : '·'),
                    style: _gd(
                      k,
                      i == pos ? 13 : 10,
                      color: i == pos ? Colors.white : GdColors.dim,
                      weight: FontWeight.w700,
                      mono: true,
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: 3 * k),
          Text(
            hint.isNotEmpty ? hint : '▲▼ Ziffer · OK weiter',
            style: _gd(k, 7.5, color: hint.isNotEmpty ? GdColors.amber : GdColors.dim, mono: true),
          ),
        ],
      );
    } else {
      bottom = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            hint.isNotEmpty ? hint : (mode == 'pin' ? 'Taste: PIN eingeben' : 'OK lang drücken'),
            style: _gd(k, 8.5, color: hint.isNotEmpty ? GdColors.amber : Colors.white, mono: true),
          ),
          if (mode != 'pin') ...[
            SizedBox(height: 3 * k),
            Container(
              width: 90 * k,
              height: 4 * k,
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(
                border: Border.all(color: GdColors.dim, width: .6 * k),
              ),
              child: FractionallySizedBox(
                widthFactor: hold.clamp(0.0, 1.0),
                child: Container(color: GdColors.blue),
              ),
            ),
          ],
        ],
      );
    }
    return ColoredBox(
      color: Colors.black,
      child: SizedBox.expand(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              _hhmm(now),
              style: _gd(
                k,
                24,
                color: GdColors.blue.withValues(alpha: .85),
                weight: FontWeight.w700,
                mono: true,
              ).copyWith(height: 1),
            ),
            Text(dd, style: _gd(k, 8, color: GdColors.dim, mono: true)),
            SizedBox(height: 4 * k),
            Text(
              title,
              style: _gd(
                k,
                8,
                color: GdColors.amber,
                weight: FontWeight.w700,
                mono: true,
              ).copyWith(letterSpacing: 1.5 * k),
            ),
            SizedBox(height: 4 * k),
            bottom,
          ],
        ),
      ),
    );
  }
}
