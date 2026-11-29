// Verwalten: Moderation des FRN-Servers (nur mit Zugang ADMIN, OWNER oder NETOWNER).

import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../frn/models.dart';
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
  String tab = 'stations';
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
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Flexible(
          child: N8Seg<String>(
            items: [
              ('stations', 'Stationen (${counts['stations']})'),
              ('mutes', 'Stumm (${counts['mutes']})'),
              ('blocks', 'Gesperrt (${counts['blocks']})'),
              ('admins', 'Admins (${counts['admins']})'),
              ('access', 'Zugangsliste (${counts['access']})'),
            ],
            value: tab,
            onChanged: (v) => setState(() => tab = v),
          ),
        ),
        const SizedBox(width: 10),
        N8Chip('Zugang ${app.frn.access}', tone: N8Tone.info, icon: Icons.verified_user_outlined, small: true),
      ]),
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
            if (s.muted) const Padding(padding: EdgeInsets.only(left: 8), child: N8Chip('stumm', small: true, tone: N8Tone.bad)),
            if (app.isOwn(s)) const Padding(padding: EdgeInsets.only(left: 8), child: N8Chip('Ich', small: true, tone: N8Tone.info)),
          ]);
          final actions = app.isOwn(s)
              ? const <Widget>[]
              : <Widget>[
                  N8Button(s.muted ? 'Aufheben' : 'Stumm', small: true, icon: s.muted ? Icons.mic_none : Icons.mic_off_outlined,
                      kind: s.muted ? N8BtnKind.good : N8BtnKind.normal, onPressed: () {
                    s.muted ? app.frn.unmute(s.modId) : app.frn.mute(s.modId);
                    app.log.info('${s.muted ? 'Stummschaltung aufgehoben' : 'Stumm geschaltet'}: ${s.callsign}');
                  }),
                  N8Button('Sperren', small: true, icon: Icons.block, kind: N8BtnKind.danger, onPressed: () async {
                    if (await confirmN8(context, 'Station sperren?', '${s.callsign} wird getrennt und kann sich nicht mehr anmelden.')) {
                      app.frn.block(s.modId);
                      app.log.info('Gesperrt: ${s.callsign}');
                    }
                  }),
                  N8Button('Admin', small: true, icon: Icons.add_moderator_outlined, onPressed: () async {
                    if (await confirmN8(context, 'Admin-Rechte vergeben?', '${s.callsign} darf danach selbst moderieren.')) {
                      app.frn.addAdmin(s.modId);
                      app.log.info('Admin hinzugefügt: ${s.callsign}');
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
      _ => ('Admins des Servers', Icons.admin_panel_settings_outlined, 'Entfernen', Icons.remove_moderator_outlined),
    };
    return ListView(children: [
      SectionHeader(title, icon: icon, count: '${entries.length}'),
      if (entries.isEmpty)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text('Keine Einträge – der Server schickt diese Liste nur an Admins.', style: TextStyle(color: l.textDim)),
        ),
      for (final e in entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            N8Avatar(e.title.isEmpty ? '?' : e.title.substring(0, e.title.length.clamp(0, 2)).toUpperCase(), size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.title, softWrap: true, style: TextStyle(fontWeight: FontWeight.w700, color: l.text)),
                if (e.subtitle.isNotEmpty) Text(e.subtitle, softWrap: true, style: TextStyle(fontSize: 12, color: l.textDim)),
              ]),
            ),
            N8Button(action, small: true, icon: actionIcon, kind: kind == 'mutes' || kind == 'blocks' ? N8BtnKind.good : N8BtnKind.danger,
                onPressed: e.id.isEmpty
                    ? null
                    : () {
                        switch (kind) {
                          case 'mutes':
                            app.frn.unmute(e.id);
                          case 'blocks':
                            app.frn.unblock(e.id);
                          default:
                            app.frn.removeAdmin(e.id);
                        }
                        app.log.info('$action: ${e.title}');
                      }),
          ]),
        ),
    ]);
  }

  Widget _access(N8Look l, AppController app) {
    final entries = app.frn.lists['access'] ?? const <FrnListEntry>[];
    final mode = app.frn.lists['access_mode'];
    final netIndex = app.rooms.indexOf(app.currentRoom);
    return ListView(children: [
      SectionHeader('Zugangsliste', icon: Icons.how_to_reg_outlined, count: '${entries.length}'),
      Text(
        'Ist für einen Raum die Zugangsliste aktiv, dürfen nur die eingetragenen E-Mail-Adressen hinein. '
        '${mode != null && mode.isNotEmpty ? 'Modus laut Server: ${mode.map((e) => e.title).join(', ')}.' : ''}',
        style: TextStyle(fontSize: 12.5, color: l.textDim, height: 1.4),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.end, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 240, maxWidth: 520),
          child: N8Field(label: 'E-Mail-Adresse', icon: Icons.alternate_email, value: accessMail, onChanged: (v) => accessMail = v),
        ),
        N8Button('Für Raum ${app.currentRoom} eintragen', icon: Icons.person_add_alt, kind: N8BtnKind.primary,
            onPressed: () {
              final m = accessMail.trim();
              // nur gültig aussehende Adressen – sonst nimmt der Server Unsinn in die Liste auf
              if (!RegExp(r'^[^@\s<>]+@[^@\s<>]+\.[^@\s<>]+$').hasMatch(m)) {
                app.log.warn('Zugangsliste: „$m“ ist keine gültige E-Mail-Adresse');
                return;
              }
              app.frn.addAccess(m, netIndex < 0 ? 0 : netIndex);
              app.log.info('Zugangsliste: $m eingetragen');
            }),
      ]),
      const SizedBox(height: 14),
      for (final e in entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            Icon(Icons.mail_outline, size: 18, color: l.textDim),
            const SizedBox(width: 10),
            Expanded(child: Text(e.title, style: TextStyle(color: l.text, fontWeight: FontWeight.w600))),
            N8Button('Entfernen', small: true, kind: N8BtnKind.danger, icon: Icons.person_remove_outlined,
                onPressed: e.email.isEmpty ? null : () => app.frn.removeAccess(e.email)),
          ]),
        ),
    ]);
  }
}
