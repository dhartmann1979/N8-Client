// Infobereich für PoC-Funkgeräte und kleine Displays, wenn die PTT-Schaltfläche ausgeblendet ist (Gerät hat eine
// eigene PTT-Taste). Was angezeigt wird, richtet sich nach dem Informationsgrad (lib/core/poc_device.dart → infoLevel):
//  0 knapp       – Zustand der PTT-Taste (bereit / SENDET mit Zeit / gesperrt) und Betriebsart
//  1 mittel      – dazu die letzten Durchgänge
//  2 ausführlich – dazu die Stationen im Raum und die Tageswerte
// Es wird nichts geblättert: jede Liste zeigt so viele Zeilen, wie in die verfügbare Höhe passen.

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/stats.dart';
import '../../theme/n8_theme.dart';
import '../pages/live_panels.dart' show QStatusButton;
import 'n8_widgets.dart';

class PocInfoPanel extends StatefulWidget {
  final AppController app;
  final int level;
  final bool head; // Zustand der PTT-Taste oben (quer steht er links unter dem Display)
  final bool list; // Listen darunter (aus: nur der Zustand)
  const PocInfoPanel(this.app, {super.key, required this.level, this.head = true, this.list = true});
  @override
  State<PocInfoPanel> createState() => _PocInfoPanelState();
}

class _PocInfoPanelState extends State<PocInfoPanel> {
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

  static String _mmss(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'jetzt';
    if (d.inHours < 1) return 'vor ${d.inMinutes} min';
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final app = widget.app;
    final level = widget.level;
    final tx = app.pttActive;
    final dur = tx && app.txStart != null ? DateTime.now().difference(app.txStart!) : Duration.zero;
    final txCol = const Color(0xFFFF2DD1);
    final (IconData icon, String state, Color col) = tx
        ? (Icons.mic, 'SENDET ${_mmss(dur)}', txCol)
        : app.pttLocked
            ? (Icons.lock_outline, '${app.qCode} · PTT gesperrt', N8Colors.amber)
            : (Icons.settings_remote_outlined, 'PTT-Taste bereit', N8Colors.green);
    final small = level == 0;
    final head = LayoutBuilder(builder: (_, hc) {
      final narrow = hc.maxWidth < 260;
      final text = !narrow || tx ? state : (app.pttLocked ? '${app.qCode} gesperrt' : 'PTT bereit');
      return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: small ? 6 : 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: tx ? txCol.withValues(alpha: .22) : Colors.white.withValues(alpha: .05),
        border: Border.all(color: tx ? txCol.withValues(alpha: .8) : Colors.white.withValues(alpha: .10)),
      ),
      child: Row(children: [
        Icon(icon, size: tx ? 20 : 17, color: col),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: n8Mono,
              fontWeight: FontWeight.w800,
              fontSize: tx ? (small ? 15 : 16.5) : (small ? 12.5 : 13.5),
              letterSpacing: tx ? 1 : 0,
              color: tx ? const Color(0xFFFF7AE4) : l.text,
            ),
          ),
        ),
        QStatusButton(app, height: small ? 26 : 28),
      ]),
    );
    });
    if (!widget.list) return head;

    TextStyle cap() => TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim);
    TextStyle row({bool strong = false}) =>
        TextStyle(fontFamily: n8Mono, fontSize: 12, fontWeight: strong ? FontWeight.w700 : FontWeight.w500, color: strong ? l.text : l.textDim);
    const rowH = 19.0, capH = 18.0;

    return LayoutBuilder(builder: (_, c) {
      final calls = app.today.calls.reversed.where((r) => r.duration.inMilliseconds > 400 || r == app.currentCall).toList();
      final stations = app.stations;
      final today = app.today;
      // verfügbare Zeilen: Rahmen 14, Kopf 46, Überschrift 22 – knapp (Stufe 0) höchstens zwei Durchgänge
      var rows = ((c.maxHeight - 14 - (widget.head ? 46 : 0) - 22) / rowH).floor();
      if (level == 0) rows = math.min(rows, 2);
      final narrow = c.maxWidth < 240;
      final sections = <Widget>[];
      if (level >= 2 && rows >= 6) {
        // Tageswerte in einer Zeile, Rest teilen sich letzte Durchgänge und Stationen
        sections.add(Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'HEUTE  ${today.count}×  ·  ${_mmss(today.airtime)}  ·  TX ${_mmss(today.txTime)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: cap(),
          ),
        ));
        rows -= 2;
      }
      final showStations = level >= 2 && stations.isNotEmpty && rows >= 5;
      final callRows = showStations ? math.max(2, (rows - 1) ~/ 2) : rows;
      final stRows = showStations ? rows - callRows - 1 : 0;
      Widget callRow(CallRecord r) => SizedBox(
            height: rowH,
            child: Row(children: [
              Text(r.tx ? '▲ ' : '▼ ', style: row().copyWith(color: r.tx ? const Color(0xFFFF7AE4) : const Color(0xFF8CC4FF))),
              Expanded(child: Text(r.callsign, maxLines: 1, overflow: TextOverflow.ellipsis, style: row(strong: true))),
              Text(narrow ? _ago(r.start) : '${_mmss(r.duration)}  ${_ago(r.start)}', style: row()),
            ]),
          );
      if (rows < 1) return widget.head ? head : const SizedBox.shrink();
      sections.add(Padding(
        padding: EdgeInsets.only(top: widget.head ? 8 : 0),
        child: SizedBox(height: capH - 4, child: Text('ZULETZT GEHÖRT', style: cap())),
      ));
      if (calls.isEmpty) {
        sections.add(SizedBox(height: rowH, child: Text('Noch kein Durchgang', style: row())));
      } else {
        for (final r in calls.take(math.max(1, callRows))) {
          sections.add(callRow(r));
        }
      }
      if (showStations && stRows > 0) {
        sections.add(Padding(
          padding: const EdgeInsets.only(top: 6),
          child: SizedBox(height: capH - 4, child: Text('IM RAUM · ${stations.length}', style: cap())),
        ));
        final take = stations.take(stRows).toList();
        for (final s in take) {
          sections.add(SizedBox(
            height: rowH,
            child: Row(children: [
              Expanded(child: Text(s.callsign, maxLines: 1, overflow: TextOverflow.ellipsis, style: row(strong: true))),
              Flexible(child: Text(s.city, maxLines: 1, overflow: TextOverflow.ellipsis, style: row())),
            ]),
          ));
        }
      }
      return Glass(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
        radius: 14,
        // Zeilen sind auf die Höhe gerechnet; falls Schrift größer eingestellt ist, wird abgeschnitten statt geblättert
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [if (widget.head) head, ...sections]),
        ),
      );
    });
  }
}
