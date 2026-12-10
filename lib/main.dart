// N8 Client – FRN-Client im Die-N8schicht-Design für Windows, macOS, Linux, Android und iOS.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/app_controller.dart';
import 'core/layout.dart';
import 'core/mini_layout.dart';
import 'core/self_update.dart';
import 'core/start_log.dart';
import 'core/updater.dart';
import 'core/net_type.dart';
import 'theme/radio_skins.dart';
import 'core/log.dart';
import 'theme/n8_theme.dart';
import 'ui/pages/home_shell.dart';

/// 1.54.0: Läuft schon eine Oberfläche? Sonst zeigt ein Fehler vor runApp() die Fehlerseite statt eines
/// unsichtbaren Prozesses (das Windows-Fenster erscheint erst mit dem ersten Bild).
bool _uiStarted = false;

void _showStartError(Object e, StackTrace? s) {
  if (_uiStarted) return;
  _uiStarted = true;
  unawaited(StartLog.step('FEHLER beim Start: $e'));
  runApp(StartErrorApp(StartLog.report(e, s)));
}

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await StartLog.step('main() läuft');
    FlutterError.onError = (d) {
      FlutterError.presentError(d);
      AppLog.instance.crash(d.exception, d.stack);
    };
    PlatformDispatcher.instance.onError = (e, s) {
      AppLog.instance.crash(e, s);
      return true;
    };
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks(['libgsm (GSM 06.10)'], _libgsmNotice);
      for (final f in ['IBMPlexSans', 'Inter', 'Barlow', 'Exo2', 'Rajdhani', 'JetBrainsMono', 'DSEG']) {
        yield LicenseEntryWithLineBreaks([f], await rootBundle.loadString('assets/fonts/$f-LICENSE.txt'));
      }
    });
    final app = AppController();
    try {
      // Hängt ein Teil der Initialisierung (Schlüsselbund, Datenbank, Audio), soll man das sehen.
      await app.init().timeout(const Duration(seconds: 60));
    } catch (e, s) {
      AppLog.instance.crash(e, s);
      _showStartError(e is TimeoutException ? 'Initialisierung hängt seit 60 s ($e)' : e, s);
      return;
    }
    await StartLog.step('Initialisierung fertig');
    // Vorführmodus ohne Server (für Screenshots und Schulungen): N8_DEMO=1
    final env = Platform.environment;
    if (env['N8_DEMO'] == '1') {
      app.loadDemo(transmitting: env['N8_DEMO_TX'] == '1', preset: env['N8_PRESET']);
      if (env['N8_STATS'] == '1') app.settings.radioStats = true;
      if (env['N8_DEMO_IDLE'] == '1') app.talker = null;
      if (env['N8_DEMO_BTPTT'] == '1') app.demoBlePtt = true;
      final q = int.tryParse(env['N8_STATUS'] ?? '');
      if (q != null) {
        app.settings.status = q;
        app.audio.muted = q == 2;
      }
      // Vorführung/Screenshots: N8_LAYOUT=<Klasse>:<Vorlage> (z. B. portrait:cockpit), N8_EDIT=1 (Bearbeiten-Modus)
      final lay = env['N8_LAYOUT'];
      if (lay != null && lay.contains(':')) {
        final p = lay.split(':');
        final pre = layoutPresets(p[0]).where((e) => e.id == p[1]).firstOrNull;
        if (pre != null) {
          final m = <String, String>{p[0]: pre.layout.encode()};
          app.settings.layouts = jsonEncode(m);
        }
      } else {
        app.settings.layouts = '';
      }
      if (env['N8_EDIT'] == '1') app.layoutEditing = true;
      final up = env['N8_DEMO_UPDATE'];
      if (up != null && up.isNotEmpty) {
        app.demoUpdate = true;
        app.updateProgress = up == 'bereit'
            ? const UpdateProgress('bereit', 1, 'Version 1.18.0 ist bereit zur Installation', version: '1.18.0')
            : UpdateProgress('laden', .43, 'Lade Version 1.18.0 …', version: '1.18.0', got: 18245000, total: 42430000,
                started: DateTime.now().subtract(const Duration(seconds: 8)));
      }
      // Vorführung Paket-Installation (N8_PAKET=deb, flatpak, winget …): neue Version gefunden, Update über die Paketverwaltung
      final pkg = await SelfUpdater.detectSource();
      if (pkg != null) {
        app.latest = const ReleaseInfo('1.29.0', 'N8 Client 1.29.0', '', '$repoUrl/releases', {});
        app.updateStatus = 'Version 1.29.0 verfügbar – Update über ${pkg.hint.name}: ${pkg.hint.command}';
      }
      // Vorführung „Updates nur über WLAN oder LAN“ (N8_NET=mobil, hotspot, wlan, lan): Update wartet auf WLAN
      final demoNet = NetCheck.parseDemo(env['N8_NET']);
      if (demoNet != null) {
        NetCheck.debug = demoNet;
        app.net = demoNet;
        if (!demoNet.freeForUpdates) {
          const u = '$repoUrl/releases/download/v1.43.0/n8-client-1.43.0';
          app.latest = const ReleaseInfo('1.43.0', 'N8 Client 1.43.0', '', '$repoUrl/releases', {
            'n8-client-1.43.0-linux-x64.tar.gz': '$u-linux-x64.tar.gz',
            'n8-client-1.43.0-windows-x64.zip': '$u-windows-x64.zip',
            'n8-client-1.43.0.apk': '$u.apk',
          }, {}, {
            '$u-linux-x64.tar.gz': 41800000,
            '$u-windows-x64.zip': 38900000,
            '$u.apk': 52400000,
          });
          app.updateWaitsForWlan = true;
          app.updateStatus = 'Version 1.43.0 verfügbar – wartet auf WLAN oder LAN (gerade ${demoNet.label})';
        }
      }
      final mini = env['N8_MINI']; // Vorführung Mini-Ansicht: on/off/auto
      if (mini != null) app.settings.miniView = mini;
      // Vorführung Anordnung der Mini-Ansicht (1.46.0): N8_MINI_WIDGETS=channel,speaker,…  N8_MINI_SCALE=db
      final mw = env['N8_MINI_WIDGETS'];
      if (mw != null) app.settings.miniLayout.pages.first.widgets = [for (final w in mw.split(',')) if (miniWidgets.containsKey(w)) w];
      if (env['N8_MINI_SCALE'] case final sc? when sc == 'db' || sc == 's') app.settings.miniLayout.options['meterScale'] = sc;
      if (env['N8_VOX'] == '1') app.settings.vox = true; // Vorführung Client-VOX
      // Vorführung Gateway: N8_MODE=gateway|crosslink, N8_GW=serial|cm108|vox, N8_GW_STATE=cos|ptt
      final mode = env['N8_MODE'];
      if (mode != null && mode.isNotEmpty) {
        await app.gateway.stop(); // evtl. beim Start schon geöffnetes Interface schließen
        app.gateway.error = '';
        app.settings.opMode = mode;
        final gi = env['N8_GW'] ?? 'serial';
        app.settings.gwIf = gi;
        app.settings.gwVox = gi == 'vox';
        app.settings.gwPort = Platform.isWindows ? 'COM3' : '/dev/ttyUSB0';
        app.settings.gwHid = '/dev/hidraw2';
        app.settings.gwHidName = 'C-Media USB Audio Device (/dev/hidraw2)';
        app.gateway.ready = true;
        app.gateway.level = -27;
        final st = env['N8_GW_STATE'] ?? '';
        app.gateway.cos = app.gateway.cosRaw = st == 'cos';
        app.gateway.radioPtt = st == 'ptt';
      }
      final viz = env['N8_VIZ'];
      if (viz != null && viz.isNotEmpty) app.settings.vizStyle = viz;
      final skin = env['N8_SKIN'];
      if (skin != null && skin.isNotEmpty) {
        app.settings.radioSkin = skin;
        radioSkin = RadioSkin.byId(skin);
      }
    }
    // Prüfung des Selbst-Updates (Entwicklung/CI): N8_UPDATE_TEST=<URL eines Pakets>
    final ut = env['N8_UPDATE_TEST'];
    if (ut != null && ut.isNotEmpty) {
      Future<void>.delayed(const Duration(seconds: 2), () async {
        await app.updater.download(ut, 'test', (p) => AppLog.instance.info(p.text));
        await app.installUpdate();
      });
    }
    app.onNotice = showN8Notice;
    _uiStarted = true;
    runApp(N8ClientApp(app, initialTab: env['N8_TAB'] ?? 'funk', initialSettings: env['N8_SETTINGS'] ?? 'account'));
    unawaited(StartLog.step('Oberfläche gestartet'));
  }, (e, s) {
    AppLog.instance.crash(e, s);
    _showStartError(e, s);
  });
}

/// 1.34.0: Snackbars aus dem AppController (z. B. Bestätigung der Admin-Vergabe).
final n8Messenger = GlobalKey<ScaffoldMessengerState>();

void showN8Notice(String text, bool warn) {
  final m = n8Messenger.currentState;
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(text),
    behavior: SnackBarBehavior.floating,
    backgroundColor: warn ? const Color(0xFF8A2A2A) : null,
    duration: Duration(seconds: warn ? 10 : 4),
    showCloseIcon: warn,
  ));
}

class N8ClientApp extends StatelessWidget {
  final AppController app;
  final String initialTab;
  final String initialSettings;
  const N8ClientApp(this.app, {super.key, this.initialTab = 'funk', this.initialSettings = 'account'});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final look = app.look;
        return N8Scope(
          look: look,
          child: MaterialApp(
            scaffoldMessengerKey: n8Messenger,
            title: 'N8 Client',
            debugShowCheckedModeBanner: false,
            theme: look.materialTheme(),
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(textScaler: TextScaler.linear(look.scale)),
                child: N8Scope(look: look, child: child!),
              );
            },
            home: HomeShell(app, initialTab: initialTab, initialSettings: initialSettings),
          ),
        );
      },
    );
  }
}

const _libgsmNotice = '''Copyright 1992, 1993, 1994 by Jutta Degener and Carsten Bormann, Technische Universitaet Berlin

Permission to use, copy, modify, and distribute this software for any purpose with or without fee is hereby granted, provided that this notice is not removed and that neither the authors nor the Technische Universitaet Berlin are deemed to have made any representations as to the suitability of this software for any purpose nor are held responsible for any defects of this software. THERE IS ABSOLUTELY NO WARRANTY FOR THIS SOFTWARE.

Berkeley/Bremen, 05.04.2009 – Jutta Degener, Carsten Bormann

Dart-Portierung (bit-genau, WAV49) im N8 Client.''';
