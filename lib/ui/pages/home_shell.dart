// Hauptfenster: Kopfzeile mit Menü und Statusleiste (wie ADN-FRN-Server), darunter die Ansichten.
// Immer die ganze Fensterbreite, symmetrische gleich hohe Blöcke.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../frn/frn_client.dart';
import '../../theme/n8_theme.dart';
import '../widgets/n8_widgets.dart';
import 'admin_page.dart';
import 'live_panels.dart';
import 'settings_page.dart';

class HomeShell extends StatefulWidget {
  final AppController app;
  final String initialTab;
  final String initialSettings;
  const HomeShell(this.app, {super.key, this.initialTab = 'funk', this.initialSettings = 'account'});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late String tab = widget.initialTab;
  bool _crashShown = false;

  AppController get app => widget.app;

  @override
  void initState() {
    super.initState();
    onOpenChat = () => setState(() => tab = MediaQuery.sizeOf(context).width >= 1000 ? 'funk' : 'chat');
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeCrash());
  }

  void _maybeCrash() {
    final r = app.crashReport;
    if (r == null || _crashShown || !mounted) return;
    _crashShown = true;
    showN8Dialog<void>(
      context,
      title: 'Der N8 Client wurde unerwartet beendet',
      subtitle: 'Der Fehler wurde festgehalten. Die Verbindung wird wie gewohnt neu aufgebaut.',
      width: 560,
      body: (_) => Container(
        constraints: const BoxConstraints(maxHeight: 220),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: .3), borderRadius: BorderRadius.circular(12)),
        child: SingleChildScrollView(child: SelectableText(r, style: const TextStyle(fontFamily: n8Mono, fontSize: 11))),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 1000;
    final compact = size.width < 700;
    final admin = app.frn.isAdmin;
    final items = <N8MenuItem>[
      const N8MenuItem('funk', 'Funk', Icons.podcasts_rounded),
      if (!wide) N8MenuItem('chat', 'Chat', Icons.forum_outlined, badge: app.unreadTotal),
      if (!wide) N8MenuItem('stations', 'Stationen', Icons.people_alt_outlined, badge: 0),
      if (admin) const N8MenuItem('admin', 'Verwalten', Icons.admin_panel_settings_outlined, admin: true),
      const N8MenuItem('settings', 'Einstellungen', Icons.settings_outlined),
    ];
    // Gewählten Reiter behalten; nur anzeigen, was es in dieser Breite gibt (Chat/Stationen stecken breit in „Funk“).
    final tab = items.any((i) => i.key == this.tab) ? this.tab : 'funk';
    app.chatVisible = wide ? tab == 'funk' : tab == 'chat';

    final frn = app.frn;
    final online = frn.online || app.demo;
    final (N8Tone conTone, String conText) = switch (frn.state) {
      _ when app.demo => (N8Tone.ok, 'Verbunden'),
      FrnState.online => (N8Tone.ok, 'Verbunden'),
      FrnState.connecting || FrnState.loggingIn => (N8Tone.warn, frn.state == FrnState.loggingIn ? 'Anmeldung' : 'Verbinde'),
      FrnState.error => (N8Tone.bad, 'Abgelehnt'),
      _ => (N8Tone.idle, 'Getrennt'),
    };
    final strip = <StripItem>[
      StripItem(conTone, 'FRN', value: conText),
      StripItem(online ? N8Tone.info : N8Tone.idle, 'Raum', value: app.currentRoom.isEmpty ? '–' : app.currentRoom),
      if (online) StripItem(N8Tone.plain, 'Stationen', value: '${app.stations.length}'),
      if (online && frn.access.isNotEmpty) StripItem(frn.isAdmin ? N8Tone.info : N8Tone.plain, 'Zugang', value: frn.access, long: true),
      if (online && frn.connectedHost.isNotEmpty) StripItem(N8Tone.plain, 'Server', value: frn.connectedHost, long: true),
      StripItem(app.audio.inputReady || app.demo ? N8Tone.ok : N8Tone.bad, 'Mikrofon', long: true),
      if (app.settings.blePtt) StripItem(app.ble.connected ? N8Tone.ok : N8Tone.warn, 'BT-Taste', value: app.ble.status, long: true),
      if (app.pttActive) const StripItem(N8Tone.bad, 'Sendet'),
    ];
    final stripRight = <StripItem>[
      if (app.updateAvailable)
        StripItem(N8Tone.warn, 'Update', value: app.latest!.version, onTap: () => setState(() => this.tab = 'settings')),
      StripItem(N8Tone.plain, 'v${app.version}', long: true),
    ];

    final brand = Row(mainAxisSize: MainAxisSize.min, children: [
      N8Logo(size: compact ? 40 : 52),
      SizedBox(width: compact ? 10 : 14),
      Flexible(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          GradientText('N8 Client', gradient: l.titleGradient, style: TextStyle(fontSize: compact ? 19 : 23, fontWeight: FontWeight.w700, letterSpacing: -.4)),
          Text(
            app.settings.account.callsign.isEmpty ? 'FreeRadioNetwork · Die N8schicht' : '${app.settings.account.callsign} · ${app.settings.server.label}',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: compact ? 11.5 : 12.5, color: l.textDim),
          ),
        ]),
      ),
    ]);

    final actions = <Widget>[
      if (online && !compact) ...[_statusMenu(l), const SizedBox(width: 8)],
      if (online)
        N8Button(compact ? '' : 'Trennen', icon: Icons.power_settings_new, kind: N8BtnKind.danger, small: compact, onPressed: app.disconnect)
      else
        N8Button(
          frn.state == FrnState.connecting || frn.state == FrnState.loggingIn ? (compact ? '' : 'Abbrechen') : (compact ? '' : 'Verbinden'),
          icon: Icons.power_settings_new,
          kind: frn.state == FrnState.connecting || frn.state == FrnState.loggingIn ? N8BtnKind.normal : N8BtnKind.good,
          small: compact,
          onPressed: frn.state == FrnState.connecting || frn.state == FrnState.loggingIn
              ? app.disconnect
              : () {
                  if (!app.settings.account.complete) {
                    setState(() => this.tab = 'settings');
                  }
                  unawaited(app.connect());
                },
        ),
    ];

    Widget body;
    switch (tab) {
      case 'settings':
        body = SettingsPage(app, initial: app.settings.account.complete ? widget.initialSettings : 'account');
      case 'admin':
        body = AdminPage(app);
      case 'chat':
        body = Glass(child: ChatPanel(app));
      case 'stations':
        body = ListView(children: [
          Glass(child: RoomsPanel(app)),
          const SizedBox(height: 14),
          Glass(child: StationsPanel(app, scroll: false)),
        ]);
      default:
        body = wide ? _funkWide(size) : _funkNarrow(size);
    }

    final pad = compact ? 8.0 : 16.0;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: N8Background(
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, pad * .6, pad, pad),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              N8TopBar(
                compact: compact,
                brand: brand,
                menu: N8Menu(items: items, active: tab, compact: compact, onSelect: (k) => setState(() => this.tab = k)),
                actions: actions,
                strip: strip,
                stripRight: stripRight,
              ),
              if (!app.settings.account.complete && !app.demo && tab != 'settings') ...[
                const SizedBox(height: 12),
                _banner(l, 'Willkommen! Trage zuerst dein FRN-Konto ein – oder fordere ein Passwort an.', 'Zum FRN-Konto', () => setState(() => this.tab = 'settings')),
              ],
              if (frn.state == FrnState.error && !app.demo) ...[
                const SizedBox(height: 12),
                _banner(l, frn.stateDetail, 'Konto prüfen', () => setState(() => this.tab = 'settings'), warn: true),
              ],
              SizedBox(height: compact ? 10 : 16),
              Expanded(child: body),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _banner(N8Look l, String text, String action, VoidCallback onTap, {bool warn = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
              colors: warn
                  ? [N8Colors.orange.withValues(alpha: .25), N8Colors.amber.withValues(alpha: .10)]
                  : [N8Colors.blue.withValues(alpha: .25), N8Colors.indigo.withValues(alpha: .12)]),
          border: Border.all(color: (warn ? N8Colors.amber : N8Colors.blue).withValues(alpha: .45)),
        ),
        child: Row(children: [
          Icon(warn ? Icons.warning_amber_rounded : Icons.info_outline, color: l.text, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: l.text, fontSize: 13.5))),
          const SizedBox(width: 10),
          N8Button(action, small: true, onPressed: onTap),
        ]),
      );

  Widget _statusMenu(N8Look l) {
    const labels = ['Verfügbar', 'Nicht verfügbar', 'Abwesend'];
    const tones = [N8Tone.ok, N8Tone.warn, N8Tone.idle];
    return PopupMenuButton<int>(
      tooltip: 'Eigener Status',
      onSelected: app.setStatus,
      itemBuilder: (_) => [
        for (var i = 0; i < 3; i++)
          PopupMenuItem(value: i, child: Row(children: [StatusDot(tones[i], size: 8), const SizedBox(width: 10), Text(labels[i])])),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: l.glassStrong, borderRadius: BorderRadius.circular(999), border: Border.all(color: l.glassBorder)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          StatusDot(tones[app.settings.status.clamp(0, 2)], size: 8),
          const SizedBox(width: 8),
          Text(labels[app.settings.status.clamp(0, 2)], style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: l.text)),
          Icon(Icons.arrow_drop_down, size: 18, color: l.textDim),
        ]),
      ),
    );
  }

  /// Breite Ansicht: drei gleich hohe Spalten – Räume & Stationen | Aktiv, PTT, zuletzt gehört | Chat.
  Widget _funkWide(Size size) {
    final pttSize = size.height < 760 ? 120.0 : 150.0;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        flex: 4,
        child: Glass(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ConstrainedBox(constraints: BoxConstraints(maxHeight: size.height * .32), child: SingleChildScrollView(child: RoomsPanel(app))),
            const SizedBox(height: 10),
            Expanded(child: StationsPanel(app)),
          ]),
        ),
      ),
      const SizedBox(width: 16),
      Expanded(
        flex: 5,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TalkerCard(app),
          const SizedBox(height: 16),
          PttCard(app, size: pttSize),
          const SizedBox(height: 16),
          Expanded(child: Glass(child: SingleChildScrollView(child: HeardPanel(app, max: 12)))),
        ]),
      ),
      const SizedBox(width: 16),
      Expanded(flex: 5, child: Glass(child: ChatPanel(app))),
    ]);
  }

  /// Schmale Ansicht (Handy): Aktiv oben, große PTT-Taste, zuletzt gehört.
  Widget _funkNarrow(Size size) {
    final ptt = (size.width * .42).clamp(120.0, 190.0);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TalkerCard(app),
      const SizedBox(height: 12),
      Expanded(child: Glass(child: SingleChildScrollView(child: HeardPanel(app, max: 10)))),
      const SizedBox(height: 12),
      PttCard(app, size: ptt),
    ]);
  }
}
