// Einstellungen mit Baum-Menü links (Gruppen standardmäßig zugeklappt) – gleiche Struktur wie in allen N8-Systemen.
// Netz-, Port- und Domain-Einstellungen stehen ausschließlich unter „Netz, Ports & Domains“,
// das FRN-Konto unter „Benutzer & Zugang“.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../audio/audio_engine.dart';
import '../../core/app_controller.dart';
import '../../core/cache_key.dart';
import '../../core/settings.dart';
import '../../core/settings_reset.dart';
import '../../core/install_source.dart';
import '../../core/menu_shortcut.dart';
import '../../core/self_update.dart';
import '../../core/updater.dart';
import '../../core/net_type.dart';
import '../../core/legal.dart';
import '../../ptt/ble_ptt.dart';
import '../../theme/n8_theme.dart';
import '../../theme/radio_skins.dart';
import '../widgets/radio_panel.dart';
import '../widgets/viz.dart';
import '../widgets/n8_widgets.dart';
import '../widgets/layout_view.dart';
import '../widgets/led_editor.dart';
import '../../core/device_led.dart';
import '../widgets/update_card.dart';
import '../../core/layout.dart';
import '../../core/hardware.dart';
import 'live_panels.dart';
import 'aprs_settings.dart';
import 'busylight_settings.dart';
import '../../core/busylight.dart' show busylightSupported;
import 'gateway_settings.dart';
import '../../audio/bt_audio.dart';

const List<TreeGroup> _allSettings = [
  TreeGroup('user', 'Benutzer & Zugang', Icons.badge_outlined, [TreeLeaf('account', 'Konto & Server', Icons.manage_accounts_outlined)]),
  TreeGroup('mode', 'Betriebsart', Icons.swap_calls_rounded, [TreeLeaf('mode', 'Betriebsart', Icons.swap_calls_rounded)]),
  TreeGroup('audio', 'Audio', Icons.graphic_eq, [TreeLeaf('audio', 'Audio', Icons.graphic_eq)]),
  TreeGroup('ptt', 'PTT & Tasten', Icons.radio_button_checked, [TreeLeaf('ptt', 'PTT & Tasten', Icons.radio_button_checked)]),
  TreeGroup('gateway', 'Gateway', Icons.cell_tower_rounded, [TreeLeaf('gateway', 'Gateway', Icons.cell_tower_rounded)]),
  TreeGroup('look', 'Darstellung', Icons.palette_outlined, [TreeLeaf('look', 'Darstellung', Icons.palette_outlined)]),
  TreeGroup('system', 'System', Icons.settings_suggest_outlined, [
    TreeLeaf('update', 'Update & Version', Icons.system_update_alt),
    TreeLeaf('perm', 'Berechtigungen', Icons.verified_user_outlined),
    TreeLeaf('cache', 'Daten & Cache', Icons.storage_outlined),
    TreeLeaf('background', 'Hintergrundbetrieb', Icons.layers_outlined),
    TreeLeaf('log', 'Protokoll', Icons.receipt_long_outlined),
    TreeLeaf('about', 'Über', Icons.info_outline),
  ]),
];

/// Menü nach Betriebsart: Gateway-Einstellungen nur bei Gateway und Crosslink.
List<TreeGroup> settingsTreeFor(String opMode) => [
  for (final g in _allSettings)
    if (g.key != 'gateway' || opMode != 'client') g,
];

/// Frühere Einzelseiten → neue Sammelseiten (Sprünge, Screenshots, gespeicherte Verweise).
String settingsPageFor(String key) => switch (key) {
  'password' || 'server' || 'sysman' || 'account' || 'aprs' => 'account',
  'output' || 'input' || 'audio' || 'test' || 'btaudio' => 'audio',
  'pttmode' || 'vox' || 'keys' || 'ble' || 'spp' || 'leds' || 'devled' || 'busylight' || 'ptt' => 'ptt',
  'radio' || 'layout' || 'theme' || 'display' || 'styles' || 'arrange' || 'colors' || 'radiocontent' || 'look' => 'look',
  _ => key,
};

class SettingsPage extends StatefulWidget {
  final AppController app;
  final String initial;
  const SettingsPage(this.app, {super.key, this.initial = 'account'});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

/// Beim nächsten Öffnen der Einstellungen direkt zu diesem Punkt springen (z. B. „Freigabe fehlt → Beheben“).
String? settingsJump;

/// Abschnitt, der beim Öffnen einer Sammelseite aufgeklappt und angezeigt wird.
String? settingsFocus;

/// Zurück-Taste (Android) in den Einstellungen am Handy: erst zur Übersicht. true = erledigt.
bool Function()? settingsBackHandler;

/// Kurzbeschreibung je Punkt – für die Übersicht am Handy und die Suche.
/// Suchbegriffe je Seite – die Suche findet so auch Punkte, die in Abschnitten einer Sammelseite stecken.
const settingsKeywords = <String, String>{
  'mode': 'betriebsart client crosslink gateway client-typ band frequenz ctcss dcs',
  'gateway': 'gateway funkgerät ptt squelch cos vox com-port seriell rts dtr cts dsr dcd cm108 cm119 gpio soundkarte interface aioc digirig uri nachlauf',
  'account': 'rufzeichen callsign passwort e-mail profil server port backup raum system manager sysman frn-konto anfordern aprs gps position standort smartbeaconing karte aprs.fi',
  'audio': 'lautsprecher kopfhörer ausgabe lautstärke mikrofon eingabe verstärkung agc rauschsperre bluetooth headset test aufnahme wiedergabe piep testton',
  'ptt': 'sendetaste halten umschalten sendezeit timeout tastatur medientasten poc hytera pnc funkgerät tastencode bluetooth ble taste anlernen lautsprechermikrofon spp led vox sprachsteuerung stimme freihand',
  'look': 'design farbe farbprofil schrift skin funkgerät anzeige wellenform spektrum wasserfall vu oszilloskop layout anordnung blöcke vorlagen größe effekte bildschirm',
  'update': 'version hardware gerät cpu speicher ram system',
};

const settingsNotes = <String, String>{
  'account': 'Profile, FRN-Konto, Server, Passwort anfordern, APRS',
  'mode': 'Client, Crosslink oder Gateway',
  'gateway': 'Funkgerät: PTT, Squelch, COM-Port, CM108, VOX',
  'audio': 'Wiedergabe, Mikrofon, Bluetooth-Audio, Test',
  'ptt': 'Sendetaste, VOX, Tastatur, Bluetooth-Taste, PoC',
  'look': 'Stilvorlagen, Funk-Ansicht, Farben, Schrift',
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
  'mode': Color(0xFF64D2FF),
  'gateway': Color(0xFFFF9F0A),
  'audio': Color(0xFF30D158),
  'ptt': Color(0xFFFF2DD1),
  'look': Color(0xFFBF5AF2),
  'system': Color(0xFFFF9F0A),
};

/// Für „Zurücksetzen“ in den Blöcken: der laufende Client und ein Zähler, der nach jedem Zurücksetzen die Seite neu aufbaut
/// (Eingabefelder und Regler übernehmen so die Standardwerte).
AppController? _resetApp;
int _resetGen = 0;

/// Fragt nach und setzt [keys] auf den Standard zurück.
Future<void> confirmReset(BuildContext context, AppController app, List<String> keys, String what) async {
  if (keys.isEmpty) return;
  final ok = await confirmN8(
    context,
    '„$what“ zurücksetzen?',
    'Alle Einstellungen in „$what“ bekommen wieder ihre Standardwerte. Konto, Passwort, Server-Profile, angelernte Tasten '
        'und gekoppelte Geräte bleiben erhalten.',
    yes: 'Zurücksetzen',
  );
  if (!ok) return;
  _resetGen++;
  await app.resetSettings(keys, what);
}

/// Kleiner Knopf „Standard“ (Zurücksetzen auf Standardwerte).
class ResetButton extends StatelessWidget {
  final VoidCallback onPressed;
  final bool compact;
  const ResetButton({super.key, required this.onPressed, this.compact = false});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return Tooltip(
      message: 'Auf Standardwerte zurücksetzen',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onPressed,
          child: Container(
            height: 30,
            padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: l.glassBorder),
              color: l.light ? Colors.black.withValues(alpha: .03) : Colors.white.withValues(alpha: .04),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.restart_alt_rounded, size: 16, color: l.textDim),
                if (!compact) ...[
                  const SizedBox(width: 5),
                  Text(
                    'Standard',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: l.textDim),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsPageState extends State<SettingsPage> {
  /// Menü passend zur Betriebsart (im Client-Betrieb ohne Gateway).
  List<TreeGroup> get settingsTree => settingsTreeFor(widget.app.settings.opMode);
  late final String _raw = _takeJump() ?? widget.initial;
  late String active = settingsPageFor(_raw);

  static String? _takeJump() {
    final j = settingsJump;
    settingsJump = null;
    return j;
  }

  final Set<String> open = {};
  bool treeOpen = false;

  /// Handy/schmal: Übersicht (true) oder eine Seite
  late bool home = !(_jumped || widget.initial != 'account' || !widget.app.settings.account.complete);
  late final bool _jumped = active != settingsPageFor(widget.initial);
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
    // Sprung auf einen früheren Einzelpunkt: dessen Abschnitt auf der Sammelseite öffnen und hinscrollen
    settingsFocus = _raw == active
        ? null
        : switch (_raw) {
            'layout' => 'arrange',
            'radio' => 'styles',
            'theme' => 'colors',
            _ => _raw,
          };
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
    // Vorführung/Screenshots: Impressum bzw. Datenschutz gleich öffnen (N8_LEGAL=impressum|datenschutz, nur im Vorführmodus)
    final legal = Platform.environment['N8_LEGAL'];
    if (widget.app.demo && (legal == 'impressum' || legal == 'datenschutz')) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showLegal(context, legal == 'datenschutz');
      });
    }
  }

  AppController get app => widget.app;
  AppSettings get s => app.settings;

  void _save() {
    unawaited(app.saveSettings());
  }

  @override
  Widget build(BuildContext context) {
    _resetApp = app;
    final l = N8Scope.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 860;
    _wide = wide;
    // Seite gibt es in dieser Betriebsart nicht (z. B. Gateway nach Wechsel auf Client): zur Betriebsart
    if (!settingsTree.any((g) => g.items.any((i) => i.key == active))) active = 'mode';
    final leaf = settingsTree.expand((g) => g.items).firstWhere((i) => i.key == active);
    final tree = N8Tree(
      groups: [
        for (final g in settingsTree)
          TreeGroup(g.key, g.label, g.icon, [
            for (final i in g.items)
              TreeLeaf(
                i.key,
                i.label,
                i.icon,
                badge: i.key == 'update' && app.updateAvailable ? 'neu' : (i.key == 'perm' && app.permBanner.isNotEmpty ? '!' : null),
              ),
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
        key: ValueKey('page-$active-$_resetGen'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // am Handy steht der Titel in der Leiste mit Zurück-Knopf
            if (wide) ...[
              Row(
                children: [
                  Icon(leaf.icon, color: l.accent, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      leaf.label,
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: l.text),
                    ),
                  ),
                  if (resetPage(active).isNotEmpty)
                    N8Button(
                      'Seite auf Standard',
                      small: true,
                      icon: Icons.restart_alt_rounded,
                      onPressed: () => confirmReset(context, app, resetPage(active), leaf.label),
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            _section(context, l),
          ],
        ),
      ),
    );
    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 250,
            child: Glass(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
              radius: 18,
              child: SingleChildScrollView(child: tree),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(child: content),
        ],
      );
    }
    // Schmal (Handy, kleines Tablet): Übersicht mit Gruppen und Suche, Seiten mit Zurück-Knopf
    if (home) return _mobileHome(l);
    final group = settingsTree.firstWhere((g) => g.items.any((i) => i.key == active));
    final gc = _groupColors[group.key] ?? l.accent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Glass(
          radius: 18,
          padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
          child: Row(
            children: [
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (group.label != leaf.label)
                      Text(
                        group.label,
                        style: TextStyle(fontSize: 11.5, color: l.textDim, fontWeight: FontWeight.w600),
                      )
                    else
                      Text(
                        settingsNotes[leaf.key] ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                        softWrap: false,
                        style: TextStyle(fontSize: 11.5, color: l.textDim, fontWeight: FontWeight.w600),
                      ),
                    Text(
                      leaf.label,
                      softWrap: true,
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: l.text, height: 1.2),
                    ),
                  ],
                ),
              ),
              if (resetPage(active).isNotEmpty)
                ResetButton(compact: true, onPressed: () => confirmReset(context, app, resetPage(active), leaf.label)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Expanded(child: content),
      ],
    );
  }

  /// Übersicht am Handy: Suche, je Gruppe eine Karte mit großen, tippbaren Zeilen (Symbol, Name, Kurzbeschreibung).
  Widget _mobileHome(N8Look l) {
    final q = query.trim().toLowerCase();
    String note(String k) => switch (k) {
      'update' =>
        app.updateAvailable ? 'Neue Version ${app.latest?.version ?? ''} verfügbar' : 'Version ${app.version} · ${settingsNotes[k]}',
      'perm' =>
        app.permBanner.isEmpty
            ? 'Alles in Ordnung'
            : '${app.permBanner.length} ${app.permBanner.length == 1 ? 'Punkt' : 'Punkte'} offen – antippen',
      'account' =>
        s.account.callsign.isEmpty
            ? 'Noch nicht eingerichtet'
            : '${s.account.callsign}${s.account.opName.isEmpty ? '' : ' · ${s.account.opName}'}',
      'mode' => switch (s.opMode) {
        'gateway' => 'Gateway · ${s.gatewayBand}',
        'crosslink' => 'Crosslink',
        _ => 'Client (PC/Handy)',
      },
      'gateway' =>
        s.opMode == 'client'
            ? 'aus – Betriebsart ist Client'
            : (app.gateway.ready || app.demo ? '${app.gateway.ifName} bereit' : 'Interface fehlt – antippen'),
      'audio' =>
        '${app.audio.outputReady ? 'Wiedergabe bereit' : 'Wiedergabe fehlt'} · ${app.audio.inputReady ? 'Mikrofon bereit' : 'Mikrofon fehlt'} · Test',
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
            decoration: BoxDecoration(
              border: last ? null : Border(bottom: BorderSide(color: l.glassBorder.withValues(alpha: .6))),
            ),
            child: Row(
              children: [
                _IconTile(i.icon, gc),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        i.label,
                        softWrap: true,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: l.text, height: 1.2),
                      ),
                      const SizedBox(height: 2),
                      Text(note(i.key), softWrap: true, style: TextStyle(fontSize: 12, color: l.textDim, height: 1.3)),
                    ],
                  ),
                ),
                if (badge != null) ...[
                  const SizedBox(width: 8),
                  N8Chip(badge, small: true, tone: badge == '!' ? N8Tone.warn : N8Tone.info),
                ],
                const SizedBox(width: 6),
                Icon(Icons.chevron_right_rounded, color: l.textDim),
              ],
            ),
          ),
        ),
      );
    }

    final groups = <Widget>[];
    bool hit(TreeGroup g, TreeLeaf i) =>
        q.isEmpty || '${i.label} ${g.label} ${settingsNotes[i.key] ?? ''} ${settingsKeywords[i.key] ?? ''}'.toLowerCase().contains(q);
    // Bereiche mit nur einer Seite: gemeinsam in einer Karte „Funkbetrieb“
    final singles = [
      for (final g in settingsTree)
        if (g.items.length == 1 && hit(g, g.items.first)) g,
    ];
    if (singles.isNotEmpty) {
      groups.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 14, 6, 6),
          child: Row(
            children: [
              Icon(Icons.cell_tower_rounded, size: 15, color: l.accent),
              const SizedBox(width: 6),
              Text(
                'FUNKBETRIEB',
                style: TextStyle(fontSize: 11, letterSpacing: 1.1, fontWeight: FontWeight.w800, color: l.textDim),
              ),
            ],
          ),
        ),
      );
      groups.add(
        Glass(
          radius: 16,
          padding: EdgeInsets.zero,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Column(
              children: [for (var n = 0; n < singles.length; n++) row(singles[n], singles[n].items.first, last: n == singles.length - 1)],
            ),
          ),
        ),
      );
    }
    for (final g in settingsTree) {
      if (g.items.length == 1) continue;
      final items = g.items.where((i) => hit(g, i)).toList();
      if (items.isEmpty) continue;
      groups.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 14, 6, 6),
          child: Row(
            children: [
              Icon(g.icon, size: 15, color: _groupColors[g.key] ?? l.accent),
              const SizedBox(width: 6),
              Text(
                g.label.toUpperCase(),
                style: TextStyle(fontSize: 11, letterSpacing: 1.1, fontWeight: FontWeight.w800, color: l.textDim),
              ),
            ],
          ),
        ),
      );
      groups.add(
        Glass(
          radius: 16,
          padding: EdgeInsets.zero,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Column(children: [for (var n = 0; n < items.length; n++) row(g, items[n], last: n == items.length - 1)]),
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        // Suche
        Container(
          decoration: BoxDecoration(
            color: l.inputBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: l.glassBorder),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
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
            ],
          ),
        ),
        ...groups,
        if (groups.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Nichts gefunden für „$query“.',
              textAlign: TextAlign.center,
              style: TextStyle(color: l.textDim),
            ),
          ),
      ],
    );
  }

  Widget _grid(List<Widget> children, {double min = 320}) => LayoutBuilder(
    builder: (_, c) {
      final cols = (c.maxWidth / min).floor().clamp(1, 3);
      final w = (c.maxWidth - (cols - 1) * 16) / cols;
      return Wrap(
        spacing: 16,
        runSpacing: 14,
        children: [for (final ch in children) SizedBox(width: w, child: ch)],
      );
    },
  );

  Widget _note(N8Look l, String text, {N8Tone tone = N8Tone.info}) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      color: toneColor(tone).withValues(alpha: .12),
      border: Border.all(color: toneColor(tone).withValues(alpha: .4)),
    ),
    child: Text(text, style: TextStyle(fontSize: 12.5, height: 1.45, color: l.text)),
  );

  /// Sammelseiten: je Bereich eine Seite mit aufklappbaren Abschnitten statt vieler Unterpunkte.
  Widget _section(BuildContext context, N8Look l) {
    final narrow = MediaQuery.sizeOf(context).width < 700;
    switch (active) {
      case 'account':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsSection(
              'account',
              'FRN-Konto',
              Icons.person_outline,
              'Rufzeichen, Name, E-Mail, Passwort, Ort',
              open: true,
              child: _part(context, l, 'account'),
            ),
            SettingsSection(
              'server',
              'Profile & Server',
              Icons.dns_outlined,
              'Server-Profile anlegen und wechseln, Server, Backup, Raum',
              open: !narrow,
              child: _part(context, l, 'server'),
            ),
            SettingsSection(
              'password',
              'Passwort anfordern',
              Icons.mark_email_read_outlined,
              'Neues FRN-Konto bzw. Passwort per E-Mail',
              open: !s.account.complete,
              child: _part(context, l, 'password'),
            ),
            SettingsSection(
              'sysman',
              'System Manager',
              Icons.hub_outlined,
              'Nur ändern, wenn euer Netz einen eigenen betreibt',
              open: false,
              child: _part(context, l, 'sysman'),
            ),
            SettingsSection(
              'aprs',
              'APRS-Position',
              Icons.satellite_alt_outlined,
              'GPS-Position smart melden, Server, SmartBeaconing',
              open: s.aprsOn && !narrow,
              child: AprsSettings(app),
            ),
          ],
        );
      case 'audio':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsSection(
              'test',
              'Schnelltest',
              Icons.play_circle_outline,
              'Kurz aufnehmen und abspielen, Testton',
              open: true,
              child: AudioLoopTest(app),
            ),
            SettingsSection(
              'output',
              'Wiedergabe',
              Icons.volume_up_outlined,
              'Ausgabegerät, Lautstärke, Töne',
              open: true,
              child: _part(context, l, 'output'),
            ),
            SettingsSection(
              'input',
              'Mikrofon',
              Icons.mic_none_rounded,
              'Eingabegerät, Verstärkung, Pegelregelung, Rauschsperre',
              open: true,
              child: _part(context, l, 'input'),
            ),
            SettingsSection(
              'btaudio',
              'Bluetooth-Audio',
              Icons.headset_mic_outlined,
              'Headsets und Lautsprecher, Ton bzw. Ton + Mikrofon',
              open: nativeBridge || app.demo,
              child: _BtAudioBlock(app, embedded: true),
            ),
          ],
        );
      case 'ptt':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsSection(
              'pttmode',
              'Sendetaste',
              Icons.touch_app_outlined,
              'Halten oder Umschalten, Sendezeitbegrenzung',
              open: true,
              child: _part(context, l, 'pttmode'),
            ),
            SettingsSection(
              'vox',
              'VOX (Senden per Stimme)',
              Icons.record_voice_over_outlined,
              s.vox ? (s.opMode == 'client' ? 'Ein – sendet, sobald ihr sprecht' : 'Ein – wirkt nur in der Betriebsart Client') : 'Aus',
              open: s.vox,
              child: _part(context, l, 'vox'),
            ),
            SettingsSection(
              'ble',
              'Bluetooth-Taste',
              Icons.bluetooth,
              'BLE-Tasten suchen und anlernen, Verhalten, Geräte',
              open: true,
              child: _part(context, l, 'ble'),
            ),
            if (Platform.isAndroid || app.demo)
              SettingsSection(
                'spp',
                'Lautsprechermikrofon (SPP)',
                Icons.settings_input_antenna_rounded,
                'Klassische Handmikrofone, die die PTT seriell melden (z. B. TIDRADIO)',
                open: !narrow,
                child: _SppBlock(app, embedded: true),
              ),
            if (s.bleDeviceId.isNotEmpty || app.demo)
              SettingsSection(
                'leds',
                'Status-LEDs',
                Icons.lightbulb_outline_rounded,
                'LED der Taste bzw. des Mikrofons bei Empfang und Senden',
                open: false,
                child: _BleLedBlock(app, embedded: true),
              ),
            if (Platform.isAndroid || app.demo)
              SettingsSection(
                'devled',
                'Status-LED des Geräts',
                Icons.emoji_objects_outlined,
                'LED am PoC-Funkgerät: Senden, Empfang, Bereitschaft – mit Test',
                open: app.pocActive && !narrow,
                child: DeviceLedBox(app),
              ),
            if (busylightSupported || app.demo)
              SettingsSection(
                'busylight',
                'Busylight (Kuando)',
                Icons.light_rounded,
                'USB-Statuslicht: Farbe je Zustand, Töne bei Nachrichten und Verbindungsverlust',
                open: app.busylight.devices.isNotEmpty && !narrow,
                child: BusylightBox(app),
              ),
            SettingsSection(
              'keys',
              'Tastatur, Medientasten & PoC',
              Icons.keyboard_outlined,
              'Tastatur-PTT anlernen, PoC-Funkgeräte',
              open: !narrow,
              child: _part(context, l, 'keys'),
            ),
          ],
        );
      case 'look':
        return LookSettings(app);
      case 'mode':
        return ModeSettings(app);
      case 'gateway':
        return GatewaySettings(
          app,
          onJump: () => setState(() {
            active = settingsPageFor(settingsJump ?? 'audio');
            settingsJump = null;
          }),
        );
      default:
        return _part(context, l, active);
    }
  }

  Widget _part(BuildContext context, N8Look l, String key) {
    switch (key) {
      case 'account':
        final a = s.account;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _note(
              l,
              'Diese Angaben meldet der Client beim FRN-Server an. Rufzeichen, Name, E-Mail und Passwort müssen zum '
              'FRN-Konto passen; ohne Konto erst unter „Passwort anfordern“ registrieren.',
            ),
            const SizedBox(height: 16),
            _grid([
              N8Field(
                label: 'Rufzeichen',
                icon: Icons.badge_outlined,
                value: a.callsign,
                hint: 'z. B. DO1ABC',
                callsign: true,
                onChanged: (v) {
                  a.callsign = v;
                  _save();
                },
              ),
              N8Field(
                label: 'Name',
                icon: Icons.person_outline,
                value: a.opName,
                hint: 'Vorname',
                onChanged: (v) {
                  a.opName = v;
                  _save();
                },
              ),
              N8Field(
                label: 'E-Mail (FRN-Konto)',
                icon: Icons.alternate_email,
                value: a.email,
                keyboard: TextInputType.emailAddress,
                onChanged: (v) {
                  a.email = v;
                  _save();
                },
              ),
              N8Field(
                label: 'FRN-Passwort',
                icon: Icons.key_outlined,
                value: a.password,
                password: true,
                help: 'Wird im Schlüsselbund des Systems gespeichert (Linux: in den Benutzereinstellungen).',
                onChanged: (v) {
                  a.password = v;
                  _save();
                },
              ),
              N8Field(
                label: 'Ort - Ortsteil',
                icon: Icons.location_on_outlined,
                value: a.city,
                hint: 'Minden - JO42',
                onChanged: (v) {
                  a.city = v;
                  _save();
                },
              ),
              N8Field(
                label: 'Land',
                icon: Icons.flag_outlined,
                value: a.country,
                hint: 'Germany',
                onChanged: (v) {
                  a.country = v;
                  _save();
                },
              ),
              N8Field(
                label: 'Band / Kanal',
                icon: Icons.settings_input_antenna,
                value: a.band,
                help: '„PC Only“ für den Client am Rechner/Handy.',
                onChanged: (v) {
                  a.band = v;
                  _save();
                },
              ),
              N8Field(
                label: 'Beschreibung',
                icon: Icons.notes,
                value: a.description,
                onChanged: (v) {
                  a.description = v;
                  _save();
                },
              ),
            ]),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                N8Button(
                  app.frn.online ? 'Neu verbinden' : 'Verbinden',
                  icon: Icons.power_settings_new,
                  kind: N8BtnKind.primary,
                  onPressed: a.complete ? () => app.connect() : null,
                ),
              ],
            ),
          ],
        );
      case 'password':
        return _PasswordRequest(app);
      case 'server':
        return _ServerSettings(app);
      case 'sysman':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _note(
              l,
              'Über den System Manager wird ein neues FRN-Konto registriert („Passwort anfordern“). '
              'Nur ändern, wenn euer Netz einen eigenen System Manager betreibt.',
            ),
            const SizedBox(height: 14),
            _grid([
              N8Field(
                label: 'System Manager (Domain)',
                icon: Icons.language,
                value: s.sysmanHost,
                onChanged: (v) {
                  s.sysmanHost = v.trim();
                  _save();
                },
              ),
              N8Field(
                label: 'Port',
                icon: Icons.numbers,
                value: '${s.sysmanPort}',
                keyboard: TextInputType.number,
                formatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (v) {
                  s.sysmanPort = int.tryParse(v) ?? 10025;
                  _save();
                },
              ),
            ]),
          ],
        );
      case 'output':
        return _AudioOut(app);
      case 'input':
        return _AudioIn(app);
      case 'pttmode':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Verhalten der Sendetaste (Bildschirm und Tastatur)', style: TextStyle(color: l.textDim, fontSize: 12.5)),
            const SizedBox(height: 10),
            N8Seg<PttMode>(
              items: const [(PttMode.hold, 'Halten zum Senden'), (PttMode.toggle, 'Umschalten (an/aus)')],
              value: s.pttMode,
              onChanged: (v) => setState(() {
                s.pttMode = v;
                _save();
              }),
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
          ],
        );
      case 'vox':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            N8Switch(
              label: 'VOX verwenden',
              help:
                  'Der Client sendet, sobald am Mikrofon gesprochen wird – ohne Taste. Standard: aus. Nur in der Betriebsart '
                  'Client (das Gateway hat eine eigene VOX). Während jemand anderes spricht und kurz danach löst die VOX nicht aus; '
                  'in QRL/QRT wird nicht gesendet. Am besten mit Headset, sonst kann Umgebungslärm auslösen.',
              value: s.vox,
              onChanged: (v) => setState(() {
                s.vox = v;
                _save();
                app.applyVox();
              }),
            ),
            if (s.vox) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  GwLed(
                    app.voxReady ? 'VOX bereit' : (s.opMode == 'client' ? 'VOX wartet auf Verbindung' : 'nur im Client-Betrieb'),
                    app.voxReady,
                    N8Colors.green,
                  ),
                  GwLed('Stimme erkannt', app.voxOpen, N8Colors.blue),
                  GwLed('Sendet per VOX', app.pttActive && app.pttSource == 'vox', N8Colors.red),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  SizedBox(
                    width: 120,
                    child: Text('Mikrofon-Pegel', style: TextStyle(fontSize: 12, color: l.textDim)),
                  ),
                  Expanded(child: LevelMeter(read: () => app.audio.lastMicRawDb, height: 12, segments: 36, showDb: true)),
                ],
              ),
              const SizedBox(height: 12),
              N8Slider(
                label: 'Schwelle',
                valueText: '${s.voxDb.round()} dBFS',
                value: s.voxDb,
                min: -70,
                max: -10,
                divisions: 60,
                help: 'Liegt das Mikrofon darüber, wird gesendet. Am Pegel einstellen: deutlich über dem Raumgeräusch, unter der Stimme.',
                onChanged: (v) => setState(() => s.voxDb = v),
                onChangeEnd: (_) => _save(),
              ),
              N8Slider(
                label: 'Ansprechzeit',
                valueText: '${s.voxAttackMs} ms',
                value: s.voxAttackMs.toDouble(),
                min: 20,
                max: 500,
                divisions: 24,
                help: 'So lange muss die Stimme anliegen – verhindert Auslösen durch Klicks und Klopfen.',
                onChanged: (v) => setState(() => s.voxAttackMs = v.round()),
                onChangeEnd: (_) => _save(),
              ),
              N8Slider(
                label: 'Haltezeit',
                valueText: '${(s.voxHangMs / 1000).toStringAsFixed(1)} s',
                value: s.voxHangMs.toDouble(),
                min: 300,
                max: 5000,
                divisions: 47,
                help: 'So lange wird nach dem letzten Wort weiter gesendet – überbrückt Sprechpausen.',
                onChanged: (v) => setState(() => s.voxHangMs = v.round()),
                onChangeEnd: (_) => _save(),
              ),
            ],
          ],
        );
      case 'keys':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            N8Switch(
              label: 'Tastatur-PTT',
              help: 'Taste halten bzw. drücken zum Senden – nicht beim Tippen im Chat.',
              value: s.keyboardPtt,
              onChanged: (v) => setState(() {
                s.keyboardPtt = v;
                _save();
              }),
            ),
            const SizedBox(height: 12),
            // 1.78.0: Wrap statt Row – auf PoC-Displays (240 px) lief die Zeile rechts über
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Taste:', style: TextStyle(color: l.textDim)),
                N8Chip(
                  app.learningKey ? 'Taste drücken …' : s.keyLabel,
                  tone: app.learningKey ? N8Tone.warn : N8Tone.info,
                  icon: Icons.keyboard,
                ),
                N8Button('Anlernen', icon: Icons.fiber_manual_record, onPressed: app.learningKey ? null : app.startKeyLearn),
              ],
            ),
            const SizedBox(height: 16),
            _note(
              l,
              'Bluetooth-Tasten, Headsets und Fernauslöser, die sich als Tastatur oder Medientaste melden (z. B. Lautstärke, '
              'Play/Pause, Headset-Taste), werden genauso angelernt: „Anlernen“ wählen und die Taste am Gerät drücken. '
              'Unter Android und iOS kommen Tastendrücke nur an, solange der N8 Client im Vordergrund ist. '
              'Android: Bluetooth-PTT-Tasten und Headset-Tasten besser unten mit „Taste anlernen“ anlernen – das wirkt auch '
              'im Hintergrund. Headset-Tasten (Play/Pause) schalten Senden mit einem kurzen Druck ein und wieder aus.',
            ),
            if (Platform.isAndroid || app.demo) ...[
              const SizedBox(height: 20),
              Text(
                'POC-FUNKGERÄTE (ANDROID)',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim),
              ),
              const SizedBox(height: 8),
              _PocDeviceBox(app, onChanged: () => setState(() {})),
              const SizedBox(height: 14),
              _note(
                l,
                'PoC-Geräte (z. B. Hytera, Inrico, Sonim, Runbo, Caltta, Zello-kompatible) melden die seitliche PTT-Taste oft als '
                'Systemnachricht statt als Tastendruck. Der N8 Client hört auf die bekannten Nachrichten – auch im Hintergrund. '
                'Meldet dein Gerät andere Namen, trage sie hier ein (mehrere durch Komma trennen).',
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (_, c) {
                  final w = c.maxWidth >= 640 ? (c.maxWidth - 16) / 2 : c.maxWidth;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                        width: w,
                        child: N8Field(
                          label: 'Zusätzliche Nachricht „gedrückt“',
                          hint: 'z. B. com.hersteller.ptt.down',
                          mono: true,
                          value: s.pocDown,
                          onChanged: (v) {
                            s.pocDown = v;
                            _save();
                          },
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: N8Field(
                          label: 'Zusätzliche Nachricht „losgelassen“',
                          hint: 'z. B. com.hersteller.ptt.up',
                          mono: true,
                          value: s.pocUp,
                          onChanged: (v) {
                            s.pocUp = v;
                            _save();
                          },
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: N8Field(
                          label: 'Zusätzliche PTT-Tastencodes',
                          hint: 'z. B. 634 (Hytera), s744 = Scancode, mehrere durch Komma',
                          mono: true,
                          value: s.pocKeys,
                          onChanged: (v) {
                            s.pocKeys = v;
                            _save();
                            unawaited(app.applyPocKeys());
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              // 1.78.0: Wrap statt Row – auf PoC-Displays liefen die Knöpfe rechts aus dem Bild
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  N8Button(
                    'Übernehmen',
                    icon: Icons.check,
                    onPressed: () {
                      unawaited(app.applyPocActions());
                      unawaited(app.applyPocKeys());
                    },
                  ),
                  N8Button(
                    app.pocLearning ? 'PTT drücken …' : 'Taste anlernen',
                    icon: Icons.fiber_manual_record,
                    onPressed: app.pocLearning ? null : app.startPocLearn,
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Text(
                      app.lastPocAction.isEmpty ? 'Noch keine PoC-Taste empfangen.' : 'Zuletzt empfangen: ${app.lastPocAction}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: l.textDim, fontFamily: n8Mono),
                    ),
                  ),
                ],
              ),
            ],
          ],
        );
      case 'ble':
        return _BleSettings(app);
      case 'update':
        return _UpdateSettings(app);
      case 'cache':
        return _CacheSettings(app);
      case 'perm':
        return _PermSettings(app);
      case 'background':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _note(
              l,
              'Der N8 Client bleibt verbunden, gibt Durchgänge wieder und reagiert auf die Bluetooth-PTT-Taste, auch wenn '
              'er nicht im Vordergrund ist – auch wenn Bildschirm oder Monitor ausgeschaltet sind.\n\n'
              '• Android: Vordergrunddienst mit Benachrichtigung „N8 Client verbunden“ (antippen öffnet die App). Für einen '
              'stabilen Betrieb die Akku-Optimierung für den N8 Client abschalten – das fragt der Client beim Einschalten nach.\n'
              '• iOS: Hintergrund-Audio – die App bleibt aktiv, solange sie verbunden ist und die Audioausgabe läuft. '
              'Wird sie in der App-Übersicht weggewischt, endet die Verbindung.\n'
              '• Windows, macOS, Linux: läuft weiter, wenn das Fenster minimiert oder verdeckt ist. Die Tastatur-PTT wirkt nur, '
              'solange das Fenster den Fokus hat; im Hintergrund die Bluetooth-Taste verwenden.',
            ),
            const SizedBox(height: 14),
            N8Switch(
              label: 'Im Hintergrund verbunden bleiben',
              help: app.background.running
                  ? 'Hintergrunddienst läuft'
                  : (app.frn.online ? 'Hintergrunddienst nicht aktiv' : 'startet beim Verbinden'),
              value: s.backgroundMode,
              onChanged: (v) async {
                await app.setBackgroundMode(v);
                if (mounted) setState(() {});
              },
            ),
            N8Switch(
              label: 'Ruhezustand verhindern, solange verbunden',
              help:
                  'Bildschirm bzw. Monitor darf ausgehen, der Rechner schläft aber nicht ein (Windows, macOS, Linux). '
                  '${app.sleepGuard.detail.isNotEmpty ? 'Aktiv: ${app.sleepGuard.detail}' : ''}',
              value: s.preventSleep,
              onChanged: (v) => setState(() {
                s.preventSleep = v;
                _save();
              }),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                N8Button(
                  'Akku-Optimierung abschalten',
                  icon: Icons.battery_saver_outlined,
                  onPressed: () async {
                    await app.background.requestBatteryExemption();
                    await app.checkPermissions();
                  },
                ),
              ],
            ),
          ],
        );
      case 'log':
        return _LogView(app);
      default:
        return _About(app);
    }
  }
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: N8Colors.blue.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: N8Colors.blue.withValues(alpha: .4)),
          ),
          child: Text(
            'Noch kein FRN-Konto? Der System Manager von FreeRadioNetwork schickt das Passwort per E-Mail. Benötigt werden '
            'Rufzeichen, Name, E-Mail, Ort in der Form „Ort - Ortsteil“, Land und Band („PC Only“). Die Angaben kommen aus '
            '„FRN-Konto“ und können hier direkt angepasst werden.',
            style: TextStyle(fontSize: 12.5, height: 1.45, color: l.text),
          ),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (_, c) {
            final w = c.maxWidth >= 680 ? (c.maxWidth - 16) / 2 : c.maxWidth;
            Widget f(Widget x) => SizedBox(width: w, child: x);
            void save() => unawaited(widget.app.saveSettings());
            return Wrap(
              spacing: 16,
              runSpacing: 14,
              children: [
                f(
                  N8Field(
                    label: 'Rufzeichen',
                    icon: Icons.badge_outlined,
                    value: a.callsign,
                    callsign: true,
                    onChanged: (v) {
                      a.callsign = v;
                      save();
                    },
                  ),
                ),
                f(
                  N8Field(
                    label: 'Name',
                    icon: Icons.person_outline,
                    value: a.opName,
                    onChanged: (v) {
                      a.opName = v;
                      save();
                    },
                  ),
                ),
                f(
                  N8Field(
                    label: 'E-Mail',
                    icon: Icons.alternate_email,
                    value: a.email,
                    onChanged: (v) {
                      a.email = v;
                      save();
                    },
                  ),
                ),
                f(
                  N8Field(
                    label: 'Ort - Ortsteil',
                    icon: Icons.location_on_outlined,
                    value: a.city,
                    hint: 'Minden - JO42',
                    onChanged: (v) {
                      a.city = v;
                      save();
                    },
                  ),
                ),
                f(
                  N8Field(
                    label: 'Land',
                    icon: Icons.flag_outlined,
                    value: a.country,
                    onChanged: (v) {
                      a.country = v;
                      save();
                    },
                  ),
                ),
                f(
                  N8Field(
                    label: 'Band / Kanal',
                    icon: Icons.settings_input_antenna,
                    value: a.band,
                    onChanged: (v) {
                      a.band = v;
                      save();
                    },
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            N8Button(
              busy ? 'Sende Anfrage …' : 'Passwort per E-Mail anfordern',
              icon: Icons.send_outlined,
              kind: N8BtnKind.primary,
              onPressed: busy
                  ? null
                  : () async {
                      setState(() => busy = true);
                      final r = await widget.app.requestFrnPassword();
                      if (!mounted) return;
                      setState(() => busy = false);
                      widget.app.log.add(r.ok ? 'info' : 'warn', 'Passwort anfordern: ${r.title}');
                      await showN8Dialog<void>(
                        this.context,
                        title: r.title,
                        subtitle: r.message,
                        body: (_) => Icon(
                          r.ok ? Icons.mark_email_read_outlined : Icons.error_outline,
                          size: 40,
                          color: r.ok ? N8Colors.green : N8Colors.orange,
                        ),
                      );
                    },
            ),
          ],
        ),
      ],
    );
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: N8Select<int>(
                label: 'Server-Profil',
                value: s.serverIndex,
                items: [for (var i = 0; i < s.servers.length; i++) (i, s.servers[i].label)],
                onChanged: (v) => setState(() {
                  s.serverIndex = v ?? 0;
                  save();
                }),
              ),
            ),
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: N8Button(
                'Neu',
                icon: Icons.add,
                onPressed: () => setState(() {
                  s.servers.add(ServerProfile(name: 'Neuer Server', host: '', backupHost: ''));
                  s.serverIndex = s.servers.length - 1;
                  save();
                }),
              ),
            ),
            const SizedBox(width: 6),
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: N8Button(
                'Löschen',
                icon: Icons.delete_outline,
                kind: N8BtnKind.danger,
                onPressed: s.servers.length < 2
                    ? null
                    : () => setState(() {
                        s.servers.removeAt(s.serverIndex);
                        s.serverIndex = 0;
                        save();
                      }),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (_, c) {
            final cols = c.maxWidth >= 680 ? 2 : 1;
            final w = (c.maxWidth - (cols - 1) * 16) / cols;
            Widget f(Widget x) => SizedBox(width: w, child: x);
            return Wrap(
              spacing: 16,
              runSpacing: 14,
              children: [
                f(
                  N8Field(
                    key: ValueKey('n${s.serverIndex}'),
                    label: 'Name',
                    icon: Icons.label_outline,
                    value: sv.name,
                    onChanged: (v) {
                      sv.name = v;
                      save();
                    },
                  ),
                ),
                f(
                  N8Field(
                    key: ValueKey('r${s.serverIndex}'),
                    label: 'Standard-Raum',
                    icon: Icons.meeting_room_outlined,
                    value: sv.room,
                    hint: 'z. B. Test',
                    help: 'Nach dem Verbinden lassen sich alle Räume links auswählen.',
                    onChanged: (v) {
                      sv.room = v;
                      save();
                    },
                  ),
                ),
                f(
                  N8Field(
                    key: ValueKey('h${s.serverIndex}'),
                    label: 'Server (Domain oder IP)',
                    icon: Icons.language,
                    value: sv.host,
                    onChanged: (v) {
                      sv.host = v.trim();
                      save();
                    },
                  ),
                ),
                f(
                  N8Field(
                    key: ValueKey('p${s.serverIndex}'),
                    label: 'Port',
                    icon: Icons.numbers,
                    value: '${sv.port}',
                    keyboard: TextInputType.number,
                    formatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (v) {
                      sv.port = int.tryParse(v) ?? 10024;
                      save();
                    },
                  ),
                ),
                f(
                  N8Field(
                    key: ValueKey('bh${s.serverIndex}'),
                    label: 'Backup-Server (Domain oder IP)',
                    icon: Icons.dns_outlined,
                    value: sv.backupHost,
                    help: 'Wird genutzt, wenn der Hauptserver nicht erreichbar ist. Meldet der Server selbst einen Backup-Server, hat dieser Vorrang.',
                    onChanged: (v) {
                      sv.backupHost = v.trim();
                      save();
                    },
                  ),
                ),
                f(
                  N8Field(
                    key: ValueKey('bp${s.serverIndex}'),
                    label: 'Backup-Port',
                    icon: Icons.numbers,
                    value: '${sv.backupPort}',
                    keyboard: TextInputType.number,
                    formatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (v) {
                      sv.backupPort = int.tryParse(v) ?? 10024;
                      save();
                    },
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        N8Switch(
          label: 'Beim Start automatisch verbinden',
          value: s.autoConnect,
          onChanged: (v) => setState(() {
            s.autoConnect = v;
            save();
          }),
        ),
        N8Switch(
          label: 'Auf Backup-Server ausweichen',
          value: s.useBackup,
          onChanged: (v) => setState(() {
            s.useBackup = v;
            save();
          }),
        ),
        N8Switch(
          label: 'Stationszahl je Raum vom Server-Dashboard holen',
          help: 'Für Server mit ADN-FRN-Dashboard (https://<server>/api/live) – zeigt, wo gerade etwas los ist. Nur verschlüsselt (HTTPS).',
          value: s.roomCountsFromDashboard,
          onChanged: (v) => setState(() {
            s.roomCountsFromDashboard = v;
            save();
          }),
        ),
        N8Switch(
          label: 'Am Server als N8-Client erkennbar sein',
          help:
              'Meldet Rufzeichen, App-Version, System und Betriebsart beim N8-Portal des Servers (https://<server>/api/n8/hello). '
              'Dafür zeigt die Stationsliste, wer Owner oder Admin ist und wer ebenfalls den N8-Client nutzt. Die FRN-Anmeldung bleibt unverändert. '
              '🔒 Nur verschlüsselt: HTTPS mit geprüftem Zertifikat, nie Klartext.',
          value: s.n8Hello,
          onChanged: (v) => setState(() {
            s.n8Hello = v;
            save();
            widget.app.n8HelloChanged();
          }),
        ),
        if (s.n8Hello) ...[
          ListenableBuilder(
            listenable: widget.app,
            builder: (context, _) {
              final app = widget.app;
              final t = app.helloAt;
              final info = !app.frn.online && !app.demo
                  ? 'Wird nach dem Verbinden gemeldet.'
                  : app.helloInfo.isEmpty
                  ? 'Noch nicht gemeldet.'
                  : '${app.helloInfo}${t == null ? '' : ' · ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}'}';
              return Padding(
                padding: const EdgeInsets.only(left: 4, top: 2, bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(app.helloOk ? Icons.check_circle : Icons.info_outline, size: 16, color: app.helloOk ? N8Colors.green : l.textDim),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(info, softWrap: true, style: TextStyle(fontSize: 12.5, color: app.helloOk ? l.text : l.textDim)),
                    ),
                  ],
                ),
              );
            },
          ),
          N8Field(
            label: 'N8-Portal-Adresse (leer = automatisch)',
            hint: 'https://www.example.org',
            help:
                'Nur nötig, wenn das Portal unter einer anderen Adresse als der FRN-Server läuft. Leer: https://<server>. '
                'Immer verschlüsselt – eine Adresse mit http:// wird auf https:// umgestellt.',
            icon: Icons.language,
            value: s.n8Portal,
            keyboard: TextInputType.url,
            onChanged: (v) {
              s.n8Portal = v.trim();
              save();
            },
          ),
        ],
        const SizedBox(height: 10),
        Text(
          'Verbunden mit: ${widget.app.frn.online ? '${widget.app.frn.connectedHost}:${widget.app.frn.connectedPort}' : '–'}',
          style: TextStyle(fontSize: 12.5, color: l.textDim),
        ),
      ],
    );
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        N8Select<int>(
          label: 'Ausgabegerät',
          value: btDropdownValue(widget.app, output: true, fallback: s.outputDevice),
          items: [(-1, 'Standard des Systems'), ...btDevItems(widget.app, output: true), for (final d in devs) (d.id, devLabel(d))],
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
        Row(
          children: [
            SizedBox(
              width: 90,
              child: Text('Pegel Empfang', style: TextStyle(fontSize: 12, color: l.textDim)),
            ),
            Expanded(child: LevelMeter(read: a.rx.current, showDb: true)),
          ],
        ),
        const SizedBox(height: 12),
        N8Switch(
          label: 'Freigabeton',
          help: 'Kurzer Ton, sobald der Server die Sendefreigabe erteilt.',
          value: s.grantBeep,
          onChanged: (v) => setState(() {
            s.grantBeep = v;
            unawaited(widget.app.saveSettings());
          }),
        ),
        N8Switch(
          label: 'Roger-Piep (nur lokal)',
          help: 'Ton beim Loslassen der Sendetaste.',
          value: s.rogerBeep,
          onChanged: (v) => setState(() {
            s.rogerBeep = v;
            unawaited(widget.app.saveSettings());
          }),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [N8Button('Geräte neu einlesen', icon: Icons.refresh, onPressed: () => setState(() => devs = a.outputDevices()))],
        ),
      ],
    );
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
    // 1.78.0: nicht mitten im Abbau des Baums benachrichtigen (Fehler „widget tree was locked“ beim Seitenwechsel)
    final app = widget.app;
    if (app.micTestRunning) scheduleMicrotask(() => unawaited(app.micTest(false)));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final s = widget.app.settings;
    final a = widget.app.audio;
    void save() => unawaited(widget.app.saveSettings());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        N8Select<int>(
          label: 'Mikrofon',
          value: btDropdownValue(widget.app, output: false, fallback: s.inputDevice),
          items: [(-1, 'Standard des Systems'), ...btDevItems(widget.app, output: false), for (final d in devs) (d.id, devLabel(d))],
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
        N8Switch(
          label: 'Automatische Pegelregelung (AGC)',
          help: 'Hält die Lautstärke gleichmäßig um −18 dBFS.',
          value: s.agc,
          onChanged: (v) => setState(() {
            s.agc = v;
            save();
          }),
        ),
        N8Switch(
          label: 'Rauschsperre',
          help: 'Sehr leise Signale (Lüfter, Rauschen) werden stummgeschaltet.',
          value: s.noiseGate,
          onChanged: (v) => setState(() {
            s.noiseGate = v;
            save();
          }),
        ),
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
        if (Platform.isAndroid || widget.app.demo)
          N8Switch(
            label: 'Robuster Aufnahmemodus (Android)',
            help:
                'Nimmt über OpenSL mit Sprach-Voreinstellung auf statt über AAudio. Hilft, wenn das Mikrofon ab und zu '
                'stumm bleibt (z. B. bei Google Pixel). Schaltet sich selbst ein, wenn das Mikrofon zweimal kurz hintereinander '
                'nicht startet.',
            value: s.micCompat,
            onChanged: (v) async {
              setState(() => s.micCompat = v);
              widget.app.audio.androidCompat = v;
              save();
              await widget.app.audio.restartInput(v ? 'robuster Aufnahmemodus' : 'Standard-Aufnahmemodus');
              if (mounted) setState(() {});
            },
          ),
        const SizedBox(height: 14),
        Glass(
          blur: false,
          padding: const EdgeInsets.all(14),
          radius: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'Mikrofon-Test',
                    style: TextStyle(fontWeight: FontWeight.w700, color: l.text),
                  ),
                  const Spacer(),
                  N8Button(
                    widget.app.micTestRunning ? 'Test beenden' : 'Test starten',
                    small: true,
                    icon: widget.app.micTestRunning ? Icons.stop : Icons.play_arrow,
                    kind: widget.app.micTestRunning ? N8BtnKind.danger : N8BtnKind.normal,
                    onPressed: () => setState(() => widget.app.micTest(!widget.app.micTestRunning)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              LevelMeter(read: a.mic.current, height: 14, segments: 40, showDb: true),
              const SizedBox(height: 6),
              Text(
                'Gut: Sprache zwischen −24 und −12 dBFS, nicht dauerhaft im roten Bereich.',
                style: TextStyle(fontSize: 11.5, color: l.textDim),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [N8Button('Geräte neu einlesen', icon: Icons.refresh, onPressed: () => setState(() => devs = a.inputDevices()))],
        ),
      ],
    );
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: N8Colors.blue.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: N8Colors.blue.withValues(alpha: .4)),
          ),
          child: Text(
            'BLE-Tasten (Zello-kompatibel, Lenkrad-PTT, TIDRADIO „TID-PTT…“): „Geräte suchen“, „Anlernen“ und die Taste einmal '
            'drücken. Klassische Lautsprechermikrofone stehen unter „Lautsprechermikrofon (SPP)“, Tastatur- und Medientasten '
            'unter „Tastatur, Medientasten & PoC“. Meldet sich eine Taste beim Anlernen als Tastatur- oder Headset-Taste, übernimmt '
            'der Client sie dort automatisch (Android). Den Ton eines Bluetooth-Mikrofons stellt ihr unter Audio → Bluetooth-Audio ein.',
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
          onChanged: (v) => setState(() {
            s.blePttMode = v;
            unawaited(app.saveSettings());
          }),
        ),
        const SizedBox(height: 10),
        N8Switch(
          label: 'PTT-Taste auf dem Bildschirm ausblenden, solange die Bluetooth-Taste verbunden ist',
          help:
              'Handy und Tablet zeigen stattdessen Leistungswerte und Grafen (Antwortzeit, Jitter, Verlust, Qualität). '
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
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  N8Button('Akku lesen', small: true, icon: Icons.battery_std_outlined, onPressed: () => app.ble.readBattery()),
                  if (app.ble.model.isNotEmpty) N8Chip('Modell ${app.ble.model}', small: true),
                  if (app.ble.connectedSince != null) N8Chip('verbunden seit ${hhmm(app.ble.connectedSince!)}', small: true),
                ],
              ),
            ),
        ],
        if (s.bleDeviceId.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'Angelernt: Dienst ${s.bleService} · Merkmal ${s.bleCharacteristic} · gedrückt ${s.blePressedHex} · los ${s.bleReleasedHex}',
            style: TextStyle(fontFamily: n8Mono, fontSize: 11, color: l.textDim),
          ),
        ],
        const SizedBox(height: 16),
        // 1.78.0: Wrap statt Row – schmale Displays (PoC) liefen rechts über
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            N8Button(
              scanning ? 'Suche läuft …' : 'Geräte suchen',
              icon: Icons.bluetooth_searching,
              kind: N8BtnKind.primary,
              onPressed: scanning
                  ? null
                  : () async {
                      setState(() {
                        scanning = true;
                        found = [];
                      });
                      final r = await app.ble.scan(
                        onUpdate: (f) {
                          if (mounted) setState(() => found = f);
                        },
                      );
                      if (mounted) {
                        setState(() {
                          scanning = false;
                          found = r;
                        });
                      }
                    },
            ),
            if (learnStatus.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Text(
                  learnStatus,
                  style: TextStyle(color: N8Colors.amber, fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        for (final d in found.take(30))
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Icon(d.paired ? Icons.bluetooth_connected : Icons.bluetooth, size: 18, color: d.paired ? l.accent : l.textDim),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    d.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: l.text, fontWeight: FontWeight.w600),
                  ),
                ),
                if (d.paired)
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: N8Chip('gekoppelt', small: true, tone: N8Tone.info),
                  ),
                Text(
                  '${d.rssi} dBm',
                  style: TextStyle(fontFamily: n8Mono, fontSize: 11.5, color: l.textDim),
                ),
                const SizedBox(width: 10),
                N8Button(
                  learning == d.id ? 'lerne …' : 'Anlernen',
                  small: true,
                  icon: Icons.fiber_manual_record,
                  onPressed: learning.isNotEmpty
                      ? null
                      : () async {
                          setState(() => learning = d.id);
                          // 1.81.0/1.82.0: BLE-Meldung oder Tastatur-/Medientaste (siehe AppController)
                          learnStatus = await app.learnBluetoothButton(
                            d.id,
                            d.name,
                            progress: (p) {
                              if (mounted) setState(() => learnStatus = p);
                            },
                          );
                          if (mounted) setState(() => learning = '');
                        },
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ThemeSettings extends StatelessWidget {
  final AppController app;
  const _ThemeSettings(this.app);
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final s = app.settings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'FARBPROFIL',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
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
                    gradient: LinearGradient(
                      colors: [p.background, Color.lerp(p.background, p.glow1, .45)!],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    border: Border.all(
                      color: s.preset == p.key ? l.accent : Colors.grey.withValues(alpha: .35),
                      width: s.preset == p.key ? 2 : 1,
                    ),
                    boxShadow: s.preset == p.key
                        ? [BoxShadow(color: l.accent.withValues(alpha: .35), blurRadius: 18, offset: const Offset(0, 6))]
                        : null,
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        top: 0,
                        right: 0,
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: [p.accent, p.accent2]),
                            border: Border.all(color: Colors.white.withValues(alpha: .5), width: 2),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.bottomLeft,
                        child: Text(
                          p.name,
                          style: TextStyle(color: p.text, fontWeight: FontWeight.w600, fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          'SCHRIFT',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f.name,
                        style: TextStyle(
                          fontFamily: f.family.isEmpty ? null : f.family,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: l.text,
                        ),
                      ),
                      Text(
                        'DO1ABC · Raum Nachtschicht',
                        style: TextStyle(
                          fontFamily: f.family.isEmpty ? null : f.family,
                          fontSize: 13.5,
                          color: l.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(f.note, style: TextStyle(fontSize: 11, color: l.textDim)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ System
String _shortcutHelp(AppController app, InstallSource? pkg) {
  if (pkg != null) return 'Aus – Menü-Eintrag und Icon gehören zum ${InstallSource.labelFor(pkg.kind)}, ${pkg.hint.name} pflegt sie.';
  final what = Platform.isWindows
      ? 'Legt beim Start die Verknüpfung „N8 Client“ im Startmenü (mit Icon) neu an, wenn sie fehlt oder ins Leere zeigt; '
            'eine kaputte Desktop-Verknüpfung wird mit repariert.'
      : Platform.isMacOS
      ? 'Meldet, wenn die App nicht unter „Programme“ liegt und deshalb im Launchpad fehlt.'
      : 'Prüft beim Start Menü-Eintrag (GNOME, KDE, XFCE …) und das komplette Icon-Set und legt fehlende Teile neu an.';
  final st = app.shortcut;
  final now = st == null
      ? ''
      : ' Zuletzt: ${st.ok ? st.text : st.toString()}${app.shortcutRepaired.isNotEmpty && st.ok ? ' – repariert' : ''}.';
  return '$what$now';
}

class _UpdateSettings extends StatelessWidget {
  final AppController app;
  const _UpdateSettings(this.app);
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final r = app.latest;
    final asset = r?.assetForPlatform();
    final pkg = SelfUpdater.source; // über eine Paketquelle installiert → kein Selbst-Update
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            N8Chip(
              'Installiert: ${app.version}${app.build.isNotEmpty ? ' (${app.build})' : ''}',
              tone: N8Tone.info,
              icon: Icons.inventory_2_outlined,
            ),
            N8Chip(
              app.updateStatus.isEmpty ? 'noch nicht geprüft' : app.updateStatus,
              tone: app.updateAvailable ? N8Tone.warn : N8Tone.ok,
              icon: app.updateWaitsForWlan
                  ? Icons.signal_cellular_alt
                  : app.updateAvailable
                  ? Icons.new_releases_outlined
                  : Icons.check_circle_outline,
            ),
            if (app.settings.updateWifiOnly && app.net.kind != NetKind.unknown)
              N8Chip(
                'Verbindung: ${app.net.label}',
                tone: app.net.freeForUpdates ? N8Tone.ok : N8Tone.warn,
                icon: switch (app.net.kind) {
                  NetKind.wifi => Icons.wifi,
                  NetKind.ethernet => Icons.settings_ethernet,
                  NetKind.cellular => Icons.signal_cellular_alt,
                  _ => Icons.portable_wifi_off,
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        _HardwareCard(app),
        const SizedBox(height: 14),
        N8Switch(
          label: 'Stündlich nach Updates suchen (zur vollen Stunde)',
          value: app.settings.updateCheck,
          onChanged: (v) {
            app.settings.updateCheck = v;
            unawaited(app.saveSettings());
          },
        ),
        N8Switch(
          label: 'Updates automatisch laden und installieren',
          help: pkg != null
              ? 'Aus – über ${InstallSource.labelFor(pkg.kind)} installiert, die Updates bringt ${pkg.hint.name}.'
              : 'Lädt neue Versionen selbst und installiert sie in einem ruhigen Moment (niemand spricht, 2 Minuten Pause). '
                    'Danach startet der Client neu und verbindet sich wieder. Android fragt einmal zur Bestätigung; iOS nur über den Link.',
          value: pkg == null && app.settings.autoUpdate,
          onChanged: pkg != null
              ? null
              : (v) {
                  app.settings.autoUpdate = v;
                  unawaited(app.saveSettings());
                },
        ),
        N8Switch(
          label: 'Updates nur über WLAN oder LAN laden',
          help:
              'Über Mobilfunk und getaktete Verbindungen (z. B. Handy-Hotspot, als „getaktet“ markiertes Netz) lädt der '
              'Client keine Updates, sondern wartet, bis wieder WLAN oder LAN da ist. Die Suche nach neuen Versionen braucht '
              'nur wenige Kilobyte und läuft weiter. „Jetzt aktualisieren“ fragt über Mobilfunk vorher nach.',
          value: app.settings.updateWifiOnly,
          onChanged: pkg != null ? null : (v) => unawaited(app.setUpdateWifiOnly(v)),
        ),
        if (MenuShortcut.supported)
          N8Switch(
            label: Platform.isMacOS ? 'Launchpad-Eintrag prüfen' : 'Startmenü-Verknüpfung mit Icon reparieren',
            help: _shortcutHelp(app, pkg),
            value: pkg == null && app.settings.autoShortcut,
            onChanged: pkg != null ? null : (v) => unawaited(app.setAutoShortcut(v)),
          ),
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
        if (pkg != null) ...[
          const SizedBox(height: 10),
          _Hint(
            l,
            N8Colors.blue,
            Icons.inventory_2_outlined,
            'Installiert über eine Paketquelle: ${pkg.label}.\n'
            'Das eingebaute Selbst-Update ist deshalb aus – neue Versionen bringt ${pkg.hint.name} zusammen mit den übrigen '
            'Programmen${pkg.n8Repo ? ' (N8-Paketquelle)' : ''}. Der Client sucht weiter nach neuen Versionen und sagt Bescheid.\n'
            '${pkg.hint.command.startsWith('Update über') ? pkg.hint.command : 'Von Hand: ${pkg.hint.command}'}',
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
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            N8Button('Jetzt prüfen', icon: Icons.refresh, onPressed: () => app.checkUpdate(manual: true)),
            if (app.keyMismatch != null && app.keyMismatchSaved.isEmpty)
              N8Button(
                'APK unter Downloads sichern',
                icon: Icons.save_alt,
                onPressed: () async {
                  app.keyMismatchSaved = await app.updater.saveApkToDownloads();
                  app.notify();
                },
              ),
            if (app.keyMismatch != null)
              N8Button('App deinstallieren', icon: Icons.delete_outline, kind: N8BtnKind.danger, onPressed: app.updater.uninstallSelf),
            if (app.keyMismatch != null)
              const SizedBox.shrink()
            else if (app.updateAvailable && app.updater.readyPath != null)
              N8Button(
                'Jetzt installieren und neu starten',
                icon: Icons.system_update_alt,
                kind: N8BtnKind.primary,
                onPressed: app.installUpdate,
              )
            else if (app.updateAvailable && SelfUpdater.supported && asset != null)
              N8Button(
                app.updater.busy ? 'Lädt …' : 'Jetzt aktualisieren',
                icon: Icons.download,
                kind: N8BtnKind.primary,
                onPressed: app.updater.busy
                    ? null
                    : () async {
                        var force = false;
                        if (await app.updateBlockedByNet()) {
                          if (!context.mounted) return;
                          force = await _confirmMobileUpdate(context, app) == true;
                          if (!force) return;
                        }
                        await app.downloadUpdate(force: force);
                        await app.installUpdate();
                      },
              )
            else if (app.updateAvailable && pkg == null)
              N8Button(
                'Herunterladen',
                icon: Icons.download,
                kind: N8BtnKind.primary,
                onPressed: () => launchUrl(Uri.parse(asset ?? r!.htmlUrl), mode: LaunchMode.externalApplication),
              ),
            N8Button(
              'Alle Versionen',
              icon: Icons.open_in_new,
              onPressed: () => launchUrl(Uri.parse('$repoUrl/releases'), mode: LaunchMode.externalApplication),
            ),
          ],
        ),
        if (r != null && r.body.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Änderungen in ${r.version}',
            style: TextStyle(fontWeight: FontWeight.w700, color: l.text),
          ),
          const SizedBox(height: 6),
          ReleaseNotes(r.body),
        ],
      ],
    );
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
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.only(top: 5), child: StatusDot(tone, size: 9)),
            const SizedBox(width: 10),
            Expanded(
              child: Wrap(
                spacing: 10,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 190,
                    child: Text(
                      p.label,
                      style: TextStyle(fontWeight: FontWeight.w700, color: l.text),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Text(p.detail, style: TextStyle(fontSize: 12.5, color: p.ok ? l.textDim : l.text, height: 1.35)),
                  ),
                ],
              ),
            ),
            if (!p.ok && p.fixable && !p.info) ...[
              const SizedBox(width: 8),
              N8Button(
                p.action ?? 'Beheben',
                small: true,
                icon: Icons.build_outlined,
                onPressed: app.permBusy ? null : () => app.fixPermission(p.key),
              ),
            ],
          ],
        ),
      );
    }

    Widget head(String t) => Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Text(
        t,
        style: TextStyle(fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: l.textDim),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            N8Button(
              app.permBusy ? 'Läuft …' : 'Prüfen und korrigieren',
              icon: Icons.build_circle_outlined,
              kind: N8BtnKind.primary,
              onPressed: app.permBusy ? null : app.fixPermissions,
            ),
            N8Button('Nur prüfen', icon: Icons.fact_check_outlined, onPressed: app.permBusy ? null : app.checkPermissions),
            if (app.permCheckedAt != null) Text('geprüft ${hhmm(app.permCheckedAt!)}', style: TextStyle(fontSize: 12, color: l.textDim)),
          ],
        ),
        if (app.permMessages.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (final m in app.permMessages) Text('• $m', style: TextStyle(fontSize: 12.5, color: l.accent, height: 1.4)),
        ],
      ],
    );
  }
}

class _LogView extends StatelessWidget {
  final AppController app;
  const _LogView(this.app);
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final e = app.log.entries.reversed.take(200).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            N8Button(
              'Kopieren',
              small: true,
              icon: Icons.copy,
              onPressed: () => Clipboard.setData(ClipboardData(text: app.log.export())),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (e.isEmpty) Text('Keine Einträge.', style: TextStyle(color: l.textDim)),
        for (final x in e)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${x.time.hour.toString().padLeft(2, '0')}:${x.time.minute.toString().padLeft(2, '0')}:${x.time.second.toString().padLeft(2, '0')}',
                  style: TextStyle(fontFamily: n8Mono, fontSize: 11.5, color: l.textDim),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: StatusDot(x.level == 'error' ? N8Tone.bad : (x.level == 'warn' ? N8Tone.warn : N8Tone.info)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SelectableText(x.text, style: TextStyle(fontSize: 12.5, color: l.text)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _About extends StatelessWidget {
  final AppController app;
  const _About(this.app);
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const N8Logo(size: 72),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GradientText(
                    'N8 Client',
                    gradient: l.titleGradient,
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'FRN-Client für Windows, macOS, Linux, Android und iOS · Version ${app.version}',
                    style: TextStyle(color: l.textDim),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'Teil der N8schicht-Familie (DMR Die N8schicht, ADN FRN Server, N8 Crosslink, N8-HotSpot). Sprechen, chatten und '
          'moderieren auf FreeRadioNetwork-Servern. GSM-06.10-Codec in reinem Dart nach libgsm (TU Berlin). Schriften unter '
          'der SIL Open Font License.',
          style: TextStyle(color: l.text, height: 1.5),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            N8Button(
              'Projekt auf GitHub',
              icon: Icons.open_in_new,
              onPressed: () => launchUrl(Uri.parse(repoUrl), mode: LaunchMode.externalApplication),
            ),
            N8Button(
              'Lizenzen',
              icon: Icons.gavel_outlined,
              onPressed: () => showLicensePage(context: context, applicationName: 'N8 Client', applicationVersion: app.version),
            ),
            // ⚖️ Impressum & Datenschutz (N8 Legal – gleiche Angaben wie in allen N8schicht-Systemen)
            N8Button('Impressum', icon: Icons.balance_outlined, onPressed: () => showLegal(context, false)),
            N8Button('Datenschutz', icon: Icons.privacy_tip_outlined, onPressed: () => showLegal(context, true)),
          ],
        ),
      ],
    );
  }
}

/// ⚖️ Impressum bzw. Datenschutzerklärung der App als Fenster (Texte: lib/core/legal.dart).
/// Rückfrage vor einem Update über Mobilfunk bzw. eine getaktete Verbindung.
Future<bool?> _confirmMobileUpdate(BuildContext context, AppController app) {
  final mb = app.updateSize > 0 ? ' (etwa ${(app.updateSize / 1e6).round()} MB)' : '';
  return showN8Dialog<bool>(
    context,
    title: 'Update über ${app.net.kind == NetKind.cellular ? 'Mobilfunk' : 'getaktete Verbindung'}?',
    subtitle: 'Gerade verbunden über: ${app.net.label}',
    body: (ctx) => Text(
      'Eingestellt ist „Updates nur über WLAN oder LAN“. Version ${app.latest?.version ?? ''}$mb trotzdem jetzt '
      'über diese Verbindung laden? Ohne Bestätigung lädt der Client das Update automatisch, sobald wieder WLAN oder LAN da ist.',
      style: TextStyle(color: N8Scope.of(context).textDim, height: 1.45),
    ),
    actions: (ctx) => [
      N8Button('Auf WLAN warten', onPressed: () => Navigator.pop(ctx, false)),
      N8Button('Trotzdem laden', icon: Icons.download, kind: N8BtnKind.primary, onPressed: () => Navigator.pop(ctx, true)),
    ],
  );
}

Future<void> showLegal(BuildContext context, bool privacy) => showN8Dialog<void>(
  context,
  title: privacy ? 'Datenschutz' : 'Impressum',
  width: 620,
  body: (_) => ReleaseNotes((privacy ? clientDatenschutz : legalImpressum('N8 Client')).replaceFirst(RegExp(r'^# .*\n+'), '')),
);

final String clientDatenschutz = legalDatenschutz(
  'N8 Client',
  extra: const [
    '## Zwischenspeicher und Anmeldedaten\nFRN-Zugangsdaten, Profile und Einstellungen liegen in den App-Einstellungen; Avatare, Talkgroup-Namen und Statistiken in einer '
        'lokalen SQLite-Datenbank, die verschlüsselt werden kann (System → Daten & Cache). Aufbewahrung und Löschen stellst du dort selbst ein.',
    '## Profilbilder (FreeRadioID.net)\nProfilbilder und DMR-ID-Daten lädt die App von FreeRadioID.net; dabei erhält FreeRadioID.net deine IP-Adresse.',
    '## Erkennung im N8-Portal\nNach der Anmeldung meldet sich die App beim Portal desselben Servers (falls vorhanden) mit Rufzeichen, Raum, App-Version, '
        'Betriebssystem und Betriebsart, damit andere dort sehen, wer den N8 Client nutzt.',
    '## FRN-Passwort anfordern\nNur wenn du „Passwort anfordern“ benutzt: Rufzeichen, Name, E-Mail-Adresse und Ort gehen an den FRN System Manager '
        '(freeradionetwork), der das Passwort per E-Mail schickt.',
    '## Updates\nDie App fragt bei GitHub (GitHub Inc., USA) nach neuen Versionen und lädt Updates von dort; dabei erhält GitHub deine IP-Adresse.',
  ],
);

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
    final pickedMedia =
        !s.btAudioRoute && s.btMedia && (s.btMediaAddress.isNotEmpty ? s.btMediaAddress.toUpperCase() == d.address : d.media);
    final status = [if (d.voice) 'Ton + Mikrofon aktiv', if (d.media && !d.voice) 'Ton aktiv'];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: (pickedVoice || pickedMedia ? l.accent : Colors.white).withValues(alpha: pickedVoice || pickedMedia ? .10 : .03),
        border: Border.all(color: pickedVoice || pickedMedia ? l.accent.withValues(alpha: .7) : l.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  d.canVoice ? Icons.headset_mic_outlined : Icons.headphones_outlined,
                  size: 20,
                  color: d.voice || d.media ? l.accent : l.textDim,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.name,
                      softWrap: true,
                      style: TextStyle(color: l.text, fontWeight: FontWeight.w700, fontSize: 14.5, height: 1.25),
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (d.profileText.isNotEmpty) N8Chip(d.profileText, small: true),
                        for (final t in status) N8Chip(t, small: true, tone: N8Tone.ok, icon: Icons.graphic_eq),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (d.battery >= 0)
                BatteryGauge(d.battery, color: d.battery <= 15 ? N8Colors.red : (d.battery <= 35 ? N8Colors.amber : N8Colors.green))
              else
                Text('Akku –', style: TextStyle(fontSize: 12, color: l.textDim)),
            ],
          ),
          if (mobile) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (d.canMedia)
                  N8Button(
                    pickedMedia ? 'Ton hier ✓' : 'Ton hier (Medien)',
                    small: true,
                    icon: Icons.music_note_outlined,
                    kind: pickedMedia ? N8BtnKind.primary : N8BtnKind.normal,
                    onPressed: () => app.setBtMedia(d.address, d.name),
                  ),
                if (d.canVoice)
                  N8Button(
                    pickedVoice ? 'Ton + Mikrofon hier ✓' : 'Ton + Mikrofon hier',
                    small: true,
                    icon: Icons.mic_none_rounded,
                    kind: pickedVoice ? N8BtnKind.primary : N8BtnKind.normal,
                    onPressed: () => app.setBtVoice(d.address, d.name),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Bluetooth-Audio: verbundene Headsets/Lautsprecher mit Akku, aktuelle Route, Mikrofon über das Headset.
class _BtAudioBlock extends StatelessWidget {
  final AppController app;
  final bool embedded;
  const _BtAudioBlock(this.app, {this.embedded = false});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final bt = app.btAudio;
    final mobile = Platform.isAndroid || Platform.isIOS;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!embedded)
          Row(
            children: [
              Icon(Icons.headset_mic_outlined, size: 18, color: l.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Bluetooth-Audio',
                  style: TextStyle(fontWeight: FontWeight.w700, color: l.text),
                ),
              ),
              if (nativeBridge) N8Button('Aktualisieren', small: true, icon: Icons.refresh, onPressed: bt.refresh),
            ],
          )
        else if (nativeBridge)
          Align(
            alignment: Alignment.centerRight,
            child: N8Button('Aktualisieren', small: true, icon: Icons.refresh, onPressed: bt.refresh),
          ),
        const SizedBox(height: 8),
        // nur verbundene, aktive Bluetooth-Audio-Geräte – je Gerät eine Karte mit Auswahl für Ton bzw. Ton + Mikrofon
        if (btDevicesFor(app).isEmpty)
          Text(
            mobile
                ? 'Kein Bluetooth-Audiogerät verbunden. Headset einschalten und in den Bluetooth-Einstellungen verbinden.'
                : 'Bluetooth-Headsets erscheinen oben in der Geräteliste, sobald sie verbunden sind.',
            style: TextStyle(fontSize: 12.5, color: l.textDim, height: 1.4),
          ),
        for (final d in btDevicesFor(app)) _BtDeviceCard(app, d),
        if (app.btHint.isNotEmpty && !btDevicesFor(app).any((d) => d.media && d.address == app.settings.btMediaAddress.toUpperCase()))
          Padding(padding: const EdgeInsets.only(bottom: 8), child: _Hint(l, N8Colors.amber, Icons.touch_app_outlined, app.btHint)),
        if (mobile || app.demo) ...[
          const SizedBox(height: 8),
          Text(
            'Bluetooth-Modus',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: l.text),
          ),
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
            Row(
              children: [
                Icon(
                  bt.micOverBt ? Icons.check_circle : Icons.error_outline,
                  size: 16,
                  color: bt.micOverBt ? N8Colors.green : N8Colors.amber,
                ),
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
              ],
            ),
          ],
          if (app.settings.btAudioRoute && Platform.isAndroid) ...[
            const SizedBox(height: 10),
            N8Switch(
              label: 'Sprachverbindung nur bei Bedarf (wenig Bluetooth-Verkehr)',
              help:
                  'Die Verbindung zum Headset-Mikrofon bzw. -Hörer wird erst beim ersten Empfangspaket oder beim Drücken der PTT '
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
      ],
    );
    if (embedded) return body;
    return Glass(blur: false, radius: 16, padding: const EdgeInsets.all(14), child: body);
  }
}

/// Gerätename mit Kennzeichnung für Bluetooth und Standard.
String devLabel(AudioDevice d) => '${d.name}${looksBluetooth(d.name) ? ' · Bluetooth' : ''}${d.isDefault ? ' (Standard)' : ''}';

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
      out.add(
        BtChoice(
          _btId('voice', d.address),
          '${d.name}\nBluetooth · ${output ? 'Freisprechen: Ton und Mikrofon' : 'Mikrofon des Geräts (Freisprechen)'}${bat(d)}',
          'voice',
          d.address,
          d.name,
        ),
      );
    }
  }
  // Sprechgeräte, die Android meldet, aber (noch) nicht in der Geräteliste stehen
  if (!app.demo) {
    for (final v in app.btAudio.voice) {
      if (out.any((c) => c.kind == 'voice' && c.address == v.address)) continue;
      out.add(
        BtChoice(
          _btId('voice', v.address),
          '${v.name}\nBluetooth · ${output ? 'Freisprechen: Ton und Mikrofon' : 'Mikrofon des Geräts (Freisprechen)'}',
          'voice',
          v.address,
          v.name,
        ),
      );
    }
  }
  return out;
}

List<(int, String)> btDevItems(AppController app, {required bool output}) => [
  for (final c in btChoices(app, output: output)) (c.id, c.label),
];

/// Wert der Gerätelisten passend zur Bluetooth-Wahl.
int btDropdownValue(AppController app, {required bool output, required int fallback}) {
  final ch = btChoices(app, output: output);
  if (ch.isEmpty) return fallback;
  final s = app.settings;
  if (s.btAudioRoute) {
    final want = s.btVoiceAddress.isNotEmpty ? s.btVoiceAddress : app.btAudio.commAddress;
    final c =
        ch.where((c) => c.kind == 'voice' && c.address == want.toUpperCase()).firstOrNull ?? ch.where((c) => c.kind == 'voice').firstOrNull;
    if (c != null) return c.id;
  }
  if (output && s.btMedia) {
    final active = btDevicesFor(app).where((d) => d.media).firstOrNull?.address ?? '';
    final want = s.btMediaAddress.isNotEmpty ? s.btMediaAddress : active;
    final c =
        ch.where((c) => c.kind == 'media' && c.address == want.toUpperCase()).firstOrNull ?? ch.where((c) => c.kind == 'media').firstOrNull;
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
        out.add(
          TextSpan(
            text: g.substring(2, g.length - 2),
            style: TextStyle(fontWeight: FontWeight.w700, color: l.text),
          ),
        );
      } else if (g.startsWith('`')) {
        out.add(
          TextSpan(
            text: g.substring(1, g.length - 1),
            style: TextStyle(fontFamily: n8Mono, fontSize: base.fontSize! - .5, color: l.accent),
          ),
        );
      } else {
        out.add(
          TextSpan(
            text: g.substring(1, g.length - 1),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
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
        kids.add(
          Padding(
            padding: EdgeInsets.only(top: lvl <= 3 ? 8 : 4, bottom: 4),
            child: Text.rich(
              TextSpan(children: _inline(h.group(2)!, base, l)),
              style: TextStyle(fontSize: lvl <= 2 ? 15 : (lvl == 3 ? 14 : 13), fontWeight: FontWeight.w800, color: l.text, height: 1.3),
            ),
          ),
        );
        continue;
      }
      final b = RegExp(r'^(\s*)([-*]|\d+\.)\s+(.*)').firstMatch(line);
      if (b != null) {
        final indent = (b.group(1)!.length / 2).floor();
        final mark = b.group(2)!.endsWith('.') ? b.group(2)! : '•';
        kids.add(
          Padding(
            padding: EdgeInsets.only(left: 4.0 + indent * 16, bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 18,
                  child: Text(
                    mark,
                    style: base.copyWith(color: l.accent, fontWeight: FontWeight.w700),
                  ),
                ),
                Expanded(
                  child: Text.rich(TextSpan(children: _inline(b.group(3)!, base, l)), style: base),
                ),
              ],
            ),
          ),
        );
        continue;
      }
      if (line.trim().startsWith('|')) {
        // Tabellenzeile: Zellen mit „ · “
        final cells = line.trim().split('|').map((c) => c.trim()).where((c) => c.isNotEmpty).join('  ·  ');
        kids.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 2),
            child: Text.rich(TextSpan(children: _inline(cells, base, l)), style: base),
          ),
        );
        continue;
      }
      kids.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Text.rich(TextSpan(children: _inline(line, base, l)), style: base),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: kids);
  }
}

/// Abschnitt einer Sammelseite: Kopf mit Symbol, Titel und Kurzbeschreibung, aufklappbar (Zustand bleibt erhalten).
class SettingsSection extends StatefulWidget {
  final String id, title, subtitle;
  final IconData icon;
  final bool open;
  final Widget child;
  const SettingsSection(this.id, this.title, this.icon, this.subtitle, {super.key, required this.child, this.open = true});
  @override
  State<SettingsSection> createState() => _SettingsSectionState();
}

final Map<String, bool> _sectionOpen = {};

class _SettingsSectionState extends State<SettingsSection> {
  late bool open = settingsFocus == widget.id ? true : (_sectionOpen[widget.id] ?? widget.open);
  @override
  void initState() {
    super.initState();
    if (settingsFocus == widget.id) {
      // erst nach dem Aufbau der Seite hinscrollen; die Seite kann beim Start einmal neu aufgebaut werden
      // Vorführung/Screenshots: das Fenster wird erst nach dem Start auf seine Größe gebracht – etwas länger warten
      final wait = Platform.environment['N8_DEMO'] == '1' ? 3000 : 400;
      Future<void>.delayed(Duration(milliseconds: wait), () {
        if (!mounted || settingsFocus != widget.id) return;
        settingsFocus = null;
        Scrollable.ensureVisible(context, alignment: .02);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: l.light ? Colors.black.withValues(alpha: .025) : Colors.white.withValues(alpha: .035),
        border: Border.all(color: open ? l.accent.withValues(alpha: .35) : l.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => setState(() => _sectionOpen[widget.id] = open = !open),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
                child: Row(
                  children: [
                    _IconTile(widget.icon, l.accent, size: 34),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.title,
                            softWrap: true,
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: l.text, height: 1.2),
                          ),
                          const SizedBox(height: 2),
                          Text(widget.subtitle, softWrap: true, style: TextStyle(fontSize: 12, color: l.textDim, height: 1.3)),
                        ],
                      ),
                    ),
                    if (resetSections[widget.id] != null && _resetApp != null) ...[
                      ResetButton(
                        compact: MediaQuery.sizeOf(context).width < 700,
                        onPressed: () => confirmReset(context, _resetApp!, resetSections[widget.id]!, widget.title),
                      ),
                      const SizedBox(width: 6),
                    ],
                    AnimatedRotation(
                      turns: open ? .5 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: Icon(Icons.expand_more_rounded, color: l.textDim),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: open
                ? Padding(padding: const EdgeInsets.fromLTRB(14, 2, 14, 16), child: widget.child)
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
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
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [color.withValues(alpha: .32), color.withValues(alpha: .14)],
      ),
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
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: TextStyle(fontSize: 12.5, color: l.text, height: 1.45)),
        ),
      ],
    ),
  );
}

/// Klassische Bluetooth-Lautsprechermikrofone mit PTT über SPP (Android): gekoppeltes Gerät wählen, der Client verbindet
/// sich seriell und wertet „+PTT=P/R“, „+PTTS=P/R“ und „#p/#r“ aus. Ton und Mikrofon laufen über das Freisprechprofil.
class _SppBlock extends StatefulWidget {
  final AppController app;
  final bool embedded;
  const _SppBlock(this.app, {this.embedded = false});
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
        ? const [
            BtBonded('TIDRADIO Q2L', 'demo2', 'dual', true, true, 0x0400),
            BtBonded('Jabra Talk 65', 'demo1', 'classic', true, false, 0x0400),
          ]
        : devs;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.settings_input_antenna, size: 18, color: l.accent),
            const SizedBox(width: 8),
            Expanded(
              child: widget.embedded
                  ? const SizedBox()
                  : Text(
                      'Lautsprechermikrofon mit PTT (klassisch, SPP)',
                      style: TextStyle(fontWeight: FontWeight.w700, color: l.text),
                    ),
            ),
            N8Button(loading ? '…' : 'Aktualisieren', small: true, icon: Icons.refresh, onPressed: loading ? null : _load),
          ],
        ),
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
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                N8Chip(
                  '${app.demo ? 'TIDRADIO Q2L' : s.sppName}: ${app.demo ? 'verbunden' : app.sppStatus}',
                  small: true,
                  tone: app.demo || app.sppStatus == 'verbunden' ? N8Tone.ok : N8Tone.warn,
                  icon: Icons.link,
                ),
                if (app.sppLast.isNotEmpty || app.demo) N8Chip('Zuletzt empfangen: ${app.demo ? '+PTT=R' : app.sppLast}', small: true),
                N8Button('Trennen', small: true, icon: Icons.link_off, onPressed: () => app.setSpp('', '')),
              ],
            ),
          ),
        if (list.isEmpty && !loading)
          Text(
            'Kein klassisches Bluetooth-Gerät verbunden. Mikrofon einschalten und in den Android-Bluetooth-Einstellungen verbinden, dann „Aktualisieren“.',
            style: TextStyle(fontSize: 12.5, color: l.textDim, height: 1.4),
          ),
        for (final d in list)
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => app.setSpp(d.address, d.name),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
              child: Row(
                children: [
                  Icon(s.sppAddress == d.address ? Icons.radio_button_checked : Icons.radio_button_off, size: 18, color: l.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      d.name,
                      softWrap: true,
                      style: TextStyle(color: l.text, fontWeight: FontWeight.w600, height: 1.25),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      if (d.spp) const N8Chip('SPP', small: true, tone: N8Tone.ok),
                      if (d.audio) const N8Chip('Audio', small: true),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
    return widget.embedded ? body : Glass(blur: false, radius: 16, padding: const EdgeInsets.all(14), child: body);
  }
}

/// Status-LEDs der Bluetooth-Taste bzw. des Bluetooth-Mikrofons: Merkmal und Befehle für Aus / RX / TX.
/// Ein einheitliches Protokoll gibt es nicht – die Werte stehen in der Anleitung des Geräts oder lassen sich mit einer
/// BLE-App (z. B. nRF Connect) ermitteln. Mit „Test“ sieht man sofort, ob die LED reagiert.
class _BleLedBlock extends StatefulWidget {
  final AppController app;
  final bool embedded;
  const _BleLedBlock(this.app, {this.embedded = false});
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
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.emoji_objects_outlined, size: 18, color: l.textDim),
            const SizedBox(width: 8),
            Expanded(
              child: widget.embedded
                  ? const SizedBox()
                  : Text(
                      'Status-LEDs (RX / TX)',
                      style: TextStyle(fontWeight: FontWeight.w700, color: l.text),
                    ),
            ),
            N8Button(
              busy ? 'Suche …' : 'Merkmale suchen',
              small: true,
              icon: Icons.search,
              onPressed: busy || !ble.connected
                  ? null
                  : () async {
                      setState(() => busy = true);
                      await ble.findWritable();
                      if (mounted) setState(() => busy = false);
                    },
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Für Bluetooth-Mikrofone und Tasten mit LED: Der Client schaltet die LED bei Empfang auf „RX“, beim Senden auf „TX“ '
          'und danach auf „Aus“ – nur bei Änderung, ohne Antwort, also mit minimalem Funkverkehr.',
          style: TextStyle(fontSize: 12, color: l.textDim, height: 1.4),
        ),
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
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (key, label) in const [('off', 'Aus'), ('rx', 'RX (Empfang)'), ('tx', 'TX (Senden)')])
              SizedBox(
                width: 200,
                child: N8Field(
                  label: 'Befehl $label (Hex)',
                  hint: 'z. B. 01 00',
                  mono: true,
                  value: switch (key) {
                    'rx' => s.bleLedRx,
                    'tx' => s.bleLedTx,
                    _ => s.bleLedOff,
                  },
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
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (key, label) in const [('rx', 'Test RX'), ('tx', 'Test TX'), ('off', 'Test Aus')])
              N8Button(
                label,
                small: true,
                icon: Icons.play_arrow_rounded,
                onPressed: ble.connected && ble.ledConfigured ? () => ble.setLed(key, force: true) : null,
              ),
          ],
        ),
      ],
    );
    return widget.embedded ? body : Glass(blur: false, radius: 16, padding: const EdgeInsets.all(12), child: body);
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
  void initState() {
    super.initState();
    // Screenshots: N8_CRYPT=1…3 öffnet den Verschlüsselungs-Assistenten bei diesem Schritt
    final step = int.tryParse(Platform.environment['N8_CRYPT'] ?? '');
    if (step != null && step >= 1 && step <= 3) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(showCacheCryptWizard(context, step: step - 1));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final app = widget.app;
    final s = app.settings;
    final st = app.db.stats();
    String mb(int b) => b > 1048576 ? '${(b / 1048576).toStringAsFixed(1)} MB' : '${(b / 1024).toStringAsFixed(0)} kB';
    Future<void> purge(String what, String label) async {
      if (!await confirmN8(
        context,
        '$label löschen?',
        'Das lässt sich nicht rückgängig machen. Auf dem Server bleibt alles erhalten.',
        yes: 'Löschen',
      )) {
        return;
      }
      app.purgeCache(what);
      if (mounted) setState(() {});
    }

    final last = app.db.lastMaintenance;
    String when(DateTime t) {
      final now = DateTime.now();
      final today = t.year == now.year && t.month == now.month && t.day == now.day;
      return today ? 'heute ${hhmm(t)}' : 'am ${t.day}.${t.month}. ${hhmm(t)}';
    }

    Widget head(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        t,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim),
      ),
    );

    Future<void> crypt(bool on) async {
      if (on) {
        final salt = await showCacheCryptWizard(context);
        if (salt == null) return;
        final err = await app.setCacheEncryption(salt);
        if (!mounted) return;
        setState(() {});
        if (!context.mounted) return;
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(err.isEmpty ? 'Cache ist jetzt verschlüsselt.' : 'Verschlüsseln fehlgeschlagen: $err')));
      } else {
        if (!await confirmN8(
          context,
          'Verschlüsselung ausschalten?',
          'Der Cache wird entschlüsselt und bleibt erhalten. Der Schlüssel wird gelöscht.',
          yes: 'Ausschalten',
        )) {
          return;
        }
        final err = await app.setCacheEncryption('');
        if (!mounted) return;
        setState(() {});
        if (err.isNotEmpty && context.mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('Entschlüsseln fehlgeschlagen: $err')));
        }
      }
    }

    Widget stat(String k, String v, IconData i) => Container(
      width: 150,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: l.light ? Colors.black.withValues(alpha: .03) : Colors.white.withValues(alpha: .05),
        border: Border.all(color: l.glassBorder),
      ),
      child: Row(
        children: [
          Icon(i, size: 18, color: l.textDim),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(k, style: TextStyle(fontSize: 11, color: l.textDim)),
                Text(
                  v,
                  style: TextStyle(fontFamily: n8Mono, fontWeight: FontWeight.w700, color: l.text),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Hint(
          l,
          N8Colors.blue,
          Icons.storage_outlined,
          'Der Client speichert gehörte Stationen, Durchgänge (die Statistik übersteht so Neustarts und Updates), '
          'den Chat-Verlauf, Avatare und die Stammdaten von FreeRadioID.net in einer lokalen SQLite-Datenbank. '
          'Nichts davon verlässt das Gerät.',
        ),
        const SizedBox(height: 14),
        if (!app.db.ready)
          Text('Cache nicht verfügbar: ${app.db.error}', style: const TextStyle(color: N8Colors.orange))
        else ...[
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              stat('Stationen', '${st.stations}', Icons.people_alt_outlined),
              stat('Durchgänge', '${st.calls}', Icons.history),
              stat('Chat', '${st.chat}', Icons.forum_outlined),
              stat('Avatare', '${st.avatars}', Icons.account_circle_outlined),
              stat('FreeRadioID', '${st.frid}', Icons.verified_outlined),
              stat('Größe', mb(st.bytes), Icons.storage_outlined),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(
            app.db.path,
            style: TextStyle(fontFamily: n8Mono, fontSize: 11, color: l.textFaint),
          ),
          const SizedBox(height: 16),
          head('WARTUNG'),
          Text(
            'Der Client räumt den Cache beim Start und danach alle ${AppController.cacheMaintainEvery.inHours} Stunden selbst auf: '
            'alte Einträge löschen, freien Platz an das System zurückgeben, Abfragen optimieren. Einmal pro Woche wird die Datei '
            'bei Bedarf komplett neu geschrieben (VACUUM).',
            style: TextStyle(fontSize: 12, color: l.textDim, height: 1.4),
          ),
          const SizedBox(height: 6),
          Text(
            last == null
                ? 'Noch nicht gewartet.'
                : 'Zuletzt ${when(last.time)}: ${last.removed} alte Einträge entfernt, ${mb(last.saved)} frei geworden'
                      '${last.vacuumed ? ', Datei neu geschrieben' : ''}.',
            style: TextStyle(fontSize: 12, color: last != null && !last.ok ? N8Colors.orange : l.text),
          ),
          if (st.freeBytes > 0) Text('Ungenutzt in der Datei: ${mb(st.freeBytes)}', style: TextStyle(fontSize: 12, color: l.textDim)),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: N8Button(
              'Jetzt aufräumen & optimieren',
              small: true,
              icon: Icons.cleaning_services_outlined,
              onPressed: () {
                final m = app.maintainCache();
                if (!mounted) return;
                setState(() {});
                if (m != null) {
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    SnackBar(
                      content: Text(
                        m.ok
                            ? 'Cache optimiert: ${mb(m.bytesBefore)} → ${mb(m.bytesAfter)}, ${m.removed} alte Einträge entfernt.'
                            : 'Wartung fehlgeschlagen: ${app.db.error}',
                      ),
                    ),
                  );
                }
              },
            ),
          ),
        ],
        const SizedBox(height: 16),
        N8Slider(
          label: 'Durchgänge und Chat aufheben',
          valueText: '${s.cacheDays} Tage',
          value: s.cacheDays.toDouble(),
          min: 7,
          max: 365,
          divisions: 51,
          help: 'Ältere Einträge löscht der Client beim Start und bei der regelmäßigen Wartung selbst.',
          onChanged: (v) => setState(() => s.cacheDays = v.round()),
          onChangeEnd: (_) => unawaited(app.saveSettings()),
        ),
        N8Switch(
          label: 'Chat-Verlauf speichern',
          help: 'Aus: Nachrichten gibt es nur bis zum Beenden des Clients; schon gespeicherter Verlauf wird bei der nächsten Wartung gelöscht.',
          value: s.cacheChat,
          onChanged: (v) => setState(() {
            s.cacheChat = v;
            unawaited(app.saveSettings());
          }),
        ),
        const SizedBox(height: 8),
        N8Switch(
          label: 'Stammdaten von FreeRadioID.net laden',
          help:
              'Einmal am Tag die öffentliche Liste der bei FreeRadioID.net registrierten Rufzeichen (DMR-ID, Vorname, Ort, Land) – '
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
            child: N8Button(
              loading ? 'Lädt …' : 'Jetzt neu laden',
              small: true,
              icon: Icons.refresh,
              onPressed: loading
                  ? null
                  : () async {
                      setState(() => loading = true);
                      await app.reloadFrid();
                      if (mounted) setState(() => loading = false);
                    },
            ),
          ),
        const SizedBox(height: 14),
        N8Switch(
          label: 'Profilbilder von FreeRadioID.net',
          help:
              'Für Rufzeichen, die bei FreeRadioID.net registriert sind, wird das Profilbild ihrer DMR-ID geladen '
              '(freeradioid.net/api/idimg-<DMR-ID>.png), auf 192 px verkleinert und im Cache gehalten – mit Bild 7 Tage, '
              'ohne eigenes Bild 1 Tag bis zur nächsten Nachfrage. Nicht registrierte Rufzeichen werden nie angefragt; '
              'ohne Bild erscheinen farbige Initialen. Die Adresse ist fest vorgegeben.',
          value: s.fridAvatars && s.fridLookup,
          onChanged: !s.fridLookup
              ? null
              : (v) => setState(() {
                  s.fridAvatars = v;
                  if (!v) app.purgeCache('avatars');
                  unawaited(app.saveSettings());
                }),
        ),
        if (!s.fridLookup)
          Text(
            'Braucht die FreeRadioID-Liste (Schalter darüber) – nur so ist die DMR-ID bekannt.',
            style: TextStyle(fontSize: 12, color: l.textDim),
          ),
        if (app.db.ready) ...[
          const SizedBox(height: 18),
          head('VERSCHLÜSSELUNG (OPTIONAL)'),
          N8Switch(
            label: 'Cache verschlüsseln',
            help: app.db.cipherAvailable
                ? (app.db.encrypted
                      ? 'An: Die Datei ist verschlüsselt (SQLite3 Multiple Ciphers, ChaCha20-Poly1305). Der Schlüssel liegt ${CacheKey.where}.'
                      : 'Aus (Standard). Wer will, verschlüsselt die Datei – etwa für Laptops, die auch andere benutzen. '
                            'Ein Assistent führt in drei Schritten durch.')
                : 'Die eingebaute SQLite-Bibliothek kann auf diesem Gerät nicht verschlüsseln.',
            value: app.db.encrypted,
            onChanged: app.db.cipherAvailable ? (v) => unawaited(crypt(v)) : null,
          ),
          if (app.db.recovered.isNotEmpty) Text(app.db.recovered, style: const TextStyle(fontSize: 12, color: N8Colors.orange)),
        ],
        const SizedBox(height: 18),
        Text(
          'LÖSCHEN',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            N8Button('Avatare', icon: Icons.account_circle_outlined, onPressed: () => purge('avatars', 'Avatare')),
            N8Button('Durchgänge', icon: Icons.history, onPressed: () => purge('calls', 'Durchgänge')),
            N8Button('Chat-Verlauf', icon: Icons.forum_outlined, onPressed: () => purge('chat', 'Chat-Verlauf')),
            N8Button('Stationen', icon: Icons.people_alt_outlined, onPressed: () => purge('stations', 'Gehörte Stationen')),
            N8Button('FreeRadioID-Daten', icon: Icons.verified_outlined, onPressed: () => purge('frid', 'FreeRadioID-Daten')),
            N8Button(
              'Alles löschen (Purge)',
              icon: Icons.delete_forever_outlined,
              kind: N8BtnKind.danger,
              onPressed: () => purge('all', 'Den gesamten Cache'),
            ),
          ],
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ Daten & Cache: Verschlüsselungs-Assistent
/// Drei Schritte: 1. was passiert · 2. Salz (zufällig oder eigenes) · 3. bestätigen. Liefert das Salz oder null.
Future<String?> showCacheCryptWizard(BuildContext context, {int step = 0}) => showN8Dialog<String>(
  context,
  title: 'Cache verschlüsseln',
  subtitle: 'Optional – der Client funktioniert auch ohne.',
  body: (ctx) => _CacheCryptWizard(step),
  actions: (ctx) => const [],
);

class _CacheCryptWizard extends StatefulWidget {
  final int initialStep;
  const _CacheCryptWizard(this.initialStep);
  @override
  State<_CacheCryptWizard> createState() => _CacheCryptWizardState();
}

class _CacheCryptWizardState extends State<_CacheCryptWizard> {
  late int step = widget.initialStep.clamp(0, 2);
  bool own = false;
  String salt = CacheKey.random();
  String ownSalt = '';

  String get value => own ? ownSalt.trim() : salt;
  bool get valid => value.length >= 16;

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    Widget dots() => Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 3; i++)
          Container(
            width: i == step ? 22 : 8,
            height: 8,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), color: i <= step ? l.accent : l.glassBorder),
          ),
      ],
    );
    TextStyle t([Color? c]) => TextStyle(fontSize: 13, color: c ?? l.text, height: 1.45);
    final pages = <Widget>[
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('1 · Was passiert', style: t().copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            'Stationen, Durchgänge, Chat-Verlauf und Avatare werden auf diesem Gerät verschlüsselt gespeichert. '
            'Der Schlüssel wird aus einem Salz abgeleitet und liegt ${CacheKey.where}. '
            'Geht der Schlüssel verloren, legt der Client den Cache einfach neu an – auf dem Server bleibt alles erhalten.',
            style: t(l.textDim),
          ),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('2 · Salz', style: t().copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          N8Switch(
            label: 'Eigenes Salz verwenden',
            help: own
                ? 'Mindestens 16 Zeichen. Nur nötig, wenn du die Datei auch woanders öffnen willst.'
                : 'Empfohlen: zufällig erzeugt (32 Byte).',
            value: own,
            onChanged: (v) => setState(() => own = v),
          ),
          if (own)
            N8Field(label: 'Salz', value: ownSalt, password: true, mono: true, onChanged: (v) => setState(() => ownSalt = v))
          else
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    '${salt.substring(0, 16)}…${salt.substring(salt.length - 8)}',
                    style: TextStyle(fontFamily: n8Mono, fontSize: 12, color: l.text),
                  ),
                ),
                IconButton(
                  tooltip: 'Neu würfeln',
                  icon: Icon(Icons.casino_outlined, color: l.textDim),
                  onPressed: () => setState(() => salt = CacheKey.random()),
                ),
              ],
            ),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('3 · Verschlüsseln', style: t().copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            'Der vorhandene Cache wird jetzt verschlüsselt neu geschrieben – das dauert nur einen Augenblick. '
            'Ausschalten geht jederzeit über denselben Schalter.',
            style: t(l.textDim),
          ),
        ],
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        dots(),
        const SizedBox(height: 14),
        pages[step],
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            N8Button(step == 0 ? 'Abbrechen' : 'Zurück', onPressed: () => step == 0 ? Navigator.pop(context) : setState(() => step--)),
            if (step < 2)
              N8Button('Weiter', kind: N8BtnKind.primary, onPressed: step == 1 && !valid ? null : () => setState(() => step++))
            else
              N8Button('Verschlüsseln', icon: Icons.lock_outline, kind: N8BtnKind.primary, onPressed: () => Navigator.pop(context, value)),
          ],
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ Audio: Schnelltest
/// Kurz aufnehmen und sofort abspielen – prüft Mikrofon, Verstärkung und Wiedergabe in einem Schritt.
class AudioLoopTest extends StatelessWidget {
  final AppController app;
  const AudioLoopTest(this.app, {super.key});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final a = app.audio;
    final ph = app.loopPhase;
    final col = ph == 'rec' ? N8Colors.red : (ph == 'play' ? N8Colors.blue : l.accent);
    final big = Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => unawaited(app.loopTest()),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [col.withValues(alpha: .55), col.withValues(alpha: .18)]),
            border: Border.all(color: col, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: col.withValues(alpha: ph.isEmpty ? .2 : .5),
                blurRadius: ph.isEmpty ? 12 : 26,
              ),
            ],
          ),
          child: Icon(ph.isEmpty ? Icons.fiber_manual_record_rounded : Icons.stop_rounded, size: 36, color: Colors.white),
        ),
      ),
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          ph == 'rec'
              ? 'Aufnahme läuft – ${AppController.loopSeconds - (app.loopProgress * AppController.loopSeconds).floor()} s'
              : ph == 'play'
              ? 'Wiedergabe der Aufnahme'
              : 'Aufnehmen & abspielen (${AppController.loopSeconds} s)',
          softWrap: true,
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: l.text),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: ph.isEmpty ? 0 : app.loopProgress,
            minHeight: 8,
            color: col,
            backgroundColor: l.light ? Colors.black.withValues(alpha: .08) : Colors.white.withValues(alpha: .08),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            SizedBox(
              width: 74,
              child: Text(ph == 'play' ? 'Wiedergabe' : 'Mikrofon', style: TextStyle(fontSize: 12, color: l.textDim)),
            ),
            Expanded(child: LevelMeter(read: ph == 'play' ? a.rx.current : a.mic.current, height: 12, segments: 34, showDb: true)),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          app.loopNote.isEmpty
              ? 'Antippen, ein paar Worte sprechen – danach hört ihr euch selbst über die gewählte Wiedergabe. '
                    'So prüft ihr Mikrofon, Verstärkung und Lautsprecher bzw. Headset in einem Schritt.'
              : app.loopNote,
          softWrap: true,
          style: TextStyle(
            fontSize: 12.5,
            color: app.loopNote.contains('leise') || app.loopNote.contains('Übersteuert') ? N8Colors.amber : l.textDim,
            height: 1.4,
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (_, c) {
            if (c.maxWidth < 360) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(child: big),
                  const SizedBox(height: 12),
                  info,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                big,
                const SizedBox(width: 16),
                Expanded(child: info),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            N8Button('Testton', icon: Icons.music_note_outlined, onPressed: () => a.beep(freq: 880, ms: 400, level: .3)),
            N8Button(
              'Roger-Piep anhören',
              icon: Icons.notifications_none_rounded,
              onPressed: () => a.beep(freq: 1000, ms: 90, level: .25, freq2: 1400),
            ),
          ],
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ Darstellung
/// Stilvorlage: Farbprofil, Funkgeräte-Design, Anzeige und Schrift in einem Griff.
class LookStyle {
  final String name, preset, skin, viz, font;
  const LookStyle(this.name, this.preset, this.skin, this.viz, this.font);
}

const lookStyles = <LookStyle>[
  LookStyle('N8 Nachtschicht', 'n8', 'n8', 'wave', 'plex'),
  LookStyle('Tiefsee', 'ocean', 'arctic', 'waterfall', 'inter'),
  LookStyle('Polarlicht', 'aurora', 'green', 'spectrum', 'exo2'),
  LookStyle('Glutnest', 'ember', 'amber', 'vu', 'barlow'),
  LookStyle('Ultraviolett', 'violet', 'oled', 'scope', 'exo2'),
  LookStyle('Funkraum', 'graphite', 'field', 'vu', 'rajdhani'),
  LookStyle('Tageslicht', 'daylight', 'arctic', 'wave', 'inter'),
  LookStyle('Röhrenradio', 'ember', 'nixie', 'vu', 'barlow'),
  LookStyle('Leitstelle', 'graphite', 'oled', 'waterfall', 'plex'),
  LookStyle('Feldeinsatz', 'aurora', 'field', 'scope', 'rajdhani'),
  LookStyle('Bernstein', 'graphite', 'amber', 'spectrum', 'rajdhani'),
  LookStyle('Neon-Labor', 'violet', 'n8', 'spectrum', 'exo2'),
  LookStyle('Küstenfunk', 'ocean', 'green', 'wave', 'barlow'),
  LookStyle('Büro hell', 'daylight', 'n8', 'spectrum', 'plex'),
];

class LookSettings extends StatefulWidget {
  final AppController app;
  const LookSettings(this.app, {super.key});
  @override
  State<LookSettings> createState() => _LookSettingsState();
}

class _LookSettingsState extends State<LookSettings> {
  late String cls = _currentClass();

  static String _currentClass() {
    final v = WidgetsBinding.instance.platformDispatcher.views.first;
    final w = v.physicalSize.width / v.devicePixelRatio, h = v.physicalSize.height / v.devicePixelRatio;
    if (w >= 1180 && h >= 600) return 'desktop';
    if (w >= 760 && h >= 600) return 'tablet';
    return w > h ? 'landscape' : 'portrait';
  }

  bool _is(LookStyle st) {
    final s = widget.app.settings;
    return s.preset == st.preset && s.radioSkin == st.skin && s.vizStyle == st.viz && s.font == st.font;
  }

  Future<void> _apply(LookStyle st) async {
    final s = widget.app.settings;
    s.preset = st.preset;
    s.vizStyle = st.viz;
    s.font = st.font;
    await widget.app.setRadioSkin(st.skin);
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final app = widget.app;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSection(
          'styles',
          'Stilvorlagen',
          Icons.auto_awesome_outlined,
          'Farben, Funkgerät, Anzeige und Schrift in einem Griff',
          child: _styleGallery(l),
        ),
        SettingsSection(
          'arrange',
          'Funk-Ansicht',
          Icons.dashboard_customize_outlined,
          'Block antippen oder lange drücken: tauschen, Design und Anzeige wählen',
          child: _arrange(l, app),
        ),
        SettingsSection(
          'colors',
          'Farbprofil & Schrift',
          Icons.palette_outlined,
          'Einzeln anpassen',
          open: false,
          child: _ThemeSettings(app),
        ),
        SettingsSection(
          'radiocontent',
          'Inhalt des Funkgeräts',
          Icons.radio_outlined,
          'LEDs, ZULETZT, Bluetooth, Statistik, Pegel',
          open: false,
          child: RadioContentEditor(app),
        ),
        SettingsSection(
          'display',
          'Oberfläche',
          Icons.aspect_ratio_rounded,
          'Größe, Effekte, Bildschirm, Chat-Hinweis',
          open: false,
          child: _DisplayPart(app),
        ),
      ],
    );
  }

  Widget _styleGallery(N8Look l) {
    return LayoutBuilder(
      builder: (_, c) {
        const gap = 10.0;
        // schmal: wischbare Leiste statt langer Liste – die gewählte Vorlage steht vorn im Blick
        if (c.maxWidth < 620) {
          return SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: lookStyles.length,
              separatorBuilder: (_, _) => const SizedBox(width: gap),
              itemBuilder: (_, n) => SizedBox(
                width: 172,
                child: _StyleCard(
                  lookStyles[n],
                  selected: _is(lookStyles[n]),
                  compact: true,
                  onTap: () => unawaited(_apply(lookStyles[n])),
                ),
              ),
            ),
          );
        }
        final cols = math.max(2, ((c.maxWidth + gap) / (180 + gap)).floor());
        final w = (c.maxWidth - (cols - 1) * gap) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final st in lookStyles)
              SizedBox(
                width: w,
                child: _StyleCard(st, selected: _is(st), onTap: () => unawaited(_apply(st))),
              ),
          ],
        );
      },
    );
  }

  Widget _arrange(N8Look l, AppController app) {
    final narrow = MediaQuery.sizeOf(context).width < 700;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: N8Seg<String>(items: [for (final c in layoutClasses) (c.$1, c.$2)], value: cls, onChanged: (v) => setState(() => cls = v)),
        ),
        const SizedBox(height: 12),
        LayoutPreviewEditor(app: app, cls: cls, maxHeight: narrow ? 300 : 340),
        const SizedBox(height: 10),
        Text(
          app.layoutCustom(cls) ? 'Eigene Anordnung für ${layoutClassName(cls)}.' : 'Standard-Anordnung für ${layoutClassName(cls)}.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: l.textDim),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            N8Button(
              'Vorlagen',
              small: true,
              icon: Icons.view_quilt_outlined,
              onPressed: () async {
                await showLayoutPresets(context, app, cls);
                if (mounted) setState(() {});
              },
            ),
            if (cls == _currentClass())
              N8Button(
                'Frei anordnen',
                small: true,
                kind: N8BtnKind.primary,
                icon: Icons.open_with_rounded,
                onPressed: () {
                  app.setLayoutEditing(true);
                  onOpenFunk?.call();
                },
              ),
            if (app.layoutCustom(cls))
              N8Button(
                'Standard',
                small: true,
                icon: Icons.restart_alt_rounded,
                onPressed: () async {
                  await app.setLayout(cls, null);
                  if (mounted) setState(() {});
                },
              ),
          ],
        ),
      ],
    );
  }
}

/// Karte einer Stilvorlage: Funkgeräte-Design auf dem Hintergrund des Farbprofils, Anzeige als kleines Bild.
class _StyleCard extends StatelessWidget {
  final LookStyle st;
  final bool selected, compact;
  final VoidCallback onTap;
  const _StyleCard(this.st, {required this.selected, required this.onTap, this.compact = false});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final p = n8Presets.firstWhere((e) => e.key == st.preset, orElse: () => n8Presets.first);
    final f = n8Fonts.firstWhere((e) => e.key == st.font, orElse: () => n8Fonts.first);
    final skin = RadioSkin.byId(st.skin);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color.lerp(p.background, p.glow1, .38)!, p.background, Color.lerp(p.background, p.glow2, .28)!],
            ),
            border: Border.all(color: selected ? l.accent : Colors.grey.withValues(alpha: .35), width: selected ? 2.5 : 1),
            boxShadow: selected ? [BoxShadow(color: l.accent.withValues(alpha: .35), blurRadius: 18, offset: const Offset(0, 6))] : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: AspectRatio(
                  aspectRatio: 700 / 290,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        'assets/skins/${st.skin}.webp',
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.medium,
                        errorBuilder: (_, _, _) => DecoratedBox(
                          decoration: BoxDecoration(gradient: LinearGradient(colors: [skin.body.first, skin.lcd.first])),
                        ),
                      ),
                      Positioned(
                        right: 5,
                        bottom: 5,
                        width: 44,
                        height: 33,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.white.withValues(alpha: .7), width: 1.5),
                            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 6)],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(5),
                            child: Image.asset('assets/viz/${st.viz}.webp', fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final c in compact ? [p.accent, p.glow2] : [p.accent, p.accent2, p.glow2])
                    Container(
                      width: compact ? 10 : 13,
                      height: compact ? 10 : 13,
                      margin: const EdgeInsets.only(right: 4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c,
                        border: Border.all(color: Colors.white.withValues(alpha: .5)),
                      ),
                    ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      st.name,
                      maxLines: compact ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: f.family.isEmpty ? null : f.family,
                        color: p.text,
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        height: 1.2,
                      ),
                    ),
                  ),
                  if (selected) Icon(Icons.check_circle, size: 17, color: p.accent),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '${p.name} · ${skin.name} · ${vizById(st.viz).name}',
                maxLines: compact ? 1 : 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: p.text.withValues(alpha: .7), height: 1.3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DisplayPart extends StatefulWidget {
  final AppController app;
  const _DisplayPart(this.app);
  @override
  State<_DisplayPart> createState() => _DisplayPartState();
}

class _DisplayPartState extends State<_DisplayPart> {
  void _save() => unawaited(widget.app.saveSettings());
  @override
  Widget build(BuildContext context) {
    final s = widget.app.settings;
    final l = N8Scope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
        N8Switch(
          label: 'Effekte reduzieren',
          help: 'Glas-Unschärfe aus – schneller auf schwachen Geräten (auf PoC-Funkgeräten und sehr kleinen Displays automatisch).',
          value: s.reduceEffects,
          onChanged: (v) => setState(() {
            s.reduceEffects = v;
            _save();
          }),
        ),
        // 1.68.0: „Gerät programmieren“ auch am Handy/Tablet (PoC-Funkgeräte über WLAN einrichten)
        if (Platform.isAndroid || Platform.isIOS || widget.app.demo)
          N8Switch(
            label: 'Reiter „Programmieren“ zeigen',
            help:
                'PoC-Funkgeräte mit dem N8 Client im selben WLAN finden und einrichten – wie am Rechner, nur ohne USB. '
                'Am Rechner ist der Reiter immer da.',
            value: s.cpsTab,
            onChanged: (v) => setState(() {
              s.cpsTab = v;
              _save();
            }),
          ),
        const SizedBox(height: 8),
        if (widget.app.display case final d?) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: l.glassBorder),
            ),
            child: Row(
              children: [
                Icon(Icons.aspect_ratio_rounded, size: 20, color: l.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Display: ${d.label}\n',
                          style: TextStyle(fontWeight: FontWeight.w600, color: l.text),
                        ),
                        TextSpan(
                          text: 'Vom System gelesen → ${d.classLabel}. Danach wählt der Client die Ansicht (bei „Automatisch“).',
                          style: TextStyle(fontSize: 12, color: l.textDim),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          'Informationsgrad kleiner Displays',
          style: TextStyle(fontWeight: FontWeight.w600, color: l.text),
        ),
        const SizedBox(height: 6),
        N8Seg<String>(
          items: const [('auto', 'Automatisch'), ('low', 'Knapp'), ('mid', 'Mittel'), ('high', 'Ausführlich')],
          value: s.infoLevel,
          onChanged: (v) => setState(() {
            s.infoLevel = v;
            _save();
          }),
        ),
        const SizedBox(height: 4),
        Text(
          'PoC-Funkgeräte und Mini-Displays: Automatisch zeigt bei 240×320 nur Sprecher und Tastenzustand, ab 320×480 '
          'zusätzlich die letzten Durchgänge und auf größeren Displays auch Stationen im Raum und Tageswerte.',
          style: TextStyle(fontSize: 12, color: l.textDim),
        ),
        const SizedBox(height: 8),
        Text(
          'Mini-Ansicht (160×128, Tastenbedienung)',
          style: TextStyle(fontWeight: FontWeight.w600, color: l.text),
        ),
        const SizedBox(height: 6),
        N8Seg<String>(
          items: const [('auto', 'Automatisch'), ('on', 'Immer'), ('off', 'Nie')],
          value: s.miniView,
          onChanged: (v) => setState(() {
            s.miniView = v;
            widget.app.miniOff = false;
            _save();
          }),
        ),
        const SizedBox(height: 4),
        Text(
          'Für PoC-Funkgeräte mit Mini-Display ohne Touch wie das ELINK YM-258: Funk, Gehört, Räume und Stationen als '
          'Seiten, bedienbar mit ◀ ▶ ▲ ▼, OK und Menü-Taste. Automatisch bei Displays bis etwa 200×280 und beim YM-258.',
          style: TextStyle(fontSize: 12, color: l.textDim),
        ),
        const SizedBox(height: 8),
        Text(
          'Vollbild (Android-Leisten ausblenden)',
          style: TextStyle(fontWeight: FontWeight.w600, color: l.text),
        ),
        const SizedBox(height: 6),
        N8Seg<String>(
          items: const [('auto', 'Automatisch'), ('on', 'Immer'), ('off', 'Nie')],
          value: s.fullscreen,
          onChanged: (v) => setState(() {
            s.fullscreen = v;
            _save();
          }),
        ),
        const SizedBox(height: 4),
        Text(
          'Blendet die Status- und Navigationsleiste von Android aus, damit das ganze Display für den Client da ist. '
          'Automatisch: auf PoC-Funkgeräten mit kleinem Display und in der Mini-Ansicht. Kommen die Leisten durch eine '
          'Wischgeste oder einen Dialog zurück, verschwinden sie nach 2 Sekunden wieder.',
          style: TextStyle(fontSize: 12, color: l.textDim),
        ),
        const SizedBox(height: 8),
        N8Switch(
          label: 'Bildschirm anlassen, solange verbunden',
          help: 'Nur Android/iOS. Aus (Standard): der Bildschirm darf ausgehen – der Client bleibt im Hintergrund aktiv.',
          value: s.keepScreenOn,
          onChanged: (v) => setState(() {
            s.keepScreenOn = v;
            _save();
          }),
        ),
        N8Switch(
          label: 'Hinweis bei neuen Chat-Nachrichten',
          value: s.chatNotify,
          onChanged: (v) => setState(() {
            s.chatNotify = v;
            _save();
          }),
        ),
      ],
    );
  }
}

/// Hardware dieses Geräts – hilft bei Fehlermeldungen und beim Vergleich zwischen Geräten.
class _HardwareCard extends StatefulWidget {
  final AppController app;
  const _HardwareCard(this.app);
  @override
  State<_HardwareCard> createState() => _HardwareCardState();
}

class _HardwareCardState extends State<_HardwareCard> {
  static List<HwLine>? _cache;
  late Future<List<HwLine>> f = _cache != null ? Future.value(_cache) : hardwareInfo(demo: widget.app.demo).then((v) => _cache = v);
  bool copied = false;

  IconData _icon(String label) => switch (label) {
    'Gerät' => Icons.devices_other_rounded,
    'System' => Icons.desktop_windows_outlined,
    'Prozessor' => Icons.memory_rounded,
    'Architektur' => Icons.account_tree_outlined,
    'Arbeitsspeicher' => Icons.sd_storage_outlined,
    'Bildschirm' => Icons.aspect_ratio_rounded,
    'Desktop' => Icons.web_asset_rounded,
    'Energie' => Icons.battery_saver_outlined,
    'Sprache' => Icons.translate_rounded,
    _ => Icons.code_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return Glass(
      blur: false,
      radius: 16,
      padding: const EdgeInsets.all(14),
      child: FutureBuilder<List<HwLine>>(
        future: f,
        builder: (_, snap) {
          final lines = snap.data ?? const <HwLine>[];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _IconTile(Icons.developer_board_rounded, l.accent, size: 32),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Hardware & System',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: l.text),
                    ),
                  ),
                  if (lines.isNotEmpty)
                    N8Button(
                      copied ? 'Kopiert' : 'Kopieren',
                      small: true,
                      icon: copied ? Icons.check_rounded : Icons.copy_rounded,
                      onPressed: () async {
                        final txt = [
                          'N8 Client ${widget.app.version}${widget.app.build.isNotEmpty ? ' (${widget.app.build})' : ''}',
                          for (final e in lines) '${e.label}: ${e.value}',
                        ].join('\n');
                        await Clipboard.setData(ClipboardData(text: txt));
                        if (!mounted) return;
                        setState(() => copied = true);
                        Future<void>.delayed(const Duration(seconds: 2), () {
                          if (mounted) setState(() => copied = false);
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (snap.connectionState != ConnectionState.done)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text('Wird ermittelt …', style: TextStyle(color: l.textDim)),
                )
              else
                LayoutBuilder(
                  builder: (_, c) {
                    final two = c.maxWidth >= 720;
                    final w = two ? (c.maxWidth - 12) / 2 : c.maxWidth;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        for (final e in lines)
                          SizedBox(
                            width: w,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 1),
                                  child: Icon(_icon(e.label), size: 16, color: l.textDim),
                                ),
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 118,
                                  child: Text(e.label, style: TextStyle(fontSize: 12.5, color: l.textDim)),
                                ),
                                Expanded(
                                  child: SelectableText(
                                    e.value,
                                    style: TextStyle(fontSize: 12.5, color: l.text, fontWeight: FontWeight.w600, height: 1.35),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
            ],
          );
        },
      ),
    );
  }
}

/// PoC-Funkgerät: Erkennung, Übersteuerung (automatisch/ein/aus), PTT-Schaltfläche ausblenden, Hinweise je Hersteller.
class _PocDeviceBox extends StatelessWidget {
  final AppController app;
  final VoidCallback onChanged;
  const _PocDeviceBox(this.app, {required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final s = app.settings;
    final p = app.poc;
    final detected = p.isPoc
        ? 'Erkannt: ${p.label.isEmpty ? 'PoC-Funkgerät' : p.label}${p.reasons.isEmpty ? '' : ' – ${p.reasons.join(', ')}'}'
        : 'Kein PoC-Funkgerät erkannt';
    void set(VoidCallback f) {
      f();
      onChanged();
      unawaited(
        app.saveSettings().then((_) async {
          await app.applyPocKeys();
          await app.applyPocActions();
        }),
      );
    }

    // 1.46.0: Zustand der PTT-Bedienungshilfe (Vorführung: alles eingerichtet)
    final pn = app.demo ? const {'service': true, 'canFront': true, 'overlay': true} : app.pttNative;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            N8Chip(
              app.pocActive ? 'PoC-Modus aktiv' : 'PoC-Modus aus',
              tone: app.pocActive ? N8Tone.ok : N8Tone.idle,
              icon: Icons.settings_remote_outlined,
            ),
            if (p.hytera) const N8Chip('Hytera-Profil', tone: N8Tone.info, icon: Icons.verified_outlined),
            if (p.mini) const N8Chip('Mini-Display 160×128', tone: N8Tone.info, icon: Icons.smartphone_outlined),
            if (app.homeDefault) const N8Chip('Startbildschirm', tone: N8Tone.ok, icon: Icons.home_outlined),
          ],
        ),
        const SizedBox(height: 6),
        Text(detected, style: TextStyle(fontSize: 12.5, color: l.textDim)),
        const SizedBox(height: 10),
        N8Seg<String>(
          items: const [('auto', 'Automatisch'), ('on', 'Immer PoC'), ('off', 'Nie PoC')],
          value: s.pocMode,
          onChanged: (v) => set(() => s.pocMode = v),
        ),
        const SizedBox(height: 4),
        N8Switch(
          label: 'PTT-Schaltfläche auf PoC-Geräten ausblenden',
          help: 'Das Gerät hat eine eigene PTT-Taste – der Platz geht an Sprecher, Stationen und Pegel.',
          value: s.hidePttOnPoc,
          onChanged: (v) => set(() => s.hidePttOnPoc = v),
        ),
        if (s.hidePttOnPoc)
          N8Switch(
            label: 'PTT-Leiste am Touchscreen trotzdem zeigen',
            help: 'Unten eine flache PTT-Leiste zum Antippen – zusätzlich zur Gerätetaste. Das Display-Layout darüber bleibt.',
            value: s.pocPttBar,
            onChanged: (v) => set(() => s.pocPttBar = v),
          ),
        if (p.profile != null && p.profile!.hint.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(p.profile!.hint, style: TextStyle(fontSize: 12.5, color: l.textDim)),
        ],
        if (Platform.isAndroid || app.demo) ...[
          const SizedBox(height: 8),
          N8Switch(
            label: 'Als Startbildschirm (Home-App) anbieten',
            help: app.homeDefault
                ? 'Der N8 Client ist der Startbildschirm. Andere Apps öffnet die Mini-Ansicht über Menü → Apps.'
                : 'Für reine Funkgeräte wie das ELINK YM-258: Nach dem Einschalten fragt Android, welche App der '
                      'Startbildschirm sein soll – dort „N8 Client“ und „Immer“ wählen.',
            value: app.homeOffered || app.homeDefault,
            onChanged: (v) async {
              await app.setHomeApp(v);
              onChanged();
            },
          ),
          if (app.homeOffered && !app.homeDefault && !app.demo)
            Align(
              alignment: Alignment.centerLeft,
              child: N8Button('Startbildschirm wählen', icon: Icons.home_outlined, small: true, onPressed: app.openHomeSettings),
            ),
          // 1.46.0: PoC ohne Zello – PTT-Taste im Hintergrund
          const SizedBox(height: 10),
          Text(
            'PTT-Taste, wenn der Client nicht vorne ist',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: l.text),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              N8Chip(
                pn['service'] == true ? 'Bedienungshilfe an' : 'Bedienungshilfe aus',
                tone: pn['service'] == true ? N8Tone.ok : N8Tone.warn,
                icon: Icons.accessibility_new,
              ),
              N8Chip(
                pn['canFront'] == true ? 'Darf nach vorne kommen' : 'Kommt nicht von selbst nach vorne',
                tone: pn['canFront'] == true ? N8Tone.ok : N8Tone.warn,
                icon: Icons.open_in_new,
              ),
              if (app.pttWaiting) const N8Chip('PTT wartet auf Verbindung', tone: N8Tone.info, icon: Icons.hourglass_top),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Die Seitentaste sendet über den N8 Client – auch wenn eine andere App vorne ist oder der Client geschlossen '
            'wurde (früher übernahm das oft Zello). Tastencodes erreicht der Client im Hintergrund nur über die '
            'Bedienungshilfe „N8 Client – PTT-Taste“; Nachrichten der Firmware (z. B. com.zello.ptt.down) kommen immer an. '
            'Am Rechner richtet „Programmieren › Gerät einrichten“ das per USB in einem Schritt ein.',
            style: TextStyle(fontSize: 12.5, color: l.textDim),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              N8Button(
                'Bedienungshilfe öffnen',
                icon: Icons.accessibility_new,
                small: true,
                onPressed: () => app.openPttSetting('accessibility'),
              ),
              if (pn['overlay'] != true)
                N8Button(
                  'Über anderen Apps erlauben',
                  icon: Icons.layers_outlined,
                  small: true,
                  onPressed: () => app.openPttSetting('overlay'),
                ),
            ],
          ),
          N8Switch(
            label: 'Bei PTT nach vorne holen',
            help: 'Gesendet wird so oder so – an: der N8 Client erscheint dabei auf dem Display.',
            value: s.pttFront,
            onChanged: (v) => set(() => s.pttFront = v),
          ),
          N8Switch(
            label: 'Geschlossenen Client mit PTT starten',
            help: 'Läuft der Client gar nicht, startet ihn die PTT-Taste. Bleibt sie gedrückt, sendet er, sobald er verbunden ist.',
            value: s.pttWake,
            onChanged: (v) => set(() => s.pttWake = v),
          ),
          N8Switch(
            label: 'Nach dem Einschalten starten (Autostart)',
            help: app.homeDefault
                ? 'Als Startbildschirm startet der Client ohnehin mit dem Gerät.'
                : 'Startet den Client, sobald das Gerät hochgefahren ist.',
            value: s.bootStart,
            onChanged: (v) => set(() => s.bootStart = v),
          ),
          // 1.41.0: Gerät programmieren (N8 CPS) über WLAN – USB geht immer
          N8Switch(
            label: 'Programmieren über WLAN erlauben',
            help:
                'Der N8 Client am Rechner (Programmieren) darf dieses Gerät über WLAN einrichten – nur nach Bestätigung hier '
                'und mit PIN. USB geht immer; das Kennwort geht nie über WLAN.',
            value: s.cpsWlan,
            onChanged: (v) {
              set(() => s.cpsWlan = v);
              unawaited(app.cps.start());
            },
          ),
          if (app.cps.pinShown.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'PIN für den Rechner: ${app.cps.pinShown}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, fontFamily: n8Mono),
              ),
            ),
        ],
      ],
    );
  }
}

/// Status-LED des Geräts (1.44.0): Weg, Farben je Zustand, Prüfung des Geräts und „LED testen“.
class DeviceLedBox extends StatelessWidget {
  final AppController app;
  const DeviceLedBox(this.app, {super.key});

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app, app.led]),
      builder: (context, _) {
        final led = app.led;
        final s = app.settings;
        final on = led.available(app.pocActive) && s.ledMode != 'off';
        final narrow = MediaQuery.sizeOf(context).width < 560;
        void set(String k, Object v) {
          switch (k) {
            case 'ledMode':
              s.ledMode = '$v';
            case 'ledOnlyPoc':
              s.ledOnlyPoc = v == true;
            case 'ledIntents':
              s.ledIntents = '$v';
            case 'ledMap':
              s.ledMap = '$v';
              led.reapply();
            default:
              s.setLedSpec(k, '$v');
          }
          unawaited(app.saveSettings());
          app.notifyListeners();
        }

        Object? get(String k) => switch (k) {
          'ledMode' => s.ledMode,
          'ledOnlyPoc' => s.ledOnlyPoc,
          'ledIntents' => s.ledIntents,
          _ => s.ledSpec(k),
        };
        final res = led.results.entries.toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                LedDot(on ? led.shown : LedSpec.off, size: 18),
                N8Chip(
                  !on
                      ? (s.ledMode == 'off' ? 'LED aus' : 'nur auf PoC-Geräten')
                      : led.testing != null
                      ? 'Test: ${led.shown.label}'
                      : '${ledStates.firstWhere((e) => e.$1 == led.state, orElse: () => ledStates.last).$2} → ${led.shown.label}',
                  tone: on ? N8Tone.ok : N8Tone.idle,
                  icon: Icons.emoji_objects_outlined,
                ),
                if (on && led.backends.isNotEmpty) N8Chip('über ${led.backends.map(ledModeLabel).join(' + ')}', tone: N8Tone.info),
                if (on && led.probed && led.backends.isEmpty) const N8Chip('kein Weg gefunden', tone: N8Tone.warn),
              ],
            ),
            const SizedBox(height: 10),
            LedEditor(
              get: get,
              set: set,
              current: on ? led.state : null,
              compact: narrow,
              onTest: (spec, mode) => led.test(spec, mode: mode == 'auto' || mode == 'off' ? null : mode),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                N8Button(
                  'LED testen (alle Farben)',
                  icon: Icons.play_arrow_rounded,
                  small: true,
                  kind: N8BtnKind.primary,
                  onPressed: led.testing != null ? null : () => led.cycle(),
                ),
                for (final m in [if (led.probe.firmware.isNotEmpty) 'firmware', 'sysfs', 'input', 'notify', 'broadcast'])
                  N8Button(
                    'nur ${ledModeLabel(m)}',
                    icon: Icons.science_outlined,
                    small: true,
                    onPressed: led.testing != null ? null : () => led.test(const LedSpec('red', 'blink'), mode: m, seconds: 4),
                  ),
                N8Button('Gerät neu prüfen', icon: Icons.refresh, small: true, onPressed: led.runProbe),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: l.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'DIAGNOSE',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    led.probed ? led.describe() : 'Noch nicht geprüft – „Gerät neu prüfen“.',
                    style: TextStyle(fontSize: 12.5, color: l.text, height: 1.35),
                  ),
                  if (led.probe.nodes.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    for (final n in led.probe.nodes)
                      LedNodeRow(
                        n,
                        assigned: parseLedMap(s.ledMap)[n.name] ?? '',
                        lit: led.testing == n.name,
                        onAssign: (v) {
                          final m = parseLedMap(s.ledMap);
                          v.isEmpty ? m.remove(n.name) : m[n.name] = v;
                          set('ledMap', formatLedMap(m));
                        },
                        onTest: led.testing != null ? null : () => led.testNode(n),
                      ),
                    if (led.probe.nodes.any((n) => n.assignable)) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Passt eine Farbe nicht (z. B. Rot statt Grün): mit 🔦 jede LED einzeln einschalten und ihr die Farbe zuordnen, die sie wirklich hat.',
                        style: TextStyle(fontSize: 12, color: l.textDim),
                      ),
                    ],
                  ],
                  if (led.lastWrite != null && led.lastDesc.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    SelectableText(
                      'Zuletzt geschrieben: ${led.lastDesc}',
                      style: TextStyle(fontSize: 11.5, fontFamily: n8Mono, color: l.textDim),
                    ),
                  ],
                  if (res.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Letzte Rückmeldung: ${res.map((e) => '${ledModeLabel(e.key)}: ${e.value}').join(' · ')}',
                      style: TextStyle(fontSize: 12, color: l.textDim),
                    ),
                  ],
                  // 1.69.0: warum eine andere Farbe leuchten kann (Kernel-Trigger, Laden, Display an)
                  if (led.probed)
                    for (final h in led.hints)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.info_outline, size: 15, color: Color(0xFFFFB020)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(h, style: TextStyle(fontSize: 12, color: l.text, height: 1.3)),
                            ),
                          ],
                        ),
                      ),
                  const SizedBox(height: 8),
                  N8Button(
                    'Diagnose kopieren',
                    icon: Icons.copy_rounded,
                    small: true,
                    onPressed: !led.probed
                        ? null
                        : () {
                            Clipboard.setData(ClipboardData(text: led.diagnoseText()));
                            ScaffoldMessenger.maybeOf(context)
                                ?.showSnackBar(const SnackBar(content: Text('LED-Diagnose kopiert – z. B. in eine Nachricht einfügen.')));
                          },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Android lässt Apps nicht offiziell an die Geräte-LED. Ob ein Weg geht, entscheidet die Firmware: Leuchtet beim Test nichts, '
              'mit „Gerät programmieren“ am Rechner per USB „LED-Schnittstellen suchen“ – das liest die LED-Nachrichten der Firmware aus.',
              style: TextStyle(fontSize: 12, color: l.textDim, height: 1.35),
            ),
          ],
        );
      },
    );
  }
}
