// Verwalten: Moderation des FRN-Servers (nur mit Zugang ADMIN, OWNER oder NETOWNER).

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../frn/models.dart';
import '../../frn/n8hello.dart';
import '../../theme/n8_theme.dart';
import '../widgets/n8_widgets.dart';
import 'live_panels.dart';

class AdminPage extends StatefulWidget {
  final AppController app;
  const AdminPage(this.app, {super.key});
  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  String tab = Platform.environment['N8_ADMIN_TAB'] ?? 'stations'; // Screenshots: stations|mutes|blocks|admins|access
  String accessMail = '';

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final app = widget.app;
    if (!app.frn.isAdmin) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Glass(
            padding: const EdgeInsets.all(26),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.admin_panel_settings_outlined, size: 44, color: l.textDim),
              const SizedBox(height: 12),
              Text('Nur für Admins', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: l.text)),
              const SizedBox(height: 8),
              Text(
                'Stationen stumm schalten, sperren und Admin-Rechte vergeben kann nur, wer auf dem FRN-Server als '
                'ADMIN, OWNER oder NETOWNER eingetragen ist. Dein Zugang: ${app.frn.access.isEmpty ? 'nicht verbunden' : app.frn.access}.',
                textAlign: TextAlign.center,
                style: TextStyle(color: l.textDim, height: 1.45),
              ),
            ]),
          ),
        ),
      );
    }
    final lists = app.frn.lists;
    final counts = {
      'stations': app.stations.length,
      'mutes': lists['mutes']?.length ?? 0,
      'blocks': lists['blocks']?.length ?? 0,
      'admins': lists['admins']?.length ?? 0,
      'access': lists['access']?.length ?? 0,
    };
    final me = app.ownRole;
    final seg = N8Seg<String>(
      items: [
        ('stations', 'Stationen (${counts['stations']})'),
        ('mutes', 'Stumm (${counts['mutes']})'),
        ('blocks', 'Gesperrt (${counts['blocks']})'),
        ('admins', 'Admins (${counts['admins']})'),
        ('access', 'Zugangsliste (${counts['access']})'),
      ],
      value: tab,
      onChanged: (v) => setState(() => tab = v),
    );
    // 1.35.0: eigene Rolle mit dem gleichen Abzeichen wie an den Stationen; schmal (Handy) unter den Reitern statt daneben
    final mine = N8Chip(me.isEmpty ? 'Zugang ${app.frn.access}' : 'Du bist ${roleLabel(me)}',
        tone: me == 'admin' ? N8Tone.info : N8Tone.warn, icon: me.isEmpty ? Icons.verified_user_outlined : roleIcon(me), small: true);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 760) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [seg, const SizedBox(height: 8), mine]);
        }
        return Row(children: [Flexible(child: seg), const SizedBox(width: 10), mine]);
      }),
      const SizedBox(height: 14),
      Expanded(
        child: Glass(
          child: switch (tab) {
            'stations' => _stations(l, app),
            'access' => _access(l, app),
            _ => _list(l, app, tab),
          },
        ),
      ),
    ]);
  }

  Widget _stations(N8Look l, AppController app) {
    return ListView(children: [
      SectionHeader('Stationen im Raum ${app.currentRoom}', icon: Icons.people_alt_outlined, count: '${app.stations.length}'),
      for (final s in app.stations)
        LayoutBuilder(builder: (context, c) {
          final narrow = c.maxWidth < 600;
          final head = Row(children: [
            N8Avatar(s.initials, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.label, softWrap: true, style: TextStyle(fontWeight: FontWeight.w700, color: l.text)),
                Text([s.city, s.band, if (s.type != s.band) s.type].where((e) => e.isNotEmpty).join(' · '),
                    softWrap: true, style: TextStyle(fontSize: 12, color: l.textDim)),
              ]),
            ),
            if (app.roleOf(s) case final r when r.isNotEmpty)
              Padding(padding: const EdgeInsets.only(left: 8), child: RoleBadge(r, pending: app.rolePending(s))),
            if (app.n8VersionOf(s) case final v?) Padding(padding: const EdgeInsets.only(left: 6), child: N8Badge(v)),
            if (s.muted) const Padding(padding: EdgeInsets.only(left: 8), child: N8Chip('stumm', small: true, tone: N8Tone.bad)),
            if (app.isOwn(s)) const Padding(padding: EdgeInsets.only(left: 8), child: N8Chip('Ich', small: true, tone: N8Tone.info)),
          ]);
          final role = app.roleOf(s);
          // Server-Owner und Raum-Owner stehen über den Admins: keine Moderation und kein Admin-Knopf (der Server lehnt ab).
          // Der Server-Owner darf Raum-Owner moderieren.
          final above = (role == 'owner' || role == 'netowner') && rolePrio(role) >= rolePrio(app.ownRole);
          final actions = app.isOwn(s)
              ? const <Widget>[]
              : above
                  ? <Widget>[N8Chip('${roleLabel(role)} · nicht moderierbar', small: true, icon: Icons.lock_outline)]
              : <Widget>[
                  N8Button(s.muted ? 'Aufheben' : 'Stumm', small: true, icon: s.muted ? Icons.mic_none : Icons.mic_off_outlined,
                      kind: s.muted ? N8BtnKind.good : N8BtnKind.normal,
                      onPressed: () => app.moderate(s.muted ? 'unmute' : 'mute', s.modId, s.callsign)),
                  N8Button('Sperren', small: true, icon: Icons.block, kind: N8BtnKind.danger, onPressed: () async {
                    if (await confirmN8(context, 'Station sperren?', '${s.callsign} wird getrennt und kann sich nicht mehr anmelden.')) {
                      app.moderate('block', s.modId, s.callsign);
                    }
                  }),
                  // 1.32.0: Admin vergeben/entziehen für OWNER, NETOWNER und ADMIN – der Server entscheidet. Ist die Station
                  // schon Admin (Rolle aus dem N8-Portal), wird der Knopf zu „Admin entziehen“ (DA).
                  // 1.34.0: bis zur Bestätigung „Wartet …“ statt eines Knopfs, der scheinbar nichts tut.
                  if (role == 'owner' || role == 'netowner')
                    const SizedBox.shrink() // Owner brauchen keine Admin-Rechte
                  else if (app.adminPendingOf(s) case final p?)
                    N8Button(p.add ? 'Admin wartet …' : 'Entzug wartet …', small: true, icon: Icons.hourglass_top, onPressed: null)
                  else if (role == 'admin')
                    N8Button('Admin entziehen', small: true, icon: Icons.remove_moderator_outlined, kind: N8BtnKind.danger,
                        onPressed: !app.frn.canGrantAdmin
                            ? null
                            : () async {
                                if (await confirmN8(context, 'Admin-Rechte entziehen?', '${s.callsign} kann danach nicht mehr moderieren.')) {
                                  app.requestAdmin(s, add: false);
                                }
                              })
                  else
                    N8Button('Admin', small: true, icon: Icons.add_moderator_outlined,
                        onPressed: !app.frn.canGrantAdmin
                            ? null
                            : () async {
                                if (await confirmN8(context, 'Admin-Rechte vergeben?', '${s.callsign} darf danach selbst moderieren.')) {
                                  app.requestAdmin(s, add: true);
                                }
                              }),
                ];
          // schmal (Handy): Knöpfe in eine eigene Zeile unter Name und Ort – nichts wird abgeschnitten
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: narrow
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    head,
                    if (actions.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 44, top: 6),
                        child: Wrap(spacing: 6, runSpacing: 6, children: actions),
                      ),
                  ])
                : Row(children: [
                    Expanded(child: head),
                    for (final a in actions) ...[const SizedBox(width: 6), a],
                  ]),
          );
        }),
    ]);
  }

  Widget _list(N8Look l, AppController app, String kind) {
    final entries = app.frn.lists[kind] ?? const <FrnListEntry>[];
    final (title, icon, action, actionIcon) = switch (kind) {
      'mutes' => ('Stumm geschaltete Stationen', Icons.mic_off_outlined, 'Aufheben', Icons.mic_none),
      'blocks' => ('Gesperrte Stationen', Icons.block, 'Entsperren', Icons.lock_open),
      _ => ('Admins dieses Raums (Liste des FRN-Servers)', Icons.admin_panel_settings_outlined, 'Entfernen', Icons.remove_moderator_outlined),
    };
    return ListView(children: [
      SectionHeader(title, icon: icon, count: '${entries.length}'),
      if (kind == 'admins' && !app.frn.canGrantAdmin)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          child: Text('Admins ernennen und entfernen können Owner, Raum-Owner und Admins. Dein Zugang: ${app.frn.access}.',
              style: TextStyle(fontSize: 12.5, color: l.textDim, height: 1.4)),
        ),
      if (entries.isEmpty)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text('Keine Einträge – der Server schickt diese Liste nur an Admins.', style: TextStyle(color: l.textDim)),
        ),
      for (final e in entries)
        LayoutBuilder(builder: (context, c) {
          // 1.35.0: Eintrag mit Station im Raum verknüpfen (Rufzeichen/Kennung) – „im Raum“ und deren Rolle sichtbar
          final st = app.stations
              .where((x) => (e.id.isNotEmpty && normId(x.modId) == normId(e.id)) || (e.callsign.isNotEmpty && x.callsign.toUpperCase() == e.callsign))
              .firstOrNull;
          final pending = st != null && app.adminPendingOf(st) != null;
          final button = N8Button(pending ? 'Wartet …' : action, small: true, icon: pending ? Icons.hourglass_top : actionIcon,
              kind: kind == 'mutes' || kind == 'blocks' ? N8BtnKind.good : N8BtnKind.danger,
              onPressed: pending || e.id.isEmpty && st == null || (kind == 'admins' && !app.frn.canGrantAdmin)
                  ? null
                  : () async {
                      switch (kind) {
                        case 'mutes':
                          app.moderate('unmute', e.id.isNotEmpty ? e.id : st!.modId, e.title);
                        case 'blocks':
                          app.moderate('unblock', e.id, e.title);
                        default:
                          if (await confirmN8(context, 'Admin-Rechte entziehen?', '${e.title} kann danach nicht mehr moderieren.')) {
                            app.removeAdminEntry(e);
                          }
                      }
                    });
          final head = Row(children: [
            N8Avatar(e.title.isEmpty ? '?' : e.title.substring(0, e.title.length.clamp(0, 2)).toUpperCase(), size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 6, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (kind == 'admins') RoleBadge('admin', pending: pending, size: 18),
                  Text(e.title, softWrap: true, style: TextStyle(fontWeight: FontWeight.w700, color: l.text)),
                  if (st != null) N8Chip(app.isOwn(st) ? 'Ich' : 'im Raum', small: true, tone: N8Tone.ok),
                ]),
                if (e.subtitle.isNotEmpty) Text(e.subtitle, softWrap: true, style: TextStyle(fontSize: 12, color: l.textDim)),
              ]),
            ),
          ]);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: c.maxWidth < 480
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    head,
                    Padding(padding: const EdgeInsets.only(left: 44, top: 6), child: Align(alignment: Alignment.centerLeft, child: button)),
                  ])
                : Row(children: [Expanded(child: head), const SizedBox(width: 8), button]),
          );
        }),
    ]);
  }

  Widget _access(N8Look l, AppController app) {
    final entries = app.frn.lists['access'] ?? const <FrnListEntry>[];
    final mode = app.frn.lists['access_mode'];
    final modeText = mode == null || mode.isEmpty ? '' : mode.map((e) => e.title).join(', ');
    bool valid(String m) => RegExp(r'^[^@\s<>]+@[^@\s<>]+\.[^@\s<>]+$').hasMatch(m);
    String? mail() {
      final m = accessMail.trim();
      // nur gültig aussehende Adressen – sonst nimmt der Server Unsinn in die Liste auf
      if (!valid(m)) {
        app.log.warn('Zugangsliste: „$m“ ist keine gültige E-Mail-Adresse');
        return null;
      }
      return m;
    }

    return ListView(children: [
      SectionHeader('Zugangsliste · Raum ${app.currentRoom}', icon: Icons.how_to_reg_outlined, count: '${entries.length}'),
      Text(
        'Mit aktiver Zugangskontrolle dürfen nur eingetragene E-Mail-Adressen in den Raum, mit aktiver Senderechte-Kontrolle '
        'dürfen nur Stationen mit Senderecht senden. Einträge gelten für den Raum, in dem du gerade bist.'
        '${modeText.isNotEmpty ? ' Modus laut Server: $modeText.' : ''}',
        style: TextStyle(fontSize: 12.5, color: l.textDim, height: 1.4),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        N8Button('Zugangskontrolle an', small: true, icon: Icons.lock_outline, onPressed: () {
          app.frn.setAccessControl(true);
          app.log.info('Zugangskontrolle einschalten gesendet (ENA:1)');
        }),
        N8Button('Zugangskontrolle aus', small: true, icon: Icons.lock_open, onPressed: () {
          app.frn.setAccessControl(false);
          app.log.info('Zugangskontrolle ausschalten gesendet (ENA:0)');
        }),
        N8Button('Senderechte-Kontrolle an', small: true, icon: Icons.mic_external_on_outlined, onPressed: () {
          app.frn.setTxControl(true);
          app.log.info('Senderechte-Kontrolle einschalten gesendet (TXR:1)');
        }),
        N8Button('Senderechte-Kontrolle aus', small: true, icon: Icons.mic_external_off_outlined, onPressed: () {
          app.frn.setTxControl(false);
          app.log.info('Senderechte-Kontrolle ausschalten gesendet (TXR:0)');
        }),
      ]),
      const SizedBox(height: 12),
      Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.end, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 240, maxWidth: 520),
          child: N8Field(label: 'E-Mail-Adresse', icon: Icons.alternate_email, value: accessMail, onChanged: (v) => accessMail = v),
        ),
        N8Button('Eintragen', icon: Icons.person_add_alt, kind: N8BtnKind.primary, onPressed: () {
          final m = mail();
          if (m == null) return;
          app.frn.addAccess(m);
          app.log.info('Zugangsliste: $m für Raum ${app.currentRoom} gesendet (AT)');
        }),
        N8Button('Senderecht geben', icon: Icons.mic_none, onPressed: () {
          final m = mail();
          if (m == null) return;
          app.frn.grantTx(m);
          app.log.info('Senderecht für $m gesendet (ETX)');
        }),
      ]),
      const SizedBox(height: 14),
      for (final e in entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Icon(Icons.mail_outline, size: 18, color: l.textDim),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 160, maxWidth: 420),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.title, softWrap: true, style: TextStyle(color: l.text, fontWeight: FontWeight.w600)),
                if (e.email.isNotEmpty && e.email != e.title)
                  Text(e.email, softWrap: true, style: TextStyle(fontSize: 12, color: l.textDim)),
              ]),
            ),
            N8Button('Senderecht', small: true, icon: Icons.mic_none, kind: N8BtnKind.good,
                onPressed: e.email.isEmpty ? null : () {
                  app.frn.grantTx(e.email);
                  app.log.info('Senderecht für ${e.email} gesendet (ETX)');
                }),
            N8Button('Nur hören', small: true, icon: Icons.mic_off_outlined,
                onPressed: e.email.isEmpty ? null : () {
                  app.frn.revokeTx(e.email);
                  app.log.info('Senderecht für ${e.email} entzogen (RTX)');
                }),
            N8Button('Entfernen', small: true, kind: N8BtnKind.danger, icon: Icons.person_remove_outlined,
                onPressed: e.email.isEmpty ? null : () {
                  app.frn.removeAccess(e.email);
                  app.log.info('Zugangsliste: ${e.email} entfernen gesendet (DT)');
                }),
          ]),
        ),
    ]);
  }
}
