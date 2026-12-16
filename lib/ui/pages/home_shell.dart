// Hauptfenster: Kopfzeile mit Menü und Statusleiste (wie ADN-FRN-Server), darunter die Ansichten.
// Immer die ganze Fensterbreite, symmetrische gleich hohe Blöcke.

import 'dart:async';
import 'dart:io' show Platform;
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
import '../widgets/layout_view.dart';
import '../widgets/update_card.dart';
import '../widgets/poc_panel.dart';
import '../../core/poc_device.dart' show infoLevel, isTinyScreen, useMiniView;
import 'mini_shell.dart';
import 'cps_page.dart';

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
    onOpenFunk = () => setState(() => tab = 'funk');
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

  Future<void> _askQuit() async {
    final home = app.homeDefault;
    final ok = await showN8Dialog<bool>(
      context,
      title: home ? 'Trennen?' : 'N8 Client beenden?',
      body: (ctx) => Text(
        home
            ? 'Der N8 Client ist der Startbildschirm und bleibt deshalb geöffnet. Er meldet sich vom FRN-Server ab und '
                  'beendet den Hintergrunddienst.'
            : 'Meldet vom FRN-Server ab, beendet Hintergrunddienst, Gateway und APRS und schließt den Client. '
                  'Ist „PTT startet den Client“ eingeschaltet, öffnet ihn die PTT-Taste wieder.',
        style: TextStyle(color: N8Scope.of(context).textDim, height: 1.45),
      ),
      actions: (ctx) => [
        N8Button('Abbrechen', onPressed: () => Navigator.pop(ctx, false)),
        N8Button(home ? 'Trennen' : 'Beenden', icon: Icons.exit_to_app, kind: N8BtnKind.danger, onPressed: () => Navigator.pop(ctx, true)),
      ],
    );
    if (ok == true) await app.quit();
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
    final tiny = isTinyScreen(size.width, size.height, display: app.display);
    // 1.39.0: Mini-Display (z. B. ELINK YM-258, 160×128) – eigene Ansicht mit Tastenbedienung
    final miniOk = useMiniView(size.width, size.height, app.settings.miniView,
        knownMini: app.poc.mini && app.settings.pocMode != 'off',
        touchlessPoc: app.poc.isPoc && !app.poc.touch && app.settings.pocMode != 'off',
        display: app.display);
    // 1.46.0: PoC-Gerät mit kleinem Display: Vollbild ohne Android-Leisten (Einstellung Anzeige › Vollbild)
    final fs = app.wantFullscreen(tiny || miniOk);
    if (fs != app.fullscreenOn) WidgetsBinding.instance.addPostFrameCallback((_) => app.applyFullscreen(fs));
    if (miniOk && !app.miniOff) {
      return MiniShell(
        app,
        onFullView: (t) => setState(() {
          app.miniOff = true;
          this.tab = t;
        }),
      );
    }
    final admin = app.frn.isAdmin;
    final items = <N8MenuItem>[
      const N8MenuItem('funk', 'Funk', Icons.podcasts_rounded),
      if (!wide && !medium) N8MenuItem('chat', 'Chat', Icons.forum_outlined, badge: app.unreadTotal),
      if (!wide) const N8MenuItem('stations', 'Stationen', Icons.people_alt_outlined),
      const N8MenuItem('stats', 'Statistik', Icons.insights_outlined),
      if (admin) const N8MenuItem('admin', 'Verwalten', Icons.admin_panel_settings_outlined, admin: true),
      const N8MenuItem('settings', 'Einstellungen', Icons.settings_outlined),
      // 1.40.0: Gerät programmieren (N8 CPS) – am Rechner per USB/WLAN; 1.68.0 auch am Handy/Tablet (nur WLAN),
      // nicht auf dem PoC-Gerät selbst (kleines Display)
      if (!tiny && ((wide && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) || app.settings.cpsTab || (app.demo && Platform.environment['N8_CPS_PHONE'] == '1'))) const N8MenuItem('cps', 'Programmieren', Icons.developer_board),
      if (miniOk) const N8MenuItem('mini', 'Mini-Ansicht', Icons.smartphone_outlined),
    ];
    // Gewählten Reiter behalten; nur anzeigen, was es in dieser Breite gibt (Chat/Stationen stecken breit in „Funk“).
    final tab = items.any((i) => i.key == this.tab) ? this.tab : 'funk';
    // Geräteklasse der eigenen Anordnung (PoC-Geräte und sehr kleine Displays bleiben fest)
    final landscapePhone = tiny && size.width > size.height && size.width >= 640;
    final String? cls = wide ? 'desktop' : (medium ? 'tablet' : (!tiny ? 'portrait' : (landscapePhone ? 'landscape' : null)));
    final chatInFunk = cls != null && app.layoutFor(cls).has('chat');
    app.chatVisible = (tab == 'funk' && chatInFunk) || tab == 'chat';
    if (tab != 'funk' && app.layoutEditing) app.layoutEditing = false;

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
      StripItem(app.settings.status == 0 ? N8Tone.ok : (app.settings.status == 1 ? N8Tone.warn : N8Tone.bad), 'Betrieb', value: app.qCode),
      if (online && frn.access.isNotEmpty) StripItem(frn.isAdmin ? N8Tone.info : N8Tone.plain, 'Zugang', value: frn.access, long: true),
      if (online && frn.connectedHost.isNotEmpty) StripItem(N8Tone.plain, 'Server', value: frn.connectedHost, long: true),
      StripItem(app.audio.inputReady || app.demo ? N8Tone.ok : N8Tone.bad, 'Mikrofon', long: true),
      if (app.settings.opMode == 'crosslink') const StripItem(N8Tone.info, 'Modus', value: 'Crosslink', long: true),
      if (app.settings.opMode == 'gateway')
        StripItem(
          !app.gateway.ready && !app.demo
              ? N8Tone.bad
              : app.gateway.radioPtt
                  ? N8Tone.bad
                  : (app.gateway.cos ? N8Tone.info : N8Tone.ok),
          'Gateway',
          value: !app.gateway.ready && !app.demo
              ? 'Interface fehlt'
              : app.gateway.radioPtt
                  ? 'Funkgerät sendet'
                  : (app.gateway.cos ? 'Squelch offen' : app.gateway.ifName),
          long: true,
        ),
      if (app.settings.opMode == 'client' && app.settings.vox)
        StripItem(
          app.pttActive && app.pttSource == 'vox' ? N8Tone.bad : (app.voxReady ? N8Tone.ok : N8Tone.idle),
          'VOX',
          value: app.pttActive && app.pttSource == 'vox' ? 'sendet' : (app.voxOpen && app.voxReady ? 'Stimme' : 'ein'),
          long: true,
        ),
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
      // 1.66.0: Android/PoC – Client wirklich beenden (Zurück schickt ihn nur in den Hintergrund)
      if (app.canQuit)
        Tooltip(
          message: app.homeDefault ? 'Trennen (Startbildschirm bleibt)' : 'N8 Client beenden',
          child: SizedBox(
            height: compact ? null : 36,
            child: N8Button('', icon: Icons.exit_to_app, small: tiny, onPressed: app.quitting ? null : _askQuit),
          ),
        ),
      // Anordnung der Funk-Ansicht bearbeiten
      if (tab == 'funk' && cls != null)
        Tooltip(
          message: app.layoutEditing ? 'Bearbeiten beenden' : 'Anordnung bearbeiten',
          child: SizedBox(
            height: compact ? null : 36,
            child: N8Button('', icon: app.layoutEditing ? Icons.check_rounded : Icons.dashboard_customize_outlined,
                kind: app.layoutEditing ? N8BtnKind.primary : N8BtnKind.normal, small: tiny, onPressed: () => app.setLayoutEditing(!app.layoutEditing)),
          ),
        ),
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
      case 'cps':
        body = CpsPage(app);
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
        body = cls == null ? _funkTiny(size) : FunkLayoutView(app, cls: cls);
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
                  menu: N8Menu(items: items, active: tab, compact: compact, tiny: tiny, onSelect: (k) => setState(() {
                    if (k == 'mini') {
                      app.miniOff = false;
                      this.tab = 'funk';
                    } else {
                      this.tab = k;
                    }
                  })),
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
                // Update: feste Höhe und Breite in jeder Phase – nichts springt beim Laden
                if (app.updateProgress != null &&
                    (app.demoUpdate ||
                        !app.demo &&
                            ((app.updater.readyPath != null && app.updateProgress!.phase == 'bereit') ||
                                (app.updater.busy || app.updateProgress!.phase == 'installieren')))) ...[
                  SizedBox(height: tiny ? 6 : 12),
                  UpdateCard(
                    app.updateProgress!,
                    compact: compact,
                    action: app.updateProgress!.phase == 'bereit' ? 'Jetzt installieren' : 'Details',
                    onAction: app.updateProgress!.phase == 'bereit'
                        ? app.installUpdate
                        : () => setState(() {
                              settingsJump = 'update';
                              this.tab = 'settings';
                            }),
                  ),
                ],
                // Nötige Freigabe fehlt (z. B. Mikrofon): Hinweis mit direktem Weg zur Prüfung
                if (app.permBanner.isNotEmpty && !app.demo && tab != 'settings') ...[
                  SizedBox(height: tiny ? 6 : 12),
                  _banner(
                    l,
                    'Freigabe fehlt: ${app.permBanner.map((p) => p.label).join(', ')} – ${app.permBanner.first.detail}',
                    'Beheben',
                    () => setState(() {
                      settingsJump = 'perm';
                      this.tab = 'settings';
                    }),
                    warn: true,
                  ),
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
        // Einstellungen am Handy: erst zurück zur Übersicht
        if (this.tab == 'settings' && (settingsBackHandler?.call() ?? false)) return;
        if (this.tab != 'funk') {
          setState(() => this.tab = 'funk');
        } else if (miniOk) {
          setState(() => app.miniOff = false); // Mini-Display: zurück zur Mini-Ansicht
        } else if (!app.homeDefault) {
          moveAppToBack(); // als Startbildschirm (Home-App) bleibt der Client stehen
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


  /// PoC-Funkgeräte und sehr kleine Displays: nur Display und PTT – im Querformat nebeneinander.
  Widget _funkTiny(Size size) {
    final landscape = size.width > size.height;
    if (landscape && size.width >= 640) {
      // Handy quer: links das Funkgerät über die volle Höhe, rechts die Anzeige „Pegel live“ mit PTT-Taste davor
      // bzw. mit Zustand der Bluetooth-Taste und Grafen
      final side = (size.width * .44).clamp(300.0, 440.0);
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: RadioPanel(app, size: RadioSize.landscape, level: false, btLine: !app.hidePttButton)),
            const SizedBox(width: 12),
            SizedBox(
              width: side,
              child: app.hidePttButton
                  ? PerfPanel(app, stage: true)
                  : LayoutBuilder(builder: (_, c) {
                      final w = c.maxWidth - 40, h = c.maxHeight - 64 - 40;
                      return PttCard(app, stage: true, size: (math.min(w, h) * .62).clamp(72.0, 200.0));
                    }),
            ),
          ],
        ),
      );
    }
    // PoC-Funkgerät mit eigener PTT-Taste: statt der Schaltfläche Infos – so viele, wie das Display hergibt
    final pocView = app.pocActive && app.hidePttButton && !app.blePttReady;
    final level = infoLevel(size.width, size.height, app.settings.infoLevel, display: app.display);
    // 1.80.0: Touchscreen-PoC (z. B. Hytera P50): flache PTT-Leiste statt der Zeile „PTT-Taste bereit“
    final bar = pocView && app.pocPttBar;
    final barH = (math.min(size.width, size.height) * .17).clamp(40.0, 60.0);
    if (landscape && pocView) {
      // quer: links Display und Zustand der PTT-Taste, rechts die letzten Durchgänge (ab Stufe „mittel“)
      final left = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: SingleChildScrollView(child: RadioPanel(app, size: RadioSize.mini))),
        const SizedBox(height: 4),
        if (bar) PttBar(app, height: barH) else PocInfoPanel(app, level: 0, list: false),
      ]);
      if (level == 0 || size.width < 420) return left;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: left),
          const SizedBox(width: 6),
          SizedBox(width: (size.width * .42).clamp(170.0, 320.0), child: PocInfoPanel(app, level: level, head: false)),
        ],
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
          Stack(alignment: Alignment.center, children: [
            PttButton(app, size: ptt),
            Positioned(top: 0, right: 0, child: QStatusButton(app, height: 28)),
          ]),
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
        if (pocView && bar) ...[
          Expanded(child: PocInfoPanel(app, level: level, head: false)),
          const SizedBox(height: 6),
          PttBar(app, height: barH),
        ] else if (pocView)
          Expanded(child: PocInfoPanel(app, level: level))
        else if (app.hidePttButton && size.height >= 560)
          Expanded(child: PerfPanel(app))
        else
          Expanded(
            child: LayoutBuilder(
              builder: (_, c) => Stack(children: [
                Center(child: PttButton(app, size: math.min(ptt, c.maxHeight - 8).clamp(60.0, 200.0))),
                Positioned(top: 4, right: 0, child: QStatusButton(app, height: 28)),
              ]),
            ),
          ),
      ],
    );
  }
}
