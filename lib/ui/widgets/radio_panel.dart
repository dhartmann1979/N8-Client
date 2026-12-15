// Der Client als Funkgerät – gleiche Optik wie die Live-Ansicht des N8-HotSpot:
// Gehäuse mit LED-Leiste, LCD mit Sprecher (RX/TX), „Pegel live“, Instrumente (Jitter, Sprachqualität heute,
// letzte Durchgänge) und Tageswerte.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../audio/bt_audio.dart';
import '../../core/app_controller.dart';
import '../../core/stats.dart';
import '../../frn/frn_client.dart';
import '../../theme/n8_theme.dart';
import '../../theme/radio_skins.dart';
import '../pages/live_panels.dart' show showRoomMenu;
import 'n8_widgets.dart';
import 'viz.dart';

/// full/medium: Desktop, Tablet, Handy hochkant · landscape: Handy quer (Display + Wellenform über die ganze Höhe) ·
/// mini: PoC-Geräte und sehr kleine Displays.
enum RadioSize { full, medium, landscape, mini }

// Farben des Displays kommen aus dem gewählten Funkgerät-Design (lib/theme/radio_skins.dart)
Color get _lcdText => radioSkin.text;

/// Nebentext im Display: abgeschwächt, aber mit mindestens 3,8:1 Kontrast zum Display-Hintergrund.
Color _dim(double a) => lcdInk(Color.alphaBlend(radioSkin.text.withValues(alpha: a), radioSkin.lcdBase), min: 3.8);
Color get _lcdBright => radioSkin.bright;
Color get _lcdAccent => radioSkin.accent;
Color get _lcdTint => radioSkin.id == 'n8' ? const Color(0xFF5AC8FA) : radioSkin.accent;
bool get _lightLcd => radioSkin.lightLcd;
// Schrift auf dem Gehäuse (LED-Beschriftung, Statistik-Zeile): auf hellem Gehäuse dunkel
Color get _bodyStrong => radioSkin.lightBody ? const Color(0xFF17202B) : Colors.white;
// RX/TX- und Status-Schrift im Display: auf hellen Displays dunkler, damit sie lesbar bleibt
Color get _rxText => lcdInk(_lightLcd ? rxColor : const Color(0xFF8CC4FF));
Color get _txText => lcdInk(_lightLcd ? txColor : const Color(0xFFFF7AE4));
Color get _okText => lcdInk(_lightLcd ? N8Colors.green : const Color(0xFF6FF0A0));
Color get _warnText => lcdInk(_lightLcd ? N8Colors.amber : const Color(0xFFFFE066));
Color get _badText => lcdInk(_lightLcd ? N8Colors.red : const Color(0xFFFF8A80));

/// Farben im Funkdisplay: Empfang blau, Senden magenta; Grün/Rot/Gelb nur für Status und Betriebsart.
const rxColor = Color(0xFF3D9BFF);
const txColor = Color(0xFFFF2DD1);
const _rxCol = rxColor;
const _txCol = txColor;
const _okCol = N8Colors.green;
const _badCol = N8Colors.red;

/// Zahl bzw. Rufzeichen im Display: bei den Geräte-Designs in 7- bzw. 14-Segment-Schrift (DSEG), mit den
/// unbeleuchteten Segmenten schwach dahinter wie bei einem echten LCD; sonst in der Monospace-Schrift.
Widget _lcdText2(
  String text, {
  required double size,
  Color? color,
  bool alpha = false,
  FontWeight weight = FontWeight.w800,
  bool right = false,
  double spacing = 0,
  List<Shadow>? shadows,
}) {
  final c = color ?? _lcdBright;
  if (radioSkin.segment && alpha) {
    // Rufzeichen: schmale Display-Schrift in Großbuchstaben (14-Segment wäre bei X/Y/Z schwer lesbar)
    return Text(
      text.toUpperCase(),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: 'Rajdhani',
        fontSize: size * 1.12,
        height: 1.05,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.6,
        color: c,
        shadows: radioSkin.lightLcd ? null : [Shadow(color: c.withValues(alpha: .45), blurRadius: 8)],
      ),
    );
  }
  final ok = RegExp(r'^[0-9 :.-]+$').hasMatch(text);
  if (!radioSkin.segment || !ok) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: right ? TextAlign.right : TextAlign.left,
      style: _mono.copyWith(fontSize: size, fontWeight: weight, color: c, letterSpacing: spacing, shadows: shadows),
    );
  }
  final t = text.replaceAll(' ', '!');
  final ghost = t.replaceAll(RegExp(r'[0-9!-]'), '8');
  final st = TextStyle(
    fontFamily: 'DSEG7',
    fontSize: size * .78,
    height: 1.15,
    letterSpacing: 1,
    color: c,
    // leuchtende Displays: Ziffern glühen leicht
    shadows: radioSkin.lightLcd ? null : [Shadow(color: c.withValues(alpha: .45), blurRadius: 8)],
  );
  return Stack(
    alignment: right ? Alignment.centerRight : Alignment.centerLeft,
    children: [
      Text(
        ghost,
        maxLines: 1,
        overflow: TextOverflow.clip,
        style: st.copyWith(
          color: c.withValues(alpha: radioSkin.lightLcd ? .10 : .07),
          shadows: const [],
        ),
      ),
      Text(t, maxLines: 1, overflow: TextOverflow.clip, style: st),
    ],
  );
}

String _clock(Duration d) {
  final m = d.inMinutes, s = d.inSeconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

String _hm(Duration d) =>
    d.inHours > 0 ? '${d.inHours} h ${d.inMinutes % 60} m' : (d.inMinutes > 0 ? '${d.inMinutes} m ${d.inSeconds % 60} s' : '${d.inSeconds} s');

Color qualityColor(Quality q) => switch (q) {
  Quality.good => N8Colors.green,
  Quality.mid => N8Colors.amber,
  Quality.bad => N8Colors.red,
  _ => N8Colors.grey,
};

/// Gehäuse des Funkgeräts.
class RadioPanel extends StatelessWidget {
  final AppController app;
  final RadioSize size;
  final bool statsInline; // Instrumente im Display aufklappen – sonst als eigenes Fenster
  final bool level; // Pegel-Display im Gehäuse (aus, wenn es groß hinter der PTT-Taste steht)
  final bool btLine; // Bluetooth-Zeile im Display (aus, wenn der Zustand der Taste unter der Anzeige steht)
  /// Eigene Anordnung: das Gehäuse füllt die gegebene Höhe; den Platz bekommt das Pegel-Display bzw. das Display.
  final bool fill;
  const RadioPanel(this.app, {super.key, this.size = RadioSize.full, this.statsInline = true, this.level = true, this.btLine = true, this.fill = false});

  @override
  Widget build(BuildContext context) {
    final mini = size == RadioSize.mini;
    if (mini) return MiniRadio(app);
    // Inhalt des Funkgeräts nach Wunsch (Darstellung → Anordnung bzw. Bearbeiten-Modus)
    final st = app.settings;
    final bt = btLine && st.rcBt;
    if (size == RadioSize.landscape) {
      // Handy quer: Gehäuse über die volle Höhe – LED-Leiste, Display, darunter die Wellenform als „Rest“
      return _Body(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (st.rcLeds) ...[_RadioBar(app, compact: true), const SizedBox(height: 6)],
            // sehr niedrige Displays: ZULETZT/Bluetooth weglassen, damit die Wellenform Platz hat
            if (!level) const Spacer(),
            _Lcd(app, compact: true, extras: MediaQuery.sizeOf(context).height >= 400, last: st.rcLast, bt: bt),
            const SizedBox(height: 6),
            if (level)
              Expanded(child: _LevelLcd(app, slim: true))
            else ...[
              // Anzeige steht rechts hinter der PTT-Taste: hier die Statistik-Leiste am unteren Rand
              const Spacer(),
              if (st.rcStats) _StatsToggle(app, wide: false, inline: false),
            ],
          ],
        ),
      );
    }
    if (fill) {
      return _Body(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth;
            final side = w >= 620 && level;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (st.rcLeds) ...[_RadioBar(app, compact: w < 520), const SizedBox(height: 6)],
                Expanded(
                  child: side
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 13,
                              child: _Lcd(app, compact: w < 760, last: st.rcLast, bt: bt, fill: true),
                            ),
                            const SizedBox(width: 8),
                            Expanded(flex: 7, child: _LevelLcd(app, slim: w < 900)),
                          ],
                        )
                      : level
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _Lcd(app, compact: w < 620, last: st.rcLast, bt: bt),
                            const SizedBox(height: 6),
                            Expanded(child: _LevelLcd(app, slim: true)),
                          ],
                        )
                      : _Lcd(app, compact: w < 620, last: st.rcLast, bt: bt, fill: true),
                ),
                if (st.rcStats) ...[const SizedBox(height: 6), _StatsToggle(app, wide: w >= 720, inline: false)],
              ],
            );
          },
        ),
      );
    }
    return _Body(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          final side = w >= 620; // Pegelverlauf neben dem Display
          final children = <Widget>[
            if (st.rcLeds) ...[_RadioBar(app, compact: w < 520), const SizedBox(height: 6)],
            if (side && level)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 13,
                      child: _Lcd(app, compact: w < 760, last: st.rcLast, bt: bt, width: (w - 8) * 13 / 20),
                    ),
                    const SizedBox(width: 8),
                    Expanded(flex: 7, child: _LevelLcd(app, slim: w < 900, width: (w - 8) * 7 / 20)),
                  ],
                ),
              )
            else ...[
              _Lcd(app, compact: !side, last: st.rcLast, bt: bt),
              if (level) ...[const SizedBox(height: 6), SizedBox(height: 74, child: _LevelLcd(app, slim: true))],
            ],
            if (st.rcStats) ...[const SizedBox(height: 6), _StatsToggle(app, wide: w >= 720, inline: statsInline)],
          ];
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
        },
      ),
    );
  }
}

/// Breite für eine Zeile: bekannt ([width]) oder per LayoutBuilder gemessen. Innerhalb von IntrinsicHeight muss die
/// Breite bekannt sein, weil ein LayoutBuilder dort keine Eigenmaße liefern kann.
class _Width extends StatelessWidget {
  final double? width;
  final Widget Function(double maxWidth) builder;
  const _Width({required this.width, required this.builder});
  @override
  Widget build(BuildContext context) {
    final w = width;
    if (w != null) return builder(w);
    return LayoutBuilder(builder: (_, c) => builder(c.maxWidth));
  }
}

/// Gehäuse im gewählten Design: Verlauf, Rand, Struktur (Metall, Gummi, Holz) und Schrauben in den Ecken.
class _Body extends StatelessWidget {
  final EdgeInsets padding;
  final Widget child;
  const _Body({required this.padding, required this.child});
  @override
  Widget build(BuildContext context) {
    final k = radioSkin;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(k.radius),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: k.body),
        border: Border.all(color: k.bodyBorder, width: k.id == 'n8' ? 1 : 1.5),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: .40), blurRadius: 30, offset: const Offset(0, 10)),
          // Kante oben hell, unten dunkel – wirkt wie ein gegossenes Gehäuse
          if (k.id != 'n8') BoxShadow(color: Colors.white.withValues(alpha: .06), blurRadius: 0, offset: const Offset(0, -1)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(k.radius),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(child: CustomPaint(painter: _BodyPainter(k))),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

class _BodyPainter extends CustomPainter {
  final RadioSkin k;
  _BodyPainter(this.k);
  @override
  void paint(Canvas c, Size s) {
    switch (k.texture) {
      case BodyTexture.brushed:
        // gebürstetes Metall: feine waagerechte Linien
        final p = Paint()..strokeWidth = 1;
        for (var y = 0.0; y < s.height; y += 2) {
          p.color = (y ~/ 2).isEven ? Colors.white.withValues(alpha: .025) : Colors.black.withValues(alpha: .03);
          c.drawLine(Offset(0, y), Offset(s.width, y), p);
        }
      case BodyTexture.rubber:
        // gummierte Oberfläche: feines Noppenraster
        final p = Paint()..color = Colors.white.withValues(alpha: .035);
        for (var y = 3.0; y < s.height; y += 6) {
          for (var x = ((y ~/ 6).isEven ? 3.0 : 6.0); x < s.width; x += 6) {
            c.drawCircle(Offset(x, y), .9, p);
          }
        }
      case BodyTexture.wood:
        // Holzmaserung: leicht gewellte Linien in zwei Tönen
        for (var i = 0; i < 26; i++) {
          final y0 = s.height * i / 26;
          final path = Path()..moveTo(0, y0);
          for (var x = 0.0; x <= s.width; x += 24) {
            path.lineTo(x, y0 + math.sin((x + i * 37) / 70) * 4 + math.sin((x + i * 11) / 23) * 1.2);
          }
          c.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = i.isEven ? 1.4 : .8
              ..color = (i % 3 == 0 ? Colors.black : const Color(0xFFFFE0B8)).withValues(alpha: i % 3 == 0 ? .10 : .05),
          );
        }
      case BodyTexture.none:
        break;
    }
    if (k.id == 'n8') return;
    // Schrauben in den Ecken (Kreuzschlitz)
    const inset = 8.0, r = 3.6;
    for (final o in [Offset(inset, inset), Offset(s.width - inset, inset), Offset(inset, s.height - inset), Offset(s.width - inset, s.height - inset)]) {
      c.drawCircle(o + const Offset(0, .8), r, Paint()..color = Colors.black.withValues(alpha: .45));
      c.drawCircle(
        o,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [Color.lerp(k.screw, Colors.white, .45)!, k.screw, Color.lerp(k.screw, Colors.black, .45)!],
            stops: const [0, .55, 1],
          ).createShader(Rect.fromCircle(center: o - const Offset(1, 1), radius: r * 1.4)),
      );
      final sl = Paint()
        ..color = Colors.black.withValues(alpha: .55)
        ..strokeWidth = .9;
      c.drawLine(o - const Offset(2, 0), o + const Offset(2, 0), sl);
      c.drawLine(o - const Offset(0, 2), o + const Offset(0, 2), sl);
    }
  }

  @override
  bool shouldRepaint(_BodyPainter o) => o.k.id != k.id;
}

/// Wird von der Oberfläche gesetzt: Klick auf die Statistik-Zeile öffnet den Reiter „Statistik“.
VoidCallback? onOpenStats;

/// Zur Funk-Ansicht wechseln (z. B. aus den Einstellungen in den Bearbeiten-Modus).
VoidCallback? onOpenFunk;

/// Statistik einklappbar: zugeklappt nur eine Zeile mit den wichtigsten Werten.
class _StatsToggle extends StatelessWidget {
  final AppController app;
  final bool wide;
  final bool inline;
  const _StatsToggle(this.app, {required this.wide, this.inline = true});
  @override
  Widget build(BuildContext context) {
    final open = inline && onOpenStats == null && app.settings.radioStats;
    final t = app.today;
    final g = t.qualityCount(Quality.good), m = t.qualityCount(Quality.mid), b = t.qualityCount(Quality.bad);
    Widget chip(String k, String v, [Color? c]) => Padding(
      padding: EdgeInsets.zero,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$k ',
              style: TextStyle(fontSize: 11, color: _bodyStrong.withValues(alpha: .55), fontWeight: FontWeight.w600),
            ),
            TextSpan(
              text: v,
              style: _mono.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: c ?? _bodyStrong),
            ),
          ],
        ),
      ),
    );
    final head = InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        if (onOpenStats != null) {
          onOpenStats!();
          return;
        }
        if (!inline) {
          _showStats(context);
          return;
        }
        app.settings.radioStats = !open;
        unawaited(app.saveSettings());
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          children: [
            Icon(onOpenStats != null ? Icons.insights : Icons.chevron_right, size: 15, color: _bodyStrong.withValues(alpha: .65)),
            const SizedBox(width: 4),
            Text(
              'STATISTIK',
              style: TextStyle(fontSize: 10.5, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: _bodyStrong.withValues(alpha: .65)),
            ),
            const SizedBox(width: 12),
            // nur ganze Werte – was nicht passt, steht im Statistik-Reiter
            Expanded(
              child: FitRow(
                height: 17,
                spacing: 12,
                children: [
                  chip('Durchgänge', '${t.count}'),
                  chip('Sprechzeit', _hm(t.airtime)),
                  chip('Ø Verlust', t.lossAvg == null ? '–' : '${t.lossAvg!.toStringAsFixed(1)} %'),
                  chip('Ø Jitter', t.jitterAvg == null ? '–' : '${t.jitterAvg!.toStringAsFixed(0)} ms'),
                  if (g + m + b > 0) ...[chip('●', '$g', N8Colors.green), chip('●', '$m', N8Colors.amber), chip('●', '$b', N8Colors.red)],
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (!open) return head;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        head,
        const SizedBox(height: 6),
        _StatsBody(app, wide: wide),
      ],
    );
  }

  /// Wenig Platz: Statistik als Fenster über der Funk-Ansicht.
  void _showStats(BuildContext context) {
    final l = N8Scope.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => N8Scope(
        look: l,
        child: ListenableBuilder(
          listenable: app,
          builder: (ctx, _) => Container(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .85),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xF22A3042), Color(0xFA141824)]),
              border: Border.all(color: Colors.white.withValues(alpha: .1)),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'STATISTIK',
                      style: TextStyle(fontSize: 12, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: Colors.white.withValues(alpha: .7)),
                    ),
                    const SizedBox(height: 10),
                    _StatsBody(app, wide: MediaQuery.sizeOf(ctx).width >= 720),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatsBody extends StatelessWidget {
  final AppController app;
  final bool wide;
  const _StatsBody(this.app, {required this.wide});
  @override
  Widget build(BuildContext context) {
    final inst = [JitterInst(app), QualityInst(app), RecentInst(app)];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wide)
          SizedBox(
            height: 186,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < inst.length; i++) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: inst[i])],
              ],
            ),
          )
        else
          for (final x in inst)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SizedBox(height: 186, child: x),
            ),
        const SizedBox(height: 8),
        TodayStats(app, cols: wide ? 5 : 3),
      ],
    );
  }
}

// ------------------------------------------------------------------ LED-Leiste
class _RadioBar extends StatelessWidget {
  final AppController app;
  final bool compact;
  const _RadioBar(this.app, {this.compact = false});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final f = app.frn;
    final online = f.online || app.demo;
    final waiting = app.pttActive && f.tx == TxState.waiting && !app.demo;
    final net = online
        ? LedState.on
        : (f.state == FrnState.connecting || f.state == FrnState.loggingIn ? LedState.blink : (f.state == FrnState.error ? LedState.on : LedState.off));
    final leds = <Widget>[
      Led('RX', app.talker != null ? LedState.pulse : LedState.off, _rxCol, tip: 'Empfang aus dem Raum'),
      Led('TX', app.pttActive ? (waiting ? LedState.blink : LedState.on) : LedState.off, waiting ? N8Colors.amber : _txCol, tip: 'Senden'),
      Led('NET', net, f.state == FrnState.error ? _badCol : (online ? _okCol : N8Colors.amber), tip: 'Verbindung zum FRN-Server'),
      Led('MIC', app.audio.inputReady || app.demo ? LedState.on : LedState.off, app.audio.inputReady || app.demo ? _okCol : _badCol, tip: 'Mikrofon bereit'),
      if (app.settings.blePtt || app.demo)
        Led(
          'BT',
          app.ble.connected || app.demo ? LedState.on : LedState.blink,
          app.ble.connected || app.demo ? _okCol : N8Colors.amber,
          tip: 'Bluetooth-PTT-Taste: ${app.demo ? 'verbunden' : app.ble.status}',
        ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 4,
        spacing: 10,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: radioSkin.id == 'n8' ? [l.accent, const Color(0xFF2A8BD8)] : radioSkin.badge,
                  ),
                  boxShadow: [BoxShadow(color: (radioSkin.id == 'n8' ? l.accent : radioSkin.badge.first).withValues(alpha: .35), blurRadius: 14)],
                ),
                child: Text(
                  'N8',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 1, color: radioSkin.badgeText),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'CLIENT · FRN',
                style: TextStyle(fontSize: 11.5, letterSpacing: 1.6, color: radioSkin.label, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          Wrap(spacing: compact ? 8 : 12, runSpacing: 4, children: leds),
        ],
      ),
    );
  }
}

enum LedState { off, on, pulse, blink }

/// LED wie am Funkgerät (.led).
class Led extends StatefulWidget {
  final String label;
  final LedState state;
  final Color color;
  final String? tip;
  const Led(this.label, this.state, this.color, {super.key, this.tip});
  @override
  State<Led> createState() => _LedState();
}

class _LedState extends State<Led> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));
  @override
  void initState() {
    super.initState();
    _sync();
  }

  void _sync() {
    final anim = widget.state == LedState.pulse || widget.state == LedState.blink;
    if (anim && !_c.isAnimating) _c.repeat(reverse: widget.state == LedState.pulse);
    if (!anim && _c.isAnimating) _c.stop();
  }

  @override
  void didUpdateWidget(Led old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        var on = widget.state != LedState.off;
        var glow = 1.0;
        if (widget.state == LedState.blink) on = _c.value < .5;
        if (widget.state == LedState.pulse) glow = 1 + _c.value * .6;
        final c = widget.color;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: on
                    ? RadialGradient(
                        center: const Alignment(-.3, -.4),
                        colors: [Color.lerp(c, Colors.white, .75)!, c, Color.lerp(c, Colors.black, .45)!],
                        stops: const [0, .45, 1],
                      )
                    : null,
                color: on ? null : const Color(0xFF262B38),
                boxShadow: on
                    ? [BoxShadow(color: c.withValues(alpha: .9), blurRadius: 10 * glow)]
                    : [BoxShadow(color: Colors.black.withValues(alpha: .7), blurRadius: 2, spreadRadius: -1)],
              ),
            ),
            const SizedBox(width: 6),
            Text(
              widget.label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.3,
                color: on
                    ? (radioSkin.lightBody ? const Color(0xFF17202B) : const Color(0xFFF5F7FB))
                    : (radioSkin.lightBody ? const Color(0x5917202B) : const Color(0x61EBF0FA)),
              ),
            ),
          ],
        );
      },
    );
    return widget.tip == null ? w : Tooltip(message: widget.tip!, child: w);
  }
}

// ------------------------------------------------------------------ LCD
BoxDecoration _lcdBox() => BoxDecoration(
  borderRadius: BorderRadius.circular(radioSkin.id == 'n8' ? 16 : 10),
  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: radioSkin.lcd),
  border: Border.all(color: radioSkin.id == 'n8' ? _lcdTint.withValues(alpha: .25) : radioSkin.lcdBorder, width: radioSkin.id == 'n8' ? 1 : 2),
  boxShadow: [
    if (radioSkin.id == 'n8') BoxShadow(color: _lcdTint.withValues(alpha: .08), blurRadius: 30),
    // leuchtende Displays strahlen etwas ins Gehäuse
    if (radioSkin.id != 'n8' && radioSkin.glow.a > 0) BoxShadow(color: radioSkin.glow.withValues(alpha: radioSkin.glow.a * .6), blurRadius: 18),
  ],
);

/// Display im gewählten Design: Hintergrund, Lichthof, Rasterzeilen, Glasreflexion und – bei den Geräte-Designs –
/// ein dunkler Einfassungsrahmen mit Innenschatten wie bei einem echten LCD hinter Kunststoffscheibe.
class LcdFrame extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const LcdFrame({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(14, 10, 14, 9)});
  @override
  Widget build(BuildContext context) {
    final k = radioSkin;
    final n8 = k.id == 'n8';
    final r = n8 ? 16.0 : 10.0;
    final lcd = Container(
      decoration: _lcdBox(),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(r - 1),
        child: Stack(
          fit: StackFit.passthrough, // füllt die Höhe, wenn das Display gestreckt wird (eigene Anordnung)
          children: [
            if (k.glow.a > 0)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-.4, -1.2),
                      radius: 1.3,
                      colors: [n8 ? _lcdTint.withValues(alpha: .16) : k.glow, k.glow.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
            if (k.scan > 0) Positioned.fill(child: CustomPaint(painter: _ScanLines(k.scan, k.lightLcd))),
            if (!n8) ...[
              // Innenschatten oben: das Display liegt etwas tiefer als die Scheibe
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 10,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: k.lightLcd ? .22 : .5),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              // Glasreflexion schräg über die linke Hälfte
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: const Alignment(.2, .4),
                      colors: [
                        Colors.white.withValues(alpha: k.lightLcd ? .22 : .07),
                        Colors.white.withValues(alpha: 0),
                      ],
                      stops: const [0, .7],
                    ),
                  ),
                ),
              ),
            ],
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
    if (n8) return lcd;
    // Einfassung (Bezel) um das Display
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(r + 3),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withValues(alpha: .55), Colors.black.withValues(alpha: .25)],
        ),
        border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: .10))),
      ),
      child: lcd,
    );
  }
}

class _ScanLines extends CustomPainter {
  final double alpha;
  final bool dark;
  _ScanLines([this.alpha = .025, this.dark = false]);
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = (dark ? Colors.black : Colors.white).withValues(alpha: alpha);
    for (var y = 0.0; y < s.height; y += 3) {
      c.drawRect(Rect.fromLTWH(0, y, s.width, 1), p);
    }
  }

  @override
  bool shouldRepaint(_ScanLines o) => o.alpha != alpha || o.dark != dark;
}

const _mono = TextStyle(fontFamily: n8Mono, fontFeatures: [FontFeature.tabularFigures()]);

class _Lcd extends StatefulWidget {
  final AppController app;
  final bool compact;
  final bool extras; // Zeilen ZULETZT und Bluetooth
  final bool bt; // Zeile Bluetooth (aus, wenn der Zustand der Taste unter der Anzeige steht)
  final bool last; // Zeile ZULETZT
  final bool fill; // füllt die gegebene Höhe: Sprecher mittig, ZULETZT/Bluetooth unten
  /// 1.78.0: bekannte Breite (neben dem Pegel in IntrinsicHeight) – dann ohne LayoutBuilder, der keine
  /// Eigenmaße liefern kann (im Debug-Build hagelte es Fehler, im Release fehlte die Kopfzeile in der Höhenberechnung).
  final double? width;
  const _Lcd(this.app, {this.compact = false, this.extras = true, this.bt = true, this.last = true, this.fill = false, this.width});
  @override
  State<_Lcd> createState() => _LcdState();
}

class _LcdState extends State<_Lcd> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final f = app.frn;
    final online = f.online || app.demo;
    final now = DateTime.now();
    final clock = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final (stTxt, stCol) = online
        ? ('verbunden', _okText)
        : (f.state == FrnState.connecting || f.state == FrnState.loggingIn
              ? ('verbinde', _warnText)
              : (f.state == FrnState.error ? ('abgelehnt', _badText) : ('getrennt', _badText)));
    final room = app.currentRoom.isEmpty ? '–' : app.currentRoom;
    final top = DefaultTextStyle(
      style: _mono.copyWith(fontSize: 12, color: _dim(.78)),
      child: _Width(
        width: widget.width == null ? null : widget.width! - 22,
        builder: (maxW) {
          // schmal (Handy): Verbindungsstatus als Punkt, damit der Raumname ganz zu lesen ist
          final narrow = maxW < 420;
          return Row(
            children: [
              Tooltip(
                message:
                    '${f.connectedHost.isNotEmpty ? f.connectedHost : app.settings.server.host} · GSM 06.10 · 13 kbit/s'
                    '${f.access.isNotEmpty ? ' · Zugang ${f.access}' : ''}${f.serverVersion.isNotEmpty ? ' · Server ${f.serverVersion}' : ''}',
                child: Text(
                  app.settings.account.callsign.isEmpty ? 'NOCALL' : app.settings.account.callsign,
                  style: TextStyle(fontWeight: FontWeight.w800, color: _lcdBright, letterSpacing: 1),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Builder(
                  // Raumname = Dropdown: Klick öffnet die Liste aller Räume
                  builder: (bctx) => Material(
                    type: MaterialType.transparency,
                    textStyle: DefaultTextStyle.of(bctx).style,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: app.rooms.length > 1 ? () => showRoomMenu(bctx, app) : null,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(5, 1, 2, 1),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          color: _lcdAccent.withValues(alpha: .08),
                          border: Border.all(color: _lcdAccent.withValues(alpha: .25)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // eher verkleinern als abschneiden
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(widget.compact || narrow ? room : '$room · ${app.stations.length} Stationen'),
                              ),
                            ),
                            Icon(Icons.expand_more, size: 15, color: _lcdText.withValues(alpha: app.rooms.length > 1 ? .8 : .3)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(width: narrow ? 8 : 10),
              if (narrow)
                Tooltip(
                  message: stTxt,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: stCol,
                      boxShadow: [BoxShadow(color: stCol.withValues(alpha: .6), blurRadius: 6)],
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: stCol),
                  ),
                  child: Text(stTxt, style: TextStyle(fontSize: 10, color: stCol)),
                ),
              // Betriebsart QRL/QRT im Display (QRV ist der Normalfall und wird nicht extra angezeigt)
              if (app.settings.status != 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    color: (app.settings.status == 1 ? _warnText : _badText).withValues(alpha: .15),
                    border: Border.all(color: app.settings.status == 1 ? _warnText : _badText),
                  ),
                  child: Text(
                    app.settings.status == 1 ? 'QRL' : 'QRT',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: app.settings.status == 1 ? _warnText : _badText),
                  ),
                ),
              ],
              const Spacer(),
              _lcdText2(clock, size: 13, weight: FontWeight.w700, right: true),
            ],
          );
        },
      ),
    );
    return LcdFrame(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
      child: Column(
        mainAxisSize: widget.fill ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          top,
          widget.fill ? const Spacer() : const SizedBox(height: 6),
          _Slot(app, compact: widget.compact),
          if (widget.fill) const Spacer(),
          // beide Zeilen immer zeigen (notfalls mit Platzhalter), damit die Höhe des Displays gleich bleibt
          if (widget.extras) ...[
            if (widget.last) ...[const SizedBox(height: 5), _LastLine(app)],
            if (widget.bt) ...[const SizedBox(height: 4), _BtLine(app)],
          ],
        ],
      ),
    );
  }
}

class _Slot extends StatelessWidget {
  final AppController app;
  final bool compact;
  const _Slot(this.app, {this.compact = false});

  /// Das Feld ist immer so hoch wie beim Senden (TX): eine unsichtbare TX-Vorlage legt die Höhe fest, Ruhe- und
  /// Empfangsanzeige werden darüber gelegt. So springt das Funkdisplay beim Wechsel RX ↔ TX ↔ Ruhe nicht mehr.
  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        IgnorePointer(
          child: Opacity(opacity: 0, child: ExcludeSemantics(child: _content(template: true))),
        ),
        Positioned.fill(child: _content()),
      ],
    );
  }

  Widget _content({bool template = false}) {
    final tx = template || app.pttActive;
    final t = template ? null : app.talker;
    final call = app.currentCall;
    final active = tx || t != null;
    final waiting = !template && tx && app.frn.tx == TxState.waiting && !app.demo;
    final col = tx ? _txCol : _rxCol;
    final dir = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'FRN',
          style: _mono.copyWith(fontWeight: FontWeight.w800, fontSize: compact ? 13 : 15, color: _lcdAccent, letterSpacing: .6),
        ),
        if (active)
          Text(
            tx ? (waiting ? '… WARTE' : '▲ TX') : '▼ RX',
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.fade,
            style: _mono.copyWith(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: tx ? _txText : _rxText),
          ),
      ],
    );
    if (!active) {
      final last = app.lastCall;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: _lcdTint.withValues(alpha: .04),
          border: Border.all(color: _lcdTint.withValues(alpha: .10)),
        ),
        child: Row(
          children: [
            SizedBox(width: compact ? 44 : 56, child: dir),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    app.frn.online || app.demo ? 'BEREIT · RUHE IM RAUM' : 'NICHT VERBUNDEN',
                    style: _mono.copyWith(fontSize: 12, letterSpacing: 1.4, color: _dim(.85)),
                  ),
                  Text(
                    last == null ? 'Noch nichts gehört' : 'Zuletzt: ${last.callsign} · ${_clock(last.duration)} · ${_ago(last.start.add(last.duration))}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _mono.copyWith(fontSize: 12.5, color: _dim(.6)),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    final st = t?.station;
    final callsign = template ? 'DO0XXX' : (tx ? (call?.callsign ?? 'TX') : (t?.callsign ?? '?'));
    final sub = template
        ? 'Name · Ort'
        : (tx
              ? [app.settings.account.opName, app.settings.account.city].where((e) => e.isNotEmpty).join(' · ')
              : [t?.name ?? '', st?.city ?? ''].where((e) => e.isNotEmpty).join(' · '));
    final band = template ? 'PC Only' : (tx ? app.settings.account.band : (st?.band ?? ''));
    final type = tx ? 'N8 CLIENT' : (st?.type ?? '').toUpperCase();
    final start = tx ? (template ? DateTime.now() : (app.txStart ?? DateTime.now())) : t!.start;
    final dur = DateTime.now().difference(start);
    final who = Row(
      children: [
        N8Avatar(
          callsign.length >= 2 ? callsign.substring(0, 2).toUpperCase() : callsign,
          size: compact ? 30 : 36,
          colors: tx ? const [Color(0xFFFF5FDF), Color(0xFFB0189A)] : const [Color(0xFF5AB0FF), Color(0xFF1F5FD6)],
          image: template ? null : app.avatarFor(callsign),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _lcdText2(
                callsign,
                size: compact ? 18 : 20,
                alpha: true,
                spacing: .8,
                shadows: [Shadow(color: _lcdAccent.withValues(alpha: .35), blurRadius: 12)],
              ),
              if (sub.isNotEmpty)
                Text(
                  sub,
                  maxLines: 1, // 1.78.0: lange Namen/Orte brachen um und liefen unten aus dem Feld (16 px)
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: _dim(.7)),
                ),
            ],
          ),
        ),
      ],
    );
    final meter = app.demo || template
        ? LevelMeter(onLcd: true, fixed: tx ? -12 : -16, height: 9, segments: 16)
        : LevelMeter(onLcd: true, read: tx ? app.audio.mic.current : app.audio.rx.current, height: 9, segments: 16);
    final sig = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        SizedBox(width: compact ? 90 : 120, child: meter),
        const SizedBox(height: 5),
        _LossMeter(template ? null : call, tx: tx),
      ],
    );
    final timer = _lcdText2(_clock(dur), size: compact ? 18 : 21, right: true);
    return CustomPaint(
      painter: _GlowPainter(col, 12),
      child: Container(
        constraints: BoxConstraints(minHeight: compact ? 48 : 54),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Builder(
          builder: (_) {
            // kein LayoutBuilder: das Display misst seine Höhe selbst (IntrinsicHeight)
            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SizedBox(width: 44, child: dir),
                      Expanded(child: who),
                      const SizedBox(width: 8),
                      timer,
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const SizedBox(width: 44),
                      Expanded(
                        child: Text(
                          [band, type].where((e) => e.isNotEmpty).join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _mono.copyWith(fontSize: 11, color: _dim(.66)),
                        ),
                      ),
                      sig,
                    ],
                  ),
                ],
              );
            }
            return Row(
              children: [
                SizedBox(width: 56, child: dir),
                Expanded(flex: 14, child: who),
                const SizedBox(width: 10),
                Expanded(
                  flex: 8,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        band.isEmpty ? '–' : band,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _mono.copyWith(fontSize: 14, color: _lcdBright),
                      ),
                      Text(
                        type,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _mono.copyWith(fontSize: 11.5, color: _dim(.66)),
                      ),
                    ],
                  ),
                ),
                sig,
                const SizedBox(width: 12),
                SizedBox(width: 64, child: timer),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Zeichnet den RX/TX-Hintergrund selbst: der Shader entsteht bei jedem Zeichnen aus der aktuellen Größe. Ein
/// zwischengespeicherter Verlauf (BoxDecoration) hatte nach einer Größenänderung nur die alte Breite – harte Kante.
class _GlowPainter extends CustomPainter {
  final Color col;
  final double radius;
  _GlowPainter(this.col, this.radius);
  @override
  void paint(Canvas c, Size s) {
    final r = Offset.zero & s;
    final rr = RRect.fromRectAndRadius(r.deflate(.5), Radius.circular(radius));
    c.save();
    c.clipRRect(rr);
    // Verlauf aus schmalen, vorab berechneten Streifen (deckend) – sieht auf jeder Grafik gleich weich aus
    const n = 96;
    final w = s.width / n;
    final p = Paint()..isAntiAlias = false;
    for (var i = 0; i < n; i++) {
      final t = (i + .5) / n;
      // sanft auslaufende Kurve: kräftig links, weich nach rechts
      final a = (.03 + .14 * math.pow(1 - t, 1.8)) * (radioSkin.lightLcd ? .55 : 1);
      p.color = Color.alphaBlend(col.withValues(alpha: a.toDouble()), _lcdBase);
      c.drawRect(Rect.fromLTWH(i * w, 0, w + .6, s.height), p);
    }
    // weicher Schein von oben, damit es nicht flach wirkt
    const m = 24;
    final h = s.height / m;
    for (var j = 0; j < m; j++) {
      final t = (j + .5) / m;
      final a = .05 * math.pow(1 - t, 2);
      c.drawRect(Rect.fromLTWH(0, j * h, s.width, h + .6), Paint()..color = Colors.white.withValues(alpha: a.toDouble() * .35));
    }
    c.restore();
    c.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = col.withValues(alpha: .34),
    );
  }

  @override
  bool shouldRepaint(_GlowPainter o) => o.col != col;
}

Color get _lcdBase => radioSkin.lcdBase;

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 60) return 'gerade eben';
  if (d.inMinutes < 60) return 'vor ${d.inMinutes} min';
  return 'vor ${d.inHours} h';
}

/// Verlust (RX) bzw. Übersteuerung (TX) als kleiner Balken (.bermeter).
class _LossMeter extends StatelessWidget {
  final CallRecord? call;
  final bool tx;
  const _LossMeter(this.call, {required this.tx});
  @override
  Widget build(BuildContext context) {
    final c = call;
    final v = c == null ? null : (tx ? c.clipPct : c.lossPct);
    final q = c?.quality ?? Quality.none;
    final col = lcdInk(qualityColor(q), min: 3);
    final label = v == null ? (tx ? 'CLIP –' : 'VERL –') : (tx ? 'CLIP ${v.toStringAsFixed(1)} %' : 'VERL ${v.toStringAsFixed(1)} %');
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 56,
          height: 8,
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(color: _dim(.12), borderRadius: BorderRadius.circular(4)),
          child: FractionallySizedBox(
            widthFactor: v == null ? 0 : (v / (tx ? 5 : 10)).clamp(0.03, 1.0),
            child: Container(
              decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(4)),
            ),
          ),
        ),
        const SizedBox(width: 7),
        SizedBox(
          width: 92,
          child: Text(
            label,
            textAlign: TextAlign.right,
            maxLines: 1, // 1.78.0: nie umbrechen (größere Systemschrift) – sonst läuft das Sprecherfeld unten aus
            overflow: TextOverflow.fade,
            softWrap: false,
            style: _mono.copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: q == Quality.good || q == Quality.none ? _lcdBright : col),
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ Pegel live (Wellenform im 20-ms-Takt)
class _LevelLcd extends StatelessWidget {
  final AppController app;
  final bool slim;
  final Widget? trailing; // rechts in der Titelzeile (z. B. Betriebsart)
  final Widget? overlay; // über der Anzeige (PTT-Taste bzw. Zustand der Bluetooth-Taste)
  final bool stage; // groß als Bühne (Hochkant): VU-Zeiger dreht sich um die Mitte
  final Widget? footer; // unter der Anzeige, abgesetzt – verdeckt nichts
  final double? width; // 1.78.0: bekannte Breite (in IntrinsicHeight) – siehe [_Lcd.width]
  const _LevelLcd(this.app, {this.slim = false, this.trailing, this.overlay, this.stage = false, this.footer, this.width});

  @override
  Widget build(BuildContext context) {
    final c = app.currentCall;
    final avg = c == null || c.avgDb < -89 ? null : c.avgDb;
    final pillCol = avg == null ? lcdInk(N8Colors.grey) : (avg > -9 ? _badText : (avg > -30 ? _okText : _warnText));
    Widget legend(Color col, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 4),
        Text(
          t,
          style: _mono.copyWith(fontSize: 10, color: _dim(.6), fontWeight: FontWeight.w700),
        ),
      ],
    );
    return LcdFrame(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Width(
            width: width == null ? null : width! - 22,
            builder: (maxW) {
              // schmale Blöcke (eigene Anordnung): erst die Legende, dann den Ø-Pegel weglassen – die Betriebsart bleibt
              final hw = maxW - (trailing != null ? 110 : 0);
              final showLegend = !slim && hw >= 300, showPill = hw >= 215;
              return Row(
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        vizById(app.settings.vizStyle).title,
                        style: _mono.copyWith(fontSize: 12, fontWeight: FontWeight.w800, color: _lcdBright, letterSpacing: 1),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (showLegend) ...[legend(lcdRx, 'RX'), const SizedBox(width: 8), legend(lcdTx, 'TX')],
                  const Spacer(),
                  if (showPill)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: pillCol.withValues(alpha: .16),
                        border: Border.all(color: pillCol.withValues(alpha: .6)),
                      ),
                      child: Text(
                        avg == null ? '– dB' : 'Ø ${avg.toStringAsFixed(1)} dB',
                        style: _mono.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: pillCol),
                      ),
                    ),
                  if (trailing != null) ...[const SizedBox(width: 8), trailing!],
                ],
              );
            },
          ),
          const SizedBox(height: 5),
          Expanded(
            child: overlay == null && !stage
                ? LiveViz(app, style: app.settings.vizStyle, key: ValueKey(app.settings.vizStyle))
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      LiveViz(app, style: app.settings.vizStyle, stage: stage, key: ValueKey('${app.settings.vizStyle}-stage')),
                      ?overlay,
                    ],
                  ),
          ),
          if (footer != null) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.only(top: 6),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: _lcdTint.withValues(alpha: .22))),
              ),
              child: footer,
            ),
          ],
        ],
      ),
    );
  }
}

/// Hochkant (Handy, Tablet): die Anzeige „Pegel live“ als großes Display im Gehäuse – darüber die PTT-Taste
/// bzw. bei verbundener Bluetooth-Taste deren Zustand. Wellenform, Spektrum, Wasserfall, VU-Meter oder Oszilloskop
/// bekommen so die ganze Fläche.
class LevelStage extends StatelessWidget {
  final AppController app;
  final Widget? overlay; // über der Anzeige (PTT-Taste)
  final Widget? footer; // unter der Anzeige (Hinweise, Zustand der Bluetooth-Taste)
  final Widget? trailing;
  final bool hub; // VU-Zeiger dreht sich um die Mitte (PTT-Taste als Nabe)
  const LevelStage(this.app, {super.key, this.overlay, this.footer, this.trailing, this.hub = true});
  @override
  Widget build(BuildContext context) => _Body(
    padding: const EdgeInsets.all(8),
    child: _LevelLcd(app, trailing: trailing, overlay: overlay, footer: footer, stage: hub),
  );
}

/// Beschriftung auf dem Display (z. B. über der Anzeige): Kapsel in Display-Farbe, Schrift mit vollem Kontrast.
class LcdLabel extends StatelessWidget {
  final Widget? leading;
  final String text;
  final Color? color;
  final double size;
  const LcdLabel(this.text, {super.key, this.leading, this.color, this.size = 11.5});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(999),
      color: radioSkin.lcdBase.withValues(alpha: .82),
      border: Border.all(color: _dim(.5).withValues(alpha: .45)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: 5)],
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _mono.copyWith(fontSize: size, fontWeight: FontWeight.w700, color: color ?? _lcdText),
          ),
        ),
      ],
    ),
  );
}

/// Signalfarben mit Kontrast zum Display (für Beschriftungen auf dem Display außerhalb dieser Datei).
Color get lcdTextRx => _rxText;
Color get lcdTextTx => _txText;
Color get lcdTextOk => _okText;
Color get lcdTextWarn => _warnText;
Color get lcdTextBad => _badText;
Color get lcdTextMain => _lcdText;
Color lcdTextDim([double a = .6]) => _dim(a);

/// Wellenform von Empfang (blau) und Senden (magenta) – ein Balken je 20 ms, läuft mit 60 Bildern/s von rechts nach links,
/// synchron zum hörbaren Ton (Empfang) bzw. zum Mikrofon (Senden).
class LiveWave extends StatefulWidget {
  final AppController app;
  final bool onLcd; // im Display: Farben mit Kontrast zum Display-Hintergrund
  const LiveWave(this.app, {super.key, this.onLcd = true});
  @override
  State<LiveWave> createState() => _LiveWaveState();
}

class _LiveWaveState extends State<LiveWave> with SingleTickerProviderStateMixin {
  late final Ticker _t = createTicker(_tick)..start();
  DateTime _lastActive = DateTime.now();

  @override
  void initState() {
    super.initState();
    _t; // Ticker sofort starten (late-Feld würde sonst nie angelegt)
    widget.app.addListener(_wake);
  }

  /// Läuft kein Ton mehr, wandert die Wellenform noch hinaus (Nachlauf), dann steht sie still.
  void _tick(Duration _) {
    if (widget.app.audioActive) _lastActive = DateTime.now();
    if (DateTime.now().difference(_lastActive) > const Duration(milliseconds: 1500)) {
      _t.stop();
    }
    setState(() {});
  }

  void _wake() {
    if (mounted && !_t.isActive && widget.app.audioActive) _t.start();
  }

  @override
  void dispose() {
    widget.app.removeListener(_wake);
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _WavePainter(widget.app, widget.onLcd), size: Size.infinite);
}

class _WavePainter extends CustomPainter {
  final AppController app;
  final bool onLcd;
  _WavePainter(this.app, this.onLcd);

  static List<(int, double)> _demo(int now, Duration win, bool tx) {
    // Vorführung: sprachähnliche Hüllkurve
    final out = <(int, double)>[];
    final start = now - win.inMicroseconds;
    for (var t = start - start % 20000; t <= now; t += 20000) {
      final x = t / 1e6;
      final syll = (math.sin(x * 9.3) * .5 + .5) * (math.sin(x * 2.1 + 1) * .5 + .5);
      final pause = math.sin(x * .9) > -.55 ? 1.0 : .05;
      final noise = math.sin(x * 97.0) * .5 + math.sin(x * 61.3) * .5;
      out.add((t, -52 + 42 * syll * pause + 4 * noise));
    }
    return out;
  }

  @override
  void paint(Canvas c, Size s) {
    final now = DateTime.now().microsecondsSinceEpoch;
    const barPx = 3.0; // Breite je 20-ms-Rahmen
    final win = Duration(microseconds: (s.width / barPx * 20000).round());
    final mid = s.height / 2;
    // Hilfslinien: −9 dB (zu laut) und −30 dB (zu leise)
    double amp(double db) => ((db + 60) / 60).clamp(0.0, 1.0);
    final guide = Paint()
      ..color = Colors.white.withValues(alpha: .09)
      ..strokeWidth = 1;
    for (final g in [-9.0, -30.0]) {
      final dy = amp(g) * (mid - 2);
      for (var x = 0.0; x < s.width; x += 7) {
        c.drawLine(Offset(x, mid - dy), Offset(x + 3, mid - dy), guide);
        c.drawLine(Offset(x, mid + dy), Offset(x + 3, mid + dy), guide);
      }
    }
    c.drawLine(Offset(0, mid), Offset(s.width, mid), Paint()..color = _lcdTint.withValues(alpha: .25));
    void draw(List<(int, double)> frames, Color col) {
      final p = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [col.withValues(alpha: .55), col, col.withValues(alpha: .55)],
        ).createShader(Offset.zero & s);
      final glow = Paint()
        ..color = col.withValues(alpha: .35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      for (final (t, db) in frames) {
        final x = s.width - (now - t) / win.inMicroseconds * s.width;
        if (x < -barPx) continue;
        final h = math.max(1.0, amp(db) * (mid - 2));
        final r = RRect.fromRectAndRadius(Rect.fromLTWH(x - barPx + .6, mid - h, barPx - 1.2, h * 2), const Radius.circular(1.2));
        if (db > -30) c.drawRRect(r, glow);
        c.drawRRect(r, p);
      }
    }

    if (app.demo) {
      draw(_demo(now, win, app.pttActive), app.pttActive ? (onLcd ? lcdTx : txColor) : (onLcd ? lcdRx : rxColor));
    } else {
      draw(app.audio.rx.recent(win), onLcd ? lcdRx : rxColor);
      draw(app.audio.mic.recent(win), onLcd ? lcdTx : txColor);
    }
  }

  @override
  bool shouldRepaint(_WavePainter o) => true;
}

TextPainter _tp(String t, double size, Color c) => TextPainter(
  text: TextSpan(
    text: t,
    style: _mono.copyWith(fontSize: size, color: c),
  ),
  textDirection: TextDirection.ltr,
)..layout();

// ------------------------------------------------------------------ Instrumente
class Inst extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final Widget child;
  const Inst(this.title, {super.key, this.trailing, required this.child});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Colors.white.withValues(alpha: .045),
        border: Border.all(color: Colors.white.withValues(alpha: .09)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // Kachel-Titel: eher etwas kleiner als abgeschnitten
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: .9,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: .62),
                      fontFamily: l.family,
                    ),
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 8),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class JitterInst extends StatelessWidget {
  final AppController app;
  final String title;
  const JitterInst(this.app, {super.key, this.title = 'Jitter (Netz)'});
  @override
  Widget build(BuildContext context) {
    final rx = app.today.rx.where((c) => c.packets > 1).toList();
    final pts = rx.length > 24 ? rx.sublist(rx.length - 24) : rx;
    final avg = app.today.jitterAvg;
    return Inst(
      title,
      trailing: Text(
        avg == null ? '–' : 'Ø ${avg.toStringAsFixed(0)} ms',
        style: _mono.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white),
      ),
      child: pts.isEmpty
          ? Center(
              child: Text('noch keine Messung', style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: .4))),
            )
          : CustomPaint(
              painter: LinePainter(pts.map((c) => c.jitterMs).toList(), const Color(0xFFBF5AF2), max: 250, marks: const [90, 220], unit: 'ms'),
            ),
    );
  }
}

class LinePainter extends CustomPainter {
  final List<double> v;
  final Color color;
  final double max;
  final List<double> marks;
  final String unit;
  LinePainter(this.v, this.color, {required this.max, this.marks = const [], this.unit = ''});
  @override
  void paint(Canvas c, Size s) {
    double y(double x) => s.height - 4 - (x.clamp(0, max) / max) * (s.height - 8);
    final grid = Paint()..color = Colors.white.withValues(alpha: .10);
    for (final m in marks) {
      for (var x = 22.0; x < s.width; x += 7) {
        c.drawLine(Offset(x, y(m)), Offset(x + 3, y(m)), grid);
      }
      _tp(m.toStringAsFixed(0), 9.5, Colors.white.withValues(alpha: .4)).paint(c, Offset(0, y(m) - 6));
    }
    final x0 = 26.0, w = s.width - x0 - 6;
    final path = Path();
    for (var i = 0; i < v.length; i++) {
      final p = Offset(x0 + (v.length == 1 ? w / 2 : i / (v.length - 1) * w), y(v[i]));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    c.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
    for (var i = 0; i < v.length; i++) {
      final p = Offset(x0 + (v.length == 1 ? w / 2 : i / (v.length - 1) * w), y(v[i]));
      c.drawCircle(p, 3, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(LinePainter o) => true;
}

class QualityInst extends StatelessWidget {
  final AppController app;
  final String title;
  const QualityInst(this.app, {super.key, this.title = 'Sprachqualität heute'});
  @override
  Widget build(BuildContext context) {
    final t = app.today;
    final g = t.qualityCount(Quality.good), m = t.qualityCount(Quality.mid), b = t.qualityCount(Quality.bad);
    final sum = g + m + b;
    Widget seg(int n, Color c, {Color fg = const Color(0xFF0B1224)}) => n == 0
        ? const SizedBox.shrink()
        : Expanded(
            flex: n,
            child: Container(
              color: c,
              alignment: Alignment.center,
              child: Text(
                '$n',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: fg),
              ),
            ),
          );
    String f(double? v, String u, [int d = 1]) => v == null ? '–' : '${v.toStringAsFixed(d)} $u';
    Widget kv(String k, String v) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(k, style: TextStyle(fontSize: 10.5, color: Colors.white.withValues(alpha: .42))),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(v, style: _mono.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
        ),
      ],
    );
    return Inst(
      title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 20,
              child: sum == 0
                  ? Container(
                      color: Colors.white.withValues(alpha: .06),
                      alignment: Alignment.center,
                      child: Text('keine Daten', style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: .4))),
                    )
                  : Row(
                      children: [
                        seg(g, N8Colors.green),
                        seg(m, N8Colors.amber),
                        seg(b, N8Colors.red, fg: Colors.white),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            // so viele Wertezeilen, wie in die Kachel passen (je ~32 px) – nichts wird abgeschnitten
            child: LayoutBuilder(
              builder: (_, c) {
                final pairs = [
                  [kv('Ø Verlust (Netz)', f(t.lossAvg, '%')), kv('max. Verlust', f(t.lossMax, '%'))],
                  [
                    kv('Ø Jitter', f(t.jitterAvg, 'ms', 0)),
                    kv('Ø Pegel RX / TX', '${t.rxLevelAvg?.toStringAsFixed(0) ?? '–'} / ${t.txLevelAvg?.toStringAsFixed(0) ?? '–'} dB'),
                  ],
                  [kv('Pakete emp. / ges.', '${t.packetsRx} / ${t.packetsTx}'), kv('im Netz verloren', '≈ ${t.packetsLost}')],
                ];
                final n = ((c.maxHeight + 4) / 33).floor().clamp(0, pairs.length);
                return Column(
                  mainAxisAlignment: n > 1 ? MainAxisAlignment.spaceBetween : MainAxisAlignment.start,
                  children: [
                    for (final pair in pairs.take(n))
                      Row(
                        children: [
                          Expanded(child: pair[0]),
                          const SizedBox(width: 8),
                          Expanded(child: pair[1]),
                        ],
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class RecentInst extends StatelessWidget {
  final AppController app;
  final String title;
  final int max;
  final bool legend;
  const RecentInst(this.app, {super.key, this.title = 'Letzte Durchgänge · Verlust', this.max = 40, this.legend = true});
  @override
  Widget build(BuildContext context) {
    final calls = app.today.calls;
    final list = calls.length > max ? calls.sublist(calls.length - max) : calls;
    Widget lg(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 4),
        Text(
          t,
          style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: .7), fontWeight: FontWeight.w600),
        ),
      ],
    );
    return Inst(
      title,
      trailing: legend ? Row(mainAxisSize: MainAxisSize.min, children: [lg(N8Colors.green, 'RX gut'), const SizedBox(width: 8), lg(txColor, 'TX')]) : null,
      child: list.isEmpty
          ? Center(
              child: Text('noch keine Durchgänge', style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: .4))),
            )
          : CustomPaint(painter: BarsPainter(list)),
    );
  }
}

class BarsPainter extends CustomPainter {
  final List<CallRecord> calls;
  BarsPainter(this.calls);
  @override
  void paint(Canvas c, Size s) {
    const max = 10.0; // % Verlust für volle Höhe
    double y(double v) => s.height - (v.clamp(0, max) / max) * s.height;
    final grid = Paint()..color = Colors.white.withValues(alpha: .10);
    for (final m in [2.0, 8.0]) {
      for (var x = 22.0; x < s.width; x += 7) {
        c.drawLine(Offset(x, y(m)), Offset(x + 3, y(m)), grid);
      }
      _tp('${m.toInt()} %', 9.5, Colors.white.withValues(alpha: .4)).paint(c, Offset(0, y(m) - 12));
    }
    final x0 = 26.0;
    final w = (s.width - x0) / calls.length;
    for (var i = 0; i < calls.length; i++) {
      final r = calls[i];
      final h = r.tx ? 0.18 * s.height + (r.duration.inSeconds.clamp(0, 60) / 60) * .3 * s.height : math.max(3.0, s.height - y(r.lossPct));
      final col = r.tx ? txColor.withValues(alpha: .75) : qualityColor(r.quality);
      c.drawRect(Rect.fromLTWH(x0 + i * w + w * .12, s.height - h, w * .76, h), Paint()..color = col);
    }
  }

  @override
  bool shouldRepaint(BarsPainter o) => true;
}

class TodayStats extends StatelessWidget {
  final AppController app;
  final int cols;
  const TodayStats(this.app, {super.key, this.cols = 5});
  @override
  Widget build(BuildContext context) {
    final t = app.today;
    final items = [
      ('Durchgänge', '${t.count}', ''),
      ('Sprechzeit', _hm(t.airtime), ''),
      ('Empfangen', '${t.rx.length}', _hm(t.rxTime)),
      ('Gesendet', '${t.txs.length}', _hm(t.txTime)),
      ('Ø Verlust', t.lossAvg == null ? '–' : '${t.lossAvg!.toStringAsFixed(1)} %', ''),
    ];
    return LayoutBuilder(
      builder: (_, c) {
        final w = (c.maxWidth - (cols - 1) * 8) / cols;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (k, v, sub) in items)
              Container(
                width: w,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: Colors.white.withValues(alpha: .04),
                  border: Border.all(color: Colors.white.withValues(alpha: .07)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      k.toUpperCase(),
                      style: TextStyle(fontSize: 10.5, letterSpacing: 1.1, color: Colors.white.withValues(alpha: .42), fontWeight: FontWeight.w700),
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: v,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white),
                          ),
                          if (sub.isNotEmpty)
                            TextSpan(
                              text: '  $sub',
                              style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: .6)),
                            ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Kleines Display für PoC-Funkgeräte und Mini-Bildschirme (ab 240×320): LEDs, Raum, Uhr, Sprecher, Pegel, Zeit.
class MiniRadio extends StatefulWidget {
  final AppController app;
  const MiniRadio(this.app, {super.key});
  @override
  State<MiniRadio> createState() => _MiniRadioState();
}

class _MiniRadioState extends State<MiniRadio> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final f = app.frn;
    final online = f.online || app.demo;
    final tx = app.pttActive;
    final waiting = tx && f.tx == TxState.waiting && !app.demo;
    final t = app.talker;
    final now = DateTime.now();
    final clock = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final active = tx || t != null;
    final call = app.currentCall;
    final callsign = tx ? (call?.callsign ?? 'TX') : (t?.callsign ?? '');
    final sub = tx ? 'Du sendest${waiting ? ' – warte auf Freigabe' : ''}' : [t?.name ?? '', t?.station?.city ?? ''].where((e) => e.isNotEmpty).join(' · ');
    final start = tx ? (app.txStart ?? now) : (t?.start ?? now);
    final leds = Wrap(
      spacing: 8,
      runSpacing: 2,
      children: [
        Led('RX', t != null ? LedState.pulse : LedState.off, _rxCol),
        Led('TX', tx ? (waiting ? LedState.blink : LedState.on) : LedState.off, waiting ? N8Colors.amber : _txCol),
        Led(
          'NET',
          online ? LedState.on : (f.state == FrnState.connecting || f.state == FrnState.loggingIn ? LedState.blink : LedState.off),
          online ? _okCol : N8Colors.amber,
        ),
        if (app.settings.blePtt || app.demo)
          Led('BT', app.ble.connected || app.demo ? LedState.on : LedState.blink, app.ble.connected || app.demo ? _okCol : N8Colors.amber),
      ],
    );
    final bat = app.demo ? 82 : (app.ble.connected ? app.ble.battery : -1);
    Widget slot(bool active, bool tx, String callsign, String sub, Duration dur, Widget meter) {
      final col = tx ? _txCol : _rxCol;
      return CustomPaint(
        painter: active ? _GlowPainter(col, 10) : null,
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          decoration: active
              ? null
              : BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: _lcdTint.withValues(alpha: .04),
                  border: Border.all(color: _lcdTint.withValues(alpha: .12)),
                ),
          child: active
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text(tx ? '▲' : '▼', style: TextStyle(fontSize: 12, color: tx ? _txText : _rxText)),
                        const SizedBox(width: 6),
                        Expanded(child: _lcdText2(callsign, size: 19, alpha: true, spacing: .6)),
                        _lcdText2(_clock(dur), size: 17, right: true),
                      ],
                    ),
                    if (sub.isNotEmpty)
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: _dim(.7)),
                      ),
                    const SizedBox(height: 5),
                    meter,
                  ],
                )
              : Center(
                  child: Text(
                    online ? 'BEREIT' : 'GETRENNT',
                    textAlign: TextAlign.center,
                    style: _mono.copyWith(fontSize: 15, letterSpacing: 3, fontWeight: FontWeight.w800, color: _dim(.8)),
                  ),
                ),
        ),
      );
    }

    return LcdFrame(
      padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: leds),
              _lcdText2(clock, size: 13, weight: FontWeight.w700, right: true),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Builder(
                  builder: (bctx) => Material(
                    type: MaterialType.transparency,
                    textStyle: DefaultTextStyle.of(bctx).style,
                    child: InkWell(
                      onTap: app.rooms.length > 1 ? () => showRoomMenu(bctx, app) : null,
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              app.currentRoom.isEmpty ? '–' : app.currentRoom.toUpperCase(),
                              overflow: TextOverflow.ellipsis,
                              style: _mono.copyWith(fontSize: 12, letterSpacing: 1, color: _lcdAccent, fontWeight: FontWeight.w800),
                            ),
                          ),
                          if (app.rooms.length > 1) Icon(Icons.expand_more, size: 15, color: _lcdAccent),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Text('${app.stations.length} ST', style: _mono.copyWith(fontSize: 11, color: _dim(.7))),
              if (bat >= 0) ...[
                const SizedBox(width: 8),
                Icon(Icons.battery_std, size: 12, color: bat <= 15 ? _badText : _dim(.7)),
                Text('$bat%', style: _mono.copyWith(fontSize: 11, color: _dim(.7))),
              ],
            ],
          ),
          const SizedBox(height: 6),
          // Höhe immer wie beim Senden (unsichtbare TX-Vorlage), damit nichts springt
          Stack(
            children: [
              IgnorePointer(
                child: Opacity(
                  opacity: 0,
                  child: slot(true, true, 'DO0XXX', 'Du sendest', Duration.zero, LevelMeter(onLcd: true, fixed: -12, height: 7, segments: 20)),
                ),
              ),
              Positioned.fill(
                child: slot(
                  active,
                  tx,
                  callsign,
                  sub,
                  now.difference(start),
                  app.demo
                      ? LevelMeter(onLcd: true, fixed: tx ? -12 : -16, height: 7, segments: 20)
                      : LevelMeter(onLcd: true, read: tx ? app.audio.mic.current : app.audio.rx.current, height: 7, segments: 20),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Kleine Bluetooth-Zeile im Display (ohne Knöpfe): PTT-Taste und Audiogerät mit Akku und Signal.
class _BtLine extends StatelessWidget {
  final AppController app;
  const _BtLine(this.app);

  @override
  Widget build(BuildContext context) {
    final parts = <Widget>[];
    Widget item(IconData ic, String name, {int battery = -1, int rssi = 0, Color? dot}) => Padding(
      padding: EdgeInsets.zero,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot != null) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
          ],
          Icon(ic, size: 12, color: _dim(.65)),
          const SizedBox(width: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(
              name,
              overflow: TextOverflow.ellipsis,
              style: _mono.copyWith(fontSize: 10.5, color: _dim(.75)),
            ),
          ),
          if (rssi != 0) ...[const SizedBox(width: 5), Text('$rssi dBm', style: _mono.copyWith(fontSize: 10.5, color: _dim(.5)))],
          if (battery >= 0) ...[
            const SizedBox(width: 5),
            Icon(battery <= 15 ? Icons.battery_alert : Icons.battery_std, size: 12, color: battery <= 15 ? _badText : (battery <= 35 ? _warnText : _okText)),
            Text('$battery%', style: _mono.copyWith(fontSize: 10.5, color: _dim(.75))),
          ],
        ],
      ),
    );
    // nur aktive Geräte: PTT-Taste, Lautsprecher, Mikrofon (bzw. ein Headset für beides)
    for (final (role, icon, name, bat, rssi) in btActiveItems(app)) {
      parts.add(item(icon, name, battery: bat, rssi: rssi, dot: role == 'ptt' ? _okText : null));
    }
    final dash = BorderSide(color: _lcdTint.withValues(alpha: .18));
    return Container(
      padding: const EdgeInsets.only(top: 5),
      decoration: BoxDecoration(border: Border(top: dash)),
      child: Row(
        children: [
          Icon(Icons.bluetooth, size: 12, color: _lcdAccent.withValues(alpha: .8)),
          const SizedBox(width: 6),
          // nur ganze Geräte-Einträge, kein Abschneiden am Rand
          Expanded(
            child: FitRow(
              height: 15,
              spacing: 14,
              children: [
                if (parts.isEmpty) Text('kein Bluetooth-Gerät aktiv', style: _mono.copyWith(fontSize: 10.5, color: _dim(.4))),
                ...parts,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Aktive Bluetooth-Geräte für Funkdisplay und PTT-Status: nur, was gerade wirklich benutzt wird – die verbundene
/// PTT-Taste, der Lautsprecher (Ton läuft darüber) und das Mikrofon. Ein Headset für beides erscheint einmal.
/// (Rolle, Symbol, Name, Akku, Signal; Rolle: ptt · audio · speaker · mic)
List<(String, IconData, String, int, int)> btActiveItems(AppController app) {
  final out = <(String, IconData, String, int, int)>[];
  final ble = app.ble;
  if (app.demo || (app.settings.blePtt && ble.connected)) {
    final n = app.demo ? 'PTT-Z' : (ble.name.isNotEmpty ? ble.name : (app.settings.bleDeviceName.isNotEmpty ? app.settings.bleDeviceName : 'PTT-Taste'));
    out.add(('ptt', Icons.radio_button_checked, n, app.demo ? 82 : ble.battery, app.demo ? -58 : ble.rssi));
  }
  final devs = app.demo
      ? const [
          BtAudioDevice('Jabra Talk 65', 'DEMO:01', 64, profiles: ['hfp'], voice: true),
          BtAudioDevice('Sony WH-1000XM5', 'DEMO:02', 80, profiles: ['a2dp', 'hfp']),
        ]
      : app.btAudio.devices;
  final s = app.settings;
  final voice = devs.where((d) => d.voice).firstOrNull ??
      // Headset-Modus mit Sprachverbindung nach Bedarf: das gewählte Sprechgerät ist bereit, auch zwischen den Durchgängen
      (s.btAudioRoute
          ? (devs.where((d) => d.address == s.btVoiceAddress.toUpperCase() && d.canVoice).firstOrNull ?? devs.where((d) => d.canVoice).firstOrNull)
          : null);
  final media = devs.where((d) => d.media).firstOrNull;
  final speaker = voice ?? media;
  if (speaker != null && voice != null && speaker.address == voice.address) {
    out.add(('audio', Icons.headset_mic_outlined, speaker.name, speaker.battery, 0));
  } else {
    if (speaker != null) out.add(('speaker', Icons.volume_up_outlined, speaker.name, speaker.battery, 0));
    if (voice != null) out.add(('mic', Icons.mic_none_rounded, voice.name, voice.battery, 0));
  }
  return out;
}

/// Letzte Sprecher im Display: Rufzeichen und Dauer, neueste zuerst.
class _LastLine extends StatelessWidget {
  final AppController app;
  const _LastLine(this.app);
  @override
  Widget build(BuildContext context) {
    final list = app.heard.where((h) => h.duration > Duration.zero).take(6).toList();
    String hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    final dash = BorderSide(color: _lcdTint.withValues(alpha: .18));
    return Container(
      padding: const EdgeInsets.only(top: 5),
      decoration: BoxDecoration(border: Border(top: dash)),
      child: Row(
        children: [
          Text(
            'ZULETZT',
            style: _mono.copyWith(fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: _lcdAccent.withValues(alpha: .8)),
          ),
          const SizedBox(width: 8),
          // nur ganze Einträge – der letzte wird nicht am Rand abgeschnitten
          Expanded(
            child: FitRow(
              height: 15,
              spacing: 14,
              children: [
                if (list.isEmpty) Text('noch niemand gehört', style: _mono.copyWith(fontSize: 10.5, color: _dim(.4))),
                for (final h in list)
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${hm(h.start)} ',
                          style: _mono.copyWith(fontSize: 10.5, color: _dim(.45)),
                        ),
                        TextSpan(
                          text: h.callsign,
                          style: _mono.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: _lcdBright),
                        ),
                        TextSpan(
                          text: ' ${_clock(h.duration)}',
                          style: _mono.copyWith(fontSize: 10.5, color: _rxText),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
