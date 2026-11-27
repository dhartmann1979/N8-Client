// Hauptfenster: Kopfzeile mit Menü und Statusleiste (wie ADN-FRN-Server), darunter die Ansichten.
// Immer die ganze Fensterbreite, symmetrische gleich hohe Blöcke.

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../audio/bt_audio.dart';
import '../../core/app_controller.dart';
import '../../frn/frn_client.dart';
import '../../theme/n8_theme.dart';
import '../widgets/n8_widgets.dart';
import '../widgets/radio_panel.dart';
import 'admin_page.dart';
import 'live_panels.dart';
import 'settings_page.dart';
import 'stats_page.dart';
import '../widgets/perf_panel.dart';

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
    onOpenStats = () => setState(() => tab = 'stats');
    onOpenChat = () => setState(() => tab = MediaQuery.sizeOf(context).width >= 760 ? 'funk' : 'chat');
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
        child: SingleChildScrollView(
          child: SelectableText(r, style: const TextStyle(fontFamily: n8Mono, fontSize: 11)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 1180 && size.height >= 600;
    // Tablet / kleines Notebook: Funkgerät + Chat nebeneinander, Stationen als eigener Reiter
    final medium = !wide && size.width >= 760 && size.height >= 600;
    final compact = size.width < 700 || size.height < 600;
    // PoC-Funkgeräte und kleine Displays (z. B. 240×320, 320×480, 480×640, Querformat mit wenig Höhe)
    final tiny = size.width < 380 || size.height < 560;
    final admin = app.frn.isAdmin;
    final items = <N8MenuItem>[
      const N8MenuItem('funk', 'Funk', Icons.podcasts_rounded),
      if (!wide && !medium) N8MenuItem('chat', 'Chat', Icons.forum_outlined, badge: app.unreadTotal),
      if (!wide) const N8MenuItem('stations', 'Stationen', Icons.people_alt_outlined),
      const N8MenuItem('stats', 'Statistik', Icons.insights_outlined),
      if (admin) const N8MenuItem('admin', 'Verwalten', Icons.admin_panel_settings_outlined, admin: true),
      const N8MenuItem('settings', 'Einstellungen', Icons.settings_outlined),
    ];
    // Gewählten Reiter behalten; nur anzeigen, was es in dieser Breite gibt (Chat/Stationen stecken breit in „Funk“).
    final tab = items.any((i) => i.key == this.tab) ? this.tab : 'funk';
    app.chatVisible = wide || medium ? tab == 'funk' : tab == 'chat';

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
      if (app.settings.blePtt)
        StripItem(
          app.ble.connected ? N8Tone.ok : N8Tone.warn,
          'BT-Taste',
          value: app.ble.connected && app.ble.battery >= 0 ? '${app.ble.battery} %' : app.ble.status,
          long: true,
        ),
      if (app.btAudio.active) StripItem(N8Tone.info, 'BT-Audio', value: app.btAudio.summary, long: true),
      if (app.pttActive) const StripItem(N8Tone.bad, 'Sendet'),
    ];
    final stripRight = <StripItem>[
      if (app.updateAvailable) StripItem(N8Tone.warn, 'Update', value: app.latest!.version, onTap: () => setState(() => this.tab = 'settings')),
      StripItem(N8Tone.plain, 'v${app.version}', long: true),
    ];

    final brand = tiny
        ? const N8Logo(size: 28)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              N8Logo(size: compact ? 40 : 52),
              SizedBox(width: compact ? 10 : 14),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GradientText(
                      'N8 Client',
                      gradient: l.titleGradient,
                      style: TextStyle(fontSize: compact ? 19 : 23, fontWeight: FontWeight.w700, letterSpacing: -.4),
                    ),
                    Text(
                      app.settings.account.callsign.isEmpty
                          ? 'FreeRadioNetwork · Die N8schicht'
                          : '${app.settings.account.callsign} · ${app.settings.server.label}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: compact ? 11.5 : 12.5, color: l.textDim),
                    ),
                  ],
                ),
              ),
            ],
          );

    final actions = <Widget>[
      if (online && !compact) ...[_statusMenu(l), const SizedBox(width: 8)],
      if (online)
        compact
            ? N8Button('', icon: Icons.power_settings_new, kind: N8BtnKind.danger, small: tiny, onPressed: app.disconnect)
            : SizedBox(
                height: 36,
                child: N8Button('Trennen', icon: Icons.power_settings_new, kind: N8BtnKind.danger, onPressed: app.disconnect),
              )
      else
        SizedBox(
          height: compact ? null : 36,
          child: N8Button(
            frn.state == FrnState.connecting || frn.state == FrnState.loggingIn ? (compact ? '' : 'Abbrechen') : (compact ? '' : 'Verbinden'),
            icon: Icons.power_settings_new,
            kind: frn.state == FrnState.connecting || frn.state == FrnState.loggingIn ? N8BtnKind.normal : N8BtnKind.good,
            small: tiny,
            onPressed: frn.state == FrnState.connecting || frn.state == FrnState.loggingIn
                ? app.disconnect
                : () {
                    if (!app.settings.account.complete) {
                      setState(() => this.tab = 'settings');
                    }
                    unawaited(app.connect());
                  },
          ),
        ),
    ];

    Widget body;
    switch (tab) {
      case 'settings':
        body = SettingsPage(app, initial: app.settings.account.complete ? widget.initialSettings : 'account');
      case 'admin':
        body = AdminPage(app);
      case 'stats':
        body = StatsPage(app);
      case 'chat':
        body = Glass(child: ChatPanel(app));
      case 'stations':
        body = ListView(
          children: [
            Glass(child: RoomsPanel(app)),
            const SizedBox(height: 14),
            Glass(child: StationsPanel(app, scroll: false)),
          ],
        );
      default:
        body = tiny ? _funkTiny(size) : (wide ? _funkWide(size) : (medium ? _funkMedium(size) : _funkNarrow(size)));
    }

    final pad = tiny ? 4.0 : (compact ? 8.0 : 16.0);
    final scaffold = Scaffold(
      backgroundColor: Colors.transparent,
      body: N8Background(
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, pad * .6, pad, pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                N8TopBar(
                  compact: compact,
                  tiny: tiny,
                  brand: brand,
                  menu: N8Menu(items: items, active: tab, compact: compact, tiny: tiny, onSelect: (k) => setState(() => this.tab = k)),
                  actions: actions,
                  strip: strip,
                  stripRight: stripRight,
                ),
                if (!app.settings.account.complete && !app.demo && tab != 'settings') ...[
                  const SizedBox(height: 12),
                  _banner(
                    l,
                    'Willkommen! Trage zuerst dein FRN-Konto ein – oder fordere ein Passwort an.',
                    'Zum FRN-Konto',
                    () => setState(() => this.tab = 'settings'),
                  ),
                ],
                if (app.updater.readyPath != null && app.updateProgress?.phase == 'bereit' && !app.demo) ...[
                  SizedBox(height: tiny ? 6 : 12),
                  _banner(
                    l,
                    'Version ${app.updater.readyVersion} ist geladen und wird in einer ruhigen Minute installiert.',
                    'Jetzt installieren',
                    app.installUpdate,
                  ),
                ] else if (app.updater.busy && app.updateProgress != null && !app.demo) ...[
                  SizedBox(height: tiny ? 6 : 12),
                  _banner(l, app.updateProgress!.text, 'Details', () => setState(() => this.tab = 'settings')),
                ],
                if (frn.state == FrnState.error && !app.demo) ...[
                  const SizedBox(height: 12),
                  _banner(l, frn.stateDetail, 'Konto prüfen', () => setState(() => this.tab = 'settings'), warn: true),
                ],
                SizedBox(height: tiny ? 6 : (compact ? 10 : 16)),
                Expanded(child: body),
              ],
            ),
          ),
        ),
      ),
    );
    // Android „Zurück“: erst zum Funk-Reiter, dann App in den Hintergrund – sie bleibt verbunden
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (this.tab != 'funk') {
          setState(() => this.tab = 'funk');
        } else {
          moveAppToBack();
        }
      },
      child: scaffold,
    );
  }

  Widget _banner(N8Look l, String text, String action, VoidCallback onTap, {bool warn = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: LinearGradient(
        colors: warn
            ? [N8Colors.orange.withValues(alpha: .25), N8Colors.amber.withValues(alpha: .10)]
            : [N8Colors.blue.withValues(alpha: .25), N8Colors.indigo.withValues(alpha: .12)],
      ),
      border: Border.all(color: (warn ? N8Colors.amber : N8Colors.blue).withValues(alpha: .45)),
    ),
    child: Row(
      children: [
        Icon(warn ? Icons.warning_amber_rounded : Icons.info_outline, color: l.text, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: TextStyle(color: l.text, fontSize: 13.5)),
        ),
        const SizedBox(width: 10),
        N8Button(action, small: true, onPressed: onTap),
      ],
    ),
  );

  Widget _statusMenu(N8Look l) {
    const labels = ['Verfügbar', 'Nicht verfügbar', 'Abwesend'];
    const tones = [N8Tone.ok, N8Tone.warn, N8Tone.idle];
    return PopupMenuButton<int>(
      tooltip: 'Eigener Status',
      onSelected: app.setStatus,
      itemBuilder: (_) => [
        for (var i = 0; i < 3; i++)
          PopupMenuItem(
            value: i,
            child: Row(children: [StatusDot(tones[i], size: 8), const SizedBox(width: 10), Text(labels[i])]),
          ),
      ],
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: l.glassStrong,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: l.glassBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatusDot(tones[app.settings.status.clamp(0, 2)], size: 8),
            const SizedBox(width: 8),
            Text(
              labels[app.settings.status.clamp(0, 2)],
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: l.text),
            ),
            Icon(Icons.arrow_drop_down, size: 18, color: l.textDim),
          ],
        ),
      ),
    );
  }

  /// Breite Ansicht: drei gleich hohe Spalten – Räume & Stationen | Funkgerät, PTT, zuletzt gehört | Chat. Nichts blättert;
  /// die Instrumente klappen nur auf, wenn genug Höhe da ist (sonst als Fenster).
  Widget _funkWide(Size size) {
    final centerFlex = size.width >= 1500 ? 8 : (size.width >= 1280 ? 7 : 6);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 3,
          child: Glass(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RoomsPanel(app),
                const SizedBox(height: 10),
                Expanded(child: StationsPanel(app)),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          flex: centerFlex,
          child: LayoutBuilder(
            builder: (_, c) {
              // festes Display oben, darunter füllt die PTT-Taste den Rest – nichts blättert
              final ptt = ((c.maxHeight - 260) * .55).clamp(96.0, 190.0);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RadioPanel(app, statsInline: false),
                  const SizedBox(height: 16),
                  Expanded(child: PttCard(app, size: ptt)),
                ],
              );
            },
          ),
        ),
        const SizedBox(width: 16),
        Expanded(flex: 4, child: Glass(child: ChatPanel(app))),
      ],
    );
  }

  /// Mittlere Breite (Tablet): Funkgerät mit PTT links, Chat rechts – gleich hoch.
  Widget _funkMedium(Size size) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(flex: 6, child: _funkNarrow(size)),
        const SizedBox(width: 14),
        Expanded(flex: 5, child: Glass(child: ChatPanel(app))),
      ],
    );
  }

  /// Schmale Ansicht (Handy): festes Display oben, zuletzt gehört dazwischen, PTT unten – nichts blättert außer der Liste.
  Widget _funkNarrow(Size size) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RadioPanel(app, statsInline: false),
        const SizedBox(height: 10),
        Expanded(
          // Bluetooth-PTT-Taste verbunden: statt der Bildschirm-Taste Leistungswerte und Grafen
          child: app.hidePttButton
              ? PerfPanel(app)
              : LayoutBuilder(builder: (_, c) => PttCard(app, size: math.min(c.maxWidth * .5, c.maxHeight - 90).clamp(90.0, 200.0))),
        ),
      ],
    );
  }

  /// PoC-Funkgeräte und sehr kleine Displays: nur Display und PTT – im Querformat nebeneinander.
  Widget _funkTiny(Size size) {
    final landscape = size.width > size.height;
    if (landscape && size.width >= 640) {
      // Handy quer: links das Funkgerät über die volle Höhe, rechts eine PTT-Karte, die genau hineinpasst
      // mit Leistungs-Panel etwas breiter, damit zwei Grafen nebeneinander passen
      final side = app.hidePttButton ? (size.width * .44).clamp(300.0, 440.0) : (size.width * .34).clamp(230.0, 330.0);
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: RadioPanel(app, size: RadioSize.landscape)),
            const SizedBox(width: 12),
            SizedBox(
              width: side,
              child: app.hidePttButton
                  ? PerfPanel(app)
                  : LayoutBuilder(builder: (_, c) => PttCard(app, size: math.min(side - 70, c.maxHeight - 96).clamp(80.0, 200.0))),
            ),
          ],
        ),
      );
    }
    if (landscape) {
      final ptt = (size.height * .42).clamp(72.0, 150.0);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(child: RadioPanel(app, size: RadioSize.mini)),
          ),
          const SizedBox(width: 6),
          Center(child: PttButton(app, size: ptt)),
          const SizedBox(width: 4),
        ],
      );
    }
    final ptt = (size.width * .46).clamp(80.0, 160.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RadioPanel(app, size: RadioSize.mini),
        const SizedBox(height: 6),
        if (app.hidePttButton && size.height >= 560)
          Expanded(child: PerfPanel(app))
        else
          Expanded(
            child: LayoutBuilder(
              builder: (_, c) => Center(child: PttButton(app, size: math.min(ptt, c.maxHeight - 8).clamp(60.0, 200.0))),
            ),
          ),
      ],
    );
  }
}
