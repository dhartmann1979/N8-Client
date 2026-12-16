// Funk-Ansicht: aktiver Sprecher, PTT-Taste, Räume, Stationen, Chat, zuletzt gehört.

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../audio/bt_audio.dart';
import '../../core/app_controller.dart';
import '../../core/settings.dart';
import '../../frn/frn_client.dart';
import '../../frn/models.dart';
import '../../frn/n8hello.dart';
import '../../theme/n8_theme.dart';
import '../../theme/radio_skins.dart';
import '../widgets/n8_widgets.dart';
import '../widgets/radio_panel.dart' show LevelStage, lcdTextDim, lcdTextWarn;

String fmtDur(Duration d) {
  final m = d.inMinutes, s = d.inSeconds % 60;
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

String ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 60) return 'gerade eben';
  if (d.inMinutes < 60) return 'vor ${d.inMinutes} min';
  if (d.inHours < 24) return 'vor ${d.inHours} h';
  return 'vor ${d.inDays} d';
}

String hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Große PTT-Taste (halten oder umschalten).
class PttButton extends StatelessWidget {
  final AppController app;
  final double size;
  const PttButton(this.app, {super.key, this.size = 150});

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final on = app.pttActive;
    final waiting = on && app.frn.tx == TxState.waiting && !app.demo;
    final locked = app.pttLocked;
    final can = (app.frn.online || app.demo) && !locked;
    final toggle = app.settings.pttMode == PttMode.toggle;
    final colors = on
        ? (waiting ? [N8Colors.amber, N8Colors.orange] : [const Color(0xFFFF5FDF), const Color(0xFFC0129F)])
        : locked
            ? [const Color(0xFF59606E), const Color(0xFF2E333D)]
            : [l.accent, Color.lerp(l.accent, N8Colors.indigo, .55)!];
    final btn = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
        border: Border.all(color: Colors.white.withValues(alpha: .28), width: 2),
        boxShadow: [
          BoxShadow(color: colors.last.withValues(alpha: on ? .65 : .35), blurRadius: on ? 46 : 26, spreadRadius: on ? 4 : 0),
          BoxShadow(color: Colors.black.withValues(alpha: .35), blurRadius: 18, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(on ? Icons.mic : (locked ? (app.qrt ? Icons.volume_off_rounded : Icons.hearing_rounded) : Icons.mic_none_rounded),
            color: Colors.white.withValues(alpha: locked ? .75 : 1), size: size * .3),
        Text(on ? (waiting ? 'WARTE' : 'SENDET') : (locked ? app.qCode : 'PTT'),
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * .12, letterSpacing: 2)),
      ]),
    );
    return Opacity(
      opacity: can || locked ? 1 : .5,
      child: Listener(
        onPointerDown: can ? (_) => app.pttDown('screen') : null,
        onPointerUp: can && !toggle ? (_) => app.pttUp('screen') : null,
        onPointerCancel: can && !toggle ? (_) => app.pttUp('screen') : null,
        child: MouseRegion(cursor: can ? SystemMouseCursors.click : SystemMouseCursors.basic, child: btn),
      ),
    );
  }
}

/// 1.80.0: Flache PTT-Leiste für PoC-Funkgeräte mit Touchscreen (z. B. Hytera P50): unten über die ganze Breite,
/// zeigt Zustand und Sendezeit, rechts daneben die Betriebsart. Das Display-Layout darüber bleibt, wie es ist.
class PttBar extends StatefulWidget {
  final AppController app;
  final double height;
  const PttBar(this.app, {super.key, this.height = 52});
  @override
  State<PttBar> createState() => _PttBarState();
}

class _PttBarState extends State<PttBar> {
  Timer? _t;

  @override
  void didUpdateWidget(covariant PttBar old) {
    super.didUpdateWidget(old);
    _tick();
  }

  @override
  void initState() {
    super.initState();
    _tick();
  }

  // Sendezeit nur während des Sendens sekündlich auffrischen
  void _tick() {
    if (widget.app.pttActive && _t == null) {
      _t = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (!widget.app.pttActive) {
          _t?.cancel();
          _t = null;
        }
        setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final app = widget.app;
    final h = widget.height;
    final on = app.pttActive;
    final waiting = on && app.frn.tx == TxState.waiting && !app.demo;
    final locked = app.pttLocked;
    final can = (app.frn.online || app.demo) && !locked;
    final toggle = app.settings.pttMode == PttMode.toggle;
    final colors = on
        ? (waiting ? [N8Colors.amber, N8Colors.orange] : [const Color(0xFFFF5FDF), const Color(0xFFC0129F)])
        : locked
            ? [const Color(0xFF59606E), const Color(0xFF2E333D)]
            : [l.accent, Color.lerp(l.accent, N8Colors.indigo, .55)!];
    final dur = on && app.txStart != null ? DateTime.now().difference(app.txStart!) : Duration.zero;
    final label = on
        ? (waiting ? 'WARTE' : 'SENDET ${dur.inMinutes}:${(dur.inSeconds % 60).toString().padLeft(2, '0')}')
        : (locked ? '${app.qCode} · gesperrt' : 'PTT');
    final bar = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      height: h,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(h / 2),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
        border: Border.all(color: Colors.white.withValues(alpha: .28), width: 1.5),
        boxShadow: [BoxShadow(color: colors.last.withValues(alpha: on ? .65 : .30), blurRadius: on ? 22 : 10, spreadRadius: on ? 2 : 0)],
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(on ? Icons.mic : (locked ? Icons.lock_outline : Icons.mic_none_rounded), color: Colors.white, size: h * .44),
        SizedBox(width: h * .12),
        Flexible(
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: (h * .34).clamp(12.0, 20.0), letterSpacing: on ? 1 : 2)),
        ),
      ]),
    );
    return Row(children: [
      Expanded(
        child: Opacity(
          opacity: can || locked ? 1 : .5,
          child: Listener(
            onPointerDown: can ? (_) => app.pttDown('screen') : null,
            onPointerUp: can && !toggle ? (_) => app.pttUp('screen') : null,
            onPointerCancel: can && !toggle ? (_) => app.pttUp('screen') : null,
            child: MouseRegion(cursor: can ? SystemMouseCursors.click : SystemMouseCursors.basic, child: bar),
          ),
        ),
      ),
      const SizedBox(width: 6),
      QStatusButton(app, height: (h * .6).clamp(26.0, 34.0)),
    ]);
  }
}

/// Betriebsart QRV · QRL · QRT als kleiner Knopf mit Auswahlmenü (oben rechts an der PTT-Taste bzw. rechts in der
/// Leiste der Bluetooth-Taste).
class QStatusButton extends StatelessWidget {
  final AppController app;
  final double height;
  final bool onLcd; // auf dem Display: Farben mit Kontrast zum Display-Hintergrund
  const QStatusButton(this.app, {super.key, this.height = 34, this.onLcd = false});

  static Color colorOf(int s) => switch (s) { 1 => N8Colors.amber, 2 => N8Colors.red, _ => N8Colors.green };
  static IconData iconOf(int s) => switch (s) { 1 => Icons.hearing_rounded, 2 => Icons.volume_off_rounded, _ => Icons.radio_rounded };

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final st = app.settings.status.clamp(0, 2);
    // Kontrast: auf dem Display zum Display-Hintergrund, im hellen Farbprofil zu Weiß
    final c = onLcd ? lcdInk(colorOf(st)) : (l.light ? inkOn(colorOf(st), Colors.white) : colorOf(st));
    const info = [
      ('QRV', 'Normalbetrieb', 'Hören und senden. Am Server: verfügbar.'),
      ('QRL', 'Nur hören', 'PTT gesperrt, Ton läuft. Am Server: nicht verfügbar.'),
      ('QRT', 'Stumm', 'Kein Ton, alles bleibt im Blick, PTT gesperrt. Am Server: abwesend.'),
    ];
    return PopupMenuButton<int>(
      tooltip: 'Betriebsart: ${info[st].$1} – ${info[st].$2}',
      position: PopupMenuPosition.under,
      color: l.light ? Colors.white : const Color(0xFF1A2030),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: l.glassBorder)),
      constraints: const BoxConstraints(minWidth: 260, maxWidth: 320),
      onSelected: app.setStatus,
      itemBuilder: (_) => [
        for (var i = 0; i < 3; i++)
          PopupMenuItem<int>(
            value: i,
            height: 56,
            child: Row(children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colorOf(i).withValues(alpha: .16),
                  border: Border.all(color: colorOf(i).withValues(alpha: i == st ? .9 : .4), width: i == st ? 2 : 1),
                ),
                child: Icon(iconOf(i), size: 16, color: l.light ? inkOn(colorOf(i), Colors.white) : colorOf(i)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('${info[i].$1} · ${info[i].$2}',
                      style: TextStyle(fontWeight: i == st ? FontWeight.w800 : FontWeight.w700, color: l.text, fontSize: 13.5)),
                  Text(info[i].$3, style: TextStyle(fontSize: 11.5, color: l.textDim, height: 1.3)),
                ]),
              ),
            ]),
          ),
      ],
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: onLcd ? Color.alphaBlend(c.withValues(alpha: .14), radioSkin.lcdBase) : c.withValues(alpha: .16),
          border: Border.all(color: c.withValues(alpha: .7)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(iconOf(st), size: 15, color: c),
          const SizedBox(width: 5),
          Text(info[st].$1, style: TextStyle(fontFamily: n8Mono, fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 1, color: c)),
          Icon(Icons.arrow_drop_down, size: 16, color: c),
        ]),
      ),
    );
  }
}

/// Block mit PTT-Taste und Hinweisen.
class PttCard extends StatelessWidget {
  final AppController app;
  final double size;
  final bool compact; // Handy: Taste links, Hinweise rechts
  final bool stage; // Hochkant: die Anzeige „Pegel live“ groß als Hintergrund der Taste
  const PttCard(this.app, {super.key, this.size = 150, this.compact = false, this.stage = false});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final s = app.settings;
    final hints = <String>[
      s.pttMode == PttMode.hold ? 'Halten zum Senden' : 'Antippen: Senden an/aus',
      if (s.keyboardPtt) '${s.keyLabel} ${s.pttMode == PttMode.hold ? 'halten' : 'drücken'}',
      if (s.blePtt) 'BT-Taste: ${app.ble.status}',
    ];
    final chips = Wrap(alignment: compact ? WrapAlignment.start : WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
      for (final h in hints) N8Chip(h, small: true),
    ]);
    final off = app.pttLocked
        ? Text(app.qrt ? 'QRT – stumm, Senden gesperrt' : 'QRL – nur hören, Senden gesperrt',
            style: TextStyle(fontSize: 12, color: l.textDim, fontWeight: FontWeight.w600))
        : (!app.frn.online && !app.demo ? Text('Zum Senden zuerst verbinden', style: TextStyle(fontSize: 12, color: l.textDim)) : null);
    if (stage) {
      // Taste genau in der Mitte (Nabe des VU-Zeigers), Hinweise unten als Beschriftung auf dem Display
      final offText = app.pttLocked
          ? (app.qrt ? 'QRT – stumm, Senden gesperrt' : 'QRL – nur hören, Senden gesperrt')
          : (!app.frn.online && !app.demo ? 'Zum Senden zuerst verbinden' : null);
      return LevelStage(
        app,
        trailing: QStatusButton(app, height: 30, onLcd: true),
        overlay: Center(child: PttButton(app, size: size)),
        // Hinweise unter der Anzeige – verdecken nichts
        footer: Center(
          child: Text(
            offText ?? hints.join('  ·  '),
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontFamily: n8Mono,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: offText != null ? lcdTextWarn : lcdTextDim(.85)),
          ),
        ),
      );
    }
    if (compact) {
      return Glass(
        padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PttButton(app, size: size),
          const SizedBox(width: 14),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              chips,
              if (off != null) ...[const SizedBox(height: 8), off],
            ]),
          ),
          const SizedBox(width: 8),
          QStatusButton(app),
        ]),
      );
    }
    return Glass(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Stack(children: [
        Positioned.fill(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            PttButton(app, size: size),
            const SizedBox(height: 14),
            chips,
            if (off != null) ...[const SizedBox(height: 8), off],
          ]),
        ),
        // Betriebsart oben rechts an der PTT-Taste
        Positioned(top: 0, right: 0, child: QStatusButton(app)),
      ]),
    );
  }
}

/// Räume als Dropdown: aktueller Raum mit Stationszahl, Klick öffnet die Liste aller Räume.
class RoomsPanel extends StatelessWidget {
  final AppController app;
  const RoomsPanel(this.app, {super.key});
  @override
  Widget build(BuildContext context) {
    final rooms = roomList(app);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      SectionHeader('Raum', icon: Icons.meeting_room_outlined, count: rooms.isEmpty ? null : '${rooms.length}'),
      RoomDropdown(app),
    ]);
  }
}

List<String> roomList(AppController app) => app.rooms.isNotEmpty ? app.rooms : (app.currentRoom.isEmpty ? <String>[] : [app.currentRoom]);

/// Feld im N8-Stil mit dem aktuellen Raum; öffnet [showRoomMenu].
class RoomDropdown extends StatelessWidget {
  final AppController app;
  const RoomDropdown(this.app, {super.key});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final rooms = roomList(app);
    final unreadOther = app.unread.entries.where((e) => e.key != app.currentRoom && rooms.contains(e.key)).fold<int>(0, (a, e) => a + e.value);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: rooms.isEmpty ? null : () => showRoomMenu(context, app),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: l.accentSoft,
            border: Border.all(color: l.accentBorder),
          ),
          child: Row(children: [
            Icon(Icons.meeting_room_outlined, size: 17, color: l.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(rooms.isEmpty ? 'Nach dem Verbinden: Raum wählen' : (app.currentRoom.isEmpty ? 'Raum wählen' : app.currentRoom),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w700, color: rooms.isEmpty ? l.textDim : l.text, fontSize: 14)),
            ),
            if (unreadOther > 0) ...[CountBadge(unreadOther), const SizedBox(width: 6)],
            if (app.currentRoom.isNotEmpty) N8Chip('${app.stations.length}', small: true, tone: N8Tone.ok, icon: Icons.person),
            const SizedBox(width: 6),
            Icon(Icons.expand_more, size: 20, color: rooms.isEmpty ? l.textDim : l.text),
          ]),
        ),
      ),
    );
  }
}

/// Liste aller Räume als Menü unter dem auslösenden Element (Feld links oder Raumname im Funkdisplay).
Future<void> showRoomMenu(BuildContext context, AppController app) async {
  final rooms = roomList(app);
  if (rooms.isEmpty) return;
  final l = N8Scope.of(context);
  final box = context.findRenderObject() as RenderBox;
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  final topLeft = box.localToGlobal(Offset(0, box.size.height + 4), ancestor: overlay);
  final width = box.size.width.clamp(240.0, 420.0);
  final pick = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(topLeft.dx, topLeft.dy, overlay.size.width - topLeft.dx - width, 0),
    constraints: BoxConstraints(minWidth: width, maxWidth: width),
    color: l.light ? Colors.white : const Color(0xFF1A2030),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: l.glassBorder)),
    items: [
      for (final r in rooms)
        PopupMenuItem<String>(
          value: r,
          height: 44,
          child: Row(children: [
            Icon(r == app.currentRoom ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 16, color: r == app.currentRoom ? l.accent : l.textDim),
            const SizedBox(width: 10),
            Expanded(
              child: Text(r,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: r == app.currentRoom ? FontWeight.w800 : FontWeight.w600, color: l.text, fontSize: 14)),
            ),
            if ((app.unread[r] ?? 0) > 0) ...[CountBadge(app.unread[r]!), const SizedBox(width: 6)],
            if (r == app.currentRoom)
              N8Chip('${app.stations.length}', small: true, tone: N8Tone.ok, icon: Icons.person)
            else if (app.roomInfo[r] != null)
              N8Chip('${app.roomInfo[r]!.clients}', small: true, icon: Icons.person_outline),
          ]),
        ),
    ],
  );
  if (pick != null && pick != app.currentRoom) await app.switchRoom(pick);
}

/// Stationen im aktuellen Raum.
class StationsPanel extends StatelessWidget {
  final AppController app;
  final bool scroll;
  const StationsPanel(this.app, {super.key, this.scroll = true});

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final list = app.stations;
    final talking = app.talker?.index ?? -1;
    _demoStation(context, app);
    Widget row(FrnStation s) {
      final own = app.isOwn(s);
      final tone = switch (s.status) { '1' => N8Tone.warn, '2' => N8Tone.idle, _ => N8Tone.ok };
      final active = s.index == talking;
      return Container(
        margin: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: active ? const Color(0xFF3D9BFF).withValues(alpha: .16) : Colors.transparent,
          border: Border.all(color: active ? const Color(0xFF3D9BFF).withValues(alpha: .55) : Colors.transparent),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: own ? null : () => showStationMenu(context, app, s),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              child: Row(children: [
                Stack(clipBehavior: Clip.none, children: [
                  N8Avatar(s.initials, size: 32, image: app.avatarFor(s.callsign)),
                  Positioned(right: -1, bottom: -1, child: StatusDot(tone, size: 9)),
                ]),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    // Rufzeichen, Name, Ort und Band umbrechen statt abzuschneiden
                    Wrap(spacing: 6, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      if (app.roleOf(s) case final r when r.isNotEmpty) RoleBadge(r, pending: app.rolePending(s)),
                      Text(s.callsign, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: l.text)),
                      if (app.n8VersionOf(s) case final v?) N8Badge(v),
                      if (s.name.isNotEmpty) Text(s.name, softWrap: true, style: TextStyle(fontSize: 13, color: l.textDim)),
                      if (own) const N8Chip('Ich', small: true, tone: N8Tone.info),
                    ]),
                    Text([s.city, s.band].where((e) => e.isNotEmpty).join(' · '),
                        softWrap: true, style: TextStyle(fontSize: 11.5, color: l.textDim, height: 1.3)),
                  ]),
                ),
                if (active) const Icon(Icons.graphic_eq_rounded, color: Color(0xFF3D9BFF), size: 18),
                if (s.muted) Tooltip(message: 'stumm geschaltet', child: Icon(Icons.mic_off_rounded, size: 16, color: N8Colors.red.withValues(alpha: .9))),
                if (s.type == 'Gateway' || s.type == 'Crosslink')
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Tooltip(message: s.type, child: Icon(s.type == 'Gateway' ? Icons.cell_tower : Icons.hub_outlined, size: 16, color: l.textDim)),
                  ),
              ]),
            ),
          ),
        ),
      );
    }

    final header = SectionHeader('Stationen', icon: Icons.people_alt_outlined, count: '${list.length}');
    if (list.isEmpty) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        header,
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(app.frn.online ? 'Keine Stationen im Raum.' : 'Nicht verbunden.', style: TextStyle(color: l.textDim, fontSize: 12.5)),
        ),
      ]);
    }
    if (!scroll) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [header, ...list.map(row)]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      header,
      Expanded(child: ListView(padding: EdgeInsets.zero, children: list.map(row).toList())),
    ]);
  }
}

/// Vorführung/Screenshots: N8_STATION=Rufzeichen öffnet nach dem Start die Details dieser Station (nur mit N8_DEMO=1).
bool _demoStationShown = false;
BuildContext? _demoStationCtx; // zuletzt gebaute Stationsliste – nach dem Umstellen der Fenstergröße ist die erste schon weg
void _demoStation(BuildContext context, AppController app) {
  final call = Platform.environment['N8_STATION'] ?? '';
  if (!app.demo || call.isEmpty) return;
  _demoStationCtx = context;
  if (_demoStationShown) return;
  _demoStationShown = true;
  Future<void>.delayed(const Duration(milliseconds: 3500), () {
    final s = app.stations.where((x) => x.callsign == call).firstOrNull;
    final ctx = _demoStationCtx;
    if (s != null && ctx != null && ctx.mounted) showStationMenu(ctx, app, s);
  });
}

/// 1.35.0: jede Rolle mit eigenem Zeichen und eigener Farbe – gleich wie im N8-Portal (👑 Server-Owner · ⭐ Raum-Owner · 🛡️ Admin).
IconData roleIcon(String role) => switch (role) {
      'owner' => Icons.workspace_premium,
      'netowner' => Icons.star_rounded,
      _ => Icons.shield,
    };

Color roleColor(String role) => switch (role) {
      'owner' => N8Colors.amber,
      'netowner' => N8Colors.orange,
      _ => N8Colors.blue,
    };

/// „N8-Client 1.22.0 · Android · Gateway“
String n8Line(AppController app, FrnStation s, String version) {
  final own = app.isOwn(s);
  final os = own ? AppController.platformKey : app.extraOf(s)?.n8Os ?? '';
  final mode = own ? app.settings.opMode : app.extraOf(s)?.n8Mode ?? '';
  return [
    'N8-Client $version',
    n8OsLabels[os] ?? '',
    switch (mode) { 'crosslink' => 'Crosslink', 'gateway' => 'Gateway', _ => '' },
  ].where((e) => e.isNotEmpty).join(' · ');
}

/// Kleines Abzeichen vor dem Rufzeichen: Server-Owner, Raum-Owner, Admin. [pending]: Vergabe/Entzug noch nicht vom
/// FRN-Server bestätigt – blass mit gestricheltem Rand.
class RoleBadge extends StatelessWidget {
  final String role;
  final bool pending;
  final double size;
  const RoleBadge(this.role, {super.key, this.pending = false, this.size = 20});
  @override
  Widget build(BuildContext context) {
    final c = roleColor(role);
    return Tooltip(
      message: pending ? '${roleLabel(role)} – wartet auf Bestätigung des Servers' : roleLabel(role),
      child: Semantics(
        label: roleLabel(role),
        child: Opacity(
          opacity: pending ? .55 : 1,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: c.withValues(alpha: pending ? .08 : .18),
              borderRadius: BorderRadius.circular(size * .3),
              border: Border.all(color: c.withValues(alpha: pending ? .8 : .5), width: pending ? 1.4 : 1),
            ),
            child: Icon(pending ? Icons.hourglass_top : roleIcon(role), size: size * .65, color: c),
          ),
        ),
      ),
    );
  }
}

/// Abzeichen hinter dem Rufzeichen: die Station nutzt den N8-Client.
class N8Badge extends StatelessWidget {
  final String version;
  const N8Badge(this.version, {super.key});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'N8-Client $version',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: Image.asset('assets/brand/n8-client-256.png', width: 18, height: 18, filterQuality: FilterQuality.medium),
        ),
      );
}

/// Aktionen zu einer Station (privat schreiben, Moderation).
Future<void> showStationMenu(BuildContext context, AppController app, FrnStation s) async {
  final admin = app.frn.isAdmin;
  await showN8Dialog<void>(
    context,
    title: s.callsign,
    subtitle: [s.name, s.city, s.country, s.band, s.type, s.statusLabel].where((e) => e.isNotEmpty).join(' · '),
    body: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(child: N8Avatar(s.initials, size: 64, image: app.avatarFor(s.callsign))),
      const SizedBox(height: 10),
      // Stammdaten von FreeRadioID.net (aus dem Cache)
      if (app.db.frid(s.callsign) case final f?) ...[
        Center(
          child: N8Chip(
            'FreeRadioID · DMR-ID ${f.dmrId}${f.country.isNotEmpty ? ' · ${f.country}' : ''}',
            small: true,
            tone: N8Tone.info,
            icon: Icons.verified_outlined,
          ),
        ),
        const SizedBox(height: 10),
      ],
      // Rolle (Owner/Admin) und N8-Client – vom Server-Portal bzw. aus der eigenen Anmeldung
      if (app.roleOf(s).isNotEmpty || app.n8VersionOf(s) != null) ...[
        Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
          if (app.roleOf(s) case final r when r.isNotEmpty)
            N8Chip(app.rolePending(s) ? '${roleLabel(r)} · wartet auf Server' : roleLabel(r),
                small: true, tone: r == 'admin' ? N8Tone.info : N8Tone.warn, icon: roleIcon(r)),
          if (app.n8VersionOf(s) case final v?) N8Chip(n8Line(app, s, v), small: true, tone: N8Tone.ok, icon: Icons.nightlight_round),
        ]),
        const SizedBox(height: 10),
      ],
      if (s.description.isNotEmpty) ...[
        Text(s.description, textAlign: TextAlign.center, style: TextStyle(color: N8Scope.of(context).textDim, fontSize: 12.5)),
        const SizedBox(height: 12),
      ],
      N8Button('Private Nachricht', icon: Icons.chat_bubble_outline, expand: true, onPressed: () {
        Navigator.pop(ctx);
        app.openPrivate(s.id);
        onOpenChat?.call();
      }),
      if (admin) ...[
        const SizedBox(height: 14),
        Text('MODERATION', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, letterSpacing: 1, fontWeight: FontWeight.w700, color: N8Scope.of(context).textDim)),
        const SizedBox(height: 8),
        Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
          if (!s.muted)
            N8Button('Stumm schalten', icon: Icons.mic_off_outlined, kind: N8BtnKind.danger, onPressed: () {
              app.frn.mute(s.modId);
              app.log.info('Stumm geschaltet: ${s.callsign}');
              Navigator.pop(ctx);
            })
          else
            N8Button('Stumm aufheben', icon: Icons.mic_none, kind: N8BtnKind.good, onPressed: () {
              app.frn.unmute(s.modId);
              app.log.info('Stummschaltung aufgehoben: ${s.callsign}');
              Navigator.pop(ctx);
            }),
          N8Button('Sperren', icon: Icons.block, kind: N8BtnKind.danger, onPressed: () async {
            final ok = await confirmN8(ctx, 'Station sperren?', '${s.callsign} wird vom Server getrennt und kann sich nicht mehr anmelden, bis die Sperre aufgehoben wird.');
            if (ok) {
              app.frn.block(s.modId);
              app.log.info('Gesperrt: ${s.callsign}');
              if (ctx.mounted) Navigator.pop(ctx);
            }
          }),
          if (app.frn.canGrantAdmin && app.adminPendingOf(s) != null)
            N8Button('Wartet auf Bestätigung …', icon: Icons.hourglass_top, onPressed: null)
          else if (app.frn.canGrantAdmin && app.roleOf(s) == 'admin')
            N8Button('Admin entziehen', icon: Icons.remove_moderator_outlined, kind: N8BtnKind.danger, onPressed: () async {
              final ok = await confirmN8(ctx, 'Admin-Rechte entziehen?', '${s.callsign} kann danach nicht mehr moderieren.');
              if (ok) {
                app.requestAdmin(s, add: false);
                if (ctx.mounted) Navigator.pop(ctx);
              }
            })
          else if (app.frn.canGrantAdmin && app.roleOf(s).isEmpty)
            N8Button('Zum Admin machen', icon: Icons.admin_panel_settings_outlined, onPressed: () async {
              final ok = await confirmN8(ctx, 'Admin-Rechte vergeben?', '${s.callsign} darf danach selbst Stationen stumm schalten und sperren.');
              if (ok) {
                app.requestAdmin(s, add: true);
                if (ctx.mounted) Navigator.pop(ctx);
              }
            }),
        ]),
      ],
    ]),
  );
}

/// Wird von der Oberfläche gesetzt, um nach „Private Nachricht“ zum Chat zu springen.
VoidCallback? onOpenChat;

/// Menü „Chat leeren“ in der Kopfzeile des Chats.
Widget _clearMenu(BuildContext context, N8Look l, AppController app) {
  final any = app.chat.values.any((v) => v.isNotEmpty) || app.chat.keys.any((k) => k.startsWith('@'));
  return PopupMenuButton<String>(
    tooltip: 'Chat leeren',
    enabled: any,
    position: PopupMenuPosition.under,
    color: l.light ? Colors.white : const Color(0xFF1A2030),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: l.glassBorder)),
    constraints: const BoxConstraints(minWidth: 230),
    onSelected: (v) async {
      if (v == 'all' && !await confirmN8(context, 'Alle Chats leeren?', 'Raum-Chat und alle privaten Unterhaltungen werden hier gelöscht. Auf dem Server und bei den anderen Stationen bleibt alles erhalten.', yes: 'Alle leeren')) {
        return;
      }
      app.clearChat(all: v == 'all');
    },
    itemBuilder: (_) => [
      PopupMenuItem(
        value: 'this',
        child: Row(children: [
          Icon(app.chatTarget.isEmpty ? Icons.cleaning_services_outlined : Icons.close, size: 18, color: l.textDim),
          const SizedBox(width: 10),
          Text(app.chatTarget.isEmpty ? 'Diesen Raum-Chat leeren' : 'Private Unterhaltung schließen', style: TextStyle(color: l.text)),
        ]),
      ),
      PopupMenuItem(
        value: 'all',
        child: Row(children: [
          Icon(Icons.delete_sweep_outlined, size: 18, color: N8Colors.red),
          const SizedBox(width: 10),
          Text('Alle Chats leeren', style: TextStyle(color: l.text)),
        ]),
      ),
    ],
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Icon(Icons.delete_sweep_outlined, size: 19, color: any ? l.textDim : l.textFaint),
    ),
  );
}

Future<bool> confirmN8(BuildContext context, String title, String text, {String yes = 'Ja, ausführen'}) async {
  final r = await showN8Dialog<bool>(
    context,
    title: title,
    subtitle: text,
    body: (_) => const SizedBox.shrink(),
    actions: (ctx) => [
      N8Button('Abbrechen', onPressed: () => Navigator.pop(ctx, false)),
      N8Button(yes, kind: N8BtnKind.danger, onPressed: () => Navigator.pop(ctx, true)),
    ],
  );
  return r ?? false;
}

/// Zuletzt gehört.
class HeardPanel extends StatelessWidget {
  final AppController app;
  final int max;
  final bool expand; // füllt den Platz, Liste blättert innen
  const HeardPanel(this.app, {super.key, this.max = 8, this.expand = false});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final list = app.heard.take(expand ? 50 : max).toList();
    Widget row(HeardEntry h) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
          child: Row(children: [
            SizedBox(width: 44, child: Text(hhmm(h.start), style: TextStyle(fontFamily: n8Mono, fontSize: 12, color: l.textDim))),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: h.callsign, style: TextStyle(fontWeight: FontWeight.w700, color: l.text)),
                  if (h.name.isNotEmpty) TextSpan(text: '  ${h.name}', style: TextStyle(color: l.textDim)),
                ]),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13.5),
              ),
            ),
            Text(h.duration == Duration.zero ? 'läuft' : fmtDur(h.duration),
                style: TextStyle(fontFamily: n8Mono, fontSize: 12, color: h.duration == Duration.zero ? const Color(0xFF3D9BFF) : l.accent)),
          ]),
        );
    final head = SectionHeader('Zuletzt gehört', icon: Icons.history, count: app.heard.isEmpty ? null : '${app.heard.length}');
    final empty = Padding(padding: const EdgeInsets.all(8), child: Text('Noch niemand gehört.', style: TextStyle(color: l.textDim, fontSize: 12.5)));
    if (expand) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        head,
        Expanded(child: list.isEmpty ? Align(alignment: Alignment.topLeft, child: empty) : ListView(padding: EdgeInsets.zero, children: list.map(row).toList())),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      head,
      if (list.isEmpty) empty,
      ...list.map(row),
    ]);
  }
}

/// Chat des Raums und private Unterhaltungen.
class ChatPanel extends StatefulWidget {
  final AppController app;
  const ChatPanel(this.app, {super.key});
  @override
  State<ChatPanel> createState() => _ChatPanelState();
}

class _ChatPanelState extends State<ChatPanel> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.app.chatVisible = true;
  }

  @override
  void dispose() {
    widget.app.chatVisible = false;
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send() {
    widget.app.sendChat(_input.text);
    _input.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final app = widget.app;
    final privates = app.chat.keys.where((k) => k.startsWith('@')).toList();
    final msgs = app.chatMessages;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
    final target = app.chatTarget.isEmpty ? null : app.stationById(app.chatTarget);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader(
        'Chat',
        icon: Icons.forum_outlined,
        count: app.unreadTotal > 0 ? '${app.unreadTotal} neu' : null,
        trailing: _clearMenu(context, l, app),
      ),
      SizedBox(
        height: 34,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          _tab(l, '# ${app.currentRoom.isEmpty ? 'Raum' : app.currentRoom}', app.chatTarget.isEmpty, app.unread[app.currentRoom] ?? 0, () {
            app.chatTarget = '';
            app.markRead();
          }),
          for (final k in privates)
            _tab(l, k, app.chatKey == k, app.unread[k] ?? 0, () {
              final cs = k.substring(1);
              final st = app.stations.where((s) => s.callsign == cs).firstOrNull;
              app.openPrivate(st?.id ?? cs);
            }),
        ]),
      ),
      const SizedBox(height: 8),
      Expanded(
        child: msgs.isEmpty
            ? Center(child: Text('Noch keine Nachrichten.', style: TextStyle(color: l.textFaint)))
            : ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: msgs.length,
                itemBuilder: (_, i) => _bubble(l, msgs[i]),
              ),
      ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: TextField(
            controller: _input,
            focusNode: _focus,
            onSubmitted: (_) => _send(),
            style: TextStyle(color: l.text, fontSize: 14, fontFamily: l.family),
            cursorColor: l.accent,
            decoration: InputDecoration(
              isDense: true,
              hintText: target != null ? 'Privat an ${target.callsign} …' : 'Nachricht an den Raum …',
              hintStyle: TextStyle(color: l.textFaint),
              filled: true,
              fillColor: l.inputBg,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide(color: l.glassBorder)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide(color: l.accent)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: (app.frn.online || app.demo) ? _send : null,
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: l.accentGradient),
            child: const Icon(Icons.send_rounded, color: Colors.white, size: 19),
          ),
        ),
      ]),
    ]);
  }

  Widget _tab(N8Look l, String label, bool on, int n, VoidCallback tap) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => setState(tap),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: on ? l.accentSoft : (l.light ? Colors.black.withValues(alpha: .04) : Colors.white.withValues(alpha: .05)),
              border: Border.all(color: on ? l.accentBorder : l.glassBorder),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: on ? l.text : l.textDim)),
              if (n > 0) ...[const SizedBox(width: 6), CountBadge(n)],
            ]),
          ),
        ),
      );

  Widget _bubble(N8Look l, ChatMessage m) {
    if (m.kind == ChatKind.system) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: N8Colors.blue.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: N8Colors.blue.withValues(alpha: .35)),
            ),
            child: Text(m.text, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: l.text)),
          ),
        ),
      );
    }
    final own = m.kind == ChatKind.own;
    final priv = m.kind == ChatKind.private || (own && m.toId != null);
    return Align(
      alignment: own ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          decoration: BoxDecoration(
            gradient: own ? LinearGradient(colors: [l.accent.withValues(alpha: .34), N8Colors.indigo.withValues(alpha: .30)]) : null,
            color: own ? null : (priv ? N8Colors.violet.withValues(alpha: .16) : l.glassStrong),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(own ? 16 : 4),
              bottomRight: Radius.circular(own ? 4 : 16),
            ),
            border: Border.all(color: priv ? N8Colors.violet.withValues(alpha: .45) : l.glassBorder),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (priv) ...[Icon(Icons.lock_outline, size: 11, color: l.textDim), const SizedBox(width: 4)],
              Flexible(
                child: Text(own ? 'Ich' : m.from,
                    overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: own ? l.text : l.accent)),
              ),
              const SizedBox(width: 8),
              Text(hhmm(m.time), style: TextStyle(fontSize: 10.5, color: l.textDim, fontFamily: n8Mono)),
            ]),
            const SizedBox(height: 2),
            SelectableText(m.text, style: TextStyle(fontSize: 14, color: l.text, height: 1.35)),
          ]),
        ),
      ),
    );
  }
}

/// Überwachte Geräte: Bluetooth-PTT-Taste (Akku, Signal, Tastendrücke), Bluetooth-Audio (Headset, Akku, Route), PoC-Taste.
class DevicesCard extends StatelessWidget {
  final AppController app;
  const DevicesCard(this.app, {super.key});

  static bool hasContent(AppController app) =>
      app.demo || app.settings.blePtt || app.btAudio.active || app.btAudio.devices.isNotEmpty || app.lastPocAction.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final rows = <Widget>[];
    final ble = app.ble;
    if (app.settings.blePtt || app.demo) {
      final con = app.demo || ble.connected;
      final name = app.demo ? 'PTT-Z Bluetooth' : (ble.name.isNotEmpty ? ble.name : (app.settings.bleDeviceName.isNotEmpty ? app.settings.bleDeviceName : 'BT-Taste'));
      final bat = app.demo ? 82 : ble.battery;
      final rssi = app.demo ? -58 : ble.rssi;
      final presses = app.demo ? 12 : ble.presses;
      final last = app.demo ? DateTime.now().subtract(const Duration(minutes: 3)) : ble.lastPress;
      rows.add(_DeviceRow(
        icon: Icons.radio_button_checked,
        title: name,
        subtitle: con
            ? [
                'PTT-Taste',
                if (rssi != 0) '$rssi dBm',
                '$presses× gedrückt',
                if (last != null) 'zuletzt ${ago(last)}',
                if (ble.pressed) 'GEDRÜCKT',
              ].join(' · ')
            : 'PTT-Taste · ${ble.status}',
        tone: con ? (ble.pressed ? N8Tone.bad : N8Tone.ok) : N8Tone.warn,
        battery: bat,
        signal: con ? rssi : null,
      ));
    }
    final bt = app.btAudio;
    // nur verbundene, aktive Bluetooth-Audio-Geräte (mit verbundenem Audio-Profil)
    final devs = app.demo
        ? const [
            BtAudioDevice('Jabra Talk 65', 'DEMO:01', 64, profiles: ['hfp'], voice: true),
            BtAudioDevice('Sony WH-1000XM5', 'DEMO:02', 80, profiles: ['a2dp', 'hfp'], media: true),
          ]
        : bt.devices;
    for (final d in devs) {
      rows.add(_DeviceRow(
        icon: d.canVoice ? Icons.headset_mic_outlined : Icons.headphones_outlined,
        title: d.name,
        subtitle: [
          if (d.profileText.isNotEmpty) d.profileText else 'Bluetooth-Audio',
          if (d.voice) 'Mikrofon und Ton laufen hier' else if (d.media) 'Ton läuft hier',
          if (d.battery < 0) 'Akku unbekannt',
        ].join(' · '),
        tone: d.voice || d.media ? N8Tone.ok : N8Tone.info,
        battery: d.battery,
      ));
    }
    if (devs.isEmpty && !nativeBridge && bt.outputs.any((o) => o.bt)) {
      rows.add(_DeviceRow(
        icon: Icons.headphones_outlined,
        title: bt.outputs.firstWhere((o) => o.bt).label,
        subtitle: 'Bluetooth-Ausgabe aktiv',
        tone: N8Tone.info,
      ));
    }
    if (app.lastPocAction.isNotEmpty) {
      rows.add(_DeviceRow(icon: Icons.settings_remote_outlined, title: 'PoC-PTT-Taste', subtitle: app.lastPocAction, tone: N8Tone.ok));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      SectionHeader('Geräte', icon: Icons.bluetooth_connected, count: rows.isEmpty ? null : '${rows.length}'),
      if (rows.isEmpty)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text('Keine Bluetooth-Taste und kein Bluetooth-Audio verbunden.', style: TextStyle(color: l.textDim, fontSize: 12.5)),
        ),
      ...rows,
    ]);
  }
}

class _DeviceRow extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final N8Tone tone;
  final int? battery;
  final int? signal;
  const _DeviceRow({required this.icon, required this.title, required this.subtitle, required this.tone, this.battery, this.signal});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final b = battery;
    final bCol = b == null || b < 0 ? N8Colors.grey : (b <= 15 ? N8Colors.red : (b <= 35 ? N8Colors.amber : N8Colors.green));
    final gauges = [
      if (signal != null && signal != 0) ...[SignalBars(signal!), const SizedBox(width: 8)],
      if (b != null && b >= 0) BatteryGauge(b, color: bCol),
    ];
    // 1.78.0: schmale Spalten (PoC, 240 px): Empfang und Akku unter den Text – vorher wurde der Name buchstabenweise
    // umgebrochen und die Zeile lief rechts über
    return LayoutBuilder(builder: (context, c) {
      final narrow = c.maxWidth < 280 && gauges.isNotEmpty;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
        child: Row(children: [
          Stack(clipBehavior: Clip.none, children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(shape: BoxShape.circle, color: l.accentSoft, border: Border.all(color: l.accentBorder)),
              child: Icon(icon, size: 18, color: l.accent),
            ),
            Positioned(right: -1, bottom: -1, child: StatusDot(tone, size: 9)),
          ]),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, softWrap: true, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: l.text, height: 1.25)),
              Text(subtitle, softWrap: true, style: TextStyle(fontSize: 11.5, color: l.textDim, height: 1.35)),
              if (narrow) ...[const SizedBox(height: 4), Wrap(runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: gauges)],
            ]),
          ),
          if (!narrow) ...gauges,
        ]),
      );
    });
  }
}

/// Akkuanzeige (Batteriesymbol mit Füllstand und Prozent).
class BatteryGauge extends StatelessWidget {
  final int percent;
  final Color color;
  const BatteryGauge(this.percent, {super.key, required this.color});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return Tooltip(
      message: 'Akku $percent %',
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 30,
          height: 15,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), border: Border.all(color: l.textDim, width: 1.3)),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: (percent / 100).clamp(0.05, 1.0),
            child: Container(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
          ),
        ),
        Container(width: 2.5, height: 6, decoration: BoxDecoration(color: l.textDim, borderRadius: BorderRadius.circular(1))),
        const SizedBox(width: 6),
        SizedBox(width: 38, child: Text('$percent %', style: TextStyle(fontFamily: n8Mono, fontSize: 12, fontWeight: FontWeight.w700, color: color))),
      ]),
    );
  }
}

/// Signalstärke (RSSI) als vier Balken.
class SignalBars extends StatelessWidget {
  final int rssi;
  const SignalBars(this.rssi, {super.key});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final n = rssi >= -60 ? 4 : (rssi >= -70 ? 3 : (rssi >= -80 ? 2 : 1));
    return Tooltip(
      message: '$rssi dBm',
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 4; i++)
          Container(
            width: 4,
            height: 5.0 + i * 3,
            margin: const EdgeInsets.only(right: 2),
            decoration: BoxDecoration(color: i < n ? l.accent : l.glassBorder, borderRadius: BorderRadius.circular(1)),
          ),
      ]),
    );
  }
}
