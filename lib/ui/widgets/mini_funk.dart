// Funk-Seite der Mini-Ansicht im N8-GD-88-Stil (1.46.0) – reine Darstellung ohne AppController.
//
// MiniShell füllt [MiniFunkData] aus dem laufenden Client; „Gerät programmieren“ (N8 CPS) zeigt mit
// [MiniFunkPreview] dieselbe Darstellung als Vorschau der gewählten Anordnung (Bereit / Empfang / Senden).
//
//   ┌ RUHE ▮▮▮ FRN QRV ─────────── ▭ 78% 14:05 ┐  Statuszeile (blau)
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
  final int bars; // 0–4 = Zustand der FRN-Verbindung
  final String qCode;
  final int status; // 0 QRV, 1 QRL, 2 QRT
  final bool locked;
  final int battery; // −1 = unbekannt
  final bool charging;
  final DateTime now;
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
  const MiniFunkData({
    required this.hdrState,
    this.bars = 4,
    this.qCode = 'QRV',
    this.status = 0,
    this.locked = false,
    this.battery = -1,
    this.charging = false,
    required this.now,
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
  });

  /// Feste Vorführdaten (CPS-Vorschau, Tests).
  factory MiniFunkData.demo(MiniDemoState s, {DateTime? now}) {
    final t = now ?? DateTime(2026, 12, 9, 14, 5);
    return switch (s) {
      MiniDemoState.rx => MiniFunkData(
        hdrState: 'RX',
        battery: 78,
        now: t,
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
        chNum: '3',
        chLabel: 'Allgemein',
        chPos: '3/12',
        tx: true,
        fixedLevel: -12,
        speaker: const MiniSpeaker(
          big: 'DB0N8',
          detail: '→ Allgemein',
          badges: [
            MiniBadge('QRV'),
            MiniBadge('7 ●'),
            MiniBadge('TOT 3:00', fg: GdColors.dim),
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
        chLabel: 'N8 FRN-Server',
        chPos: '3/12',
        fixedLevel: -80,
        speaker: const MiniSpeaker(
          prefix: '3',
          big: 'Allgemein',
          detail: '7 Stationen im Kanal',
          badges: [
            MiniBadge('QRV', fg: GdColors.green),
            MiniBadge('VOL 80'),
          ],
          state: 'Bereit',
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
        Container(
          height: 11 * k,
          padding: EdgeInsets.symmetric(horizontal: 2.5 * k),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: chipBg, borderRadius: BorderRadius.circular(3 * k)),
          child: Text(
            d.hdrState,
            style: mono.copyWith(color: chipFg, fontSize: 8.5 * k, fontWeight: FontWeight.w900),
          ),
        ),
        SizedBox(width: 3 * k),
        // Empfangsbalken = Zustand der FRN-Verbindung
        SizedBox(
          width: 10 * k,
          height: 8 * k,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < 4; i++)
                Container(
                  width: 1.8 * k,
                  height: (2.2 + i * 1.9) * k,
                  margin: EdgeInsets.only(right: .7 * k),
                  color: i < d.bars ? _ink : _ink.withValues(alpha: .25),
                ),
            ],
          ),
        ),
        SizedBox(width: 2 * k),
        Text('FRN', style: mono),
        if (layout.opt('qcode')) ...[
          SizedBox(width: 3 * k),
          Text(d.qCode, style: mono.copyWith(color: d.status == 0 ? _ink : (d.status == 2 ? const Color(0xFFB00000) : const Color(0xFF7A4A00)))),
        ],
      ],
    );
    final right = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (d.locked) ...[Icon(Icons.lock, size: 9 * k, color: _ink), SizedBox(width: 2 * k)],
        if (layout.opt('battery') && d.battery >= 0) ...[
          _battery(),
          SizedBox(width: 1.5 * k),
          Text('${d.battery}%', style: mono.copyWith(fontSize: 8 * k)),
          SizedBox(width: 3 * k),
        ],
        if (layout.opt('clock')) Text(_hhmm(d.now), style: mono),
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

  Widget _battery() {
    final p = d.battery.clamp(0, 100);
    final c = d.charging ? const Color(0xFF0B7A33) : (p <= 15 ? const Color(0xFFB00000) : _ink);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 13 * k,
          height: 7 * k,
          padding: EdgeInsets.all(1 * k),
          decoration: BoxDecoration(
            border: Border.all(color: _ink, width: .9 * k),
            borderRadius: BorderRadius.circular(1.5 * k),
          ),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: (p / 100).clamp(.08, 1.0),
            child: Container(color: c),
          ),
        ),
        Container(width: 1.2 * k, height: 3 * k, color: _ink),
      ],
    );
  }
}

String _hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Inhalt der Funk-Seite: Module in der Reihenfolge der Anordnung.
class MiniFunkBody extends StatelessWidget {
  final MiniFunkData d;
  final MiniLayout layout;
  final double k;
  const MiniFunkBody(this.d, {super.key, required this.layout, this.k = 1});

  Widget _sep() => Container(
    height: 1,
    margin: EdgeInsets.symmetric(vertical: 1.5 * k),
    color: GdColors.blue.withValues(alpha: .55),
  );

  Widget _line(String t, Color c) => Text(
    t,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: _gd(k, 7.5, color: c, mono: true),
  );

  /// Kennzeichen-Kästchen wie „T100.0 25k 1W“ am GD-88.
  Widget _badge(MiniBadge b) => Container(
    margin: EdgeInsets.only(right: 2 * k),
    padding: EdgeInsets.symmetric(horizontal: 2 * k),
    height: 9 * k,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: GdColors.badge, borderRadius: BorderRadius.circular(1.5 * k)),
    child: Text(
      b.text,
      maxLines: 1,
      style: _gd(k, 7, color: b.fg, weight: FontWeight.w800, mono: true).copyWith(height: 1),
    ),
  );

  Widget _channel() => Row(
    children: [
      if (d.chNum != null)
        Text(
          '${d.chNum} ',
          style: _gd(k, 9, color: d.chAmber ? GdColors.amber : GdColors.blue, weight: FontWeight.w900, mono: true),
        ),
      Expanded(
        child: Text(
          d.chLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _gd(k, 9, color: d.chAmber ? GdColors.amber : Colors.white, weight: FontWeight.w700),
        ),
      ),
      if (d.chPos.isNotEmpty)
        Text(
          d.chPos,
          style: _gd(k, 8, color: GdColors.dim, weight: FontWeight.w700, mono: true),
        ),
    ],
  );

  List<Widget> _speaker() {
    final s = d.speaker;
    final bigStyle = _gd(k, 17, color: s.bigColor, weight: FontWeight.w800).copyWith(height: 1.05, letterSpacing: -.2 * k);
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          if (s.prefix != null)
            Text(
              '${s.prefix} ',
              style: _gd(k, 10, color: GdColors.blue, weight: FontWeight.w900, mono: true),
            ),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(s.big, maxLines: 1, style: bigStyle),
            ),
          ),
        ],
      ),
      if (s.detail.isNotEmpty)
        Text(
          s.detail,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _gd(k, 9, weight: FontWeight.w700),
        ),
      if (s.badges.isNotEmpty) ...[
        SizedBox(height: 1 * k),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          child: Row(children: [for (final b in s.badges) _badge(b)]),
        ),
      ],
      _sep(),
      Row(
        children: [
          Expanded(
            child: Text(
              s.state,
              maxLines: 1,
              style: _gd(k, 10, color: s.stateColor, weight: FontWeight.w800),
            ),
          ),
          if (s.time.isNotEmpty) Text(s.time, style: _gd(k, 10, weight: FontWeight.w900, mono: true)),
        ],
      ),
      if (s.sub.isNotEmpty) _line(s.sub, GdColors.dim),
    ];
  }

  Widget _meter() {
    final db = layout.options['meterScale'] == 'db';
    final peak = layout.opt('peak');
    if (d.fixedLevel != null || d.level == null) {
      return MiniMeter(key: ValueKey('m${d.tx}${d.rx}'), fixed: d.fixedLevel ?? -90, mic: d.tx, db: db, peak: peak && (d.tx || d.rx), k: k);
    }
    return MiniMeter(key: ValueKey('m${d.tx}'), read: d.level, mic: d.tx, db: db, peak: peak, k: k);
  }

  Widget _tagged(String tag, String text, String right, {Color color = Colors.white}) => Row(
    children: [
      _badge(MiniBadge(tag, fg: GdColors.blue)),
      Expanded(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _gd(k, 8.5, color: color, weight: FontWeight.w700),
        ),
      ),
      if (right.isNotEmpty) Text(' $right', style: _gd(k, 8, color: GdColors.dim, mono: true)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final parts = <Widget>[];
    for (final w in layout.funk) {
      switch (w) {
        case 'channel':
          parts.add(_channel());
        case 'speaker':
          parts.addAll(_speaker());
        case 'meter':
          parts
            ..add(_sep())
            ..add(_meter());
        case 'lastHeard':
          parts.add(_tagged('B', d.last.isEmpty ? 'noch nichts gehört' : d.last, d.lastAgo, color: d.last.isEmpty ? GdColors.dim : Colors.white));
        case 'today':
          parts.add(_tagged('H', d.today, '', color: GdColors.dim));
        case 'hints':
          parts.add(_line('▲▼ Kanal  OK Menü  ◀▶ Seite', GdColors.dim));
      }
    }
    if (parts.isEmpty) parts.add(_channel());
    return LayoutBuilder(
      builder: (_, c) => Align(
        alignment: Alignment.topLeft,
        child: FittedBox(
          // zu viele Module oder große Schrift: verkleinern statt überlaufen
          fit: BoxFit.scaleDown,
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: c.maxWidth, maxWidth: c.maxWidth, minHeight: c.maxHeight),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: parts),
          ),
        ),
      ),
    );
  }
}

/// Softkey-Leiste: links, Mitte (Seite bzw. Hinweis), rechts.
class MiniSoftkeys extends StatelessWidget {
  final String left, mid, right;
  final bool hot; // Mitte hervorgehoben (Hinweis, Kanalwahl)
  final double k;
  const MiniSoftkeys(this.left, this.mid, this.right, {super.key, this.hot = false, this.k = 1});

  @override
  Widget build(BuildContext context) {
    final soft = TextStyle(fontSize: 8.5 * k, fontWeight: FontWeight.w800, color: Colors.white);
    return Container(
      height: 13 * k,
      padding: EdgeInsets.symmetric(horizontal: 3 * k),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .35),
        border: Border(top: BorderSide(color: GdColors.blue.withValues(alpha: .35))),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 36 * k,
            child: Text(left, maxLines: 1, style: soft),
          ),
          Expanded(
            child: Text(
              mid,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 8 * k, fontWeight: hot ? FontWeight.w800 : FontWeight.w500, color: hot ? GdColors.amber : GdColors.dim),
            ),
          ),
          SizedBox(
            width: 36 * k,
            child: Text(right, maxLines: 1, textAlign: TextAlign.right, style: soft),
          ),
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
              MiniSoftkeys('Menü', 'Funk 1/${pages.length}', 'Zurück'),
            ],
          ),
        ),
      ),
    );
  }
}
