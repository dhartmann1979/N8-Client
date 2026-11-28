// Leistungs-Panel für Handy und Tablet: ersetzt die PTT-Taste, solange eine Bluetooth-PTT-Taste verbunden ist.
// Oben der Zustand der Taste (Name, Akku, Signal, Tastendrücke, Senden), darunter so viele Grafen, wie Platz ist –
// Antwortzeit, Jitter, Verlust der letzten Durchgänge, Sprachqualität, Heute.

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../theme/n8_theme.dart';
import 'n8_widgets.dart';
import 'radio_panel.dart';
import '../pages/live_panels.dart' show QStatusButton;

class PerfPanel extends StatefulWidget {
  final AppController app;
  final bool stage; // Hochkant: Zustand der Taste groß auf der Anzeige „Pegel live“
  const PerfPanel(this.app, {super.key, this.stage = false});
  @override
  State<PerfPanel> createState() => _PerfPanelState();
}

class _PerfPanelState extends State<PerfPanel> {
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
    final grid = LayoutBuilder(builder: (_, c) {
            // so viele Kacheln wie sinnvoll hineinpassen (mind. ~112 px hoch), nichts blättert
            final cols = c.maxWidth >= 300 ? 2 : 1;
            const gap = 10.0, minH = 112.0;
            final tiles = <Widget>[
              _RttInst(app),
              JitterInst(app, title: 'Jitter'),
              RecentInst(app, title: 'Verlust je Durchgang', max: 24, legend: false),
              QualityInst(app, title: 'Qualität'),
              _TodayInst(app),
            ];
            var rows = math.max(1, ((c.maxHeight + gap) / (minH + gap)).floor());
            rows = math.min(rows, (tiles.length / cols).ceil());
            final n = math.min(tiles.length, rows * cols);
            final h = (c.maxHeight - (rows - 1) * gap) / rows;
            final w = (c.maxWidth - (cols - 1) * gap) / cols;
            return Wrap(spacing: gap, runSpacing: gap, children: [
              for (var i = 0; i < n; i++)
                SizedBox(
                  // letzte Kachel einer unvollständigen Reihe über die ganze Breite
                  width: (i == n - 1 && n % cols != 0) ? c.maxWidth : w,
                  height: h,
                  child: tiles[i],
                ),
            ]);
          });
    if (widget.stage) {
      // Bühne oben (gut die Hälfte), darunter die Grafen – nichts blättert
      return LayoutBuilder(builder: (_, c) {
        final h = (c.maxHeight * .52).clamp(160.0, 340.0);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(height: h, child: LevelStage(app, hub: false, trailing: QStatusButton(app, height: 30, onLcd: true), overlay: _KeyStage(app))),
          const SizedBox(height: 10),
          Expanded(child: Glass(padding: const EdgeInsets.all(12), child: grid)),
        ]);
      });
    }
    return Glass(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _KeyHeader(app),
        const SizedBox(height: 10),
        Expanded(child: grid),
      ]),
    );
  }
}

/// Zustand der Bluetooth-Taste als Beschriftung auf der Anzeige: beim Senden groß „SENDET“ mit Laufzeit.
class _KeyStage extends StatelessWidget {
  final AppController app;
  const _KeyStage(this.app);
  @override
  Widget build(BuildContext context) {
    final ble = app.ble;
    final tx = app.pttActive;
    final name = app.demo ? 'PTT-Z' : (ble.name.isNotEmpty ? ble.name : app.settings.bleDeviceName);
    final bat = app.demo ? 82 : ble.battery;
    final rssi = app.demo ? -58 : ble.rssi;
    final presses = app.demo ? 27 : ble.presses;
    final dur = tx && app.txStart != null ? DateTime.now().difference(app.txStart!) : Duration.zero;
    String mmss(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
    final state = tx
        ? LcdLabel('SENDET · ${mmss(dur)}', size: 17, color: lcdTextTx, leading: Icon(Icons.mic, size: 18, color: lcdTextTx))
        : app.pttLocked
            ? LcdLabel('${app.qCode} · Taste gesperrt', size: 13, color: lcdTextWarn, leading: Icon(Icons.lock_outline, size: 15, color: lcdTextWarn))
            : LcdLabel('PTT über Bluetooth-Taste', size: 13, leading: Icon(Icons.bluetooth_connected, size: 15, color: lcdTextOk));
    final batCol = bat <= 15 ? lcdTextBad : (bat <= 35 ? lcdTextWarn : lcdTextOk);
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          state,
          const SizedBox(height: 6),
          LcdLabel(
            [if (bat >= 0) '$bat %', name, if (rssi != 0) '$rssi dBm', '$presses× gedrückt'].join(' · '),
            size: 11,
            color: lcdTextDim(.85),
            leading: bat >= 0 ? Icon(bat <= 15 ? Icons.battery_alert : Icons.battery_std, size: 13, color: batCol) : null,
          ),
        ]),
      ),
    );
  }
}

/// Zustand der Bluetooth-Taste; beim Senden magenta mit Laufzeit.
class _KeyHeader extends StatelessWidget {
  final AppController app;
  const _KeyHeader(this.app);
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final ble = app.ble;
    final tx = app.pttActive;
    final name = app.demo ? 'PTT-Z' : (ble.name.isNotEmpty ? ble.name : app.settings.bleDeviceName);
    final bat = app.demo ? 82 : ble.battery;
    final rssi = app.demo ? -58 : ble.rssi;
    final presses = app.demo ? 27 : ble.presses;
    final col = tx ? const Color(0xFFFF2DD1) : const Color(0xFF3D9BFF);
    final dur = tx && app.txStart != null ? DateTime.now().difference(app.txStart!) : Duration.zero;
    String mmss(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: tx ? col.withValues(alpha: .22) : Colors.white.withValues(alpha: .05),
        border: Border.all(color: tx ? col.withValues(alpha: .8) : Colors.white.withValues(alpha: .10)),
      ),
      child: Row(children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: (tx ? col : N8Colors.green).withValues(alpha: .18),
            border: Border.all(color: (tx ? col : N8Colors.green).withValues(alpha: .7)),
          ),
          child: Icon(tx ? Icons.mic : Icons.bluetooth_connected, size: 18, color: tx ? col : N8Colors.green),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(tx ? 'SENDET · ${mmss(dur)}' : (app.pttLocked ? '${app.qCode} · Bluetooth-Taste gesperrt' : 'PTT über Bluetooth-Taste'),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: tx ? const Color(0xFFFF7AE4) : l.text, letterSpacing: tx ? 1 : 0)),
            Row(children: [
              if (bat >= 0) ...[
                Icon(bat <= 15 ? Icons.battery_alert : Icons.battery_std, size: 13,
                    color: bat <= 15 ? N8Colors.red : (bat <= 35 ? N8Colors.amber : N8Colors.green)),
                Text('$bat % · ', style: TextStyle(fontSize: 11.5, color: l.textDim, fontWeight: FontWeight.w600)),
              ],
              Expanded(
                child: Text(
                  [name, if (rssi != 0) '$rssi dBm', '$presses×'].join(' · '),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: l.textDim),
                ),
              ),
            ]),
          ]),
        ),
        const SizedBox(width: 8),
        // Betriebsart rechts – symmetrisch zum Tasten-Symbol links
        QStatusButton(app),
      ]),
    );
  }
}

class _RttInst extends StatelessWidget {
  final AppController app;
  const _RttInst(this.app);
  @override
  Widget build(BuildContext context) {
    final h = app.frn.rttHistory;
    final v = h.length > 40 ? h.sublist(h.length - 40) : h;
    return Inst(
      'Ping',
      trailing: Text(app.frn.rttMs == 0 ? '–' : 'Ø ${app.frn.rttMs.toStringAsFixed(0)} ms',
          style: const TextStyle(fontFamily: n8Mono, fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
      child: v.isEmpty
          ? Center(child: Text('noch keine Messung', style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: .4))))
          : CustomPaint(
              painter: LinePainter(v, const Color(0xFF5AC8FA), max: math.max(150, v.reduce(math.max) * 1.2), marks: const [50, 100], unit: 'ms'),
            ),
    );
  }
}

/// Heute in einer Zeile: Durchgänge, Sprechzeit, Ø Verlust.
class _TodayInst extends StatelessWidget {
  final AppController app;
  const _TodayInst(this.app);
  @override
  Widget build(BuildContext context) {
    final t = app.today;
    final a = t.airtime;
    final talk = a.inHours > 0 ? '${a.inHours} h ${a.inMinutes % 60} m' : '${a.inMinutes} m ${a.inSeconds % 60} s';
    final loss = t.lossAvg;
    Widget kv(String k, String v) => Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: Colors.white.withValues(alpha: .45))),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(v, style: const TextStyle(fontFamily: n8Mono, fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
          ]),
        );
    return Inst(
      'Heute',
      child: Center(
        child: Row(children: [
          kv('Durchgänge', '${t.count}'),
          kv('Sprechzeit', talk),
          kv('Ø Verlust', loss == null ? '–' : '${loss.toStringAsFixed(1)} %'),
        ]),
      ),
    );
  }
}
