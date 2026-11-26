// Der Client als Funkgerät – gleiche Optik wie die Live-Ansicht des N8-HotSpot:
// Gehäuse mit LED-Leiste, LCD mit Sprecher (RX/TX), „Pegel live“, Instrumente (Jitter, Sprachqualität heute,
// letzte Durchgänge) und Tageswerte.

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/stats.dart';
import '../../frn/frn_client.dart';
import '../../theme/n8_theme.dart';
import 'n8_widgets.dart';

enum RadioSize { full, medium, mini }

const _lcdText = Color(0xFFCFEFFF);
const _lcdBright = Color(0xFFF4FBFF);
const _lcdAccent = Color(0xFF8FDCFF);
const _rxCol = N8Colors.green;
const _txCol = Color(0xFFFF453A);

String _clock(Duration d) {
  final m = d.inMinutes, s = d.inSeconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

String _hm(Duration d) => d.inHours > 0 ? '${d.inHours} h ${d.inMinutes % 60} m' : (d.inMinutes > 0 ? '${d.inMinutes} m ${d.inSeconds % 60} s' : '${d.inSeconds} s');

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
  const RadioPanel(this.app, {super.key, this.size = RadioSize.full});

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final mini = size == RadioSize.mini;
    if (mini) return MiniRadio(app);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: l.light
              ? [const Color(0xFF2E3548), const Color(0xFF1A1F2E)]
              : [const Color(0xFF2A3042).withValues(alpha: .92), const Color(0xFF141824).withValues(alpha: .96)],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: .10)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .40), blurRadius: 36, offset: const Offset(0, 12))],
      ),
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        final side = w >= 620; // Pegelverlauf neben dem Display
        final children = <Widget>[
          _RadioBar(app, compact: w < 520),
          const SizedBox(height: 6),
          if (side)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(flex: 13, child: _Lcd(app, compact: w < 760)),
                const SizedBox(width: 8),
                Expanded(flex: 7, child: _LevelLcd(app, slim: w < 900)),
              ]),
            )
          else ...[
            _Lcd(app, compact: true),
            const SizedBox(height: 6),
            SizedBox(height: 74, child: _LevelLcd(app, slim: true)),
          ],
          const SizedBox(height: 6),
          _StatsToggle(app, wide: w >= 720),
        ];
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
      }),
    );
  }
}

/// Statistik einklappbar: zugeklappt nur eine Zeile mit den wichtigsten Werten.
class _StatsToggle extends StatelessWidget {
  final AppController app;
  final bool wide;
  const _StatsToggle(this.app, {required this.wide});
  @override
  Widget build(BuildContext context) {
    final open = app.settings.radioStats;
    final t = app.today;
    final g = t.qualityCount(Quality.good), m = t.qualityCount(Quality.mid), b = t.qualityCount(Quality.bad);
    Widget chip(String k, String v, [Color? c]) => Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '$k ', style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: .45), fontWeight: FontWeight.w600)),
            TextSpan(text: v, style: _mono.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: c ?? Colors.white)),
          ])),
        );
    final head = InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        app.settings.radioStats = !open;
        unawaited(app.saveSettings());
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(children: [
          AnimatedRotation(turns: open ? .25 : 0, duration: const Duration(milliseconds: 150),
              child: Icon(Icons.chevron_right, size: 16, color: Colors.white.withValues(alpha: .6))),
          const SizedBox(width: 4),
          Text('STATISTIK', style: TextStyle(fontSize: 10.5, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: Colors.white.withValues(alpha: .6))),
          const SizedBox(width: 12),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                chip('Durchgänge', '${t.count}'),
                chip('Sprechzeit', _hm(t.airtime)),
                chip('Ø Verlust', t.lossAvg == null ? '–' : '${t.lossAvg!.toStringAsFixed(1)} %'),
                chip('Ø Jitter', t.jitterAvg == null ? '–' : '${t.jitterAvg!.toStringAsFixed(0)} ms'),
                if (g + m + b > 0) ...[
                  chip('●', '$g', N8Colors.green),
                  chip('●', '$m', N8Colors.amber),
                  chip('●', '$b', N8Colors.red),
                ],
              ]),
            ),
          ),
        ]),
      ),
    );
    if (!open) return head;
    final inst = [_JitterInst(app), _QualityInst(app), _RecentInst(app)];
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      head,
      const SizedBox(height: 6),
      if (wide)
        SizedBox(
          height: 186,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < inst.length; i++) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: inst[i])],
          ]),
        )
      else
        for (final x in inst) Padding(padding: const EdgeInsets.only(bottom: 8), child: SizedBox(height: 186, child: x)),
      const SizedBox(height: 8),
      _Today(app, cols: wide ? 5 : 3),
    ]);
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
      Led('NET', net, f.state == FrnState.error ? _txCol : (online ? _rxCol : N8Colors.amber), tip: 'Verbindung zum FRN-Server'),
      Led('MIC', app.audio.inputReady || app.demo ? LedState.on : LedState.off, app.audio.inputReady || app.demo ? _rxCol : _txCol,
          tip: 'Mikrofon bereit'),
      if (app.settings.blePtt || app.demo)
        Led('BT', app.ble.connected || app.demo ? LedState.on : LedState.blink, const Color(0xFF5AC8FA),
            tip: 'Bluetooth-PTT-Taste: ${app.demo ? 'verbunden' : app.ble.status}'),
      if (app.btAudio.active || app.demo) Led('HEADSET', LedState.on, const Color(0xFF5AC8FA), tip: 'Bluetooth-Audio: ${app.btAudio.summary}'),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 4,
        spacing: 10,
        children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(7),
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [l.accent, const Color(0xFF2A8BD8)]),
                boxShadow: [BoxShadow(color: l.accent.withValues(alpha: .35), blurRadius: 14)],
              ),
              child: const Text('N8', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 1, color: Color(0xFF0B1224))),
            ),
            const SizedBox(width: 8),
            Text('CLIENT · FRN', style: TextStyle(fontSize: 11.5, letterSpacing: 1.6, color: Colors.white.withValues(alpha: .62), fontWeight: FontWeight.w700)),

          ]),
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
        return Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 11,
            height: 11,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: on
                  ? RadialGradient(center: const Alignment(-.3, -.4), colors: [Color.lerp(c, Colors.white, .75)!, c, Color.lerp(c, Colors.black, .45)!], stops: const [0, .45, 1])
                  : null,
              color: on ? null : const Color(0xFF262B38),
              boxShadow: on
                  ? [BoxShadow(color: c.withValues(alpha: .9), blurRadius: 10 * glow)]
                  : [BoxShadow(color: Colors.black.withValues(alpha: .7), blurRadius: 2, spreadRadius: -1)],
            ),
          ),
          const SizedBox(width: 6),
          Text(widget.label,
              style: TextStyle(
                  fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: on ? const Color(0xFFF5F7FB) : const Color(0x61EBF0FA))),
        ]);
      },
    );
    return widget.tip == null ? w : Tooltip(message: widget.tip!, child: w);
  }
}

// ------------------------------------------------------------------ LCD
BoxDecoration _lcdBox() => BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0A1A24), Color(0xFF07121B)]),
      border: Border.all(color: const Color(0xFF5AC8FA).withValues(alpha: .25)),
      boxShadow: [
        BoxShadow(color: const Color(0xFF5AC8FA).withValues(alpha: .08), blurRadius: 30),
      ],
    );

class _LcdFrame extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const _LcdFrame({required this.child, this.padding = const EdgeInsets.fromLTRB(14, 10, 14, 9)});
  @override
  Widget build(BuildContext context) => Container(
        decoration: _lcdBox(),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-.4, -1.2),
                    radius: 1.3,
                    colors: [const Color(0xFF5AC8FA).withValues(alpha: .16), Colors.transparent],
                  ),
                ),
              ),
            ),
            Positioned.fill(child: CustomPaint(painter: _ScanLines())),
            Padding(padding: padding, child: child),
          ]),
        ),
      );
}

class _ScanLines extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = Colors.white.withValues(alpha: .025);
    for (var y = 0.0; y < s.height; y += 3) {
      c.drawRect(Rect.fromLTWH(0, y, s.width, 1), p);
    }
  }

  @override
  bool shouldRepaint(_ScanLines o) => false;
}

const _mono = TextStyle(fontFamily: n8Mono, fontFeatures: [FontFeature.tabularFigures()]);

class _Lcd extends StatefulWidget {
  final AppController app;
  final bool compact;
  const _Lcd(this.app, {this.compact = false});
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
        ? ('verbunden', const Color(0xFF6FF0A0))
        : (f.state == FrnState.connecting || f.state == FrnState.loggingIn
            ? ('verbinde', const Color(0xFFFFE066))
            : (f.state == FrnState.error ? ('abgelehnt', const Color(0xFFFF8A80)) : ('getrennt', const Color(0xFFFF8A80))));
    final room = app.currentRoom.isEmpty ? '–' : app.currentRoom;
    final top = DefaultTextStyle(
      style: _mono.copyWith(fontSize: 12, color: _lcdText.withValues(alpha: .78)),
      child: Row(children: [
        Text(app.settings.account.callsign.isEmpty ? 'NOCALL' : app.settings.account.callsign,
            style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFEAF8FF), letterSpacing: 1)),
        const SizedBox(width: 12),
        Flexible(
          child: Tooltip(
            message: '${f.connectedHost.isNotEmpty ? f.connectedHost : app.settings.server.host} · GSM 06.10 · 13 kbit/s'
                '${f.access.isNotEmpty ? ' · Zugang ${f.access}' : ''}${f.serverVersion.isNotEmpty ? ' · Server ${f.serverVersion}' : ''}',
            child: Text(widget.compact ? room : '$room · ${app.stations.length} Stationen', overflow: TextOverflow.ellipsis),
          ),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: stCol)),
          child: Text(stTxt, style: TextStyle(fontSize: 10, color: stCol)),
        ),
        const Spacer(),
        Text(clock, style: const TextStyle(color: Color(0xFFEAF8FF), fontWeight: FontWeight.w700)),
      ]),
    );
    return _LcdFrame(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        top,
        const SizedBox(height: 6),
        _Slot(app, compact: widget.compact),
      ]),
    );
  }
}

class _Slot extends StatelessWidget {
  final AppController app;
  final bool compact;
  const _Slot(this.app, {this.compact = false});

  @override
  Widget build(BuildContext context) {
    final tx = app.pttActive;
    final t = app.talker;
    final call = app.currentCall;
    final active = tx || t != null;
    final waiting = tx && app.frn.tx == TxState.waiting && !app.demo;
    final col = tx ? _txCol : _rxCol;
    final dir = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('FRN', style: _mono.copyWith(fontWeight: FontWeight.w800, fontSize: compact ? 13 : 15, color: _lcdAccent, letterSpacing: .6)),
      if (active)
        Text(tx ? (waiting ? '… WARTE' : '▲ TX') : '▼ RX',
            style: _mono.copyWith(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: tx ? const Color(0xFFFF8A80) : const Color(0xFF6FF0A0))),
    ]);
    if (!active) {
      final last = app.lastCall;
      return Container(
        constraints: BoxConstraints(minHeight: compact ? 44 : 54),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: const Color(0xFF5AC8FA).withValues(alpha: .04),
          border: Border.all(color: const Color(0xFF5AC8FA).withValues(alpha: .10)),
        ),
        child: Row(children: [
          SizedBox(width: compact ? 44 : 56, child: dir),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(app.frn.online || app.demo ? 'BEREIT · RUHE IM RAUM' : 'NICHT VERBUNDEN',
                  style: _mono.copyWith(fontSize: 12, letterSpacing: 1.4, color: _lcdText.withValues(alpha: .85))),
              Text(last == null ? 'Noch nichts gehört' : 'Zuletzt: ${last.callsign} · ${_clock(last.duration)} · ${_ago(last.start.add(last.duration))}',
                  overflow: TextOverflow.ellipsis, style: _mono.copyWith(fontSize: 12.5, color: _lcdText.withValues(alpha: .6))),
            ]),
          ),
        ]),
      );
    }
    final st = t?.station;
    final callsign = tx ? (call?.callsign ?? 'TX') : (t?.callsign ?? '?');
    final sub = tx
        ? [app.settings.account.opName, app.settings.account.city].where((e) => e.isNotEmpty).join(' · ')
        : [t?.name ?? '', st?.city ?? ''].where((e) => e.isNotEmpty).join(' · ');
    final band = tx ? app.settings.account.band : (st?.band ?? '');
    final type = tx ? 'N8 CLIENT' : (st?.type ?? '').toUpperCase();
    final start = tx ? (app.txStart ?? DateTime.now()) : t!.start;
    final dur = DateTime.now().difference(start);
    final who = Row(children: [
      N8Avatar(callsign.length >= 2 ? callsign.substring(0, 2).toUpperCase() : callsign, size: compact ? 30 : 36,
          colors: tx ? const [Color(0xFFFF6961), N8Colors.orange] : null),
      const SizedBox(width: 10),
      Expanded(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(callsign,
              overflow: TextOverflow.ellipsis,
              style: _mono.copyWith(
                  fontSize: compact ? 18 : 20,
                  fontWeight: FontWeight.w800,
                  color: _lcdBright,
                  letterSpacing: .8,
                  shadows: [Shadow(color: _lcdAccent.withValues(alpha: .35), blurRadius: 12)])),
          if (sub.isNotEmpty)
            Text(sub, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: _lcdText.withValues(alpha: .7))),
        ]),
      ),
    ]);
    final meter = app.demo
        ? LevelMeter(fixed: tx ? -12 : -16, height: 9, segments: 16)
        : LevelMeter(read: tx ? app.audio.mic.current : app.audio.rx.current, height: 9, segments: 16);
    final sig = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
      SizedBox(width: compact ? 90 : 120, child: meter),
      const SizedBox(height: 5),
      _LossMeter(call, tx: tx),
    ]);
    final timer = Text(_clock(dur), textAlign: TextAlign.right, style: _mono.copyWith(fontSize: compact ? 17 : 20, fontWeight: FontWeight.w800, color: _lcdBright));
    return Container(
      constraints: BoxConstraints(minHeight: compact ? 48 : 54),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(colors: [col.withValues(alpha: .20), col.withValues(alpha: .05)]),
        border: Border.all(color: col.withValues(alpha: .5)),
      ),
      child: Builder(builder: (_) {
        // kein LayoutBuilder: das Display misst seine Höhe selbst (IntrinsicHeight)
        if (compact) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [SizedBox(width: 44, child: dir), Expanded(child: who), const SizedBox(width: 8), timer]),
            const SizedBox(height: 6),
            Row(children: [
              const SizedBox(width: 44),
              Expanded(
                child: Text([band, type].where((e) => e.isNotEmpty).join(' · '),
                    overflow: TextOverflow.ellipsis, style: _mono.copyWith(fontSize: 11, color: _lcdText.withValues(alpha: .66))),
              ),
              sig,
            ]),
          ]);
        }
        return Row(children: [
          SizedBox(width: 56, child: dir),
          Expanded(flex: 14, child: who),
          const SizedBox(width: 10),
          Expanded(
            flex: 8,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(band.isEmpty ? '–' : band, overflow: TextOverflow.ellipsis, style: _mono.copyWith(fontSize: 14, color: const Color(0xFFEAF8FF))),
              Text(type, overflow: TextOverflow.ellipsis, style: _mono.copyWith(fontSize: 11.5, color: _lcdText.withValues(alpha: .66))),
            ]),
          ),
          sig,
          const SizedBox(width: 12),
          SizedBox(width: 64, child: timer),
        ]);
      }),
    );
  }
}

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
    final col = qualityColor(q);
    final label = v == null ? (tx ? 'CLIP –' : 'VERL –') : (tx ? 'CLIP ${v.toStringAsFixed(1)} %' : 'VERL ${v.toStringAsFixed(1)} %');
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 56,
        height: 8,
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(color: _lcdText.withValues(alpha: .12), borderRadius: BorderRadius.circular(4)),
        child: FractionallySizedBox(
          widthFactor: v == null ? 0 : (v / (tx ? 5 : 10)).clamp(0.03, 1.0),
          child: Container(decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(4))),
        ),
      ),
      const SizedBox(width: 7),
      SizedBox(
        width: 92,
        child: Text(label,
            textAlign: TextAlign.right,
            style: _mono.copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: q == Quality.good || q == Quality.none ? const Color(0xFFEAF8FF) : col)),
      ),
    ]);
  }
}

// ------------------------------------------------------------------ Pegel live
class _LevelLcd extends StatefulWidget {
  final AppController app;
  final bool slim;
  const _LevelLcd(this.app, {this.slim = false});
  @override
  State<_LevelLcd> createState() => _LevelLcdState();
}

class _LevelLcdState extends State<_LevelLcd> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (widget.app.talker != null || widget.app.pttActive) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.app.currentCall;
    final live = widget.app.talker != null || widget.app.pttActive;
    final avg = c == null || c.avgDb < -89 ? null : c.avgDb;
    final pillCol = avg == null ? N8Colors.grey : (avg > -9 ? N8Colors.red : (avg > -30 ? N8Colors.green : N8Colors.amber));
    return _LcdFrame(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text('PEGEL LIVE', style: _mono.copyWith(fontSize: 12.5, fontWeight: FontWeight.w800, color: const Color(0xFFEAF8FF), letterSpacing: 1)),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: pillCol.withValues(alpha: .16),
              border: Border.all(color: pillCol.withValues(alpha: .6)),
            ),
            child: Text(avg == null ? '– dB' : 'Ø ${avg.toStringAsFixed(1)} dB',
                style: _mono.copyWith(fontSize: 11.5, fontWeight: FontWeight.w800, color: pillCol)),
          ),
        ]),
        SizedBox(height: widget.slim ? 3 : 5),
        Expanded(
          child: c == null || c.curve.isEmpty
              ? Center(child: Text('Noch kein Durchgang', style: TextStyle(fontSize: 12.5, color: _lcdText.withValues(alpha: .45))))
              : CustomPaint(
                  painter: _CurvePainter(c.curve, c.tx ? const Color(0xFFFF8A80) : const Color(0xFF5AC8FA),
                      caption: widget.slim ? '' : '${c.callsign} · ${live ? 'jetzt' : _ago(c.start.add(c.duration))}'),
                ),
        ),
      ]),
    );
  }
}

TextPainter _tp(String t, double size, Color c) =>
    TextPainter(text: TextSpan(text: t, style: _mono.copyWith(fontSize: size, color: c)), textDirection: TextDirection.ltr)..layout();

class _CurvePainter extends CustomPainter {
  final List<double> v;
  final Color color;
  final String caption;
  _CurvePainter(this.v, this.color, {this.caption = ''});
  @override
  void paint(Canvas c, Size s) {
    const lo = -60.0, hi = 0.0;
    double y(double db) => s.height - (db.clamp(lo, hi) - lo) / (hi - lo) * s.height;
    // Zonen: zu leise (unter −30), gut, zu laut (über −9)
    c.drawRect(Rect.fromLTRB(0, y(-9), s.width, 0), Paint()..color = N8Colors.red.withValues(alpha: .07));
    c.drawRect(Rect.fromLTRB(0, y(-30), s.width, y(-9)), Paint()..color = N8Colors.green.withValues(alpha: .07));
    c.drawRect(Rect.fromLTRB(0, s.height, s.width, y(-30)), Paint()..color = N8Colors.amber.withValues(alpha: .05));
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: .10)
      ..strokeWidth = 1;
    for (final g in [-9.0, -30.0]) {
      for (var x = 0.0; x < s.width; x += 7) {
        c.drawLine(Offset(x, y(g)), Offset(x + 3, y(g)), grid);
      }
      _tp('${g.toInt()}', 9.5, Colors.white.withValues(alpha: .4)).paint(c, Offset(2, y(g) - 12));
    }
    final pts = v.length > 150 ? v.sublist(v.length - 150) : v;
    final n = math.max(pts.length, 30);
    final dx = s.width / (n - 1);
    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final p = Offset(i * dx, y(pts[i]));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    final area = Path.from(path)
      ..lineTo((pts.length - 1) * dx, s.height)
      ..lineTo(0, s.height)
      ..close();
    c.drawPath(area,
        Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color.withValues(alpha: .35), color.withValues(alpha: .02)]).createShader(Offset.zero & s));
    c.drawPath(path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round);
    final last = Offset((pts.length - 1) * dx, y(pts.last));
    c.drawCircle(last, 4, Paint()..color = const Color(0xFFFFD60A));
    if (caption.isNotEmpty) {
      final tp = _tp(caption, 10.5, Colors.white.withValues(alpha: .55));
      tp.paint(c, Offset(s.width - tp.width - 4, 0));
    }
  }

  @override
  bool shouldRepaint(_CurvePainter o) => true;
}

// ------------------------------------------------------------------ Instrumente
class _Inst extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final Widget child;
  const _Inst(this.title, {this.trailing, required this.child});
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
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(title.toUpperCase(),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, letterSpacing: .9, fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: .62), fontFamily: l.family)),
          ),
          ?trailing,
        ]),
        const SizedBox(height: 8),
        Expanded(child: child),
      ]),
    );
  }
}

class _JitterInst extends StatelessWidget {
  final AppController app;
  const _JitterInst(this.app);
  @override
  Widget build(BuildContext context) {
    final rx = app.today.rx.where((c) => c.packets > 1).toList();
    final pts = rx.length > 24 ? rx.sublist(rx.length - 24) : rx;
    final avg = app.today.jitterAvg;
    return _Inst('Jitter (Netz)',
        trailing: Text(avg == null ? '–' : 'Ø ${avg.toStringAsFixed(0)} ms',
            style: _mono.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
        child: pts.isEmpty
            ? Center(child: Text('noch keine Messung', style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: .4))))
            : CustomPaint(painter: _LinePainter(pts.map((c) => c.jitterMs).toList(), const Color(0xFFBF5AF2), max: 250, marks: const [90, 220], unit: 'ms')));
  }
}

class _LinePainter extends CustomPainter {
  final List<double> v;
  final Color color;
  final double max;
  final List<double> marks;
  final String unit;
  _LinePainter(this.v, this.color, {required this.max, this.marks = const [], this.unit = ''});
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
    c.drawPath(path,
        Paint()
          ..color = color
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke);
    for (var i = 0; i < v.length; i++) {
      final p = Offset(x0 + (v.length == 1 ? w / 2 : i / (v.length - 1) * w), y(v[i]));
      c.drawCircle(p, 3, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_LinePainter o) => true;
}

class _QualityInst extends StatelessWidget {
  final AppController app;
  const _QualityInst(this.app);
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
              child: Text('$n', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: fg)),
            ),
          );
    String f(double? v, String u, [int d = 1]) => v == null ? '–' : '${v.toStringAsFixed(d)} $u';
    Widget kv(String k, String v) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(k, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: Colors.white.withValues(alpha: .42))),
          Text(v, maxLines: 1, overflow: TextOverflow.ellipsis, style: _mono.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
        ]);
    return _Inst('Sprachqualität heute',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 20,
              child: sum == 0
                  ? Container(color: Colors.white.withValues(alpha: .06), alignment: Alignment.center,
                      child: Text('keine Daten', style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: .4))))
                  : Row(children: [seg(g, N8Colors.green), seg(m, N8Colors.amber), seg(b, N8Colors.red, fg: Colors.white)]),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (final pair in [
                [kv('Ø Verlust (Netz)', f(t.lossAvg, '%')), kv('max. Verlust', f(t.lossMax, '%'))],
                [kv('Ø Jitter', f(t.jitterAvg, 'ms', 0)), kv('Ø Pegel RX / TX', '${t.rxLevelAvg?.toStringAsFixed(0) ?? '–'} / ${t.txLevelAvg?.toStringAsFixed(0) ?? '–'} dB')],
                [kv('Pakete emp. / ges.', '${t.packetsRx} / ${t.packetsTx}'), kv('im Netz verloren', '≈ ${t.packetsLost}')],
              ])
                Row(children: [Expanded(child: pair[0]), const SizedBox(width: 8), Expanded(child: pair[1])]),
            ]),
          ),
        ]));
  }
}

class _RecentInst extends StatelessWidget {
  final AppController app;
  const _RecentInst(this.app);
  @override
  Widget build(BuildContext context) {
    final calls = app.today.calls;
    final list = calls.length > 40 ? calls.sublist(calls.length - 40) : calls;
    Widget lg(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 9, height: 9, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 4),
          Text(t, style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: .7), fontWeight: FontWeight.w600)),
        ]);
    return _Inst('Letzte Durchgänge · Verlust',
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [lg(N8Colors.green, 'RX'), const SizedBox(width: 8), lg(const Color(0xB35AC8FA), 'TX')]),
        child: list.isEmpty
            ? Center(child: Text('noch keine Durchgänge', style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: .4))))
            : CustomPaint(painter: _BarsPainter(list)));
  }
}

class _BarsPainter extends CustomPainter {
  final List<CallRecord> calls;
  _BarsPainter(this.calls);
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
      final col = r.tx ? const Color(0x8C5AC8FA) : qualityColor(r.quality);
      c.drawRect(Rect.fromLTWH(x0 + i * w + w * .12, s.height - h, w * .76, h), Paint()..color = col);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter o) => true;
}

class _Today extends StatelessWidget {
  final AppController app;
  final int cols;
  const _Today(this.app, {this.cols = 5});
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
    return LayoutBuilder(builder: (_, c) {
      final w = (c.maxWidth - (cols - 1) * 8) / cols;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (k, v, sub) in items)
          Container(
            width: w,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: Colors.white.withValues(alpha: .04),
              border: Border.all(color: Colors.white.withValues(alpha: .07)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(k.toUpperCase(), style: TextStyle(fontSize: 10.5, letterSpacing: 1.1, color: Colors.white.withValues(alpha: .42), fontWeight: FontWeight.w700)),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: v, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
                  if (sub.isNotEmpty) TextSpan(text: '  $sub', style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: .6))),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ]),
          ),
      ]);
    });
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
    final col = tx ? _txCol : _rxCol;
    final call = app.currentCall;
    final callsign = tx ? (call?.callsign ?? 'TX') : (t?.callsign ?? '');
    final sub = tx ? 'Du sendest${waiting ? ' – warte auf Freigabe' : ''}' : [t?.name ?? '', t?.station?.city ?? ''].where((e) => e.isNotEmpty).join(' · ');
    final start = tx ? (app.txStart ?? now) : (t?.start ?? now);
    final leds = Wrap(spacing: 8, runSpacing: 2, children: [
      Led('RX', t != null ? LedState.pulse : LedState.off, _rxCol),
      Led('TX', tx ? (waiting ? LedState.blink : LedState.on) : LedState.off, waiting ? N8Colors.amber : _txCol),
      Led('NET', online ? LedState.on : (f.state == FrnState.connecting || f.state == FrnState.loggingIn ? LedState.blink : LedState.off),
          online ? _rxCol : N8Colors.amber),
      if (app.settings.blePtt || app.demo) Led('BT', app.ble.connected || app.demo ? LedState.on : LedState.blink, const Color(0xFF5AC8FA)),
    ]);
    final bat = app.demo ? 82 : (app.ble.connected ? app.ble.battery : -1);
    return _LcdFrame(
      padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: leds), Text(clock, style: _mono.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: _lcdBright))]),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(
            child: Text(app.currentRoom.isEmpty ? '–' : app.currentRoom.toUpperCase(),
                overflow: TextOverflow.ellipsis, style: _mono.copyWith(fontSize: 12, letterSpacing: 1, color: _lcdAccent, fontWeight: FontWeight.w800)),
          ),
          Text('${app.stations.length} ST', style: _mono.copyWith(fontSize: 11, color: _lcdText.withValues(alpha: .7))),
          if (bat >= 0) ...[
            const SizedBox(width: 8),
            Icon(Icons.battery_std, size: 12, color: bat <= 15 ? N8Colors.red : _lcdText.withValues(alpha: .7)),
            Text('$bat%', style: _mono.copyWith(fontSize: 11, color: _lcdText.withValues(alpha: .7))),
          ],
        ]),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            gradient: active ? LinearGradient(colors: [col.withValues(alpha: .22), col.withValues(alpha: .05)]) : null,
            color: active ? null : const Color(0xFF5AC8FA).withValues(alpha: .04),
            border: Border.all(color: active ? col.withValues(alpha: .5) : const Color(0xFF5AC8FA).withValues(alpha: .12)),
          ),
          child: active
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Text(tx ? '▲' : '▼', style: TextStyle(fontSize: 12, color: tx ? const Color(0xFFFF8A80) : const Color(0xFF6FF0A0))),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(callsign,
                          overflow: TextOverflow.ellipsis,
                          style: _mono.copyWith(fontSize: 19, fontWeight: FontWeight.w800, color: _lcdBright, letterSpacing: .6)),
                    ),
                    Text(_clock(now.difference(start)), style: _mono.copyWith(fontSize: 16, fontWeight: FontWeight.w800, color: _lcdBright)),
                  ]),
                  if (sub.isNotEmpty)
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: _lcdText.withValues(alpha: .7))),
                  const SizedBox(height: 5),
                  app.demo
                      ? LevelMeter(fixed: tx ? -12 : -16, height: 7, segments: 20)
                      : LevelMeter(read: tx ? app.audio.mic.current : app.audio.rx.current, height: 7, segments: 20),
                ])
              : Text(online ? 'BEREIT' : 'GETRENNT',
                  textAlign: TextAlign.center,
                  style: _mono.copyWith(fontSize: 15, letterSpacing: 3, fontWeight: FontWeight.w800, color: _lcdText.withValues(alpha: .8))),
        ),
      ]),
    );
  }
}
