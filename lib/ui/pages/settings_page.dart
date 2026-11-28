// Einstellungen mit Baum-Menü links (Gruppen standardmäßig zugeklappt) – gleiche Struktur wie in allen N8-Systemen.
// Netz-, Port- und Domain-Einstellungen stehen ausschließlich unter „Netz, Ports & Domains“,
// das FRN-Konto unter „Benutzer & Zugang“.

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../audio/audio_engine.dart';
import '../../core/app_controller.dart';
import '../../core/settings.dart';
import '../../core/self_update.dart';
import '../../core/updater.dart';
import '../../ptt/ble_ptt.dart';
import '../../theme/n8_theme.dart';
import '../../theme/radio_skins.dart';
import '../widgets/radio_panel.dart';
import '../widgets/viz.dart';
import '../widgets/n8_widgets.dart';
import '../widgets/layout_view.dart';
import '../widgets/update_card.dart';
import '../../core/layout.dart';
import 'live_panels.dart';
import '../../audio/bt_audio.dart';

const List<TreeGroup> settingsTree = [
  TreeGroup('user', 'Benutzer & Zugang', Icons.badge_outlined, [
    TreeLeaf('account', 'FRN-Konto', Icons.person_outline),
    TreeLeaf('password', 'Passwort anfordern', Icons.mark_email_read_outlined),
  ]),
  TreeGroup('net', 'Netz, Ports & Domains', Icons.lan_outlined, [
    TreeLeaf('server', 'FRN-Server', Icons.dns_outlined),
    TreeLeaf('sysman', 'System Manager', Icons.hub_outlined),
  ]),
  TreeGroup('audio', 'Audio', Icons.graphic_eq, [
    TreeLeaf('output', 'Wiedergabe', Icons.volume_up_outlined),
    TreeLeaf('input', 'Mikrofon', Icons.mic_none),
  ]),
  TreeGroup('ptt', 'PTT & Tasten', Icons.radio_button_checked, [
    TreeLeaf('pttmode', 'Sendetaste', Icons.touch_app_outlined),
    TreeLeaf('keys', 'Tastatur & Medientasten', Icons.keyboard_outlined),
    TreeLeaf('ble', 'Bluetooth-Taste', Icons.bluetooth),
  ]),
  TreeGroup('look', 'Darstellung', Icons.palette_outlined, [
    TreeLeaf('radio', 'Funkgerät-Design', Icons.radio_outlined),
    TreeLeaf('layout', 'Anordnung', Icons.dashboard_customize_outlined),
    TreeLeaf('theme', 'Farbprofil & Schrift', Icons.color_lens_outlined),
    TreeLeaf('display', 'Anzeige', Icons.tune),
  ]),
  TreeGroup('system', 'System', Icons.settings_suggest_outlined, [
    TreeLeaf('update', 'Update & Version', Icons.system_update_alt),
    TreeLeaf('perm', 'Berechtigungen', Icons.verified_user_outlined),
    TreeLeaf('cache', 'Daten & Cache', Icons.storage_outlined),
    TreeLeaf('background', 'Hintergrundbetrieb', Icons.layers_outlined),
    TreeLeaf('log', 'Protokoll', Icons.receipt_long_outlined),
    TreeLeaf('about', 'Über', Icons.info_outline),
  ]),
];

class SettingsPage extends StatefulWidget {
  final AppController app;
  final String initial;
  const SettingsPage(this.app, {super.key, this.initial = 'account'});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

/// Beim nächsten Öffnen der Einstellungen direkt zu diesem Punkt springen (z. B. „Freigabe fehlt → Beheben“).
String? settingsJump;

/// Zurück-Taste (Android) in den Einstellungen am Handy: erst zur Übersicht. true = erledigt.
bool Function()? settingsBackHandler;

/// Kurzbeschreibung je Punkt – für die Übersicht am Handy und die Suche.
const settingsNotes = <String, String>{
  'account': 'Rufzeichen, Name, Passwort, Ort',
  'password': 'Neues FRN-Passwort per E-Mail',
  'server': 'Server, Port, Backup-Server, Raum',
  'sysman': 'System Manager für Passwort-Anfragen',
  'output': 'Ausgabegerät, Lautstärke, Bluetooth-Audio',
  'input': 'Mikrofon, Verstärkung, AGC, Mikrofon-Test',
  'pttmode': 'Halten oder Umschalten, Sendezeit',
  'keys': 'Tastatur-PTT, Medientasten, PoC-Geräte',
  'ble': 'BLE-Taste, Lautsprechermikrofon, Status-LEDs',
  'radio': 'Design und Anzeige des Funkgeräts',
  'layout': 'Blöcke der Funk-Ansicht anordnen',
  'theme': 'Farbprofil und Schrift',
  'display': 'Größe, Effekte, Bildschirm an',
  'update': 'Version, automatische Updates',
  'perm': 'Freigaben prüfen und korrigieren',
  'cache': 'Datenbank, Aufbewahrung, Löschen',
  'background': 'Im Hintergrund verbunden bleiben',
  'log': 'Verbindungen, Fehler, Moderation',
  'about': 'Version, Lizenzen, Projekt',
};

const _groupColors = <String, Color>{
  'user': Color(0xFF3D9BFF),
  'net': Color(0xFF40C8E0),
  'audio': Color(0xFF30D158),
  'ptt': Color(0xFFFF2DD1),
  'look': Color(0xFFBF5AF2),
  'system': Color(0xFFFF9F0A),
};

class _SettingsPageState extends State<SettingsPage> {
  late String active = _takeJump() ?? widget.initial;

  static String? _takeJump() {
    final j = settingsJump;
    settingsJump = null;
    return j;
  }
  final Set<String> open = {};
  bool treeOpen = false;
  /// Handy/schmal: Übersicht (true) oder eine Seite
  late bool home = !(_jumped || widget.initial != 'account' || !widget.app.settings.account.complete);
  late final bool _jumped = active != widget.initial;
  bool _wide = true;
  String query = '';

  @override
  void dispose() {
    settingsBackHandler = null;
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    settingsBackHandler = () {
      if (_wide || home || !mounted) return false;
      setState(() => home = true);
      return true;
    };
    // nur die Gruppe des aktiven Punkts aufklappen, alle anderen bleiben zu
    for (final g in settingsTree) {
      if (g.items.any((i) => i.key == active)) open.add(g.key);
    }
    // Vorführung/Screenshots: Übersicht am Handy (N8_TREE=open)
    if (Platform.environment['N8_TREE'] == 'open') {
      home = true;
      open.addAll(settingsTree.map((g) => g.key));
    }
  }

  AppController get app => widget.app;
  AppSettings get s => app.settings;

  void _save() {
    unawaited(app.saveSettings());
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 860;
    _wide = wide;
    final leaf = settingsTree.expand((g) => g.items).firstWhere((i) => i.key == active);
    final tree = N8Tree(
      groups: [
        for (final g in settingsTree)
          TreeGroup(g.key, g.label, g.icon, [
            for (final i in g.items)
              TreeLeaf(i.key, i.label, i.icon,
                  badge: i.key == 'update' && app.updateAvailable
                      ? 'neu'
                      : (i.key == 'perm' && app.permBanner.isNotEmpty ? '!' : null)),
          ]),
      ],
      open: open,
      active: active,
      onToggle: (k) => setState(() => open.contains(k) ? open.remove(k) : open.add(k)),
      onSelect: (k) => setState(() {
        active = k;
        treeOpen = false;
      }),
    );
    final content = Glass(
      padding: wide ? const EdgeInsets.fromLTRB(20, 18, 20, 20) : const EdgeInsets.fromLTRB(14, 14, 14, 16),
      child: SingleChildScrollView(
        key: ValueKey('page-$active'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // am Handy steht der Titel in der Leiste mit Zurück-Knopf
          if (wide) ...[
            Row(children: [
              Icon(leaf.icon, color: l.accent, size: 22),
              const SizedBox(width: 10),
              Expanded(child: Text(leaf.label, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: l.text))),
            ]),
            const SizedBox(height: 16),
          ],
          _section(context, l),
        ]),
      ),
    );
    if (wide) {
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: 250, child: Glass(padding: const EdgeInsets.fromLTRB(8, 10, 8, 10), radius: 18, child: SingleChildScrollView(child: tree))),
        const SizedBox(width: 16),
        Expanded(child: content),
      ]);
    }
    // Schmal (Handy, kleines Tablet): Übersicht mit Gruppen und Suche, Seiten mit Zurück-Knopf
    if (home) return _mobileHome(l);
    final group = settingsTree.firstWhere((g) => g.items.any((i) => i.key == active));
    final gc = _groupColors[group.key] ?? l.accent;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Glass(
        radius: 18,
        padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
        child: Row(children: [
          Tooltip(
            message: 'Zurück zur Übersicht',
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => setState(() => home = true),
                child: SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_back_rounded, color: l.text)),
              ),
            ),
          ),
          const SizedBox(width: 4),
          _IconTile(leaf.icon, gc, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(group.label, style: TextStyle(fontSize: 11.5, color: l.textDim, fontWeight: FontWeight.w600)),
              Text(leaf.label, softWrap: true, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: l.text, height: 1.2)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 10),
      Expanded(child: content),
    ]);
  }

  /// Übersicht am Handy: Suche, je Gruppe eine Karte mit großen, tippbaren Zeilen (Symbol, Name, Kurzbeschreibung).
  Widget _mobileHome(N8Look l) {
    final q = query.trim().toLowerCase();
    String note(String k) => switch (k) {
          'update' => app.updateAvailable ? 'Neue Version ${app.latest?.version ?? ''} verfügbar' : 'Version ${app.version} · ${settingsNotes[k]}',
          'perm' => app.permBanner.isEmpty ? 'Alles in Ordnung' : '${app.permBanner.length} ${app.permBanner.length == 1 ? 'Punkt' : 'Punkte'} offen – antippen',
          'account' => s.account.callsign.isEmpty ? 'Noch nicht eingerichtet' : '${s.account.callsign}${s.account.opName.isEmpty ? '' : ' · ${s.account.opName}'}',
          'server' => '${s.server.host}:${s.server.port}',
          _ => settingsNotes[k] ?? '',
        };
    Widget row(TreeGroup g, TreeLeaf i, {bool last = false}) {
      final gc = _groupColors[g.key] ?? l.accent;
      final badge = i.key == 'update' && app.updateAvailable ? 'neu' : (i.key == 'perm' && app.permBanner.isNotEmpty ? '!' : null);
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => setState(() {
            active = i.key;
            home = false;
          }),
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: l.glassBorder.withValues(alpha: .6)))),
            child: Row(children: [
              _IconTile(i.icon, gc),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(i.label, softWrap: true, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: l.text, height: 1.2)),
                  const SizedBox(height: 2),
                  Text(note(i.key), softWrap: true, style: TextStyle(fontSize: 12, color: l.textDim, height: 1.3)),
                ]),
              ),
              if (badge != null) ...[
                const SizedBox(width: 8),
                N8Chip(badge, small: true, tone: badge == '!' ? N8Tone.warn : N8Tone.info),
              ],
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: l.textDim),
            ]),
          ),
        ),
      );
    }

    final groups = <Widget>[];
    for (final g in settingsTree) {
      final items = g.items.where((i) => q.isEmpty || '${i.label} ${g.label} ${settingsNotes[i.key] ?? ''}'.toLowerCase().contains(q)).toList();
      if (items.isEmpty) continue;
      groups.add(Padding(
        padding: const EdgeInsets.fromLTRB(6, 14, 6, 6),
        child: Row(children: [
          Icon(g.icon, size: 15, color: _groupColors[g.key] ?? l.accent),
          const SizedBox(width: 6),
          Text(g.label.toUpperCase(), style: TextStyle(fontSize: 11, letterSpacing: 1.1, fontWeight: FontWeight.w800, color: l.textDim)),
        ]),
      ));
      groups.add(Glass(
        radius: 16,
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Column(children: [for (var n = 0; n < items.length; n++) row(g, items[n], last: n == items.length - 1)]),
        ),
      ));
    }
    return ListView(padding: const EdgeInsets.only(bottom: 16), children: [
      // Suche
      Container(
        decoration: BoxDecoration(color: l.inputBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: l.glassBorder)),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(children: [
          Icon(Icons.search_rounded, color: l.textDim, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              onChanged: (v) => setState(() => query = v),
              style: TextStyle(color: l.text, fontSize: 15),
              decoration: InputDecoration(
                hintText: 'Einstellung suchen …',
                hintStyle: TextStyle(color: l.textDim),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        ]),
      ),
      ...groups,
      if (groups.isEmpty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Nichts gefunden für „$query“.', textAlign: TextAlign.center, style: TextStyle(color: l.textDim)),
        ),
    ]);
  }

  Widget _grid(List<Widget> children, {double min = 320}) => LayoutBuilder(builder: (_, c) {
        final cols = (c.maxWidth / min).floor().clamp(1, 3);
        final w = (c.maxWidth - (cols - 1) * 16) / cols;
        return Wrap(spacing: 16, runSpacing: 14, children: [for (final ch in children) SizedBox(width: w, child: ch)]);
      });

  Widget _note(N8Look l, String text, {N8Tone tone = N8Tone.info}) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: toneColor(tone).withValues(alpha: .12),
          border: Border.all(color: toneColor(tone).withValues(alpha: .4)),
        ),
        child: Text(text, style: TextStyle(fontSize: 12.5, height: 1.45, color: l.text)),
      );

  Widget _section(BuildContext context, N8Look l) {
    switch (active) {
      case 'account':
        final a = s.account;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _note(l, 'Diese Angaben meldet der Client beim FRN-Server an. Rufzeichen, Name, E-Mail und Passwort müssen zum '
              'FRN-Konto passen; ohne Konto erst unter „Passwort anfordern“ registrieren.'),
          const SizedBox(height: 16),
          _grid([
            N8Field(label: 'Rufzeichen', icon: Icons.badge_outlined, value: a.callsign, hint: 'z. B. DO1ABC',
                formatters: [UpperCaseFormatter()], onChanged: (v) { a.callsign = v; _save(); }),
            N8Field(label: 'Name', icon: Icons.person_outline, value: a.opName, hint: 'Vorname', onChanged: (v) { a.opName = v; _save(); }),
            N8Field(label: 'E-Mail (FRN-Konto)', icon: Icons.alternate_email, value: a.email, keyboard: TextInputType.emailAddress,
                onChanged: (v) { a.email = v; _save(); }),
            N8Field(label: 'FRN-Passwort', icon: Icons.key_outlined, value: a.password, password: true,
                help: 'Wird im Schlüsselbund des Systems gespeichert (Linux: in den Benutzereinstellungen).', onChanged: (v) { a.password = v; _save(); }),
            N8Field(label: 'Ort - Ortsteil', icon: Icons.location_on_outlined, value: a.city, hint: 'Minden - JO42',
                onChanged: (v) { a.city = v; _save(); }),
            N8Field(label: 'Land', icon: Icons.flag_outlined, value: a.country, hint: 'Germany', onChanged: (v) { a.country = v; _save(); }),
            N8Field(label: 'Band / Kanal', icon: Icons.settings_input_antenna, value: a.band,
                help: '„PC Only“ für den Client am Rechner/Handy.', onChanged: (v) { a.band = v; _save(); }),
            N8Field(label: 'Beschreibung', icon: Icons.notes, value: a.description, onChanged: (v) { a.description = v; _save(); }),
          ]),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: [
            N8Button(app.frn.online ? 'Neu verbinden' : 'Verbinden', icon: Icons.power_settings_new, kind: N8BtnKind.primary,
                onPressed: a.complete ? () => app.connect() : null),
            N8Button('Passwort anfordern', icon: Icons.mark_email_read_outlined, onPressed: () => setState(() => active = 'password')),
          ]),
        ]);
      case 'password':
        return _PasswordRequest(app);
      case 'server':
        return _ServerSettings(app);
      case 'sysman':
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _note(l, 'Über den System Manager wird ein neues FRN-Konto registriert („Passwort anfordern“). '
              'Nur ändern, wenn euer Netz einen eigenen System Manager betreibt.'),
          const SizedBox(height: 14),
          _grid([
            N8Field(label: 'System Manager (Domain)', icon: Icons.language, value: s.sysmanHost, onChanged: (v) { s.sysmanHost = v.trim(); _save(); }),
            N8Field(label: 'Port', icon: Icons.numbers, value: '${s.sysmanPort}', keyboard: TextInputType.number,
                formatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (v) { s.sysmanPort = int.tryParse(v) ?? 10025; _save(); }),
          ]),
        ]);
      case 'output':
        return _AudioOut(app);
      case 'input':
        return _AudioIn(app);
      case 'pttmode':
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Verhalten der Sendetaste (Bildschirm und Tastatur)', style: TextStyle(color: l.textDim, fontSize: 12.5)),
          const SizedBox(height: 10),
          N8Seg<PttMode>(
            items: const [(PttMode.hold, 'Halten zum Senden'), (PttMode.toggle, 'Umschalten (an/aus)')],
            value: s.pttMode,
            onChanged: (v) => setState(() { s.pttMode = v; _save(); }),
          ),
          const SizedBox(height: 18),
          N8Slider(
            label: 'Sendezeitbegrenzung',
            valueText: s.txTimeoutSec == 0 ? 'aus' : '${s.txTimeoutSec} s',
            value: s.txTimeoutSec.toDouble(),
            min: 0,
            max: 600,
            divisions: 20,
            help: 'Beendet einen Durchgang automatisch – schützt vor „hängender“ Taste.',
            onChanged: (v) => setState(() => s.txTimeoutSec = v.round()),
            onChangeEnd: (_) => _save(),
          ),
        ]);
      case 'keys':
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          N8Switch(label: 'Tastatur-PTT', help: 'Taste halten bzw. drücken zum Senden – nicht beim Tippen im Chat.',
              value: s.keyboardPtt, onChanged: (v) => setState(() { s.keyboardPtt = v; _save(); })),
          const SizedBox(height: 12),
          Row(children: [
            Text('Taste:', style: TextStyle(color: l.textDim)),
            const SizedBox(width: 10),
            N8Chip(app.learningKey ? 'Taste drücken …' : s.keyLabel, tone: app.learningKey ? N8Tone.warn : N8Tone.info, icon: Icons.keyboard),
            const SizedBox(width: 10),
            N8Button('Anlernen', icon: Icons.fiber_manual_record, onPressed: app.learningKey ? null : app.startKeyLearn),
          ]),
          const SizedBox(height: 16),
          _note(l,
              'Bluetooth-Tasten, Headsets und Fernauslöser, die sich als Tastatur oder Medientaste melden (z. B. Lautstärke, '
              'Play/Pause, Headset-Taste), werden genauso angelernt: „Anlernen“ wählen und die Taste am Gerät drücken. '
              'Unter Android und iOS kommen Tastendrücke nur an, solange der N8 Client im Vordergrund ist.'),
          if (Platform.isAndroid || app.demo) ...[
            const SizedBox(height: 20),
            Text('POC-FUNKGERÄTE (ANDROID)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim)),
            const SizedBox(height: 8),
            _note(l,
                'PoC-Geräte (z. B. Inrico, Sonim, Runbo, Hytera, Caltta, Zello-kompatible) melden die seitliche PTT-Taste oft als '
                'Systemnachricht statt als Tastendruck. Der N8 Client hört auf die bekannten Nachrichten – auch im Hintergrund. '
                'Meldet dein Gerät andere Namen, trage sie hier ein (mehrere durch Komma trennen).'),
            const SizedBox(height: 12),
            LayoutBuilder(builder: (_, c) {
              final w = c.maxWidth >= 640 ? (c.maxWidth - 16) / 2 : c.maxWidth;
              return Wrap(spacing: 16, runSpacing: 12, children: [
                SizedBox(width: w, child: N8Field(label: 'Zusätzliche Nachricht „gedrückt“', hint: 'z. B. com.hersteller.ptt.down', mono: true,
                    value: s.pocDown, onChanged: (v) { s.pocDown = v; _save(); })),
                SizedBox(width: w, child: N8Field(label: 'Zusätzliche Nachricht „losgelassen“', hint: 'z. B. com.hersteller.ptt.up', mono: true,
                    value: s.pocUp, onChanged: (v) { s.pocUp = v; _save(); })),
              ]);
            }),
            const SizedBox(height: 10),
            Row(children: [
              N8Button('Übernehmen', icon: Icons.check, onPressed: app.applyPocActions),
              const SizedBox(width: 12),
              Expanded(
                child: Text(app.lastPocAction.isEmpty ? 'Noch keine PoC-Taste empfangen.' : 'Zuletzt empfangen: ${app.lastPocAction}',
                    overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: l.textDim, fontFamily: n8Mono)),
              ),
            ]),
          ],
        ]);
      case 'ble':
        return _BleSettings(app);
      case 'radio':
        return _RadioSkinSettings(app);
      case 'layout':
        return _LayoutSettings(app);
      case 'theme':
        return _ThemeSettings(app);
      case 'display':
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          N8Slider(
            label: 'Größe der Oberfläche',
            valueText: '${(s.uiScale * 100).round()} %',
            value: s.uiScale,
            min: .8,
            max: 1.4,
            divisions: 12,
            onChanged: (v) => setState(() => s.uiScale = v),
            onChangeEnd: (_) => _save(),
          ),
          const SizedBox(height: 8),
          N8Switch(label: 'Effekte reduzieren', help: 'Glas-Unschärfe aus – schneller auf schwachen Geräten und PoC-Funkgeräten (bei sehr kleinen Displays automatisch).',
              value: s.reduceEffects, onChanged: (v) => setState(() { s.reduceEffects = v; _save(); })),
          N8Switch(label: 'Bildschirm anlassen, solange verbunden', help: 'Nur Android/iOS. Aus (Standard): der Bildschirm darf ausgehen – der Client bleibt im Hintergrund aktiv.',
              value: s.keepScreenOn, onChanged: (v) => setState(() { s.keepScreenOn = v; _save(); })),
          N8Switch(label: 'Hinweis bei neuen Chat-Nachrichten', value: s.chatNotify,
              onChanged: (v) => setState(() { s.chatNotify = v; _save(); })),
        ]);
      case 'update':
        return _UpdateSettings(app);
      case 'cache':
        return _CacheSettings(app);
      case 'perm':
        return _PermSettings(app);
      case 'background':
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _note(l, 'Der N8 Client bleibt verbunden, gibt Durchgänge wieder und reagiert auf die Bluetooth-PTT-Taste, auch wenn '
              'er nicht im Vordergrund ist – auch wenn Bildschirm oder Monitor ausgeschaltet sind.\n\n'
              '• Android: Vordergrunddienst mit Benachrichtigung „N8 Client verbunden“ (antippen öffnet die App). Für einen '
              'stabilen Betrieb die Akku-Optimierung für den N8 Client abschalten – das fragt der Client beim Einschalten nach.\n'
              '• iOS: Hintergrund-Audio – die App bleibt aktiv, solange sie verbunden ist und die Audioausgabe läuft. '
              'Wird sie in der App-Übersicht weggewischt, endet die Verbindung.\n'
              '• Windows, macOS, Linux: läuft weiter, wenn das Fenster minimiert oder verdeckt ist. Die Tastatur-PTT wirkt nur, '
              'solange das Fenster den Fokus hat; im Hintergrund die Bluetooth-Taste verwenden.'),
          const SizedBox(height: 14),
          N8Switch(
            label: 'Im Hintergrund verbunden bleiben',
            help: app.background.running ? 'Hintergrunddienst läuft' : (app.frn.online ? 'Hintergrunddienst nicht aktiv' : 'startet beim Verbinden'),
            value: s.backgroundMode,
            onChanged: (v) async {
              await app.setBackgroundMode(v);
              if (mounted) setState(() {});
            },
          ),
          N8Switch(
            label: 'Ruhezustand verhindern, solange verbunden',
            help: 'Bildschirm bzw. Monitor darf ausgehen, der Rechner schläft aber nicht ein (Windows, macOS, Linux). '
                '${app.sleepGuard.detail.isNotEmpty ? 'Aktiv: ${app.sleepGuard.detail}' : ''}',
            value: s.preventSleep,
            onChanged: (v) => setState(() { s.preventSleep = v; _save(); }),
          ),
          const SizedBox(height: 10),
          Row(children: [
            N8Button('Akku-Optimierung abschalten', icon: Icons.battery_saver_outlined, onPressed: () async {
              await app.background.requestBatteryExemption();
              await app.checkPermissions();
            }),
          ]),
        ]);
      case 'log':
        return _LogView(app);
      default:
        return _About(app);
    }
  }
}

class UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue o, TextEditingValue n) => n.copyWith(text: n.text.toUpperCase());
}

// ------------------------------------------------------------------ Passwort anfordern
class _PasswordRequest extends StatefulWidget {
  final AppController app;
  const _PasswordRequest(this.app);
  @override
  State<_PasswordRequest> createState() => _PasswordRequestState();
}

class _PasswordRequestState extends State<_PasswordRequest> {
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final a = widget.app.settings.account;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: N8Colors.blue.withValues(alpha: .12), borderRadius: BorderRadius.circular(14), border: Border.all(color: N8Colors.blue.withValues(alpha: .4))),
        child: Text(
          'Noch kein FRN-Konto? Der System Manager von FreeRadioNetwork schickt das Passwort per E-Mail. Benötigt werden '
          'Rufzeichen, Name, E-Mail, Ort in der Form „Ort - Ortsteil“, Land und Band („PC Only“). Die Angaben kommen aus '
          '„FRN-Konto“ und können hier direkt angepasst werden.',
          style: TextStyle(fontSize: 12.5, height: 1.45, color: l.text),
        ),
      ),
      const SizedBox(height: 14),
      LayoutBuilder(builder: (_, c) {
        final w = c.maxWidth >= 680 ? (c.maxWidth - 16) / 2 : c.maxWidth;
        Widget f(Widget x) => SizedBox(width: w, child: x);
        void save() => unawaited(widget.app.saveSettings());
        return Wrap(spacing: 16, runSpacing: 14, children: [
          f(N8Field(label: 'Rufzeichen', icon: Icons.badge_outlined, value: a.callsign, formatters: [UpperCaseFormatter()], onChanged: (v) { a.callsign = v; save(); })),
          f(N8Field(label: 'Name', icon: Icons.person_outline, value: a.opName, onChanged: (v) { a.opName = v; save(); })),
          f(N8Field(label: 'E-Mail', icon: Icons.alternate_email, value: a.email, onChanged: (v) { a.email = v; save(); })),
          f(N8Field(label: 'Ort - Ortsteil', icon: Icons.location_on_outlined, value: a.city, hint: 'Minden - JO42', onChanged: (v) { a.city = v; save(); })),
          f(N8Field(label: 'Land', icon: Icons.flag_outlined, value: a.country, onChanged: (v) { a.country = v; save(); })),
          f(N8Field(label: 'Band / Kanal', icon: Icons.settings_input_antenna, value: a.band, onChanged: (v) { a.band = v; save(); })),
        ]);
      }),
      const SizedBox(height: 16),
      Row(children: [
        N8Button(busy ? 'Sende Anfrage …' : 'Passwort per E-Mail anfordern', icon: Icons.send_outlined, kind: N8BtnKind.primary,
            onPressed: busy
                ? null
                : () async {
                    setState(() => busy = true);
                    final r = await widget.app.requestFrnPassword();
                    if (!mounted) return;
                    setState(() => busy = false);
                    widget.app.log.add(r.ok ? 'info' : 'warn', 'Passwort anfordern: ${r.title}');
                    await showN8Dialog<void>(this.context, title: r.title, subtitle: r.message, body: (_) => Icon(
                        r.ok ? Icons.mark_email_read_outlined : Icons.error_outline, size: 40, color: r.ok ? N8Colors.green : N8Colors.orange));
                  }),
      ]),
    ]);
  }
}

// ------------------------------------------------------------------ Netz, Ports & Domains
class _ServerSettings extends StatefulWidget {
  final AppController app;
  const _ServerSettings(this.app);
  @override
  State<_ServerSettings> createState() => _ServerSettingsState();
}

class _ServerSettingsState extends State<_ServerSettings> {
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final s = widget.app.settings;
    final sv = s.server;
    void save() => unawaited(widget.app.saveSettings());
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: N8Select<int>(
            label: 'Server-Profil',
            value: s.serverIndex,
            items: [for (var i = 0; i < s.servers.length; i++) (i, s.servers[i].label)],
            onChanged: (v) => setState(() { s.serverIndex = v ?? 0; save(); }),
          ),
        ),
        const SizedBox(width: 10),
        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: N8Button('Neu', icon: Icons.add, onPressed: () => setState(() {
            s.servers.add(ServerProfile(name: 'Neuer Server', host: '', backupHost: ''));
            s.serverIndex = s.servers.length - 1;
            save();
          })),
        ),
        const SizedBox(width: 6),
        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: N8Button('Löschen', icon: Icons.delete_outline, kind: N8BtnKind.danger,
              onPressed: s.servers.length < 2
                  ? null
                  : () => setState(() {
                        s.servers.removeAt(s.serverIndex);
                        s.serverIndex = 0;
                        save();
                      })),
        ),
      ]),
      const SizedBox(height: 16),
      LayoutBuilder(builder: (_, c) {
        final cols = c.maxWidth >= 680 ? 2 : 1;
        final w = (c.maxWidth - (cols - 1) * 16) / cols;
        Widget f(Widget x) => SizedBox(width: w, child: x);
        return Wrap(spacing: 16, runSpacing: 14, children: [
          f(N8Field(key: ValueKey('n${s.serverIndex}'), label: 'Name', icon: Icons.label_outline, value: sv.name, onChanged: (v) { sv.name = v; save(); })),
          f(N8Field(key: ValueKey('r${s.serverIndex}'), label: 'Standard-Raum', icon: Icons.meeting_room_outlined, value: sv.room, hint: 'z. B. Test',
              help: 'Nach dem Verbinden lassen sich alle Räume links auswählen.', onChanged: (v) { sv.room = v; save(); })),
          f(N8Field(key: ValueKey('h${s.serverIndex}'), label: 'Server (Domain oder IP)', icon: Icons.language, value: sv.host, onChanged: (v) { sv.host = v.trim(); save(); })),
          f(N8Field(key: ValueKey('p${s.serverIndex}'), label: 'Port', icon: Icons.numbers, value: '${sv.port}', keyboard: TextInputType.number,
              formatters: [FilteringTextInputFormatter.digitsOnly], onChanged: (v) { sv.port = int.tryParse(v) ?? 10024; save(); })),
          f(N8Field(key: ValueKey('bh${s.serverIndex}'), label: 'Backup-Server (Domain oder IP)', icon: Icons.dns_outlined, value: sv.backupHost,
              help: 'Wird genutzt, wenn der Hauptserver nicht erreichbar ist. Meldet der Server selbst einen Backup-Server, hat dieser Vorrang.',
              onChanged: (v) { sv.backupHost = v.trim(); save(); })),
          f(N8Field(key: ValueKey('bp${s.serverIndex}'), label: 'Backup-Port', icon: Icons.numbers, value: '${sv.backupPort}', keyboard: TextInputType.number,
              formatters: [FilteringTextInputFormatter.digitsOnly], onChanged: (v) { sv.backupPort = int.tryParse(v) ?? 10024; save(); })),
        ]);
      }),
      const SizedBox(height: 14),
      N8Switch(label: 'Beim Start automatisch verbinden', value: s.autoConnect, onChanged: (v) => setState(() { s.autoConnect = v; save(); })),
      N8Switch(label: 'Auf Backup-Server ausweichen', value: s.useBackup, onChanged: (v) => setState(() { s.useBackup = v; save(); })),
      N8Switch(
        label: 'Stationszahl je Raum vom Server-Dashboard holen',
        help: 'Für Server mit ADN-FRN-Dashboard (https://<server>/api/live) – zeigt, wo gerade etwas los ist.',
        value: s.roomCountsFromDashboard,
        onChanged: (v) => setState(() { s.roomCountsFromDashboard = v; save(); }),
      ),
      const SizedBox(height: 10),
      Text('Verbunden mit: ${widget.app.frn.online ? '${widget.app.frn.connectedHost}:${widget.app.frn.connectedPort}' : '–'}',
          style: TextStyle(fontSize: 12.5, color: l.textDim)),
    ]);
  }
}

// ------------------------------------------------------------------ Audio
class _AudioOut extends StatefulWidget {
  final AppController app;
  const _AudioOut(this.app);
  @override
  State<_AudioOut> createState() => _AudioOutState();
}

class _AudioOutState extends State<_AudioOut> {
  List<AudioDevice> devs = [];
  @override
  void initState() {
    super.initState();
    devs = widget.app.audio.outputDevices();
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final s = widget.app.settings;
    final a = widget.app.audio;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      N8Select<int>(
        label: 'Ausgabegerät',
        value: btDropdownValue(widget.app, output: true, fallback: s.outputDevice),
        items: [
          (-1, 'Standard des Systems'),
          ...btDevItems(widget.app, output: true),
          for (final d in devs) (d.id, devLabel(d)),
        ],
        onChanged: (v) => selectAudio(widget.app, v, devs, output: true),
        help: a.outputReady ? null : 'Ausgabe nicht bereit: ${a.outputError}',
      ),
      const SizedBox(height: 16),
      N8Slider(
        label: 'Lautstärke Empfang',
        valueText: '${(s.rxVolume * 100).round()} %',
        value: s.rxVolume,
        min: 0,
        max: 2,
        divisions: 40,
        onChanged: (v) => setState(() {
          s.rxVolume = v;
          a.volume = v;
        }),
        onChangeEnd: (_) => unawaited(widget.app.saveSettings()),
      ),
      const SizedBox(height: 6),
      Row(children: [
        SizedBox(width: 90, child: Text('Pegel Empfang', style: TextStyle(fontSize: 12, color: l.textDim))),
        Expanded(child: LevelMeter(read: a.rx.current, showDb: true)),
      ]),
      const SizedBox(height: 12),
      N8Switch(label: 'Freigabeton', help: 'Kurzer Ton, sobald der Server die Sendefreigabe erteilt.', value: s.grantBeep,
          onChanged: (v) => setState(() { s.grantBeep = v; unawaited(widget.app.saveSettings()); })),
      N8Switch(label: 'Roger-Piep (nur lokal)', help: 'Ton beim Loslassen der Sendetaste.', value: s.rogerBeep,
          onChanged: (v) => setState(() { s.rogerBeep = v; unawaited(widget.app.saveSettings()); })),
      const SizedBox(height: 14),
      _BtAudioBlock(widget.app),
      const SizedBox(height: 12),
      Row(children: [
        N8Button('Testton', icon: Icons.music_note_outlined, onPressed: () => a.beep(freq: 880, ms: 400, level: .3)),
        const SizedBox(width: 8),
        N8Button('Geräte neu einlesen', icon: Icons.refresh, onPressed: () => setState(() => devs = a.outputDevices())),
      ]),
    ]);
  }
}

class _AudioIn extends StatefulWidget {
  final AppController app;
  const _AudioIn(this.app);
  @override
  State<_AudioIn> createState() => _AudioInState();
}

class _AudioInState extends State<_AudioIn> {
  List<AudioDevice> devs = [];
  @override
  void initState() {
    super.initState();
    devs = widget.app.audio.inputDevices();
  }

  @override
  void dispose() {
    widget.app.micTest(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final s = widget.app.settings;
    final a = widget.app.audio;
    void save() => unawaited(widget.app.saveSettings());
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      N8Select<int>(
        label: 'Mikrofon',
        value: btDropdownValue(widget.app, output: false, fallback: s.inputDevice),
        items: [
          (-1, 'Standard des Systems'),
          ...btDevItems(widget.app, output: false),
          for (final d in devs) (d.id, devLabel(d)),
        ],
        onChanged: (v) => selectAudio(widget.app, v, devs, output: false),
        help: a.inputReady ? 'Aufnahme mit 8 kHz mono – passend zum GSM-Codec von FRN.' : 'Mikrofon nicht bereit: ${a.inputError}',
      ),
      const SizedBox(height: 16),
      N8Slider(
        label: 'Mikrofon-Verstärkung',
        valueText: '${s.txGainDb >= 0 ? '+' : ''}${s.txGainDb.toStringAsFixed(0)} dB',
        value: s.txGainDb,
        min: -20,
        max: 20,
        divisions: 40,
        onChanged: (v) => setState(() {
          s.txGainDb = v;
          a.txGainDb = v;
        }),
        onChangeEnd: (_) => save(),
      ),
      N8Switch(label: 'Automatische Pegelregelung (AGC)', help: 'Hält die Lautstärke gleichmäßig um −18 dBFS.', value: s.agc,
          onChanged: (v) => setState(() { s.agc = v; save(); })),
      N8Switch(label: 'Rauschsperre', help: 'Sehr leise Signale (Lüfter, Rauschen) werden stummgeschaltet.', value: s.noiseGate,
          onChanged: (v) => setState(() { s.noiseGate = v; save(); })),
      if (s.noiseGate)
        N8Slider(
          label: 'Schwelle Rauschsperre',
          valueText: '${s.noiseGateDb.round()} dBFS',
          value: s.noiseGateDb,
          min: -70,
          max: -25,
          divisions: 45,
          onChanged: (v) => setState(() => s.noiseGateDb = v),
          onChangeEnd: (_) => save(),
        ),
      const SizedBox(height: 14),
      Glass(
        blur: false,
        padding: const EdgeInsets.all(14),
        radius: 16,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Text('Mikrofon-Test', style: TextStyle(fontWeight: FontWeight.w700, color: l.text)),
            const Spacer(),
            N8Button(widget.app.micTestRunning ? 'Test beenden' : 'Test starten',
                small: true,
                icon: widget.app.micTestRunning ? Icons.stop : Icons.play_arrow,
                kind: widget.app.micTestRunning ? N8BtnKind.danger : N8BtnKind.normal,
                onPressed: () => setState(() => widget.app.micTest(!widget.app.micTestRunning))),
          ]),
          const SizedBox(height: 10),
          LevelMeter(read: a.mic.current, height: 14, segments: 40, showDb: true),
          const SizedBox(height: 6),
          Text('Gut: Sprache zwischen −24 und −12 dBFS, nicht dauerhaft im roten Bereich.', style: TextStyle(fontSize: 11.5, color: l.textDim)),
        ]),
      ),
      const SizedBox(height: 10),
      Row(children: [N8Button('Geräte neu einlesen', icon: Icons.refresh, onPressed: () => setState(() => devs = a.inputDevices()))]),
    ]);
  }
}

// ------------------------------------------------------------------ Bluetooth-PTT
class _BleSettings extends StatefulWidget {
  final AppController app;
  const _BleSettings(this.app);
  @override
  State<_BleSettings> createState() => _BleSettingsState();
}

class _BleSettingsState extends State<_BleSettings> {
  List<BleFound> found = [];
  bool scanning = false;
  String learnStatus = '';
  String learning = '';

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final app = widget.app;
    final s = app.settings;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: N8Colors.blue.withValues(alpha: .12), borderRadius: BorderRadius.circular(14), border: Border.all(color: N8Colors.blue.withValues(alpha: .4))),
        child: Text(
          'Für BLE-PTT-Tasten (z. B. Zello-kompatible Tasten, Lenkrad-PTT, TIDRADIO „TID-PTT…“, Handmikrofone mit BLE). Gerät '
          'suchen, „Anlernen“ wählen und die Taste einmal drücken und wieder loslassen. Im System schon gekoppelte Tasten stehen '
          'oben mit „gekoppelt“. Klassische Lautsprechermikrofone, die die PTT über eine serielle Verbindung melden (SPP), '
          'stehen weiter unten; Tasten, die sich als Tastatur oder Medientaste melden, unter „Tastatur & Medientasten“. '
          'Der Ton eines Bluetooth-Mikrofons läuft immer über das Freisprechprofil: Audio → Wiedergabe → Bluetooth-Modus '
          '„Headset: Ton + Mikrofon“.',
          style: TextStyle(fontSize: 12.5, height: 1.45, color: l.text),
        ),
      ),
      const SizedBox(height: 14),
      N8Switch(
        label: 'Bluetooth-Taste verwenden',
        help: s.bleDeviceId.isEmpty ? 'Noch keine Taste angelernt.' : '${s.bleDeviceName} · Status: ${app.ble.status}',
        value: s.blePtt,
        onChanged: s.bleDeviceId.isEmpty ? null : (v) => app.setBleEnabled(v),
      ),
      const SizedBox(height: 8),
      Text('Verhalten der Bluetooth-Taste', style: TextStyle(fontSize: 12, color: l.textDim)),
      const SizedBox(height: 6),
      N8Seg<PttMode>(
        items: const [(PttMode.hold, 'Halten zum Senden'), (PttMode.toggle, 'Umschalten (an/aus)')],
        value: s.blePttMode,
        onChanged: (v) => setState(() { s.blePttMode = v; unawaited(app.saveSettings()); }),
      ),
      const SizedBox(height: 10),
      N8Switch(
        label: 'PTT-Taste auf dem Bildschirm ausblenden, solange die Bluetooth-Taste verbunden ist',
        help: 'Handy und Tablet zeigen stattdessen Leistungswerte und Grafen (Antwortzeit, Jitter, Verlust, Qualität). '
            'Trennt sich die Taste, erscheint die PTT-Taste sofort wieder.',
        value: s.hidePttWithBle,
        onChanged: (v) => setState(() {
          s.hidePttWithBle = v;
          unawaited(app.saveSettings());
          app.notify();
        }),
      ),
      if (s.bleDeviceId.isNotEmpty || app.demo) ...[
        const SizedBox(height: 14),
        Glass(blur: false, radius: 16, padding: const EdgeInsets.all(12), child: DevicesCard(app)),
        if (app.ble.connected)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              N8Button('Akku lesen', small: true, icon: Icons.battery_std_outlined, onPressed: () => app.ble.readBattery()),
              if (app.ble.model.isNotEmpty) N8Chip('Modell ${app.ble.model}', small: true),
              if (app.ble.connectedSince != null) N8Chip('verbunden seit ${hhmm(app.ble.connectedSince!)}', small: true),
            ]),
          ),
      ],
      if (s.bleDeviceId.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text('Angelernt: Dienst ${s.bleService} · Merkmal ${s.bleCharacteristic} · gedrückt ${s.blePressedHex} · los ${s.bleReleasedHex}',
            style: TextStyle(fontFamily: n8Mono, fontSize: 11, color: l.textDim)),
      ],
      if (s.bleDeviceId.isNotEmpty || app.demo) ...[
        const SizedBox(height: 16),
        _BleLedBlock(app),
      ],
      if (Platform.isAndroid || app.demo) ...[
        const SizedBox(height: 16),
        _SppBlock(app),
      ],
      const SizedBox(height: 16),
      Row(children: [
        N8Button(scanning ? 'Suche läuft …' : 'Geräte suchen', icon: Icons.bluetooth_searching, kind: N8BtnKind.primary,
            onPressed: scanning
                ? null
                : () async {
                    setState(() {
                      scanning = true;
                      found = [];
                    });
                    final r = await app.ble.scan(onUpdate: (f) {
                      if (mounted) setState(() => found = f);
                    });
                    if (mounted) {
                      setState(() {
                        scanning = false;
                        found = r;
                      });
                    }
                  }),
        const SizedBox(width: 10),
        if (learnStatus.isNotEmpty) Expanded(child: Text(learnStatus, style: TextStyle(color: N8Colors.amber, fontWeight: FontWeight.w600))),
      ]),
      const SizedBox(height: 10),
      for (final d in found.take(30))
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            Icon(d.paired ? Icons.bluetooth_connected : Icons.bluetooth, size: 18, color: d.paired ? l.accent : l.textDim),
            const SizedBox(width: 8),
            Expanded(child: Text(d.name, overflow: TextOverflow.ellipsis, style: TextStyle(color: l.text, fontWeight: FontWeight.w600))),
            if (d.paired) const Padding(padding: EdgeInsets.only(right: 8), child: N8Chip('gekoppelt', small: true, tone: N8Tone.info)),
            Text('${d.rssi} dBm', style: TextStyle(fontFamily: n8Mono, fontSize: 11.5, color: l.textDim)),
            const SizedBox(width: 10),
            N8Button(learning == d.id ? 'lerne …' : 'Anlernen', small: true, icon: Icons.fiber_manual_record,
                onPressed: learning.isNotEmpty
                    ? null
                    : () async {
                        setState(() => learning = d.id);
                        final r = await app.ble.learn(d.id, progress: (p) {
                          if (mounted) setState(() => learnStatus = p);
                        });
                        if (r != null) {
                          await app.applyBleLearn(d.id, d.name, r);
                          learnStatus = 'Angelernt: ${d.name}';
                        }
                        if (mounted) setState(() => learning = '');
                      }),
          ]),
        ),
    ]);
  }
}

// ------------------------------------------------------------------ Darstellung
/// Auswahl des Funkgerät-Designs: oben die Live-Vorschau mit dem gewählten Design, darunter alle Designs als
/// Vorschaubilder (Screenshots aus assets/skins, erzeugt mit tool/skin-thumbs.sh).
class _RadioSkinSettings extends StatelessWidget {
  final AppController app;
  const _RadioSkinSettings(this.app);
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final cur = app.settings.radioSkin;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('VORSCHAU', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim)),
      const SizedBox(height: 8),
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: IgnorePointer(child: RadioPanel(app, statsInline: false)),
        ),
      ),
      const SizedBox(height: 20),
      Text('ANZEIGE „PEGEL LIVE“', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim)),
      const SizedBox(height: 4),
      Text('Wie der Ton im Funkdisplay dargestellt wird – passt sich dem gewählten Design an.', style: TextStyle(fontSize: 12.5, color: l.textDim)),
      const SizedBox(height: 10),
      _VizChooser(app),
      const SizedBox(height: 20),
      Text('DESIGN WÄHLEN', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim)),
      const SizedBox(height: 4),
      Text('Gehäuse, Display und Schrift des Funkgeräts – die Signalfarben bleiben: Empfang blau, Senden magenta.',
          style: TextStyle(fontSize: 12.5, color: l.textDim)),
      const SizedBox(height: 10),
      LayoutBuilder(builder: (_, c) {
        final cols = c.maxWidth >= 900 ? 3 : (c.maxWidth >= 560 ? 2 : 1);
        final w = (c.maxWidth - (cols - 1) * 12) / cols;
        return Wrap(spacing: 12, runSpacing: 12, children: [
          for (final k in radioSkins)
            SizedBox(
              width: w,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => unawaited(app.setRadioSkin(k.id)),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: cur == k.id ? l.accentSoft : (l.light ? Colors.black.withValues(alpha: .03) : Colors.white.withValues(alpha: .04)),
                      border: Border.all(color: cur == k.id ? l.accent : l.glassBorder, width: cur == k.id ? 2 : 1),
                      boxShadow: cur == k.id ? [BoxShadow(color: l.accent.withValues(alpha: .30), blurRadius: 18, offset: const Offset(0, 6))] : null,
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: AspectRatio(
                          aspectRatio: 700 / 290,
                          child: Image.asset('assets/skins/${k.id}.webp',
                              fit: BoxFit.cover,
                              filterQuality: FilterQuality.medium,
                              errorBuilder: (_, _, _) => DecoratedBox(
                                    decoration: BoxDecoration(gradient: LinearGradient(colors: [k.body.first, k.lcd.first])),
                                  )),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(child: Text(k.name, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: l.text))),
                        if (cur == k.id) Icon(Icons.check_circle, size: 18, color: l.accent),
                      ]),
                      const SizedBox(height: 2),
                      Text(k.note, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: l.textDim, height: 1.35)),
                    ]),
                  ),
                ),
              ),
            ),
        ]);
      }),
    ]);
  }
}

/// Auswahl der Anzeige „Pegel live“ mit Vorschaubildern (assets/viz, erzeugt mit tool/skin-thumbs.sh).
class _VizChooser extends StatelessWidget {
  final AppController app;
  const _VizChooser(this.app);
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final cur = app.settings.vizStyle;
    return LayoutBuilder(builder: (_, c) {
      final cols = c.maxWidth >= 900 ? 5 : (c.maxWidth >= 560 ? 3 : 2);
      final w = (c.maxWidth - (cols - 1) * 10) / cols;
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final v in vizStyles)
          SizedBox(
            width: w,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  app.settings.vizStyle = v.id;
                  unawaited(app.saveSettings());
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: cur == v.id ? l.accentSoft : (l.light ? Colors.black.withValues(alpha: .03) : Colors.white.withValues(alpha: .04)),
                    border: Border.all(color: cur == v.id ? l.accent : l.glassBorder, width: cur == v.id ? 2 : 1),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: AspectRatio(
                        aspectRatio: 4 / 3,
                        child: Image.asset('assets/viz/${v.id}.webp',
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(color: Colors.black26, child: Icon(v.icon, color: l.textDim))),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(children: [
                      Icon(v.icon, size: 15, color: cur == v.id ? l.accent : l.textDim),
                      const SizedBox(width: 6),
                      Expanded(child: Text(v.name, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: l.text))),
                    ]),
                    Text(v.note, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: l.textDim, height: 1.3)),
                  ]),
                ),
              ),
            ),
          ),
      ]);
    });
  }
}

class _ThemeSettings extends StatelessWidget {
  final AppController app;
  const _ThemeSettings(this.app);
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final s = app.settings;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('FARBPROFIL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final p in n8Presets)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              s.preset = p.key;
              unawaited(app.saveSettings());
            },
            child: Container(
              width: 128,
              height: 58,
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: LinearGradient(colors: [p.background, Color.lerp(p.background, p.glow1, .45)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
                border: Border.all(color: s.preset == p.key ? l.accent : Colors.grey.withValues(alpha: .35), width: s.preset == p.key ? 2 : 1),
                boxShadow: s.preset == p.key ? [BoxShadow(color: l.accent.withValues(alpha: .35), blurRadius: 18, offset: const Offset(0, 6))] : null,
              ),
              child: Stack(children: [
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [p.accent, p.accent2]),
                        border: Border.all(color: Colors.white.withValues(alpha: .5), width: 2)),
                  ),
                ),
                Align(alignment: Alignment.bottomLeft, child: Text(p.name, style: TextStyle(color: p.text, fontWeight: FontWeight.w600, fontSize: 12.5))),
              ]),
            ),
          ),
      ]),
      const SizedBox(height: 20),
      Text('SCHRIFT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final f in n8Fonts)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              s.font = f.key;
              unawaited(app.saveSettings());
            },
            child: Container(
              width: 230,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: l.light ? Colors.black.withValues(alpha: .04) : Colors.white.withValues(alpha: .06),
                border: Border.all(color: s.font == f.key ? l.accent : l.glassBorder, width: s.font == f.key ? 2 : 1),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(f.name, style: TextStyle(fontFamily: f.family.isEmpty ? null : f.family, fontSize: 15, fontWeight: FontWeight.w700, color: l.text)),
                Text('DO1ABC · Raum Nachtschicht', style: TextStyle(fontFamily: f.family.isEmpty ? null : f.family, fontSize: 13.5, color: l.accent, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(f.note, style: TextStyle(fontSize: 11, color: l.textDim)),
              ]),
            ),
          ),
      ]),
    ]);
  }
}

// ------------------------------------------------------------------ System
class _UpdateSettings extends StatelessWidget {
  final AppController app;
  const _UpdateSettings(this.app);
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final r = app.latest;
    final asset = r?.assetForPlatform();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 10, runSpacing: 10, children: [
        N8Chip('Installiert: ${app.version}${app.build.isNotEmpty ? ' (${app.build})' : ''}', tone: N8Tone.info, icon: Icons.inventory_2_outlined),
        N8Chip(app.updateStatus.isEmpty ? 'noch nicht geprüft' : app.updateStatus,
            tone: app.updateAvailable ? N8Tone.warn : N8Tone.ok, icon: app.updateAvailable ? Icons.new_releases_outlined : Icons.check_circle_outline),
      ]),
      const SizedBox(height: 14),
      N8Switch(label: 'Stündlich nach Updates suchen (zur vollen Stunde)', value: app.settings.updateCheck,
          onChanged: (v) {
            app.settings.updateCheck = v;
            unawaited(app.saveSettings());
          }),
      N8Switch(
          label: 'Updates automatisch laden und installieren',
          help: 'Lädt neue Versionen selbst und installiert sie in einem ruhigen Moment (niemand spricht, 2 Minuten Pause). '
              'Danach startet der Client neu und verbindet sich wieder. Android fragt einmal zur Bestätigung; iOS nur über den Link.',
          value: app.settings.autoUpdate,
          onChanged: (v) {
            app.settings.autoUpdate = v;
            unawaited(app.saveSettings());
          }),
      if (app.updateProgress != null) ...[
        const SizedBox(height: 10),
        UpdateCard(
          app.updateProgress!,
          center: false,
          compact: MediaQuery.sizeOf(context).width < 700,
          action: app.updateProgress!.phase == 'bereit' && app.updater.readyPath != null ? 'Jetzt installieren' : null,
          onAction: app.installUpdate,
        ),
      ],
      if (app.ownSigning != null && app.ownSigning!.ownDebug && app.keyMismatch == null) ...[
        const SizedBox(height: 10),
        _Hint(
          l,
          N8Colors.amber,
          Icons.key_outlined,
          'Diese Installation ist mit einem Test-Schlüssel (Android Debug) signiert. Jede so gebaute Version hat einen anderen '
          'Schlüssel – Android lässt Updates darüber nicht zu. Sobald die Versionen mit dem festen N8-Schlüssel erscheinen, '
          'die App einmal neu installieren; danach laufen Updates automatisch.',
        ),
      ],
      if (app.keyMismatch != null) ...[
        const SizedBox(height: 10),
        _Hint(
          l,
          N8Colors.orange,
          Icons.gpp_maybe_outlined,
          'Android installiert ein Update nur, wenn es mit demselben Schlüssel signiert ist wie die installierte App.\n'
          'Installiert: ${app.keyMismatch!.ownDebug ? 'Test-Schlüssel (Android Debug)' : app.keyMismatch!.ownSubject}\n'
          'Neue Version: ${app.keyMismatch!.apkDebug ? 'Test-Schlüssel (Android Debug)' : app.keyMismatch!.apkSubject}\n\n'
          'Einmalig neu installieren: ${app.keyMismatchSaved.isNotEmpty ? 'Die neue APK liegt unter ${app.keyMismatchSaved}. ' : ''}'
          '1. „App deinstallieren“ tippen. 2. Die APK aus „Downloads“ öffnen und installieren. '
          'Konto und Server bitte danach neu eintragen (Android löscht beim Deinstallieren die Einstellungen).',
        ),
      ],
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        N8Button('Jetzt prüfen', icon: Icons.refresh, onPressed: () => app.checkUpdate(manual: true)),
        if (app.keyMismatch != null && app.keyMismatchSaved.isEmpty)
          N8Button('APK unter Downloads sichern', icon: Icons.save_alt, onPressed: () async {
            app.keyMismatchSaved = await app.updater.saveApkToDownloads();
            app.notify();
          }),
        if (app.keyMismatch != null)
          N8Button('App deinstallieren', icon: Icons.delete_outline, kind: N8BtnKind.danger, onPressed: app.updater.uninstallSelf),
        if (app.keyMismatch != null)
          const SizedBox.shrink()
        else if (app.updateAvailable && app.updater.readyPath != null)
          N8Button('Jetzt installieren und neu starten', icon: Icons.system_update_alt, kind: N8BtnKind.primary, onPressed: app.installUpdate)
        else if (app.updateAvailable && SelfUpdater.supported && asset != null)
          N8Button(app.updater.busy ? 'Lädt …' : 'Jetzt aktualisieren', icon: Icons.download, kind: N8BtnKind.primary,
              onPressed: app.updater.busy ? null : () async {
                await app.downloadUpdate();
                await app.installUpdate();
              })
        else if (app.updateAvailable)
          N8Button('Herunterladen', icon: Icons.download, kind: N8BtnKind.primary,
              onPressed: () => launchUrl(Uri.parse(asset ?? r!.htmlUrl), mode: LaunchMode.externalApplication)),
        N8Button('Alle Versionen', icon: Icons.open_in_new, onPressed: () => launchUrl(Uri.parse('$repoUrl/releases'), mode: LaunchMode.externalApplication)),
      ]),
      if (r != null && r.body.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text('Änderungen in ${r.version}', style: TextStyle(fontWeight: FontWeight.w700, color: l.text)),
        const SizedBox(height: 6),
        ReleaseNotes(r.body),
      ],
    ]);
  }
}

class _PermSettings extends StatelessWidget {
  final AppController app;
  const _PermSettings(this.app);

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final need = app.permissions.where((p) => p.need).toList();
    final opt = app.permissions.where((p) => !p.need).toList();
    final bad = app.permProblems.length;
    final warn = opt.where((p) => !p.ok && !p.info).length;
    Widget row(PermissionInfo p) {
      final tone = p.ok ? (p.info ? N8Tone.info : N8Tone.ok) : (p.info ? N8Tone.info : (p.need ? N8Tone.bad : N8Tone.warn));
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 5), child: StatusDot(tone, size: 9)),
          const SizedBox(width: 10),
          Expanded(
            child: Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SizedBox(width: 190, child: Text(p.label, style: TextStyle(fontWeight: FontWeight.w700, color: l.text))),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Text(p.detail, style: TextStyle(fontSize: 12.5, color: p.ok ? l.textDim : l.text, height: 1.35)),
              ),
            ]),
          ),
          if (!p.ok && p.fixable && !p.info) ...[
            const SizedBox(width: 8),
            N8Button(p.action ?? 'Beheben', small: true, icon: Icons.build_outlined, onPressed: app.permBusy ? null : () => app.fixPermission(p.key)),
          ],
        ]),
      );
    }

    Widget head(String t) => Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: Text(t, style: TextStyle(fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: l.textDim)),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Hint(
        l,
        bad > 0 ? N8Colors.red : (warn > 0 ? N8Colors.amber : N8Colors.green),
        bad > 0 ? Icons.error_outline : (warn > 0 ? Icons.info_outline : Icons.verified_outlined),
        bad > 0
            ? '$bad ${bad == 1 ? 'Punkt verhindert' : 'Punkte verhindern'} den vollen Betrieb. „Prüfen und korrigieren“ behebt, was ohne Umweg geht; '
                'für den Rest öffnet der jeweilige Knopf die richtige Stelle in den Systemeinstellungen.'
            : warn > 0
                ? 'Alles Nötige ist in Ordnung. $warn ${warn == 1 ? 'Zusatzfunktion braucht' : 'Zusatzfunktionen brauchen'} noch eine Freigabe.'
                : 'Alles in Ordnung – der N8 Client hat alle Freigaben und Rechte, die er braucht.',
      ),
      const SizedBox(height: 14),
      if (app.permissions.isEmpty) Text('Noch nicht geprüft.', style: TextStyle(color: l.textDim)),
      if (need.isNotEmpty) ...[head('NÖTIG'), for (final p in need) row(p)],
      if (opt.isNotEmpty) ...[head('ZUSATZFUNKTIONEN & HINWEISE'), for (final p in opt) row(p)],
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        N8Button(app.permBusy ? 'Läuft …' : 'Prüfen und korrigieren',
            icon: Icons.build_circle_outlined, kind: N8BtnKind.primary, onPressed: app.permBusy ? null : app.fixPermissions),
        N8Button('Nur prüfen', icon: Icons.fact_check_outlined, onPressed: app.permBusy ? null : app.checkPermissions),
        if (app.permCheckedAt != null) Text('geprüft ${hhmm(app.permCheckedAt!)}', style: TextStyle(fontSize: 12, color: l.textDim)),
      ]),
      if (app.permMessages.isNotEmpty) ...[
        const SizedBox(height: 10),
        for (final m in app.permMessages) Text('• $m', style: TextStyle(fontSize: 12.5, color: l.accent, height: 1.4)),
      ],
    ]);
  }
}

class _LogView extends StatelessWidget {
  final AppController app;
  const _LogView(this.app);
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final e = app.log.entries.reversed.take(200).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        N8Button('Kopieren', small: true, icon: Icons.copy, onPressed: () => Clipboard.setData(ClipboardData(text: app.log.export()))),
      ]),
      const SizedBox(height: 10),
      if (e.isEmpty) Text('Keine Einträge.', style: TextStyle(color: l.textDim)),
      for (final x in e)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${x.time.hour.toString().padLeft(2, '0')}:${x.time.minute.toString().padLeft(2, '0')}:${x.time.second.toString().padLeft(2, '0')}',
                style: TextStyle(fontFamily: n8Mono, fontSize: 11.5, color: l.textDim)),
            const SizedBox(width: 8),
            Padding(padding: const EdgeInsets.only(top: 4), child: StatusDot(x.level == 'error' ? N8Tone.bad : (x.level == 'warn' ? N8Tone.warn : N8Tone.info))),
            const SizedBox(width: 8),
            Expanded(child: SelectableText(x.text, style: TextStyle(fontSize: 12.5, color: l.text))),
          ]),
        ),
    ]);
  }
}

class _About extends StatelessWidget {
  final AppController app;
  const _About(this.app);
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const N8Logo(size: 72),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GradientText('N8 Client', gradient: l.titleGradient, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            Text('FRN-Client für Windows, macOS, Linux, Android und iOS · Version ${app.version}', style: TextStyle(color: l.textDim)),
          ]),
        ),
      ]),
      const SizedBox(height: 16),
      Text(
        'Teil der N8schicht-Familie (DMR Die N8schicht, ADN FRN Server, N8 Crosslink, N8-HotSpot). Sprechen, chatten und '
        'moderieren auf FreeRadioNetwork-Servern. GSM-06.10-Codec in reinem Dart nach libgsm (TU Berlin). Schriften unter '
        'der SIL Open Font License.',
        style: TextStyle(color: l.text, height: 1.5),
      ),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [
        N8Button('Projekt auf GitHub', icon: Icons.open_in_new, onPressed: () => launchUrl(Uri.parse(repoUrl), mode: LaunchMode.externalApplication)),
        N8Button('Lizenzen', icon: Icons.gavel_outlined, onPressed: () => showLicensePage(context: context, applicationName: 'N8 Client', applicationVersion: app.version)),
      ]),
    ]);
  }
}


/// Karte eines verbundenen Bluetooth-Audio-Geräts: Name, Akku, Profile, was gerade darüber läuft, und Knöpfe
/// „Ton hier“ (Medien) bzw. „Ton + Mikrofon hier“ (Freisprechen).
class _BtDeviceCard extends StatelessWidget {
  final AppController app;
  final BtAudioDevice d;
  const _BtDeviceCard(this.app, this.d);
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final s = app.settings;
    final mobile = Platform.isAndroid || Platform.isIOS || app.demo;
    final pickedVoice = s.btAudioRoute && (s.btVoiceAddress.isNotEmpty ? s.btVoiceAddress.toUpperCase() == d.address : d.voice);
    final pickedMedia = !s.btAudioRoute && s.btMedia && (s.btMediaAddress.isNotEmpty ? s.btMediaAddress.toUpperCase() == d.address : d.media);
    final status = [
      if (d.voice) 'Ton + Mikrofon aktiv',
      if (d.media && !d.voice) 'Ton aktiv',
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: (pickedVoice || pickedMedia ? l.accent : Colors.white).withValues(alpha: pickedVoice || pickedMedia ? .10 : .03),
        border: Border.all(color: pickedVoice || pickedMedia ? l.accent.withValues(alpha: .7) : l.glassBorder),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(d.canVoice ? Icons.headset_mic_outlined : Icons.headphones_outlined, size: 20, color: d.voice || d.media ? l.accent : l.textDim),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.name, softWrap: true, style: TextStyle(color: l.text, fontWeight: FontWeight.w700, fontSize: 14.5, height: 1.25)),
              const SizedBox(height: 3),
              Wrap(spacing: 6, runSpacing: 4, children: [
                if (d.profileText.isNotEmpty) N8Chip(d.profileText, small: true),
                for (final t in status) N8Chip(t, small: true, tone: N8Tone.ok, icon: Icons.graphic_eq),
              ]),
            ]),
          ),
          const SizedBox(width: 8),
          if (d.battery >= 0)
            BatteryGauge(d.battery, color: d.battery <= 15 ? N8Colors.red : (d.battery <= 35 ? N8Colors.amber : N8Colors.green))
          else
            Text('Akku –', style: TextStyle(fontSize: 12, color: l.textDim)),
        ]),
        if (mobile) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (d.canMedia)
              N8Button(pickedMedia ? 'Ton hier ✓' : 'Ton hier (Medien)',
                  small: true, icon: Icons.music_note_outlined, kind: pickedMedia ? N8BtnKind.primary : N8BtnKind.normal,
                  onPressed: () => app.setBtMedia(d.address, d.name)),
            if (d.canVoice)
              N8Button(pickedVoice ? 'Ton + Mikrofon hier ✓' : 'Ton + Mikrofon hier',
                  small: true, icon: Icons.mic_none_rounded, kind: pickedVoice ? N8BtnKind.primary : N8BtnKind.normal,
                  onPressed: () => app.setBtVoice(d.address, d.name)),
          ]),
        ],
      ]),
    );
  }
}

/// Bluetooth-Audio: verbundene Headsets/Lautsprecher mit Akku, aktuelle Route, Mikrofon über das Headset.
class _BtAudioBlock extends StatelessWidget {
  final AppController app;
  const _BtAudioBlock(this.app);
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final bt = app.btAudio;
    final mobile = Platform.isAndroid || Platform.isIOS;
    return Glass(
      blur: false,
      radius: 16,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.headset_mic_outlined, size: 18, color: l.accent),
          const SizedBox(width: 8),
          Expanded(child: Text('Bluetooth-Audio', style: TextStyle(fontWeight: FontWeight.w700, color: l.text))),
          if (nativeBridge) N8Button('Aktualisieren', small: true, icon: Icons.refresh, onPressed: bt.refresh),
        ]),
        const SizedBox(height: 8),
        // nur verbundene, aktive Bluetooth-Audio-Geräte – je Gerät eine Karte mit Auswahl für Ton bzw. Ton + Mikrofon
        if (btDevicesFor(app).isEmpty)
          Text(mobile ? 'Kein Bluetooth-Audiogerät verbunden. Headset einschalten und in den Bluetooth-Einstellungen verbinden.' : 'Bluetooth-Headsets erscheinen oben in der Geräteliste, sobald sie verbunden sind.',
              style: TextStyle(fontSize: 12.5, color: l.textDim, height: 1.4)),
        for (final d in btDevicesFor(app)) _BtDeviceCard(app, d),
        if (app.btHint.isNotEmpty && !btDevicesFor(app).any((d) => d.media && d.address == app.settings.btMediaAddress.toUpperCase()))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _Hint(l, N8Colors.amber, Icons.touch_app_outlined, app.btHint),
          ),
        if (mobile || app.demo) ...[
          const SizedBox(height: 8),
          Text('Bluetooth-Modus', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: l.text)),
          const SizedBox(height: 6),
          N8Seg<String>(
            items: const [('off', 'Aus'), ('media', 'Ton (Medien)'), ('headset', 'Headset: Ton + Mikrofon')],
            value: app.settings.btAudioRoute ? 'headset' : (app.settings.btMedia ? 'media' : 'off'),
            onChanged: app.setBtMode,
          ),
          const SizedBox(height: 6),
          Text(
            app.settings.btAudioRoute
                ? 'Freisprechprofil: Wiedergabe als Sprachanruf und Mikrofon am Headset. Klingt schmaler (Telefonqualität) – '
                    'für FRN mit 8 kHz ohnehin passend.'
                : app.settings.btMedia
                    ? 'Ton in voller Qualität über das Headset (A2DP), gesprochen wird ins Mikrofon des Geräts.'
                    : 'Android entscheidet selbst; mit verbundenem Headset läuft der Ton meist darüber, das Mikrofon bleibt am Gerät.',
            style: TextStyle(fontSize: 12, color: l.textDim, height: 1.4),
          ),
          if (app.settings.btAudioRoute && !app.demo) ...[
            const SizedBox(height: 6),
            Row(children: [
              Icon(bt.micOverBt ? Icons.check_circle : Icons.error_outline, size: 16, color: bt.micOverBt ? N8Colors.green : N8Colors.amber),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  bt.micOverBt
                      ? 'Aktiv über ${bt.communication}'
                      : (app.settings.btOnDemand
                          ? 'Bereit – die Sprachverbindung wird bei Empfang und Senden aufgebaut'
                          : 'Headset-Verbindung (SCO) noch nicht aktiv – Headset eingeschaltet und verbunden?'),
                  style: TextStyle(fontSize: 12, color: l.text),
                ),
              ),
            ]),
          ],
          if (app.settings.btAudioRoute && Platform.isAndroid) ...[
            const SizedBox(height: 10),
            N8Switch(
              label: 'Sprachverbindung nur bei Bedarf (wenig Bluetooth-Verkehr)',
              help: 'Die Verbindung zum Headset-Mikrofon bzw. -Hörer wird erst beim ersten Empfangspaket oder beim Drücken der PTT '
                  'aufgebaut – vor der Wiedergabe, die mit 250 ms Vorrat startet – und nach dem Durchgang wieder getrennt. '
                  'Gesendet wird über das Bluetooth-Mikrofon nur, solange PTT gedrückt ist.',
              value: app.settings.btOnDemand,
              onChanged: (v) async {
                app.settings.btOnDemand = v;
                await app.saveSettings();
                await app.setBtMode('headset');
              },
            ),
            if (app.settings.btOnDemand)
              N8Slider(
                label: 'Nachlauf bis zum Trennen',
                valueText: '${(app.settings.btHangMs / 1000).toStringAsFixed(1)} s',
                value: app.settings.btHangMs.toDouble(),
                min: 500,
                max: 10000,
                divisions: 19,
                help: 'Kurz: am wenigsten Bluetooth-Verkehr. Länger: schnelle Wechsel ohne erneuten Verbindungsaufbau.',
                onChanged: (v) {
                  app.settings.btHangMs = v.round();
                  app.notify();
                },
                onChangeEnd: (_) => unawaited(app.saveSettings()),
              ),
          ],
        ],
      ]),
    );
  }
}


/// Gerätename mit Kennzeichnung für Bluetooth und Standard.
String devLabel(AudioDevice d) =>
    '${d.name}${looksBluetooth(d.name) ? ' · Bluetooth' : ''}${d.isDefault ? ' (Standard)' : ''}';

/// Bluetooth-Eintrag der Gerätelisten: ein bestimmtes Gerät für den Medien-Ton bzw. zum Sprechen (Ton + Mikrofon).
class BtChoice {
  final int id;
  final String label, kind, address, name; // kind: media · voice
  const BtChoice(this.id, this.label, this.kind, this.address, this.name);
}

/// Feste Kennung aus Art und Geräteadresse – die Auswahl hängt so nie an der Position in einer Liste, die sich
/// zwischen Anzeige und Antippen ändern kann.
int _btId(String kind, String address) => -(kind == 'media' ? 3000000 : 1000000) - (address.toUpperCase().hashCode & 0xFFFFF);

const _demoBt = [
  BtAudioDevice('Jabra Talk 65', 'DEMO:01', 64, profiles: ['hfp'], voice: true),
  BtAudioDevice('Sony WH-1000XM5', 'DEMO:02', 80, profiles: ['a2dp', 'hfp'], media: true),
];

List<BtAudioDevice> btDevicesFor(AppController app) => app.demo ? _demoBt : app.btAudio.devices;

/// Android/iOS: jedes verbundene Bluetooth-Audio-Gerät einzeln – für den Ton als Medien (beste Qualität) und, wenn es
/// ein Mikrofon hat, zum Sprechen (Freisprechen: Ton und Mikrofon). Am Rechner sind Headsets normale Systemgeräte.
List<BtChoice> btChoices(AppController app, {required bool output}) {
  if (!nativeBridge && !app.demo) return const [];
  final devs = [...btDevicesFor(app)]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  final out = <BtChoice>[];
  String bat(BtAudioDevice d) => d.battery >= 0 ? ' · Akku ${d.battery} %' : '';
  for (final d in devs) {
    if (output && d.canMedia) {
      out.add(BtChoice(_btId('media', d.address), '${d.name}\nBluetooth · Medien, beste Tonqualität${bat(d)}', 'media', d.address, d.name));
    }
    if (d.canVoice) {
      out.add(BtChoice(_btId('voice', d.address),
          '${d.name}\nBluetooth · ${output ? 'Freisprechen: Ton und Mikrofon' : 'Mikrofon des Geräts (Freisprechen)'}${bat(d)}', 'voice', d.address, d.name));
    }
  }
  // Sprechgeräte, die Android meldet, aber (noch) nicht in der Geräteliste stehen
  if (!app.demo) {
    for (final v in app.btAudio.voice) {
      if (out.any((c) => c.kind == 'voice' && c.address == v.address)) continue;
      out.add(BtChoice(_btId('voice', v.address), '${v.name}\nBluetooth · ${output ? 'Freisprechen: Ton und Mikrofon' : 'Mikrofon des Geräts (Freisprechen)'}',
          'voice', v.address, v.name));
    }
  }
  return out;
}

List<(int, String)> btDevItems(AppController app, {required bool output}) => [for (final c in btChoices(app, output: output)) (c.id, c.label)];

/// Wert der Gerätelisten passend zur Bluetooth-Wahl.
int btDropdownValue(AppController app, {required bool output, required int fallback}) {
  final ch = btChoices(app, output: output);
  if (ch.isEmpty) return fallback;
  final s = app.settings;
  if (s.btAudioRoute) {
    final want = s.btVoiceAddress.isNotEmpty ? s.btVoiceAddress : app.btAudio.commAddress;
    final c = ch.where((c) => c.kind == 'voice' && c.address == want.toUpperCase()).firstOrNull ?? ch.where((c) => c.kind == 'voice').firstOrNull;
    if (c != null) return c.id;
  }
  if (output && s.btMedia) {
    final active = btDevicesFor(app).where((d) => d.media).firstOrNull?.address ?? '';
    final want = s.btMediaAddress.isNotEmpty ? s.btMediaAddress : active;
    final c = ch.where((c) => c.kind == 'media' && c.address == want.toUpperCase()).firstOrNull ?? ch.where((c) => c.kind == 'media').firstOrNull;
    if (c != null) return c.id;
  }
  return fallback;
}

Future<void> selectAudio(AppController app, int? v, List<AudioDevice> devs, {required bool output}) async {
  if (v != null && v <= -1000000) {
    final c = btChoices(app, output: output).where((c) => c.id == v).firstOrNull;
    if (c == null) return;
    return c.kind == 'media' ? app.setBtMedia(c.address, c.name) : app.setBtVoice(c.address, c.name);
  }
  // anderes Gerät gewählt: Headset-Modus aufheben; wer nur das Mikrofon wechselt, behält den BT-Ton als Medien
  if (app.settings.btAudioRoute) {
    await app.setBtMode(output ? 'off' : 'media');
  } else if (output && app.settings.btMedia) {
    await app.setBtMode('off');
  }
  final d = v == null || v < 0 ? null : devs.firstWhere((d) => d.id == v);
  output ? await app.setOutputDevice(d) : await app.setInputDevice(d);
}


/// Release-Notizen (Markdown aus GitHub) lesbar dargestellt: Überschriften, Aufzählungen, **fett**, `Code`, Tabellen
/// als Zeilen – statt der rohen Zeichen.
class ReleaseNotes extends StatelessWidget {
  final String md;
  const ReleaseNotes(this.md, {super.key});

  List<InlineSpan> _inline(String t, TextStyle base, N8Look l) {
    final out = <InlineSpan>[];
    final re = RegExp(r'(\*\*[^*]+\*\*|`[^`]+`|\*[^*]+\*)');
    var pos = 0;
    for (final m in re.allMatches(t)) {
      if (m.start > pos) out.add(TextSpan(text: t.substring(pos, m.start)));
      final g = m.group(0)!;
      if (g.startsWith('**')) {
        out.add(TextSpan(text: g.substring(2, g.length - 2), style: TextStyle(fontWeight: FontWeight.w700, color: l.text)));
      } else if (g.startsWith('`')) {
        out.add(TextSpan(text: g.substring(1, g.length - 1), style: TextStyle(fontFamily: n8Mono, fontSize: base.fontSize! - .5, color: l.accent)));
      } else {
        out.add(TextSpan(text: g.substring(1, g.length - 1), style: const TextStyle(fontStyle: FontStyle.italic)));
      }
      pos = m.end;
    }
    if (pos < t.length) out.add(TextSpan(text: t.substring(pos)));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final base = TextStyle(fontSize: 12.5, color: l.textDim, height: 1.45);
    final kids = <Widget>[];
    for (final raw in md.split('\n')) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        kids.add(const SizedBox(height: 6));
        continue;
      }
      if (RegExp(r'^\|?\s*-{3,}').hasMatch(line.trim())) continue; // Tabellen-Trennzeile
      final h = RegExp(r'^(#{1,4})\s+(.*)').firstMatch(line);
      if (h != null) {
        final lvl = h.group(1)!.length;
        kids.add(Padding(
          padding: EdgeInsets.only(top: lvl <= 3 ? 8 : 4, bottom: 4),
          child: Text.rich(TextSpan(children: _inline(h.group(2)!, base, l)),
              style: TextStyle(fontSize: lvl <= 2 ? 15 : (lvl == 3 ? 14 : 13), fontWeight: FontWeight.w800, color: l.text, height: 1.3)),
        ));
        continue;
      }
      final b = RegExp(r'^(\s*)([-*]|\d+\.)\s+(.*)').firstMatch(line);
      if (b != null) {
        final indent = (b.group(1)!.length / 2).floor();
        final mark = b.group(2)!.endsWith('.') ? b.group(2)! : '•';
        kids.add(Padding(
          padding: EdgeInsets.only(left: 4.0 + indent * 16, bottom: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 18, child: Text(mark, style: base.copyWith(color: l.accent, fontWeight: FontWeight.w700))),
            Expanded(child: Text.rich(TextSpan(children: _inline(b.group(3)!, base, l)), style: base)),
          ]),
        ));
        continue;
      }
      if (line.trim().startsWith('|')) {
        // Tabellenzeile: Zellen mit „ · “
        final cells = line.trim().split('|').map((c) => c.trim()).where((c) => c.isNotEmpty).join('  ·  ');
        kids.add(Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 2),
          child: Text.rich(TextSpan(children: _inline(cells, base, l)), style: base),
        ));
        continue;
      }
      kids.add(Padding(padding: const EdgeInsets.only(bottom: 2), child: Text.rich(TextSpan(children: _inline(line, base, l)), style: base)));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: kids);
  }
}

/// Symbol in einer farbigen Kachel (Übersicht der Einstellungen).
class _IconTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const _IconTile(this.icon, this.color, {this.size = 38});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * .3),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [color.withValues(alpha: .32), color.withValues(alpha: .14)]),
          border: Border.all(color: color.withValues(alpha: .55)),
        ),
        child: Icon(icon, size: size * .52, color: color),
      );
}

/// Hinweis-Kasten (farbiger Rand, Symbol, Text).
class _Hint extends StatelessWidget {
  final N8Look l;
  final Color color;
  final IconData icon;
  final String text;
  const _Hint(this.l, this.color, this.icon, this.text);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: color.withValues(alpha: .10),
          border: Border.all(color: color.withValues(alpha: .45)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(fontSize: 12.5, color: l.text, height: 1.45))),
        ]),
      );
}


/// Eigene Anordnung der Funk-Ansicht: je Geräteklasse Vorlagen, eigene Layouts, Inhalt des Funkgeräts.
class _LayoutSettings extends StatefulWidget {
  final AppController app;
  const _LayoutSettings(this.app);
  @override
  State<_LayoutSettings> createState() => _LayoutSettingsState();
}

class _LayoutSettingsState extends State<_LayoutSettings> {
  late String cls = _current();

  String _current() {
    final sz = WidgetsBinding.instance.platformDispatcher.views.first;
    final w = sz.physicalSize.width / sz.devicePixelRatio, h = sz.physicalSize.height / sz.devicePixelRatio;
    if (w >= 1180 && h >= 600) return 'desktop';
    if (w >= 760 && h >= 600) return 'tablet';
    if (w < 380 || h < 560) return w > h ? 'landscape' : 'portrait';
    return 'portrait';
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final app = widget.app;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Hint(l, N8Colors.blue, Icons.dashboard_customize_outlined,
          'Die Funk-Ansicht besteht aus Blöcken – Funkgerät, Anzeige mit PTT, Anzeige, PTT-Taste, Chat, Räume & Stationen, Grafen, '
          'zuletzt gehört und Bluetooth-Taste. Jede Geräteklasse hat ihre eigene Anordnung. Am schnellsten gestaltet man direkt in '
          'der Funk-Ansicht: oben auf das Symbol „Anordnung bearbeiten“ tippen, Blöcke ziehen, auf einen anderen Block ziehen zum '
          'Tauschen, an der Ecke unten rechts die Größe ändern.'),
      const SizedBox(height: 14),
      Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        N8Seg<String>(items: [for (final c in layoutClasses) (c.$1, c.$2)], value: cls, onChanged: (v) => setState(() => cls = v)),
        if (app.layoutCustom(cls)) N8Chip('eigene Anordnung', small: true, tone: N8Tone.info, icon: Icons.edit_outlined) else const N8Chip('Standard', small: true),
        if (cls == _current())
          N8Button('In der Funk-Ansicht bearbeiten', small: true, kind: N8BtnKind.primary, icon: Icons.open_in_new_rounded, onPressed: () {
            app.setLayoutEditing(true);
            onOpenFunk?.call();
          }),
      ]),
      const SizedBox(height: 14),
      Text('VORLAGEN', style: TextStyle(fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: l.textDim)),
      const SizedBox(height: 8),
      LayoutPresetPicker(app: app, cls: cls, onPicked: () => setState(() {})),
      const SizedBox(height: 20),
      Text('FUNKGERÄT', style: TextStyle(fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: l.textDim)),
      const SizedBox(height: 8),
      RadioContentEditor(app),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerLeft,
        child: N8Button('${layoutClassName(cls)}: Standard wiederherstellen', small: true, icon: Icons.restart_alt_rounded, onPressed: () async {
          await app.setLayout(cls, null);
          setState(() {});
        }),
      ),
    ]);
  }
}

/// Klassische Bluetooth-Lautsprechermikrofone mit PTT über SPP (Android): gekoppeltes Gerät wählen, der Client verbindet
/// sich seriell und wertet „+PTT=P/R“, „+PTTS=P/R“ und „#p/#r“ aus. Ton und Mikrofon laufen über das Freisprechprofil.
class _SppBlock extends StatefulWidget {
  final AppController app;
  const _SppBlock(this.app);
  @override
  State<_SppBlock> createState() => _SppBlockState();
}

class _SppBlockState extends State<_SppBlock> {
  List<BtBonded> devs = [];
  bool loading = false;

  Future<void> _load() async {
    setState(() => loading = true);
    final l = await bondedBtDevices();
    if (!mounted) return;
    setState(() {
      loading = false;
      // Audio-Geräte und Geräte mit SPP-Dienst zuerst, reine BLE-Geräte haben kein SPP
      // nur verbundene klassische Geräte – nur gekoppelte, ausgeschaltete Mikrofone stehen nicht in der Liste
      devs = l.where((d) => d.type != 'le' && d.connected).toList()
        ..sort((a, b) {
          final x = (b.spp ? 2 : 0) + (b.audio ? 1 : 0), y = (a.spp ? 2 : 0) + (a.audio ? 1 : 0);
          if (x != y) return x - y;
          return a.name.compareTo(b.name);
        });
    });
  }

  @override
  void initState() {
    super.initState();
    if (!widget.app.demo) unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final app = widget.app;
    final s = app.settings;
    final list = app.demo
        ? const [BtBonded('TIDRADIO Q2L', 'demo2', 'dual', true, true, 0x0400), BtBonded('Jabra Talk 65', 'demo1', 'classic', true, false, 0x0400)]
        : devs;
    return Glass(
      blur: false,
      radius: 16,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.settings_input_antenna, size: 18, color: l.accent),
          const SizedBox(width: 8),
          Expanded(child: Text('Lautsprechermikrofon mit PTT (klassisch, SPP)', style: TextStyle(fontWeight: FontWeight.w700, color: l.text))),
          N8Button(loading ? '…' : 'Aktualisieren', small: true, icon: Icons.refresh, onPressed: loading ? null : _load),
        ]),
        const SizedBox(height: 6),
        Text(
          'Viele Zello-kompatible Handmikrofone melden die PTT-Taste über eine serielle Bluetooth-Verbindung (z. B. „+PTT=P“ / '
          '„+PTT=R“). Gerät zuerst in den Android-Bluetooth-Einstellungen koppeln, dann hier wählen. Kommt beim Drücken nichts '
          'an, zeigt „Zuletzt empfangen“, was das Gerät sendet.',
          style: TextStyle(fontSize: 12, color: l.textDim, height: 1.4),
        ),
        const SizedBox(height: 8),
        if (s.sppAddress.isNotEmpty || app.demo)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              N8Chip('${app.demo ? 'TIDRADIO Q2L' : s.sppName}: ${app.demo ? 'verbunden' : app.sppStatus}',
                  small: true, tone: app.demo || app.sppStatus == 'verbunden' ? N8Tone.ok : N8Tone.warn, icon: Icons.link),
              if (app.sppLast.isNotEmpty || app.demo) N8Chip('Zuletzt empfangen: ${app.demo ? '+PTT=R' : app.sppLast}', small: true),
              N8Button('Trennen', small: true, icon: Icons.link_off, onPressed: () => app.setSpp('', '')),
            ]),
          ),
        if (list.isEmpty && !loading)
          Text('Kein klassisches Bluetooth-Gerät verbunden. Mikrofon einschalten und in den Android-Bluetooth-Einstellungen verbinden, dann „Aktualisieren“.',
              style: TextStyle(fontSize: 12.5, color: l.textDim, height: 1.4)),
        for (final d in list)
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => app.setSpp(d.address, d.name),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
              child: Row(children: [
                Icon(s.sppAddress == d.address ? Icons.radio_button_checked : Icons.radio_button_off, size: 18, color: l.accent),
                const SizedBox(width: 8),
                Expanded(child: Text(d.name, softWrap: true, style: TextStyle(color: l.text, fontWeight: FontWeight.w600, height: 1.25))),
                const SizedBox(width: 6),
                Wrap(spacing: 4, runSpacing: 4, children: [
                  if (d.spp) const N8Chip('SPP', small: true, tone: N8Tone.ok),
                  if (d.audio) const N8Chip('Audio', small: true),
                ]),
              ]),
            ),
          ),
      ]),
    );
  }
}

/// Status-LEDs der Bluetooth-Taste bzw. des Bluetooth-Mikrofons: Merkmal und Befehle für Aus / RX / TX.
/// Ein einheitliches Protokoll gibt es nicht – die Werte stehen in der Anleitung des Geräts oder lassen sich mit einer
/// BLE-App (z. B. nRF Connect) ermitteln. Mit „Test“ sieht man sofort, ob die LED reagiert.
class _BleLedBlock extends StatefulWidget {
  final AppController app;
  const _BleLedBlock(this.app);
  @override
  State<_BleLedBlock> createState() => _BleLedBlockState();
}

class _BleLedBlockState extends State<_BleLedBlock> {
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final app = widget.app;
    final s = app.settings;
    final ble = app.ble;
    void save() {
      app.applyBleLed();
      unawaited(app.saveSettings());
    }

    final current = s.bleLedCharacteristic.isEmpty ? '' : '${s.bleLedService}|${s.bleLedCharacteristic}';
    final items = <(String, String)>[
      ('', 'keine LED-Steuerung'),
      for (final w in {...ble.writable, if (current.isNotEmpty) current}) (w, w.split('|').last),
    ];
    return Glass(
      blur: false,
      radius: 16,
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.emoji_objects_outlined, size: 18, color: l.textDim),
          const SizedBox(width: 8),
          Expanded(child: Text('Status-LEDs (RX / TX)', style: TextStyle(fontWeight: FontWeight.w700, color: l.text))),
          N8Button(busy ? 'Suche …' : 'Merkmale suchen', small: true, icon: Icons.search,
              onPressed: busy || !ble.connected
                  ? null
                  : () async {
                      setState(() => busy = true);
                      await ble.findWritable();
                      if (mounted) setState(() => busy = false);
                    }),
        ]),
        const SizedBox(height: 6),
        Text('Für Bluetooth-Mikrofone und Tasten mit LED: Der Client schaltet die LED bei Empfang auf „RX“, beim Senden auf „TX“ '
            'und danach auf „Aus“ – nur bei Änderung, ohne Antwort, also mit minimalem Funkverkehr.',
            style: TextStyle(fontSize: 12, color: l.textDim, height: 1.4)),
        const SizedBox(height: 10),
        N8Select<String>(
          label: 'Beschreibbares Merkmal',
          value: items.any((e) => e.$1 == current) ? current : '',
          items: items,
          onChanged: (v) {
            final p = (v ?? '').split('|');
            s.bleLedService = p.length == 2 ? p[0] : '';
            s.bleLedCharacteristic = p.length == 2 ? p[1] : '';
            save();
            setState(() {});
          },
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final (key, label) in const [('off', 'Aus'), ('rx', 'RX (Empfang)'), ('tx', 'TX (Senden)')])
            SizedBox(
              width: 200,
              child: N8Field(
                label: 'Befehl $label (Hex)',
                hint: 'z. B. 01 00',
                mono: true,
                value: switch (key) { 'rx' => s.bleLedRx, 'tx' => s.bleLedTx, _ => s.bleLedOff },
                onChanged: (v) {
                  final t = v.trim();
                  switch (key) {
                    case 'rx':
                      s.bleLedRx = t;
                    case 'tx':
                      s.bleLedTx = t;
                    default:
                      s.bleLedOff = t;
                  }
                  save();
                },
              ),
            ),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (key, label) in const [('rx', 'Test RX'), ('tx', 'Test TX'), ('off', 'Test Aus')])
            N8Button(label, small: true, icon: Icons.play_arrow_rounded,
                onPressed: ble.connected && ble.ledConfigured ? () => ble.setLed(key, force: true) : null),
        ]),
      ]),
    );
  }
}


/// System → Daten & Cache: SQLite-Cache mit Übersicht, Aufbewahrung, FreeRadioID-Daten, Avatar-Quelle und Löschen.
class _CacheSettings extends StatefulWidget {
  final AppController app;
  const _CacheSettings(this.app);
  @override
  State<_CacheSettings> createState() => _CacheSettingsState();
}

class _CacheSettingsState extends State<_CacheSettings> {
  bool loading = false;

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final app = widget.app;
    final s = app.settings;
    final st = app.db.stats();
    String mb(int b) => b > 1048576 ? '${(b / 1048576).toStringAsFixed(1)} MB' : '${(b / 1024).toStringAsFixed(0)} kB';
    Future<void> purge(String what, String label) async {
      if (!await confirmN8(context, '$label löschen?', 'Das lässt sich nicht rückgängig machen. Auf dem Server bleibt alles erhalten.',
          yes: 'Löschen')) {
        return;
      }
      app.purgeCache(what);
      if (mounted) setState(() {});
    }

    Widget stat(String k, String v, IconData i) => Container(
          width: 150,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: l.light ? Colors.black.withValues(alpha: .03) : Colors.white.withValues(alpha: .05),
            border: Border.all(color: l.glassBorder),
          ),
          child: Row(children: [
            Icon(i, size: 18, color: l.textDim),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(k, style: TextStyle(fontSize: 11, color: l.textDim)),
                Text(v, style: TextStyle(fontFamily: n8Mono, fontWeight: FontWeight.w700, color: l.text)),
              ]),
            ),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Hint(l, N8Colors.blue, Icons.storage_outlined, 'Der Client speichert gehörte Stationen, Durchgänge (die Statistik übersteht so Neustarts und Updates), '
          'den Chat-Verlauf, Avatare und die Stammdaten von FreeRadioID.net in einer lokalen SQLite-Datenbank. '
          'Nichts davon verlässt das Gerät.'),
      const SizedBox(height: 14),
      if (!app.db.ready)
        Text('Cache nicht verfügbar: ${app.db.error}', style: const TextStyle(color: N8Colors.orange))
      else ...[
        Wrap(spacing: 10, runSpacing: 10, children: [
          stat('Stationen', '${st.stations}', Icons.people_alt_outlined),
          stat('Durchgänge', '${st.calls}', Icons.history),
          stat('Chat', '${st.chat}', Icons.forum_outlined),
          stat('Avatare', '${st.avatars}', Icons.account_circle_outlined),
          stat('FreeRadioID', '${st.frid}', Icons.verified_outlined),
          stat('Größe', mb(st.bytes), Icons.storage_outlined),
        ]),
        const SizedBox(height: 6),
        SelectableText(app.db.path, style: TextStyle(fontFamily: n8Mono, fontSize: 11, color: l.textFaint)),
      ],
      const SizedBox(height: 16),
      N8Slider(
        label: 'Durchgänge und Chat aufheben',
        valueText: '${s.cacheDays} Tage',
        value: s.cacheDays.toDouble(),
        min: 7,
        max: 365,
        divisions: 51,
        help: 'Ältere Einträge löscht der Client beim Start selbst.',
        onChanged: (v) => setState(() => s.cacheDays = v.round()),
        onChangeEnd: (_) => unawaited(app.saveSettings()),
      ),
      N8Switch(
        label: 'Chat-Verlauf speichern',
        help: 'Aus: Nachrichten gibt es nur bis zum Beenden des Clients.',
        value: s.cacheChat,
        onChanged: (v) => setState(() {
          s.cacheChat = v;
          unawaited(app.saveSettings());
        }),
      ),
      const SizedBox(height: 8),
      N8Switch(
        label: 'Stammdaten von FreeRadioID.net laden',
        help: 'Einmal am Tag die öffentliche Liste der bei FreeRadioID.net registrierten Rufzeichen (DMR-ID, Vorname, Ort, Land) – '
            'erscheint bei bekannten Stationen im Stations-Fenster.',
        value: s.fridLookup,
        onChanged: (v) => setState(() {
          s.fridLookup = v;
          unawaited(app.saveSettings());
        }),
      ),
      if (s.fridLookup)
        Align(
          alignment: Alignment.centerLeft,
          child: N8Button(loading ? 'Lädt …' : 'Jetzt neu laden', small: true, icon: Icons.refresh, onPressed: loading
              ? null
              : () async {
                  setState(() => loading = true);
                  await app.reloadFrid();
                  if (mounted) setState(() => loading = false);
                }),
        ),
      const SizedBox(height: 14),
      N8Field(
        label: 'Avatar-Quelle (Adresse, {call} = Rufzeichen, {id} = DMR-ID)',
        hint: 'https://…/{call}.jpg',
        icon: Icons.account_circle_outlined,
        value: s.avatarUrl,
        help: 'Bilder werden einmal geladen und im Cache gehalten (30 Tage, ohne Bild 7 Tage bis zur nächsten Nachfrage). '
            'FreeRadioID.net bietet derzeit keine Profilbilder an – sobald es dort eine Adresse gibt, hier eintragen. '
            'Leer: farbige Initialen.',
        onChanged: (v) {
          s.avatarUrl = v.trim();
          unawaited(app.saveSettings());
        },
      ),
      const SizedBox(height: 18),
      Text('LÖSCHEN', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        N8Button('Avatare', icon: Icons.account_circle_outlined, onPressed: () => purge('avatars', 'Avatare')),
        N8Button('Durchgänge', icon: Icons.history, onPressed: () => purge('calls', 'Durchgänge')),
        N8Button('Chat-Verlauf', icon: Icons.forum_outlined, onPressed: () => purge('chat', 'Chat-Verlauf')),
        N8Button('Stationen', icon: Icons.people_alt_outlined, onPressed: () => purge('stations', 'Gehörte Stationen')),
        N8Button('FreeRadioID-Daten', icon: Icons.verified_outlined, onPressed: () => purge('frid', 'FreeRadioID-Daten')),
        N8Button('Alles löschen (Purge)', icon: Icons.delete_forever_outlined, kind: N8BtnKind.danger, onPressed: () => purge('all', 'Den gesamten Cache')),
      ]),
    ]);
  }
}
