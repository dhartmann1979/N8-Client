// 1.46.0: „Programmieren › Gerät einrichten“ und „Programmieren › Fernwartung“ – direkt per ADB (USB oder ADB über
// WLAN), ohne CPS-Sitzung. Gerät auslesen, PTT/Startbildschirm/Autostart auf den N8 Client umstellen (Zello ersetzen),
// Live-Bild des Gerätebildschirms mit Tasten, Klicks und PTT.
//
// Vorführung (N8_DEMO=1): N8_CPS_PAGE=setup|remote, N8_SETUP_DONE=1 (nach dem Umstellen), N8_REMOTE_IMG=<png>,
// N8_PERMS=1|fixed (Berechtigungs-Check vor/nach dem Korrigieren).

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/cps_client.dart';
import '../../core/device_setup.dart';
import '../../theme/n8_theme.dart';
import '../widgets/n8_widgets.dart';

/// Gemeinsamer Zustand beider Seiten (bleibt beim Wechsel zwischen den Seiten erhalten).
class DeviceTools extends ChangeNotifier {
  final AppController app;
  DeviceTools(this.app) {
    if (app.demo) _demo();
  }

  String adbPath = '';
  List<AdbDevice> devices = [];
  String serial = '';
  String host = '';
  DeviceReport? report;
  bool busy = false;
  String status = '';
  final log = <(String, String, bool)>[]; // (Befehl, Ausgabe, ok)
  final done = <String>{};

  // 1.52.0: Berechtigungs-Check (Fernwartung)
  List<PermCheck>? perms;
  DateTime? permsAt;
  String permMsg = '';

  /// Rechte des N8 Clients am Gerät prüfen (liest das Gerät neu aus).
  Future<void> permCheck() async {
    await scan();
    final r = report;
    if (r == null) return;
    perms = permissionChecks(r);
    permsAt = DateTime.now();
    final bad = perms!.where((p) => !p.ok).toList();
    permMsg = bad.isEmpty ? 'Alle Rechte in Ordnung' : '${bad.length} fehlen – „Korrigieren“ setzt sie per ADB';
    app.log.info('Berechtigungs-Check am Gerät: $permMsg');
    notifyListeners();
  }

  /// Fehlende Rechte per ADB korrigieren und danach neu prüfen.
  Future<void> permFix(List<PermCheck> list) async {
    final todo = list.where((p) => p.fixable).toList();
    if (todo.isEmpty) return;
    if (app.demo) {
      for (final p in todo) {
        for (final c in p.fix) {
          log.add((c, '', true));
        }
      }
      _demo(after: true);
      perms = permissionChecks(report!);
      permMsg = 'Korrigiert: ${todo.map((p) => p.title).join(', ')} – alle Rechte in Ordnung';
      notifyListeners();
      return;
    }
    // 1.55.0: System-Kopie auffrischen startet das Gerät neu – immer als Letztes, danach nicht sofort neu prüfen
    todo.sort((a, b) => (a.id == 'silent' ? 1 : 0) - (b.id == 'silent' ? 1 : 0));
    await apply([for (final p in todo) SetupStep(p.id, p.title, p.help, p.fix)]);
    if (todo.any((p) => p.id == 'silent')) {
      permMsg = 'Korrigiert: ${todo.map((p) => p.title).join(', ')} – das Gerät startet neu. Danach „Neu prüfen“.';
      app.log.info('Berechtigungs-Check: System-Kopie des Clients aufgefrischt, Gerät startet neu');
      notifyListeners();
      return;
    }
    final before = {for (final p in todo) p.id};
    await permCheck();
    final still = perms?.where((p) => before.contains(p.id) && !p.ok).toList() ?? [];
    permMsg = still.isEmpty
        ? 'Korrigiert: ${todo.map((p) => p.title).join(', ')}'
        : 'Nicht korrigierbar per ADB: ${still.map((p) => p.title).join(', ')} – am Gerät von Hand erlauben (Fernbild nutzen)';
    notifyListeners();
  }

  // Fernwartung
  Uint8List? frame;
  int frameW = 0, frameH = 0;
  bool live = false;
  bool _grabbing = false;
  Timer? _timer;
  DateTime? lastFrame;
  int fps = 0;
  bool pttHeld = false;

  bool get ready => serial.isNotEmpty || app.demo;

  void select(String s) {
    serial = s;
    report = null;
    frame = null;
    notifyListeners();
  }
  DeviceAdb? get _dev => serial.isEmpty || adbPath.isEmpty ? null : DeviceAdb(adbPath, serial);

  void _set(String s) {
    status = s;
    notifyListeners();
  }

  Future<void> findDevices() async {
    if (app.demo) return;
    busy = true;
    _set('Suche Geräte per USB …');
    try {
      final p = await findAdb(custom: adbPath.isEmpty ? '' : adbPath);
      if (p == null) {
        _set('ADB nicht gefunden – Android Platform-Tools installieren oder Pfad unter „Gerät & Verbindung“ eintragen.');
        return;
      }
      adbPath = p;
      devices = await Adb(p).devices();
      final ok = devices.where((d) => d.ready).toList();
      if (!ok.any((d) => d.serial == serial)) serial = ok.isEmpty ? '' : ok.first.serial;
      _set(devices.isEmpty ? 'Kein Gerät gefunden – USB-Kabel und USB-Debugging prüfen.' : '${devices.length} Gerät(e) gefunden');
    } catch (e) {
      _set('ADB: $e');
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> connectHost() async {
    if (app.demo || host.trim().isEmpty) return;
    if (adbPath.isEmpty) await findDevices();
    if (adbPath.isEmpty) return;
    _set('Verbinde ${host.trim()} …');
    final out = await adbConnect(adbPath, host.trim());
    await findDevices();
    final h = host.contains(':') ? host.trim() : '${host.trim()}:5555';
    if (devices.any((d) => d.serial == h && d.ready)) serial = h;
    _set(out);
  }

  Future<void> wifiAdb() async {
    final d = _dev;
    if (d == null) return;
    _set('ADB über WLAN wird eingeschaltet …');
    try {
      final ip = await d.enableTcp();
      if (ip.isEmpty) {
        _set('Gerät hat keine WLAN-Adresse – erst „WLAN“ einrichten.');
        return;
      }
      host = '$ip:5555';
      notifyListeners();
      await Future<void>.delayed(const Duration(seconds: 2));
      await connectHost();
    } catch (e) {
      _set('ADB über WLAN: $e');
    }
  }

  Future<void> scan() async {
    if (app.demo) return _demo();
    final d = _dev;
    if (d == null) {
      await findDevices();
      if (_dev == null) return;
    }
    busy = true;
    _set('Gerät wird ausgelesen …');
    try {
      report = await _dev!.scan();
      final r = report!;
      _set('Ausgelesen: ${r.manufacturer} ${r.model}, Android ${r.android}'
          '${r.todo.isEmpty ? ' – alles zeigt auf den N8 Client' : ' – offen: ${r.todo.length}'}');
    } catch (e) {
      _set('Auslesen fehlgeschlagen: $e');
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Einzelne Schritte (oder alle) ausführen, danach neu auslesen.
  Future<void> apply(List<SetupStep> steps) async {
    if (app.demo) {
      done.addAll(steps.map((s) => s.id));
      for (final s in steps) {
        for (final c in s.commands) {
          log.add((c, '', true));
        }
      }
      _demo(after: true);
      return;
    }
    final d = _dev;
    if (d == null || steps.isEmpty) return;
    busy = true;
    for (final s in steps) {
      _set('${s.title} …');
      try {
        for (final (c, out) in await d.run(s)) {
          final bad = RegExp(r'(Exception|Error|Unknown|not found|denied|usage:|Failure)', caseSensitive: false).hasMatch(out);
          log.add((c, out, !bad));
        }
        done.add(s.id);
      } catch (e) {
        log.add((s.commands.join('; '), '$e', false));
      }
    }
    busy = false;
    app.log.info('Gerät einrichten: ${steps.map((s) => s.title).join(', ')}');
    await scan();
  }

  Future<void> uninstall(String pkg) async {
    if (app.demo) {
      log.add(('pm uninstall --user 0 $pkg', 'Success', true));
      report?.packages.remove(pkg);
      notifyListeners();
      return;
    }
    final d = _dev;
    if (d == null) return;
    final out = await d.uninstallZello(pkg);
    log.add(('pm uninstall --user 0 $pkg', out.trim(), out.contains('Success')));
    await scan();
  }

  // ---------------------------------------------------------------- Fernwartung
  void setLive(bool on) {
    live = on;
    _timer?.cancel();
    if (on) {
      _timer = Timer.periodic(const Duration(milliseconds: 350), (_) => grab());
      unawaited(grab());
    }
    notifyListeners();
  }

  int _frames = 0;
  DateTime _fpsAt = DateTime.now();

  Future<void> grab() async {
    if (_grabbing) return;
    _grabbing = true;
    try {
      Uint8List b;
      if (app.demo) {
        final p = Platform.environment['N8_REMOTE_IMG'];
        if (p == null || !File(p).existsSync()) return;
        b = File(p).readAsBytesSync();
      } else {
        final d = _dev;
        if (d == null) return;
        b = await d.screencap();
      }
      final img = await decodeImageFromList(b);
      frame = b;
      frameW = img.width;
      frameH = img.height;
      img.dispose();
      lastFrame = DateTime.now();
      _frames++;
      final s = lastFrame!.difference(_fpsAt).inMilliseconds;
      if (s >= 2000) {
        fps = (_frames * 1000 / s).round();
        _frames = 0;
        _fpsAt = lastFrame!;
      }
      if (status.startsWith('Bild:')) status = '';
      notifyListeners();
    } catch (e) {
      _set('Bild: $e');
      if (live && '$e'.contains('device')) setLive(false);
    } finally {
      _grabbing = false;
    }
  }

  Future<void> _after(Future<void> Function(DeviceAdb d) f) async {
    final d = _dev;
    if (d == null) return;
    try {
      await f(d);
    } catch (e) {
      _set('$e');
    }
    if (!live) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await grab();
    }
  }

  Future<void> key(int code, {bool long = false}) => _after((d) => d.key(code, long: long));
  Future<void> tap(int x, int y) => _after((d) => d.tap(x, y));
  Future<void> swipe(int x1, int y1, int x2, int y2) => _after((d) => d.swipe(x1, y1, x2, y2));
  Future<void> text(String t) => _after((d) => d.text(t));

  Future<void> ptt(bool down) async {
    pttHeld = down;
    notifyListeners();
    if (app.demo) return;
    await _after((d) => d.ptt(down));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // ---------------------------------------------------------------- Vorführung
  void _demo({bool after = false}) {
    after = after || Platform.environment['N8_SETUP_DONE'] == '1';
    adbPath = '/usr/bin/adb';
    devices = const [AdbDevice('YM258A1B2C3', 'device', 'YM-258')];
    serial = 'YM258A1B2C3';
    final sec = <String, String>{
      'props': '[ro.product.model]: [YM-258]\n[ro.product.manufacturer]: [ELINK]\n[ro.product.brand]: [ELINK]\n'
          '[ro.build.version.release]: [8.1.0]\n[ro.build.version.sdk]: [27]\n[ro.build.display.id]: [YM258_V1.3_20250611]\n'
          '[persist.sys.ptt.app]: [${after ? n8Package : 'com.loudtalks'}]\n[ro.poc.platform]: [mt6739]\n',
      'wm': 'Physical size: 160x128\nPhysical density: 120\n',
      'home': after ? 'priority=0 preferredOrder=0 match=0x108000 specificIndex=-1 isDefault=true\n$n8Home\n' : 'android/com.android.internal.app.ResolverActivity\n',
      'pkgs': 'package:android\npackage:com.android.settings\npackage:com.elink.keyservice\npackage:com.mediatek.camera\n'
          'package:$n8Package\npackage:com.android.launcher3\n',
      'pkgs3': 'package:$n8Package\n',
      'sys': 'screen_off_timeout=30000\nptt_key_app=${after ? n8Package : 'com.loudtalks'}\n'
          'side_key_long=${after ? n8Main : 'com.loudtalks/com.zello.ui.Svc'}\nsos_key_app=com.elink.sos\n',
      'sec': 'enabled_accessibility_services=${after ? n8PttService : ''}\naccessibility_enabled=${after ? 1 : 0}\n'
          'default_input_method=com.android.inputmethod.latin/.LatinIME\n',
      'glob': 'adb_enabled=1\nstay_on_while_plugged_in=0\n',
      'idle': after ? 'user,$n8Package,10093\n' : 'system,com.android.shell,2000\n',
      'ops': 'SYSTEM_ALERT_WINDOW: ${after ? 'allow' : 'default'}\nRUN_IN_BACKGROUND: allow\n'
          'RUN_ANY_IN_BACKGROUND: ${after ? 'allow' : 'ignore'}\nREQUEST_INSTALL_PACKAGES: ${after ? 'allow' : 'default'}\n',
      'pid': after ? '4711\n' : '',
      'n8': '    versionName=1.52.0\n    runtime permissions:\n      android.permission.RECORD_AUDIO: granted=${after ? 'true' : 'false'}\n'
          '      android.permission.ACCESS_FINE_LOCATION: granted=${after ? 'true' : 'false'}\n'
          '${after ? '      android.permission.INSTALL_PACKAGES: granted=true\n' : ''}'
          '    enabledComponents:\n      de.dien8schicht.n8_client.HomeAlias\n'
          'Hidden system packages:\n  Package [$n8Package] (1a2b):\n    codePath=/system/priv-app/N8Client\n', // 1.55.0
      'root': 'A:0\nB:\nC:\n',
      'leds': after // 1.69.0
          ? 'L:red:666:666:none\nL:green:666:666:none\nL:lcd-backlight:644:644:backlight\nSE:Permissive\nRC:1\n'
          : 'L:red:644:644:battery-charging\nL:green:644:644:none\nL:lcd-backlight:644:644:backlight\nSE:Permissive\n',
    };
    const recv = '  Non-Data Actions:\n      com.zello.ptt.down:\n        8a1c2f0 $n8Package/.PttReceiver filter 4b1\n'
        '        77de120 com.elink.keyservice/.PttForwarder filter 9c2\n      android.intent.action.PTT_DOWN:\n'
        '        8a1c2f0 $n8Package/.PttReceiver filter 4b1\n      com.elink.sos.KEY:\n        3f0a9d1 com.elink.sos/.SosReceiver filter 2aa\n';
    report = buildReport(sec, recv);
    status = after ? 'Umgestellt – alles zeigt auf den N8 Client' : 'Ausgelesen: ELINK YM-258, Android 8.1.0 – offen: ${report!.todo.length}';
    if (after && log.isEmpty) {
      for (final s in setupSteps(buildReport({...sec, 'sys': 'ptt_key_app=com.loudtalks\nside_key_long=com.loudtalks/com.zello.ui.Svc\n'}, ''))) {
        for (final c in s.commands) {
          log.add((c, '', true));
        }
      }
    }
    notifyListeners();
  }
}

// ==================================================================== Seite „Gerät einrichten“
class DeviceSetupView extends StatelessWidget {
  final DeviceTools t;
  const DeviceSetupView(this.t, {super.key});

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return ListenableBuilder(
      listenable: t,
      builder: (context, _) {
        final r = t.report;
        return SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _pageTitle(l, 'Gerät einrichten', 'PoC-Funkgerät per USB auslesen und PTT-Taste, Startbildschirm und Autostart auf den N8 Client legen – '
                'z. B. wenn vorher Zello die PTT-App war.'),
            DevicePicker(t),
            const SizedBox(height: 12),
            if (r == null)
              Glass(
                blur: false,
                child: Text(
                  'Gerät per USB anschließen (USB-Debugging an), dann „Gerät auslesen“. Eine Programmier-Sitzung am Gerät ist dafür '
                  'nicht nötig – der N8 Client muss nur installiert sein.',
                  style: TextStyle(fontSize: 13, color: l.textDim),
                ),
              )
            else ...[
              _summary(context, l, r),
              const SizedBox(height: 12),
              _steps(context, l, r),
              const SizedBox(height: 12),
              _findings(l, r),
              if (t.log.isNotEmpty) ...[const SizedBox(height: 12), _log(l)],
            ],
          ]),
        );
      },
    );
  }

  Widget _summary(BuildContext context, N8Look l, DeviceReport r) {
    Widget info(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 150, child: Text(k, style: TextStyle(fontSize: 13, color: l.textDim))),
            Expanded(child: Text(v.isEmpty ? '–' : v, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: l.text, fontFamily: n8Mono))),
          ]),
        );
    Widget check(bool ok, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Icon(ok ? Icons.check_circle : Icons.error_outline, size: 18, color: toneColor(ok ? N8Tone.ok : N8Tone.warn)),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: l.text))),
          ]),
        );
    final home = r.home.isEmpty ? 'unbekannt' : (r.home == 'chooser' ? 'keiner fest – Android fragt' : r.home);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: Glass(
          blur: false,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SectionHeader('Gerät', icon: Icons.developer_board),
            info('Modell', '${r.manufacturer} ${r.model}'.trim()),
            info('Android', r.android.isEmpty ? '' : '${r.android} (API ${r.sdk})'),
            info('Firmware', r.build),
            info('Display', [if (r.physSize.isNotEmpty) r.physSize.replaceAll('x', ' × '), if (r.density.isNotEmpty) '${r.density} dpi', if (r.overrideSize.isNotEmpty) 'angepasst ${r.overrideSize}'].join(' · ')),
            info('N8 Client', r.n8Installed ? (r.n8Version.isEmpty ? 'installiert' : r.n8Version) : 'nicht installiert'),
            info('Startbildschirm', home),
            info('Apps', '${r.packages.length} (davon ${r.userPackages.length} nachinstalliert)'),
            info('Zello', r.zelloInstalled.isEmpty ? 'nicht installiert' : r.zelloInstalled.join(', ')),
          ]),
        ),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Glass(
          blur: false,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SectionHeader('Zeigt alles auf den N8 Client?', icon: Icons.fact_check_outlined),
            check(r.n8Installed, 'N8 Client installiert'),
            check(r.homeIsN8, 'Startbildschirm (Home-Taste, Einschalten)'),
            check(r.pttServiceOn, 'PTT-Taste systemweit (Bedienungshilfe)'),
            check(r.pttReceivers.any((x) => x.$2.startsWith('$n8Package/')), 'Empfängt PTT-Nachrichten der Firmware'),
            check(r.overlayOk, 'Darf bei PTT nach vorne kommen'),
            check(r.batteryWhitelisted, 'Akku-Optimierung aus'),
            check(r.micGranted, 'Mikrofon erlaubt'),
            check(r.zelloSettings.isEmpty || r.zelloSettings.every((s) => s.replacement == null), 'Keine Einstellung zeigt mehr auf Zello'),
          ]),
        ),
      ),
    ]);
  }

  Widget _steps(BuildContext context, N8Look l, DeviceReport r) {
    final steps = setupSteps(r);
    final ok = <String, bool>{
      'home': r.homeIsN8,
      'ptt': r.pttServiceOn,
      'front': r.overlayOk,
      'battery': r.batteryWhitelisted,
      'perms': r.micGranted,
      'zello': r.zelloSettings.every((s) => s.replacement == null),
    };
    final todo = steps.where((s) => s.id != 'start' && ok[s.id] != true).toList();
    return Glass(
      blur: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(child: SectionHeader('Auf den N8 Client umstellen', icon: Icons.swap_horiz)),
          N8Button(todo.isEmpty ? 'Alles erledigt' : 'Alles umstellen (${todo.length})',
              icon: Icons.auto_fix_high, small: true, kind: N8BtnKind.primary,
              onPressed: t.busy || todo.isEmpty || !r.n8Installed ? null : () => t.apply([...todo, steps.last])),
        ]),
        for (final s in steps)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(s.id == 'start' ? Icons.play_circle_outline : (ok[s.id] == true ? Icons.check_circle : Icons.radio_button_unchecked),
                  size: 18, color: s.id == 'start' ? l.textDim : toneColor(ok[s.id] == true ? N8Tone.ok : N8Tone.idle)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: l.text)),
                  Text(s.help, style: TextStyle(fontSize: 12, color: l.textDim)),
                  for (final c in s.commands)
                    Text('adb shell $c', style: TextStyle(fontSize: 11, color: l.textFaint, fontFamily: n8Mono), overflow: TextOverflow.ellipsis),
                ]),
              ),
              const SizedBox(width: 8),
              N8Button(s.id == 'start' ? 'Starten' : 'Ausführen', small: true, onPressed: t.busy || !r.n8Installed ? null : () => t.apply([s])),
            ]),
          ),
        if (r.zelloInstalled.isNotEmpty) ...[
          const SizedBox(height: 6),
          Row(children: [
            Icon(Icons.delete_outline, size: 18, color: toneColor(N8Tone.warn)),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Zello ist noch installiert (${r.zelloInstalled.join(', ')}) und kann die PTT-Taste abfangen.',
                  style: TextStyle(fontSize: 12.5, color: l.text)),
            ),
            for (final p in r.zelloInstalled)
              N8Button('Entfernen', small: true, kind: N8BtnKind.danger, onPressed: t.busy ? null : () => _confirmUninstall(context, p)),
          ]),
        ],
        const SizedBox(height: 6),
        Text(
          'Autostart: Als Startbildschirm startet der N8 Client mit dem Gerät. Sonst unter „System › Nach dem Einschalten starten“ '
          'einschalten und aufs Gerät schreiben.',
          style: TextStyle(fontSize: 12, color: l.textFaint),
        ),
      ]),
    );
  }

  Future<void> _confirmUninstall(BuildContext context, String pkg) async {
    final l = N8Scope.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: l.popupBg,
        title: const Text('Zello entfernen?'),
        content: Text('„$pkg“ wird für den Hauptnutzer deinstalliert (System-Apps werden deaktiviert). Rückgängig nur durch Neuinstallation '
            'bzw. „pm install-existing $pkg“.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Abbrechen')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Entfernen')),
        ],
      ),
    );
    if (ok == true) await t.uninstall(pkg);
  }

  Widget _findings(N8Look l, DeviceReport r) {
    Widget row(String a, String b, {N8Tone tone = N8Tone.plain}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 5, child: Text(a, style: TextStyle(fontSize: 12, color: l.text, fontFamily: n8Mono), overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 8),
            Expanded(
              flex: 6,
              child: Text(b,
                  style: TextStyle(fontSize: 12, color: tone == N8Tone.plain ? l.textDim : toneColor(tone), fontFamily: n8Mono), overflow: TextOverflow.ellipsis),
            ),
          ]),
        );
    final z = r.zelloSettings;
    final p = r.pttSettings;
    final props = r.interestingProps;
    return Glass(
      blur: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionHeader('Was die Firmware mit der PTT-Taste macht', icon: Icons.manage_search),
        Text('Empfänger von PTT-/Tasten-Nachrichten', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: l.text)),
        if (r.pttReceivers.isEmpty) Text('keine gefunden', style: TextStyle(fontSize: 12, color: l.textFaint)),
        for (final (a, c) in r.pttReceivers) row(a, c, tone: c.startsWith('$n8Package/') ? N8Tone.ok : N8Tone.plain),
        const SizedBox(height: 8),
        Text('Einstellungen mit Zello-Verweis', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: l.text)),
        if (z.isEmpty) Text('keine', style: TextStyle(fontSize: 12, color: l.textFaint)),
        for (final s in z) row('${s.ns}/${s.key}', s.replacement == null ? s.value : '${s.value}  →  ${s.replacement}', tone: N8Tone.warn),
        if (p.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Weitere PTT-/Tasten-Einstellungen', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: l.text)),
          for (final s in p) row('${s.ns}/${s.key}', s.value, tone: s.value.contains(n8Package) ? N8Tone.ok : N8Tone.plain),
        ],
        if (props.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Systemwerte (getprop)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: l.text)),
          for (final e in props)
            row(e.key, e.value, tone: RegExp('loudtalks|zello').hasMatch(e.value) ? N8Tone.warn : (e.value.contains(n8Package) ? N8Tone.ok : N8Tone.plain)),
          if (props.any((e) => RegExp('loudtalks|zello').hasMatch(e.value)))
            Text('Systemwerte (persist.*) lassen sich ohne Root nicht ändern – die Bedienungshilfe fängt die Taste trotzdem ab.',
                style: TextStyle(fontSize: 11.5, color: l.textFaint)),
        ],
      ]),
    );
  }

  Widget _log(N8Look l) => Glass(
        blur: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SectionHeader('Protokoll', icon: Icons.terminal),
          for (final (c, out, ok) in t.log.reversed.take(14))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 1.5),
              child: Text('${ok ? '✓' : '✗'} $c${out.isEmpty ? '' : '  →  ${out.split('\n').first}'}',
                  style: TextStyle(fontSize: 11.5, color: ok ? l.textDim : toneColor(N8Tone.bad), fontFamily: n8Mono), overflow: TextOverflow.ellipsis),
            ),
        ]),
      );
}

Widget _pageTitle(N8Look l, String t, String sub) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: l.text)),
        const SizedBox(height: 3),
        Text(sub, style: TextStyle(fontSize: 13, color: l.textDim)),
      ]),
    );

/// Geräteauswahl (USB oder ADB über WLAN).
class DevicePicker extends StatefulWidget {
  final DeviceTools t;
  final bool remote;
  const DevicePicker(this.t, {super.key, this.remote = false});
  @override
  State<DevicePicker> createState() => _DevicePickerState();
}

class _DevicePickerState extends State<DevicePicker> {
  DeviceTools get t => widget.t;
  bool get remote => widget.remote;
  late final _host = TextEditingController(text: t.host);

  @override
  void dispose() {
    _host.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final ready = t.devices.where((d) => d.ready).toList();
    return Glass(
      blur: false,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Icon(Icons.usb, size: 18, color: l.textDim),
        if (ready.isEmpty)
          Text(t.devices.isEmpty ? 'Kein Gerät' : t.devices.map((d) => '${d.serial}: ${d.stateText}').join(' · '),
              style: TextStyle(fontSize: 13, color: l.textDim))
        else
          for (final d in ready)
            ChoiceChip(
              label: Text('${d.model.isEmpty ? 'Android' : d.model} · ${d.serial}', style: const TextStyle(fontSize: 12.5)),
              selected: d.serial == t.serial,
              onSelected: (_) => t.select(d.serial),
            ),
        N8Button('Suchen', icon: Icons.refresh, small: true, onPressed: t.busy ? null : t.findDevices),
        if (!remote)
          N8Button('Gerät auslesen', icon: Icons.manage_search, small: true, kind: N8BtnKind.primary, onPressed: t.busy ? null : t.scan),
        SizedBox(
          width: 170,
          child: TextField(
            controller: _host,
            onChanged: (v) => t.host = v,
            onSubmitted: (_) => t.connectHost(),
            style: TextStyle(fontSize: 12.5, color: l.text, fontFamily: n8Mono),
            decoration: InputDecoration(isDense: true, hintText: 'IP für ADB über WLAN', hintStyle: TextStyle(fontSize: 12, color: l.textFaint)),
          ),
        ),
        N8Button('Verbinden', icon: Icons.wifi, small: true, onPressed: t.busy ? null : t.connectHost),
        N8Button('ADB über WLAN einschalten', icon: Icons.wifi_tethering, small: true, onPressed: t.busy || !t.ready ? null : t.wifiAdb),
        if (t.status.isNotEmpty) Text(t.status, style: TextStyle(fontSize: 12, color: l.textDim)),
      ]),
    );
  }
}

// ==================================================================== Seite „Fernwartung“
class RemoteView extends StatefulWidget {
  final DeviceTools t;
  const RemoteView(this.t, {super.key});
  @override
  State<RemoteView> createState() => _RemoteViewState();
}

class _RemoteViewState extends State<RemoteView> {
  DeviceTools get t => widget.t;
  final _focus = FocusNode();
  Offset? _down;
  String _text = '';

  @override
  void initState() {
    super.initState();
    if (t.frame == null && t.ready) unawaited(t.grab());
    final pe = Platform.environment['N8_PERMS'];
    if (t.app.demo && pe != null) {
      if (pe == 'fixed') t._demo(after: true);
      t.perms = permissionChecks(t.report!);
      final bad = t.perms!.where((p) => !p.ok).toList();
      t.permMsg = bad.isEmpty ? 'Alle Rechte in Ordnung' : '${bad.length} fehlen – „Korrigieren“ setzt sie per ADB';
    }
    if (t.app.demo && Platform.environment['N8_REMOTE_LIVE'] == '1') {
      t.live = true;
      t.fps = 3;
    }
  }

  @override
  void dispose() {
    if (!t.app.demo) t.setLive(false);
    _focus.dispose();
    super.dispose();
  }

  (int, int)? _toDevice(Offset p, Size box) {
    if (t.frameW == 0) return null;
    final s = (box.width / t.frameW).clamp(0.0, box.height / t.frameH);
    final w = t.frameW * s, h = t.frameH * s;
    final ox = (box.width - w) / 2, oy = (box.height - h) / 2;
    final x = ((p.dx - ox) / s).round(), y = ((p.dy - oy) / s).round();
    if (x < 0 || y < 0 || x >= t.frameW || y >= t.frameH) return null;
    return (x, y);
  }

  KeyEventResult _onKey(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final code = switch (k) {
      LogicalKeyboardKey.arrowUp => 19,
      LogicalKeyboardKey.arrowDown => 20,
      LogicalKeyboardKey.arrowLeft => 21,
      LogicalKeyboardKey.arrowRight => 22,
      LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter => 23,
      LogicalKeyboardKey.escape || LogicalKeyboardKey.backspace => 4,
      LogicalKeyboardKey.home => 3,
      LogicalKeyboardKey.f1 => 1,
      LogicalKeyboardKey.f2 => 2,
      _ => -1,
    };
    if (code < 0) return KeyEventResult.ignored;
    unawaited(t.key(code));
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return ListenableBuilder(
      listenable: t,
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _pageTitle(l, 'Fernwartung', 'Live-Bild des Gerätebildschirms per ADB – mit Berechtigungs-Check, Tasten, Klicks, Texteingabe und PTT. '
            'Klick ins Bild = Tippen, Ziehen = Wischen; Pfeiltasten, Enter, Esc und Pos1 gehen ans Gerät.'),
        DevicePicker(t, remote: true),
        const SizedBox(height: 10),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: _screen(l)),
            const SizedBox(width: 14),
            SizedBox(width: 300, child: SingleChildScrollView(child: _pad(l))),
          ]),
        ),
      ]),
    );
  }

  Widget _screen(N8Look l) {
    final f = t.frame;
    return Glass(
      blur: false,
      padding: const EdgeInsets.all(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          // 1.78.0: N8Switch füllt seine Breite (Expanded) – in einer Row braucht er eine feste Breite, sonst blieb der
          // ganze Bildbereich der Fernwartung leer (Layout-Fehler „unbounded width“)
          SizedBox(width: 120, child: N8Switch(label: 'Live', value: t.live, onChanged: t.ready ? t.setLive : null)),
          const SizedBox(width: 10),
          N8Button('Bild holen', icon: Icons.photo_camera_outlined, small: true, onPressed: t.ready ? t.grab : null),
          const Spacer(),
          Text(
            f == null ? 'kein Bild' : '${t.frameW} × ${t.frameH}${t.live ? ' · ${t.fps} Bilder/s' : ''}',
            style: TextStyle(fontSize: 12, color: l.textDim, fontFamily: n8Mono),
          ),
        ]),
        const SizedBox(height: 8),
        Expanded(
          child: Container(
            decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(14), border: Border.all(color: l.glassBorder)),
            clipBehavior: Clip.antiAlias,
            child: f == null
                ? Center(
                    child: Text(t.ready ? '„Bild holen“ oder „Live“ einschalten' : 'Erst ein Gerät wählen (USB oder ADB über WLAN)',
                        style: const TextStyle(color: Colors.white70, fontSize: 13)))
                : LayoutBuilder(
                    builder: (context, c) => Focus(
                      focusNode: _focus,
                      onKeyEvent: _onKey,
                      child: GestureDetector(
                        onTapDown: (d) => _focus.requestFocus(),
                        onTapUp: (d) {
                          final p = _toDevice(d.localPosition, c.biggest);
                          if (p != null) unawaited(t.tap(p.$1, p.$2));
                        },
                        onPanStart: (d) => _down = d.localPosition,
                        onPanEnd: (d) {
                          final a = _down == null ? null : _toDevice(_down!, c.biggest);
                          _down = null;
                          final v = d.velocity.pixelsPerSecond;
                          if (a == null) return;
                          final s = t.frameW / c.maxWidth;
                          unawaited(t.swipe(a.$1, a.$2, (a.$1 + v.dx * s * .25).round().clamp(0, t.frameW - 1),
                              (a.$2 + v.dy * s * .25).round().clamp(0, t.frameH - 1)));
                        },
                        child: MouseRegion(
                          cursor: SystemMouseCursors.precise,
                          child: Image.memory(f, fit: BoxFit.contain, gaplessPlayback: true, filterQuality: FilterQuality.none),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ]),
    );
  }

  /// 1.52.0: Berechtigungs-Check – alle Rechte des Clients prüfen und fehlende per ADB korrigieren.
  Widget _perms(N8Look l) {
    final ps = t.perms;
    final bad = ps?.where((p) => p.fixable).toList() ?? const <PermCheck>[];
    return Glass(
      blur: false,
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionHeader('Rechte-Check', icon: Icons.verified_user_outlined),
        Row(children: [
          Expanded(child: N8Button(ps == null ? 'Prüfen' : 'Neu prüfen', icon: Icons.fact_check_outlined, small: true, onPressed: t.busy || !t.ready ? null : t.permCheck)),
          const SizedBox(width: 6),
          Expanded(
            child: N8Button(bad.isEmpty ? 'Korrigieren' : 'Korrigieren (${bad.length})', icon: Icons.build_outlined, small: true,
                kind: N8BtnKind.primary, onPressed: t.busy || bad.isEmpty ? null : () => t.permFix(bad)),
          ),
        ]),
        if (ps == null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Prüft Mikrofon, Benachrichtigungen, Bluetooth, Standort, Bedienungshilfe, Über anderen Apps, Akku, '
                'Hintergrund, Updates (auch ohne Rückfrage), Startbildschirm und ob der Client läuft.', style: TextStyle(fontSize: 11.5, color: l.textFaint)),
          )
        else ...[
          const SizedBox(height: 6),
          for (final p in ps)
            Tooltip(
              message: '${p.help}${p.fix.isEmpty ? '' : '\n${p.fix.map((c) => 'adb shell $c').join('\n')}'}',
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  Icon(p.ok ? Icons.check_circle : (p.required ? Icons.cancel : Icons.error_outline), size: 16,
                      color: toneColor(p.ok ? N8Tone.ok : (p.required ? N8Tone.bad : N8Tone.warn))),
                  const SizedBox(width: 6),
                  Expanded(child: Text(p.title, style: TextStyle(fontSize: 12, color: l.text), overflow: TextOverflow.ellipsis)),
                  if (p.fixable)
                    InkWell(
                      onTap: t.busy ? null : () => t.permFix([p]),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        child: Text('korrigieren', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: toneColor(N8Tone.info))),
                      ),
                    ),
                ]),
              ),
            ),
          if (t.permMsg.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(t.permMsg, style: TextStyle(fontSize: 11.5, color: l.textDim)),
          ],
        ],
      ]),
    );
  }

  Widget _pad(N8Look l) {
    Widget k(String label, int code, {double w = 84}) => SizedBox(
          width: w,
          child: N8Button(label, small: true, onPressed: t.ready ? () => t.key(code) : null),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _perms(l),
      const SizedBox(height: 10),
      Glass(
        blur: false,
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          const SectionHeader('Tasten', icon: Icons.gamepad_outlined),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [k('Softkey L', 1), k('▲', 19, w: 64), k('Softkey R', 2)]),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [k('◀', 21, w: 64), k('OK', 23, w: 84), k('▶', 22, w: 64)]),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [k('Zurück', 4), k('▼', 20, w: 64), k('Home', 3)]),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [k('Menü', 82), k('Laut −', 25, w: 64), k('Laut +', 24)]),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [k('Wecken', 224), k('Apps', 187, w: 64), k('Ein/Aus', 26)]),
          const SizedBox(height: 6),
          Wrap(spacing: 4, runSpacing: 4, alignment: WrapAlignment.center, children: [
            for (var d = 1; d <= 9; d++) k('$d', 7 + d, w: 40),
            k('*', 17, w: 40),
            k('0', 7, w: 40),
            k('#', 18, w: 40),
          ]),
        ]),
      ),
      const SizedBox(height: 10),
      Glass(
        blur: false,
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SectionHeader('PTT am Gerät', icon: Icons.mic_rounded),
          Listener(
            onPointerDown: t.ready ? (_) => t.ptt(true) : null,
            onPointerUp: t.ready ? (_) => t.ptt(false) : null,
            onPointerCancel: t.ready ? (_) => t.ptt(false) : null,
            child: Container(
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: t.pttHeld ? const LinearGradient(colors: [Color(0xFFFF2D55), Color(0xFFFF7A2D)]) : null,
                color: t.pttHeld ? null : l.glassStrong,
                border: Border.all(color: t.pttHeld ? const Color(0xFFFF2D55) : l.glassBorder),
              ),
              child: Text(t.pttHeld ? 'SENDET – loslassen beendet' : 'PTT gedrückt halten',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: t.pttHeld ? Colors.white : l.text)),
            ),
          ),
          const SizedBox(height: 6),
          Text('Wie die Seitentaste: der N8 Client am Gerät sendet über dessen Mikrofon (Nachricht com.zello.ptt.down an den Client).',
              style: TextStyle(fontSize: 11.5, color: l.textFaint)),
        ]),
      ),
      const SizedBox(height: 10),
      Glass(
        blur: false,
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SectionHeader('Text eingeben', icon: Icons.keyboard_outlined),
          TextField(
            onChanged: (v) => _text = v,
            onSubmitted: (v) => t.text(v),
            style: TextStyle(fontSize: 13, color: l.text),
            decoration: InputDecoration(isDense: true, hintText: 'Text → Enter schickt ihn ans Gerät', hintStyle: TextStyle(fontSize: 12, color: l.textFaint)),
          ),
          const SizedBox(height: 6),
          Align(alignment: Alignment.centerRight, child: N8Button('Senden', small: true, onPressed: t.ready ? () => t.text(_text) : null)),
        ]),
      ),
    ]);
  }
}
