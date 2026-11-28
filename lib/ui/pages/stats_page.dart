// Reiter „Statistik“: Grafen zu Audio, Netzwerk und Qualität sowie alle Durchgänge des Tages mit ihren Messwerten.

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/stats.dart';
import '../../frn/frn_client.dart';
import '../../theme/n8_theme.dart';
import '../widgets/n8_widgets.dart';
import '../widgets/radio_panel.dart';

class StatsPage extends StatefulWidget {
  final AppController app;
  const StatsPage(this.app, {super.key});
  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  Timer? _t;
  String filter = 'all';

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
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 1100 ? 3 : (c.maxWidth >= 700 ? 2 : 1);
      final w = (c.maxWidth - (cols - 1) * 14) / cols;
      Widget grid(List<Widget> cards) => Wrap(spacing: 14, runSpacing: 14, children: [for (final x in cards) SizedBox(width: w, height: 214, child: x)]);
      return ListView(padding: EdgeInsets.zero, children: [
        _panel(TodayStats(app, cols: c.maxWidth >= 640 ? 5 : 3)),
        const SizedBox(height: 18),
        const SectionHeader('Audio', icon: Icons.graphic_eq),
        grid([
          Inst('Pegel live', child: ClipRRect(borderRadius: BorderRadius.circular(10), child: LiveWave(app, onLcd: false))),
          Inst('Pegel je Durchgang',
              trailing: _legend(),
              child: _calls(app).isEmpty ? _empty() : CustomPaint(painter: _LevelPerCall(_calls(app)))),
          _AudioKv(app),
        ]),
        const SizedBox(height: 18),
        const SectionHeader('Netzwerk', icon: Icons.lan_outlined),
        grid([
          Inst('Antwortzeit des Servers',
              trailing: Text(app.frn.rttMs == 0 ? '–' : 'Ø ${app.frn.rttMs.toStringAsFixed(0)} ms', style: _v),
              child: app.frn.rttHistory.isEmpty
                  ? _empty('noch keine Messung')
                  : CustomPaint(painter: LinePainter(_last(app.frn.rttHistory, 60), const Color(0xFF5AC8FA), max: math.max(150, app.frn.rttHistory.reduce(math.max) * 1.2), marks: const [50, 100], unit: 'ms'))),
          JitterInst(app),
          _NetKv(app),
        ]),
        const SizedBox(height: 18),
        const SectionHeader('Qualität', icon: Icons.verified_outlined),
        grid([QualityInst(app), RecentInst(app), _QualityHelp()]),
        const SizedBox(height: 18),
        SectionHeader('Durchgänge heute', icon: Icons.history, count: '${app.today.count}', trailing: N8Seg<String>(
          items: const [('all', 'Alle'), ('rx', 'Empfangen'), ('tx', 'Gesendet')],
          value: filter,
          onChanged: (v) => setState(() => filter = v),
        )),
        _panel(_CallTable(app, filter: filter, narrow: c.maxWidth < 760)),
        const SizedBox(height: 8),
      ]);
    });
  }

  static List<double> _last(List<double> v, int n) => v.length > n ? v.sublist(v.length - n) : v;
  static List<CallRecord> _calls(AppController app) {
    final c = app.today.calls;
    return c.length > 30 ? c.sublist(c.length - 30) : c;
  }

  static Widget _empty([String t = 'noch keine Durchgänge']) =>
      Center(child: Text(t, style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: .4))));

  static Widget _legend() => Row(mainAxisSize: MainAxisSize.min, children: [
        for (final (c, t) in const [(rxColor, 'RX'), (txColor, 'TX')]) ...[
          Container(width: 9, height: 9, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 4),
          Text(t, style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: .7), fontWeight: FontWeight.w600)),
          const SizedBox(width: 8),
        ],
      ]);

  Widget _panel(Widget child) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [const Color(0xFF2A3042).withValues(alpha: .92), const Color(0xFF141824).withValues(alpha: .96)]),
          border: Border.all(color: Colors.white.withValues(alpha: .10)),
        ),
        child: child,
      );
}

const _v = TextStyle(fontFamily: n8Mono, fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white);

Widget _kv(String k, String v, {Color? color}) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(k, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: Colors.white.withValues(alpha: .45))),
      Text(v, maxLines: 1, overflow: TextOverflow.ellipsis, style: _v.copyWith(color: color)),
    ]);

Widget _kvGrid(List<Widget> items) => Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      for (var i = 0; i < items.length; i += 2)
        Row(children: [Expanded(child: items[i]), const SizedBox(width: 8), Expanded(child: i + 1 < items.length ? items[i + 1] : const SizedBox())]),
    ]);

String _f(double? v, String u, [int d = 1]) => v == null ? '–' : '${v.toStringAsFixed(d)} $u';

class _AudioKv extends StatelessWidget {
  final AppController app;
  const _AudioKv(this.app);
  @override
  Widget build(BuildContext context) {
    final t = app.today;
    final rxPeak = t.rx.isEmpty ? null : t.rx.map((c) => c.peakDb).reduce(math.max);
    final txClip = t.txs.isEmpty ? null : t.txs.map((c) => c.clipPct).reduce((a, b) => a + b) / t.txs.length;
    return Inst('Audio',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            SizedBox(width: 34, child: Text('MIC', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white.withValues(alpha: .55)))),
            Expanded(child: app.demo ? const LevelMeter(fixed: -60, height: 8, segments: 24) : LevelMeter(read: app.audio.mic.current, height: 8, segments: 24)),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            SizedBox(width: 34, child: Text('RX', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white.withValues(alpha: .55)))),
            Expanded(child: app.demo ? const LevelMeter(fixed: -16, height: 8, segments: 24) : LevelMeter(read: app.audio.rx.current, height: 8, segments: 24)),
          ]),
          const SizedBox(height: 10),
          Expanded(
            child: _kvGrid([
              _kv('Ø Pegel Empfang', _f(t.rxLevelAvg, 'dB')),
              _kv('Ø Pegel Senden', _f(t.txLevelAvg, 'dB')),
              _kv('max. Spitze Empfang', _f(rxPeak, 'dB')),
              _kv('Ø Übersteuerung TX', _f(txClip, '%', 2), color: txClip != null && txClip > 1 ? N8Colors.amber : null),
              _kv('Codec', 'GSM 06.10 · 8 kHz'),
              _kv('AGC / Rauschsperre', '${app.settings.agc ? 'an' : 'aus'} / ${app.settings.noiseGate ? 'an' : 'aus'}'),
            ]),
          ),
        ]));
  }
}

class _NetKv extends StatelessWidget {
  final AppController app;
  const _NetKv(this.app);
  @override
  Widget build(BuildContext context) {
    final f = app.frn;
    final since = f.connectedAt == null ? null : DateTime.now().difference(f.connectedAt!);
    String dur(Duration d) => d.inHours > 0 ? '${d.inHours} h ${d.inMinutes % 60} min' : '${d.inMinutes} min ${d.inSeconds % 60} s';
    String mb(int b) => b > 1048576 ? '${(b / 1048576).toStringAsFixed(1)} MB' : '${(b / 1024).toStringAsFixed(0)} kB';
    final online = f.online || app.demo;
    return Inst('Verbindung',
        trailing: Text(online ? 'verbunden' : (f.state == FrnState.connecting ? 'verbinde' : 'getrennt'),
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: online ? N8Colors.green : N8Colors.amber)),
        child: _kvGrid([
          _kv('Server', f.connectedHost.isEmpty ? app.settings.server.host : '${f.connectedHost}:${f.connectedPort}'),
          _kv('Raum · Zugang', '${app.currentRoom.isEmpty ? '–' : app.currentRoom} · ${f.access.isEmpty ? '–' : f.access}'),
          _kv('verbunden seit', since == null ? '–' : dur(since)),
          _kv('Neuverbindungen', '${math.max(0, f.connects - 1)}', color: f.connects > 2 ? N8Colors.amber : null),
          _kv('Daten empfangen / gesendet', '${mb(f.bytesReceived)} / ${mb(f.bytesOut)}'),
          _kv('Pakete im Netz verloren', '≈ ${app.today.packetsLost}'),
          _kv('Server-Version', f.serverVersion.isEmpty ? '–' : f.serverVersion),
          _kv('Backup-Server', f.backupHost.isEmpty ? (app.settings.server.backupHost.isEmpty ? '–' : app.settings.server.backupHost) : f.backupHost),
        ]));
  }
}

class _QualityHelp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    Widget row(Color c, String t, String d) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(margin: const EdgeInsets.only(top: 3), width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '$t  ', style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white, fontSize: 12.5)),
                TextSpan(text: d, style: TextStyle(color: Colors.white.withValues(alpha: .6), fontSize: 12)),
              ])),
            ),
          ]),
        );
    return Inst('So wird bewertet',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          row(N8Colors.green, 'Sauber', 'unter 2 % Verlust und unter 90 ms Jitter'),
          row(N8Colors.amber, 'Hörbar', 'bis 8 % Verlust bzw. 220 ms Jitter – kurze Aussetzer'),
          row(N8Colors.red, 'Gestört', 'darüber – Durchgang abgehackt'),
          Text('Senden: bewertet nach Pegel (−34 bis −6 dB) und Übersteuerung (unter 1 %).',
              style: TextStyle(color: Colors.white.withValues(alpha: .55), fontSize: 11.5)),
        ]));
  }
}

/// Ø-Pegel je Durchgang als Punkte/Linie, RX blau, TX magenta.
class _LevelPerCall extends CustomPainter {
  final List<CallRecord> calls;
  _LevelPerCall(this.calls);
  @override
  void paint(Canvas c, Size s) {
    const lo = -50.0, hi = 0.0;
    double y(double db) => s.height - 4 - (db.clamp(lo, hi) - lo) / (hi - lo) * (s.height - 8);
    final grid = Paint()..color = Colors.white.withValues(alpha: .10);
    for (final g in [-9.0, -30.0]) {
      for (var x = 26.0; x < s.width; x += 7) {
        c.drawLine(Offset(x, y(g)), Offset(x + 3, y(g)), grid);
      }
      final tp = TextPainter(
          text: TextSpan(text: '${g.toInt()}', style: TextStyle(fontFamily: n8Mono, fontSize: 9.5, color: Colors.white.withValues(alpha: .4))),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(c, Offset(0, y(g) - 6));
    }
    const x0 = 30.0;
    final w = (s.width - x0 - 6) / math.max(1, calls.length - 1);
    for (var i = 0; i < calls.length; i++) {
      final r = calls[i];
      if (r.avgDb < -89) continue;
      final p = Offset(x0 + i * w, y(r.avgDb));
      final col = r.tx ? txColor : rxColor;
      // Spanne Ø → Spitze
      c.drawLine(p, Offset(p.dx, y(r.peakDb)), Paint()
        ..color = col.withValues(alpha: .35)
        ..strokeWidth = 3);
      c.drawCircle(p, 4, Paint()..color = col);
    }
  }

  @override
  bool shouldRepaint(_LevelPerCall o) => true;
}

/// Alle Durchgänge des Tages mit Messwerten.
class _CallTable extends StatelessWidget {
  final AppController app;
  final String filter;
  final bool narrow;
  const _CallTable(this.app, {required this.filter, required this.narrow});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final rows = app.today.calls.reversed.where((c) => filter == 'all' || (filter == 'tx') == c.tx).take(200).toList();
    if (rows.isEmpty) {
      return Padding(padding: const EdgeInsets.all(12), child: Text('Noch keine Durchgänge.', style: TextStyle(color: l.textDim)));
    }
    String hms(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';
    String dur(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
    const head = TextStyle(fontSize: 10.5, letterSpacing: 1, fontWeight: FontWeight.w800, color: Color(0x99FFFFFF));
    Widget cell(String t, {double w = 70, TextAlign a = TextAlign.right, Color? c}) => SizedBox(
        width: w, child: Text(t, textAlign: a, style: TextStyle(fontFamily: n8Mono, fontSize: 12.5, color: c ?? Colors.white.withValues(alpha: .85))));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(6, 2, 6, 8),
        child: Row(children: [
          const SizedBox(width: 74, child: Text('ZEIT', style: head)),
          const SizedBox(width: 40, child: Text('', style: head)),
          const Expanded(child: Text('RUFZEICHEN', style: head)),
          const SizedBox(width: 56, child: Text('DAUER', textAlign: TextAlign.right, style: head)),
          if (!narrow) ...[
            const SizedBox(width: 70, child: Text('Ø PEGEL', textAlign: TextAlign.right, style: head)),
            const SizedBox(width: 70, child: Text('JITTER', textAlign: TextAlign.right, style: head)),
          ],
          const SizedBox(width: 70, child: Text('VERLUST', textAlign: TextAlign.right, style: head)),
          const SizedBox(width: 74, child: Text('QUALITÄT', textAlign: TextAlign.right, style: head)),
        ]),
      ),
      for (final r in rows)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.white.withValues(alpha: .06)))),
          child: Row(children: [
            SizedBox(width: 74, child: Text(hms(r.start), style: TextStyle(fontFamily: n8Mono, fontSize: 12.5, color: Colors.white.withValues(alpha: .6)))),
            SizedBox(
              width: 40,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    color: (r.tx ? txColor : rxColor).withValues(alpha: .18),
                    border: Border.all(color: (r.tx ? txColor : rxColor).withValues(alpha: .6)),
                  ),
                  child: Text(r.tx ? 'TX' : 'RX',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: r.tx ? const Color(0xFFFF7AE4) : const Color(0xFF8CC4FF))),
                ),
              ),
            ),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: r.callsign, style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white)),
                  if (r.name.isNotEmpty) TextSpan(text: '  ${r.name}', style: TextStyle(color: Colors.white.withValues(alpha: .55))),
                ]),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13.5),
              ),
            ),
            cell(dur(r.duration), w: 56),
            if (!narrow) ...[
              cell(r.avgDb < -89 ? '–' : '${r.avgDb.toStringAsFixed(0)} dB'),
              cell(r.tx ? '–' : '${r.jitterMs.toStringAsFixed(0)} ms'),
            ],
            cell(r.tx ? '${r.clipPct.toStringAsFixed(1)} % C' : '${r.lossPct.toStringAsFixed(1)} %'),
            SizedBox(
              width: 74,
              child: Align(
                alignment: Alignment.centerRight,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: qualityColor(r.quality).withValues(alpha: .18),
                    border: Border.all(color: qualityColor(r.quality).withValues(alpha: .55)),
                  ),
                  child: Text(switch (r.quality) { Quality.good => 'sauber', Quality.mid => 'hörbar', Quality.bad => 'gestört', _ => '–' },
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: qualityColor(r.quality))),
                ),
              ),
            ),
          ]),
        ),
    ]);
  }
}
