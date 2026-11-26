// Funk-Ansicht: aktiver Sprecher, PTT-Taste, Räume, Stationen, Chat, zuletzt gehört.

import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/settings.dart';
import '../../frn/frn_client.dart';
import '../../frn/models.dart';
import '../../theme/n8_theme.dart';
import '../widgets/n8_widgets.dart';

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

/// Karte „Aktiv“ – wer spricht gerade (.slot / .slot.active.network / .slot.active.rf).
class TalkerCard extends StatelessWidget {
  final AppController app;
  final bool expand;
  const TalkerCard(this.app, {super.key, this.expand = false});

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final tx = app.pttActive;
    final t = app.talker;
    final waiting = tx && app.frn.tx == TxState.waiting && !app.demo;
    Gradient? g;
    Color? border;
    List<BoxShadow>? glow;
    if (tx) {
      g = LinearGradient(colors: [N8Colors.red.withValues(alpha: .30), N8Colors.orange.withValues(alpha: .12)]);
      border = const Color(0xFFFF6961).withValues(alpha: .6);
      glow = [BoxShadow(color: N8Colors.red.withValues(alpha: .25), blurRadius: 40, offset: const Offset(0, 10))];
    } else if (t != null) {
      g = LinearGradient(colors: [N8Colors.green.withValues(alpha: .28), N8Colors.blue.withValues(alpha: .10)]);
      border = N8Colors.green.withValues(alpha: .55);
      glow = [BoxShadow(color: N8Colors.green.withValues(alpha: .22), blurRadius: 40, offset: const Offset(0, 10))];
    }
    Widget body;
    if (tx) {
      final dur = app.txStart == null ? Duration.zero : DateTime.now().difference(app.txStart!);
      final a = app.settings.account;
      body = Row(children: [
        N8Avatar(a.callsign.isEmpty ? 'TX' : a.callsign.substring(0, a.callsign.length.clamp(0, 2)).toUpperCase(),
            colors: const [N8Colors.red, N8Colors.orange]),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(waiting ? 'Warte auf Freigabe …' : 'Du sendest', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: l.text)),
            const SizedBox(height: 2),
            Text('${a.callsign} · Raum ${app.currentRoom}', style: TextStyle(color: l.textDim, fontSize: 13)),
            const SizedBox(height: 10),
            ValueListenableBuilder<double>(valueListenable: app.audio.micLevel, builder: (_, v, _) => LevelMeter(app.demo ? -14 : v)),
          ]),
        ),
        const SizedBox(width: 12),
        Text(fmtDur(dur), style: TextStyle(fontFamily: n8Mono, fontSize: 22, fontWeight: FontWeight.w700, color: l.text)),
      ]);
    } else if (t != null) {
      final dur = DateTime.now().difference(t.start);
      final st = t.station;
      body = Row(children: [
        N8Avatar(st?.initials ?? '?'),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(t.callsign, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: l.text, letterSpacing: -.3))),
              const SizedBox(width: 10),
              if (st != null && st.band.isNotEmpty) N8Chip(st.band, small: true, tone: N8Tone.info),
            ]),
            Text([t.name, st?.city ?? ''].where((e) => e.isNotEmpty).join(' · '), overflow: TextOverflow.ellipsis, style: TextStyle(color: l.textDim, fontSize: 13.5)),
            const SizedBox(height: 10),
            ValueListenableBuilder<double>(valueListenable: app.audio.rxLevel, builder: (_, v, _) => LevelMeter(app.demo ? -20 : v)),
          ]),
        ),
        const SizedBox(width: 12),
        Text(fmtDur(dur), style: TextStyle(fontFamily: n8Mono, fontSize: 22, fontWeight: FontWeight.w700, color: l.text)),
      ]);
    } else {
      final last = app.lastTalker;
      body = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.graphic_eq_rounded, size: 30, color: l.textFaint),
          const SizedBox(height: 8),
          Text(app.frn.online || app.demo ? 'Ruhe im Raum' : 'Nicht verbunden', style: TextStyle(fontSize: 15, color: l.textFaint)),
          if (last != null)
            Text('Zuletzt ${last.callsign} ${ago(last.start)}', style: TextStyle(fontSize: 12.5, color: l.textFaint)),
        ]),
      );
    }
    return Glass(
      gradient: g,
      borderColor: border,
      glow: glow,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min, children: [
        Row(children: [
          Text(tx ? 'SENDEN' : 'AKTIV', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: l.textDim, letterSpacing: 1)),
          const Spacer(),
          Text('Raum ${app.currentRoom.isEmpty ? '–' : app.currentRoom}', style: TextStyle(fontSize: 12, color: l.textDim, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 12),
        if (expand) Expanded(child: Center(child: body)) else SizedBox(height: 82, child: Center(child: body)),
      ]),
    );
  }
}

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
    final can = app.frn.online || app.demo;
    final toggle = app.settings.pttMode == PttMode.toggle;
    final colors = on
        ? (waiting ? [N8Colors.amber, N8Colors.orange] : [const Color(0xFFFF6961), N8Colors.red])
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
        Icon(on ? Icons.mic : Icons.mic_none_rounded, color: Colors.white, size: size * .3),
        Text(on ? (waiting ? 'WARTE' : 'SENDET') : 'PTT',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * .12, letterSpacing: 2)),
      ]),
    );
    return Opacity(
      opacity: can ? 1 : .5,
      child: Listener(
        onPointerDown: can ? (_) => app.pttDown('screen') : null,
        onPointerUp: can && !toggle ? (_) => app.pttUp('screen') : null,
        onPointerCancel: can && !toggle ? (_) => app.pttUp('screen') : null,
        child: MouseRegion(cursor: can ? SystemMouseCursors.click : SystemMouseCursors.basic, child: btn),
      ),
    );
  }
}

/// Block mit PTT-Taste und Hinweisen.
class PttCard extends StatelessWidget {
  final AppController app;
  final double size;
  const PttCard(this.app, {super.key, this.size = 150});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final s = app.settings;
    final hints = <String>[
      s.pttMode == PttMode.hold ? 'Halten zum Senden' : 'Antippen: Senden an/aus',
      if (s.keyboardPtt) '${s.keyLabel} ${s.pttMode == PttMode.hold ? 'halten' : 'drücken'}',
      if (s.blePtt) 'BT-Taste: ${app.ble.status}',
    ];
    return Glass(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        PttButton(app, size: size),
        const SizedBox(height: 14),
        Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
          for (final h in hints) N8Chip(h, small: true),
        ]),
        if (!app.frn.online && !app.demo) ...[
          const SizedBox(height: 8),
          Text('Zum Senden zuerst verbinden', style: TextStyle(fontSize: 12, color: l.textDim)),
        ],
      ]),
    );
  }
}

/// Raumliste mit Stationszahlen.
class RoomsPanel extends StatelessWidget {
  final AppController app;
  const RoomsPanel(this.app, {super.key});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final rooms = app.rooms.isNotEmpty ? app.rooms : (app.currentRoom.isEmpty ? <String>[] : [app.currentRoom]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      SectionHeader('Räume', icon: Icons.meeting_room_outlined, count: rooms.isEmpty ? null : '${rooms.length}'),
      if (rooms.isEmpty)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text('Nach dem Verbinden erscheinen hier die Räume des Servers.', style: TextStyle(color: l.textDim, fontSize: 12.5)),
        ),
      for (final r in rooms)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => app.switchRoom(r),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: r == app.currentRoom ? l.accentSoft : Colors.transparent,
                  border: Border.all(color: r == app.currentRoom ? l.accentBorder : Colors.transparent),
                ),
                child: Row(children: [
                  Icon(r == app.currentRoom ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 16, color: r == app.currentRoom ? l.accent : l.textDim),
                  const SizedBox(width: 10),
                  Expanded(child: Text(r, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: l.text, fontSize: 14))),
                  if ((app.unread[r] ?? 0) > 0) ...[CountBadge(app.unread[r]!), const SizedBox(width: 6)],
                  if (r == app.currentRoom)
                    N8Chip('${app.stations.length}', small: true, tone: N8Tone.ok, icon: Icons.person)
                  else if (app.roomInfo[r] != null)
                    N8Chip('${app.roomInfo[r]!.clients}', small: true, icon: Icons.person_outline),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }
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
    Widget row(FrnStation s) {
      final own = app.isOwn(s);
      final tone = switch (s.status) { '1' => N8Tone.warn, '2' => N8Tone.idle, _ => N8Tone.ok };
      final active = s.index == talking;
      return Container(
        margin: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: active ? N8Colors.green.withValues(alpha: .16) : Colors.transparent,
          border: Border.all(color: active ? N8Colors.green.withValues(alpha: .5) : Colors.transparent),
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
                  N8Avatar(s.initials, size: 32),
                  Positioned(right: -1, bottom: -1, child: StatusDot(tone, size: 9)),
                ]),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(
                        child: Text(s.callsign,
                            overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: l.text)),
                      ),
                      if (s.name.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Flexible(child: Text(s.name, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: l.textDim))),
                      ],
                      if (own) ...[const SizedBox(width: 6), const N8Chip('Ich', small: true, tone: N8Tone.info)],
                    ]),
                    Text([s.city, s.band].where((e) => e.isNotEmpty).join(' · '),
                        overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: l.textDim)),
                  ]),
                ),
                if (active) const Icon(Icons.graphic_eq_rounded, color: N8Colors.green, size: 18),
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

/// Aktionen zu einer Station (privat schreiben, Moderation).
Future<void> showStationMenu(BuildContext context, AppController app, FrnStation s) async {
  final admin = app.frn.isAdmin;
  await showN8Dialog<void>(
    context,
    title: s.callsign,
    subtitle: [s.name, s.city, s.country, s.band, s.type, s.statusLabel].where((e) => e.isNotEmpty).join(' · '),
    body: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
          N8Button('Zum Admin machen', icon: Icons.admin_panel_settings_outlined, onPressed: () async {
            final ok = await confirmN8(ctx, 'Admin-Rechte vergeben?', '${s.callsign} darf danach selbst Stationen stumm schalten und sperren.');
            if (ok) {
              app.frn.addAdmin(s.modId);
              app.log.info('Admin hinzugefügt: ${s.callsign}');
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
  const HeardPanel(this.app, {super.key, this.max = 8});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final list = app.heard.take(max).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      SectionHeader('Zuletzt gehört', icon: Icons.history, count: app.heard.isEmpty ? null : '${app.heard.length}'),
      if (list.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text('Noch niemand gehört.', style: TextStyle(color: l.textDim, fontSize: 12.5))),
      for (final h in list)
        Padding(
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
                style: TextStyle(fontFamily: n8Mono, fontSize: 12, color: h.duration == Duration.zero ? N8Colors.green : l.accent)),
          ]),
        ),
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
      SectionHeader('Chat', icon: Icons.forum_outlined, count: app.unreadTotal > 0 ? '${app.unreadTotal} neu' : null),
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
