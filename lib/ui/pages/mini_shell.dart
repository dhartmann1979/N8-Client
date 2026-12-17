// Mini-Ansicht (1.39.0) für PoC-Funkgeräte mit sehr kleinem Display ohne Touch – Vorbild ELINK YM-258 mit
// 1,77″-Display 160×128 (quer). Alles ist mit den Gerätetasten bedienbar und passt ohne Blättern auf das Display:
//
//   ◀ ▶        Seite wechseln: Funk · Gehört · Kanäle · Stationen · Info
//   ▲ ▼        Funk: Kanal (Raum) vorwählen wie am Funkgerät · Listen: Auswahl
//   OK         Funk: vorgewählten Kanal übernehmen bzw. Menü · Kanäle: wechseln · Menü: ausführen
//   Menü/Soft-L Menü öffnen/schließen        Zurück/Soft-R  Menü schließen bzw. zur Funk-Seite
//   1–5        Seite direkt                   *              Betriebsart QRV → QRL → QRT
//   Anruf      Verbinden
//
// Auf Android meldet MainActivity die Tasten als Ereignis „navkey“ (nur solange diese Ansicht offen ist); am
// Desktop (Vorführung, Screenshots) gelten Pfeiltasten, Enter, Esc, F1/F2 und Ziffern. Touch funktioniert zusätzlich.
// Ist der Client als Startbildschirm (Home-App) eingerichtet, öffnet das Menü auch andere Apps.

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../audio/bt_audio.dart' show moveAppToBack;
import '../../core/app_controller.dart';
import '../../core/aprs.dart' show aprsLat, aprsLon;
import '../../core/codeplug.dart' show Channel;
import '../../core/mini_layout.dart';
import '../../core/net_type.dart' show BatteryReading;
import '../../core/settings.dart' show PttMode;
import '../../ptt/ble_ptt.dart' show BleFound;
import '../../core/stats.dart';
import '../../core/wifi.dart';
import '../../frn/frn_client.dart';
import '../../theme/n8_theme.dart';
import '../widgets/mini_funk.dart';
import '../widgets/mini_meter.dart';
import '../widgets/n8_widgets.dart' show CallsignFormatter;

/// Seiten der Mini-Ansicht.
const miniPages = ['Funk', 'Gehört', 'Kanäle', 'Stationen', 'Info'];

class MiniShell extends StatefulWidget {
  final AppController app;

  /// Volle Ansicht öffnen (z. B. für Konto und Einstellungen), [tab] = Reiter der vollen Ansicht.
  final void Function(String tab) onFullView;
  final int initialPage;
  const MiniShell(this.app, {super.key, required this.onFullView, this.initialPage = 0});
  @override
  State<MiniShell> createState() => MiniShellState();
}

/// Eintrag im Menü der Mini-Ansicht.
class _Item {
  final String label;
  final IconData icon;
  final FutureOr<void> Function() run;
  final Color? color;
  const _Item(this.label, this.icon, this.run, {this.color});
}

class MiniShellState extends State<MiniShell> {
  late int page = widget.initialPage.clamp(0, miniPages.length - 1);
  int sel = 0; // Auswahl in Liste bzw. Menü
  int top = 0; // erste sichtbare Zeile
  String? menu; // null = zu, 'main' = Hauptmenü, 'apps' = App-Liste, 'konto' = FRN-Konto, 'wlan' = WLAN (1.43.0)
  String? edit; // Konto-Feld, das gerade bearbeitet wird
  final TextEditingController _text = TextEditingController();
  List<(String, String)> apps = const [];
  // 1.43.0: WLAN – Zustand (auch für die Info-Seite) und Netze der letzten Suche
  WifiState wifi = const WifiState(supported: false);
  List<WifiNet> wifiNets = const [];
  bool wifiScanning = false;

  /// Vorgewählter Kanal (Index in [_chs]) – 1.41.0: gemeinsam mit Drehknopf/Kanaltasten in app.keys; OK übernimmt.
  int? get chPreview => app.keys.preselect;

  /// Kanalliste: eigene Kanäle aus „Gerät programmieren“ oder die Räume des Servers.
  List<Channel> get _chs => app.keys.channels;
  int _ticks = 0;
  // 1.49.1: Bildschirmschoner – letzte Taste und ob er gerade läuft
  int _idleSecs = 0; // Sekunden in Ruhe ohne Taste (Takt der Sekundenuhr)
  bool saver = false;
  // 1.50.0: Sperrbildschirm – gesperrt?, PIN-Eingabe (Ziffern, Stelle), OK-lang-Fortschritt, Fehlversuche
  bool locked = false;
  List<int>? pinDigits;
  int pinPos = 0;
  String lockHint = '';
  DateTime? _okDownAt;
  DateTime? _quitAsk; // 1.66.0: „Beenden“ will eine zweite Bestätigung
  double lockHold = 0;
  int _wrong = 0;
  DateTime _blockedUntil = DateTime(0);

  /// PIN festlegen (Mini-Menü): Ziffern der neuen PIN, null = keine Eingabe
  List<int>? pinSet;
  String toast = '';
  DateTime _toastAt = DateTime(0);
  Timer? _tick;
  final FocusNode _focus = FocusNode(debugLabel: 'mini');

  AppController get app => widget.app;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      // 1.73.1: Akku alle 5 s direkt vom Kernel nachlesen – auf dem YM-258 kommt die Android-Systemnachricht
      // ohne Ladekabel nur alle paar Minuten (1.70.0 verließ sich darauf)
      if (_ticks++ % 5 == 0) unawaited(app.readBattery());
      if (_ticks % 5 == 1) unawaited(app.readSignal());
      if (_ticks % 10 == 1 && (menu == 'wlan' || page == 4)) unawaited(_wifiRefresh());
      _saverTick();
      // Vorwahl verfällt nach 6 s ohne Bestätigung (wie am Funkgerät)
      setState(() {});
    });
    app.onNavKey = _nav;
    app.onHomeKey = _home;
    app.onLockedKey = _lockedNative;
    app.onScreen = _onScreen;
    unawaited(app.setMiniKeys(true));
    app.miniShellOpen = true;
    unawaited(_wifiRefresh());
    // Vorführung/Screenshots: N8_MINI_MENU=main|apps, N8_MINI_PAGE=0–3
    if (app.demo) {
      final m = Platform.environment['N8_MINI_MENU'] ?? '';
      if (m == 'main') menu = 'main';
      if (m == 'apps') unawaited(_openApps());
      if (m == 'konto') _openKonto();
      if (m == 'aprs') menu = 'aprs'; // 1.62.0 (mit N8_APRS=1)
      if (m == 'display') menu = 'display'; // 1.71.0
      if (m == 'btptt') {
        // 1.82.0: Bluetooth-PTT (Vorführung mit gefundenen Knöpfen)
        menu = 'btptt';
        btFound = const [
          BleFound('AA:01', 'PTT-Z', -58, paired: true),
          BleFound('AA:02', 'BT-PTT', -71),
          BleFound('AA:03', 'Zello PTT', -80),
        ];
      }
      if (m == 'edit') _startEdit('callsign');
      if (m == 'wlan') {
        menu = 'wlan';
        wifi = const WifiState(
          enabled: true,
          ssid: 'Shack',
          ip: '192.168.178.57',
          freq: 2437,
          rssi: -58,
          level: 3,
          saved: ['Shack', 'Auto-Hotspot'],
        );
        wifiNets = const [
          WifiNet(ssid: 'Shack', freq: 2437, level: 3, saved: true),
          WifiNet(ssid: 'Auto-Hotspot', freq: 2462, level: 2, saved: true),
          WifiNet(ssid: 'Gast', freq: 2412, level: 2, security: 'open'),
          WifiNet(ssid: 'FRITZ!Box 5G', freq: 5180, level: 3),
        ];
      }
      page = int.tryParse(Platform.environment['N8_MINI_PAGE'] ?? '') ?? page;
      if (Platform.environment['N8_MINI_SAVER'] == '1') saver = true;
      // 1.50.0: Vorführung Sperrbildschirm – N8_MINI_LOCK=key|pin|pinentry
      final lk = Platform.environment['N8_MINI_LOCK'] ?? '';
      if (lk.isNotEmpty) {
        locked = true;
        if (lk == 'pinentry') {
          pinDigits = [0, 0, 7, 0];
          pinPos = 2;
        }
      }
      final ch = int.tryParse(Platform.environment['N8_MINI_CH'] ?? '');
      if (ch != null) {
        app.keys.preselect = ch;
      }
      sel = int.tryParse(Platform.environment['N8_MINI_SEL'] ?? '') ?? (page == 2 ? math.max(0, _chIndex) : 0);
    }
  }

  void _nav(String k, int repeat) => key(k, repeat: repeat);

  // ------------------------------------------------------------ 1.49.1: Bildschirmschoner
  int get _saverAfter => (app.settings.miniLayout.options['saver'] as int?) ?? 0;

  /// Nichts los: kein Empfang, nicht senden, kein Menü, keine Eingabe, keine Kanal-Vorwahl.
  /// 1.72.0: PIN für „Gerät programmieren“ über WLAN, bildschirmfüllend (Demo: N8_CPS_PIN=123456).
  String get _pinNow => app.demo ? (Platform.environment['N8_CPS_PIN'] ?? app.cps.pinShown) : app.cps.pinShown;
  String _pinHidden = '';
  bool get _pinOpen => _pinNow.isNotEmpty && _pinNow != _pinHidden;

  bool get _quiet => !app.pttActive && app.talker == null && menu == null && edit == null && chPreview == null;

  void _saverTick() {
    if (!_quiet) {
      _idleSecs = 0;
      saver = false;
      return;
    }
    _idleSecs++;
    final after = _saverAfter;
    if (!saver && after > 0 && _idleSecs >= after) {
      saver = true;
      _lockNow(); // 1.50.0: mit dem Schoner sperren
    }
    // 1.50.0: gesperrt und unbedient – Sperrbildschirm nach 10 s wieder in den Schoner (bzw. Sperre ohne Eingabe)
    if (locked && !saver && _idleSecs >= 10) {
      pinDigits = null;
      lockHint = '';
      lockHold = 0;
      if (after > 0) saver = true;
    }
  }

  // ------------------------------------------------------------ 1.50.0: Sperrbildschirm
  String get _lockMode {
    final o = app.settings.miniLayout.options;
    final m = '${o['lock'] ?? 'off'}';
    if (m == 'pin' && !miniPinValid('${o['lockPin']}')) return 'key'; // PIN fehlt → OK lang
    return m;
  }

  /// Sperren, wenn eine Sperre eingestellt ist (Schoner startet, Display aus, Menü „Jetzt sperren“).
  void _lockNow() {
    if (_lockMode == 'off' || locked) return;
    locked = true;
    menu = null;
    edit = null;
    pinSet = null;
    page = 0;
    sel = 0;
    top = 0;
    pinDigits = null;
    lockHint = '';
    lockHold = 0;
    app.keys.cancelPreselect();
  }

  void _unlock() {
    locked = false;
    saver = false;
    pinDigits = null;
    lockHint = '';
    lockHold = 0;
    _wrong = 0;
    _okDownAt = null;
    _say('Entsperrt');
  }

  void _onScreen(bool on) {
    if (!mounted) return;
    setState(() {
      if (!on) {
        _lockNow();
        if (_saverAfter > 0) saver = true;
      }
      _idleSecs = 0;
    });
  }

  /// Tasten vom Gerät (auch belegte und Drehknopf) – gesperrt verbraucht die Sperre alles.
  bool _lockedNative(String k, String fn, int repeat) {
    if (!mounted || !locked) return false;
    final name = switch (fn) {
      '' => k,
      'enc:+1' => 'down',
      'enc:-1' => 'up',
      'lock' => 'unlockKey',
      'menu' || 'back' => fn,
      _ => 'wake',
    };
    lockKey(name, repeat: repeat);
    return true;
  }

  /// Taste bei gesperrtem Gerät. Öffentlich für Tests.
  void lockKey(String k, {int repeat = 0}) {
    if (!mounted) return;
    _idleSecs = 0;
    setState(() {
      final wasSaver = saver;
      saver = false;
      if (_lockMode == 'pin') {
        _pinKey(k, repeat, fresh: wasSaver);
        return;
      }
      // OK lang (≥ 1,2 s) oder die Tastenfunktion „Tastensperre“ entsperrt
      if (k == 'unlockKey') {
        _unlock();
        return;
      }
      if (k == 'ok') {
        final now = DateTime.now();
        if (repeat == 0 || _okDownAt == null) {
          _okDownAt = now;
          lockHold = 0;
        } else {
          // Android wiederholt eine gehaltene Taste nach 0,5 s alle 50 ms → 14 Wiederholungen ≈ 1,2 s
          final ms = now.difference(_okDownAt!).inMilliseconds;
          lockHold = math.max(ms / 1200, repeat / 14);
          if (lockHold >= 1) _unlock();
        }
        return;
      }
      _okDownAt = null;
      lockHold = 0;
    });
  }

  void _pinKey(String k, int repeat, {bool fresh = false}) {
    final now = DateTime.now();
    if (now.isBefore(_blockedUntil)) {
      pinDigits = null;
      lockHint = 'Gesperrt ${_blockedUntil.difference(now).inSeconds + 1} s';
      return;
    }
    if (fresh) return; // die weckende Taste zeigt nur den Sperrbildschirm
    final d = pinDigits;
    if (d == null) {
      // nächste Taste öffnet die Eingabe (eine Ziffer zählt schon)
      pinDigits = [0, 0, 0, 0];
      pinPos = 0;
      lockHint = '';
      if (k.length == 2 && k.startsWith('d')) _pinDigit(int.parse(k.substring(1)));
      return;
    }
    if (repeat > 0 && k != 'up' && k != 'down') return;
    switch (k) {
      case 'up':
        d[pinPos] = (d[pinPos] + 1) % 10;
      case 'down':
        d[pinPos] = (d[pinPos] + 9) % 10;
      case 'ok' || 'right':
        _pinNext();
      case 'left' || 'back' || 'softRight' || 'end':
        if (pinPos > 0) {
          pinPos--;
        } else {
          pinDigits = null;
          saver = _saverAfter > 0;
        }
      case 'unlockKey':
        break; // Tastensperre-Taste entsperrt bei PIN nicht
      default:
        if (k.length == 2 && k.startsWith('d')) _pinDigit(int.parse(k.substring(1)));
    }
  }

  void _pinDigit(int v) {
    pinDigits![pinPos] = v;
    _pinNext();
  }

  void _pinNext() {
    final d = pinDigits!;
    lockHint = '';
    if (pinPos < d.length - 1) {
      pinPos++;
      return;
    }
    if (d.join() == '${app.settings.miniLayout.options['lockPin']}') {
      _unlock();
      return;
    }
    _wrong++;
    pinDigits = [0, 0, 0, 0];
    pinPos = 0;
    lockHint = 'Falsche PIN';
    if (_wrong >= 5) {
      // nach 5 Fehlversuchen 30 s warten
      _wrong = 0;
      _blockedUntil = DateTime.now().add(const Duration(seconds: 30));
      pinDigits = null;
      lockHint = 'Gesperrt 30 s';
    }
  }

  void _cycleLock() {
    final o = app.settings.miniLayout.options;
    final ks = miniLockModes.keys.toList();
    final next = ks[(ks.indexOf('${o['lock']}') + 1) % ks.length];
    if (next == 'pin' && !miniPinValid('${o['lockPin']}')) {
      // erst eine PIN festlegen, dann umschalten
      pinSet = [0, 0, 0, 0];
      pinPos = 0;
      return;
    }
    o['lock'] = next;
    unawaited(app.settings.save());
    _say('Sperre ${miniLockModes[next]}');
  }

  /// PIN festlegen im Menü: ▲▼/Drehknopf stellt die Ziffer, OK weiter, nach der 4. Stelle gespeichert.
  void _pinSetKey(String k) {
    final d = pinSet!;
    switch (k) {
      case 'up':
        d[pinPos] = (d[pinPos] + 1) % 10;
      case 'down':
        d[pinPos] = (d[pinPos] + 9) % 10;
      case 'ok' || 'right':
        if (pinPos < 3) {
          pinPos++;
        } else {
          final o = app.settings.miniLayout.options;
          o['lockPin'] = d.join();
          o['lock'] = 'pin';
          unawaited(app.settings.save());
          pinSet = null;
          _say('PIN gespeichert · Sperre PIN');
        }
      case 'left' || 'back' || 'softRight' || 'end' || 'menu':
        if (pinPos > 0 && k == 'left') {
          pinPos--;
        } else {
          pinSet = null;
        }
      default:
        if (k.length == 2 && k.startsWith('d')) {
          d[pinPos] = int.parse(k.substring(1));
          _pinSetKey('ok');
        }
    }
  }

  void _cycleSaver() {
    final o = app.settings.miniLayout.options;
    final i = miniSaverTimes.indexOf(_saverAfter);
    o['saver'] = miniSaverTimes[(i + 1) % miniSaverTimes.length];
    unawaited(app.settings.save());
    _say('Schoner ${miniSaverLabel(o['saver'] as int)}');
  }

  void _cycleSaverStyle() {
    final o = app.settings.miniLayout.options;
    final ks = miniSaverStyles.keys.toList();
    o['saverStyle'] = ks[(ks.indexOf('${o['saverStyle']}') + 1) % ks.length];
    unawaited(app.settings.save());
    _say('Schoner-Stil ${miniSaverStyles[o['saverStyle']]}');
  }

  void _home() {
    if (!mounted) return;
    setState(() {
      menu = null;
      page = 0;
      sel = 0;
      top = 0;
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    unawaited(app.setScreenBrightness(-1));
    // nur abmelden, wenn keine neuere Mini-Ansicht übernommen hat
    if (app.onNavKey == _nav) {
      app.miniShellOpen = false;
      app.onNavKey = null;
      app.onHomeKey = null;
      app.onLockedKey = null;
      app.onScreen = null;
      unawaited(app.setMiniKeys(false));
    }
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  /// Beenden mit Rückfrage: erstes OK fragt, zweites OK innerhalb von 4 s beendet.
  void _quit() {
    final now = DateTime.now();
    if (_quitAsk == null || now.difference(_quitAsk!) > const Duration(seconds: 4)) {
      _quitAsk = now;
      _say('Nochmal OK = Beenden');
      return;
    }
    _quitAsk = null;
    menu = null;
    _say(app.homeDefault ? 'Trenne …' : 'Beende …');
    unawaited(app.quit());
  }

  void _say(String t) {
    toast = t;
    _toastAt = DateTime.now();
  }

  // ------------------------------------------------------------ Menü
  List<_Item> _menuItems() {
    final online = app.frn.online || app.demo;
    final busy = app.frn.state == FrnState.connecting || app.frn.state == FrnState.loggingIn;
    return [
      if (!app.settings.account.complete && !app.demo)
        _Item('FRN-Konto einrichten', Icons.person_outline, _openKonto, color: N8Colors.amber)
      else if (online || busy)
        _Item(busy ? 'Abbrechen' : 'Trennen', Icons.power_settings_new, app.disconnect, color: N8Colors.red)
      else
        _Item('Verbinden', Icons.power_settings_new, () => app.connect(), color: N8Colors.green),
      _Item('Kanal wechseln', Icons.swap_vert, () => _goto(2)),
      _Item('Betriebsart: ${app.qCode}', Icons.tune, _cycleStatus),
      _Item(
        'Lautstärke ${(app.settings.rxVolume * 100).round()} %',
        Icons.volume_up_outlined,
        () => _volume(app.settings.rxVolume >= 1.95 ? -app.settings.rxVolume : .1),
      ),
      if (app.homeDefault || app.demo) _Item('Apps', Icons.apps, _openApps),
      _Item(
        app.homeDefault ? 'Startbildschirm: aktiv' : 'Als Startbildschirm',
        Icons.home_outlined,
        () => app.homeOffered || app.homeDefault ? app.openHomeSettings() : app.setHomeApp(true),
      ),
      if (app.homeOffered && !app.homeDefault) _Item('Startbildschirm aus', Icons.home_work_outlined, () => app.setHomeApp(false)),
      if (app.settings.account.complete || app.demo) _Item('FRN-Konto', Icons.person_outline, _openKonto),
      if (app.wifi.available || app.demo) _Item('WLAN', Icons.wifi, openWifi),
      // 1.49.0: Berechtigungen prüfen/beheben und Systeminfo mit Update-Prüfung direkt am Gerät
      _Item(
        app.permBanner.isEmpty ? 'Berechtigungen' : 'Berechtigungen (${app.permBanner.length}!)',
        Icons.verified_user_outlined,
        openPerm,
        color: app.permBanner.isEmpty ? null : N8Colors.amber,
      ),
      // 1.62.0: APRS-Positionsmeldung direkt am Gerät
      _Item(
        'APRS: ${app.settings.aprsOn ? (app.aprs.gpsOk ? 'an · GPS ok' : 'an') : 'aus'}',
        Icons.satellite_alt_outlined,
        openAprs,
        color: app.settings.aprsOn && !app.aprs.gpsOk ? N8Colors.amber : null,
      ),
      _Item(
        app.updateAvailable ? 'System · Update ${app.latest!.version}' : 'System & Update',
        Icons.system_update_alt,
        openSystem,
        color: app.updateAvailable ? N8Colors.amber : null,
      ),
      // 1.82.0 (Daniel, Hytera P50): Bluetooth-PTT-Knopf direkt am Gerät suchen und anlernen
      _Item(
        'BT-PTT: ${_btState()}',
        Icons.bluetooth,
        openBtPtt,
        color: app.blePttReady || app.demo ? null : (app.settings.blePtt ? N8Colors.amber : null),
      ),
      // 1.71.0 (Daniel): Helligkeit, Schoner, Vollbild, Tastenlicht und Benachrichtigungs-LED unter „Display“
      _Item('Display', Icons.brightness_6_outlined, openDisplay),
      // 1.50.0: Sperrbildschirm (sperrt mit dem Schoner und beim Ausschalten des Displays)
      _Item('Sperre: ${miniLockModes[_lockMode]}', Icons.lock_outline, _cycleLock),
      if (_lockMode == 'pin')
        _Item('PIN ändern', Icons.pin_outlined, () {
          pinSet = [0, 0, 0, 0];
          pinPos = 0;
        }),
      if (_lockMode != 'off')
        _Item('Jetzt sperren', Icons.lock, () {
          _lockNow();
          saver = _saverAfter > 0;
        }),
      _Item('Volle Ansicht', Icons.open_in_full, () => widget.onFullView('settings')),
      // 1.66.0: Ohne Übersicht der letzten Apps (YM-258, Vollbild) ließ sich der Client sonst nicht schließen
      if (app.canQuit) _Item(app.homeDefault ? 'Beenden (nur trennen)' : 'Beenden', Icons.exit_to_app, _quit, color: N8Colors.red),
      _Item('Schließen', Icons.close, () => setState(() => menu = null)),
    ];
  }

  /// Beschriftungen des Hauptmenüs (für Tests).
  @visibleForTesting
  List<String> menuLabels() => [for (final i in _menuItems()) i.label];

  // ------------------------------------------------------------ FRN-Konto (ohne Touch: Felder einzeln bearbeiten)
  static const _fields = [
    ('callsign', 'Rufzeichen'),
    ('opName', 'Name'),
    ('email', 'E-Mail'),
    ('password', 'Passwort'),
    ('city', 'QTH (Ort)'),
    ('country', 'Land'),
  ];

  String _get(String f) {
    final a = app.settings.account;
    return switch (f) {
      'callsign' => a.callsign,
      'opName' => a.opName,
      'email' => a.email,
      'password' => a.password,
      'city' => a.city,
      _ => a.country,
    };
  }

  void _set(String f, String v) {
    final a = app.settings.account;
    switch (f) {
      case 'callsign':
        a.callsign = CallsignFormatter.normalize(v);
      case 'opName':
        a.opName = v.trim();
      case 'email':
        a.email = v.trim();
      case 'password':
        a.password = v;
      case 'city':
        a.city = v.trim();
      default:
        a.country = v.trim();
    }
    unawaited(app.saveSettings());
  }

  void _openKonto() {
    menu = 'konto';
    sel = 0;
    top = 0;
  }

  void _startEdit(String f) {
    edit = f;
    _text.text = _get(f);
    _text.selection = TextSelection.collapsed(offset: _text.text.length);
    unawaited(app.setMiniKeys(false)); // Tasten gehen jetzt an die Texteingabe (Mehrfachtipp/Tastatur des Geräts)
  }

  void _endEdit({required bool save}) {
    if (edit == null) return;
    if (save) {
      _set(edit!, _text.text);
      _say('${_fields.firstWhere((e) => e.$1 == edit).$2} gespeichert');
      final i = _fields.indexWhere((e) => e.$1 == edit);
      if (i >= 0 && i < _fields.length - 1) sel = i + 1; // gleich weiter zum nächsten Feld
    }
    edit = null;
    unawaited(app.setMiniKeys(true));
    _focus.requestFocus();
  }

  // ------------------------------------------------------------ WLAN (1.43.0)
  // Ohne Tastatur kein Kennwort: gespeicherte und offene Netze lassen sich hier wählen, neue Netze mit Kennwort kommen
  // vom Rechner (Programmieren › WLAN, per USB).
  Future<void> _wifiRefresh() async {
    if (app.demo && app.wifi.call == null) return;
    final st = await app.wifi.state();
    if (mounted) setState(() => wifi = st);
  }

  /// WLAN-Menü öffnen (öffentlich für Tests).
  void openWifi() {
    menu = 'wlan';
    sel = 0;
    top = 0;
    unawaited(_wifiRefresh());
    unawaited(_wifiScan());
  }

  /// Untermenüs, aus denen ◀ bzw. Zurück ins Hauptmenü führt.
  bool get _sub => const {'apps', 'konto', 'wlan', 'perm', 'system', 'aprs', 'display', 'btptt'}.contains(menu);

  // ------------------------------------------------------------ 1.49.0: Berechtigungen
  void openPerm() {
    setState(() {
      menu = 'perm';
      sel = 0;
      top = 0;
    });
    if (!app.demo) unawaited(app.checkPermissions().then((_) => mounted ? setState(() {}) : null));
  }

  List<_Row> _permRows(N8Look l) {
    final list = app.permissions;
    final bad = list.where((p) => !p.ok && !p.info).length;
    return [
      _Row(
        app.permBusy ? 'Prüfe …' : (bad == 0 ? 'Neu prüfen' : 'Alles beheben'),
        list.isEmpty ? '' : (bad == 0 ? 'alles OK' : '$bad offen'),
        icon: Icons.build_outlined,
        color: bad == 0 ? _green : N8Colors.amber,
      ),
      for (final p in list)
        _Row(
          p.label,
          p.ok ? 'OK' : (p.info ? 'Hinweis' : (p.need ? 'fehlt' : 'aus')),
          mark: p.ok ? '✓' : (p.info ? 'i' : '!'),
          markColor: p.ok ? _green : (p.info || !p.need ? N8Colors.amber : N8Colors.red),
          dimLeft: p.ok,
        ),
    ];
  }

  void _permOk() {
    if (app.permBusy) return;
    if (sel == 0) {
      final bad = app.permissions.any((p) => !p.ok && !p.info);
      _say(bad ? 'Behebe …' : 'Prüfe …');
      unawaited(
        (bad ? app.fixPermissions() : app.checkPermissions()).then((_) {
          if (!mounted) return;
          setState(
            () => _say(
              app.permMessages.isNotEmpty
                  ? app.permMessages.first
                  : (app.permProblems.isEmpty ? 'Alles in Ordnung' : '${app.permProblems.length} offen'),
            ),
          );
        }),
      );
      return;
    }
    final i = sel - 1;
    if (i >= app.permissions.length) return;
    final p = app.permissions[i];
    if (p.ok) {
      _say('${p.label}: ${p.detail}');
    } else if (p.fixable) {
      _say('Behebe ${p.label} …');
      unawaited(
        app.fixPermission(p.key).then((_) {
          if (mounted) setState(() => _say(app.permMessages.isNotEmpty ? app.permMessages.first : p.label));
        }),
      );
    } else {
      _say(p.detail);
    }
  }

  // ------------------------------------------------------------ 1.62.0: APRS-Positionsmeldung
  void openAprs() => setState(() {
    menu = 'aprs';
    sel = 0;
    top = 0;
  });

  static const _ambig = ['genau', '~200 m', '~2 km', '~20 km', '~100 km'];

  List<_Row> _aprsRows(N8Look l) {
    final s = app.settings;
    final a = app.aprs;
    final f = a.fix;
    final ago = a.lastSentAt == null ? 'noch keine' : _agoShort(a.lastSentAt!);
    return [
      _Row('APRS melden', s.aprsOn ? 'an' : 'aus', icon: Icons.satellite_alt_outlined, color: s.aprsOn ? _green : null),
      _Row('Jetzt melden', '', icon: Icons.send_rounded, color: s.aprsOn && a.gpsOk ? _green : l.textDim),
      _Row('Genauigkeit', _ambig[s.aprsAmbiguity.clamp(0, 4)], dimLeft: true),
      _Row('Raum senden', s.aprsRoom ? 'an' : 'aus', dimLeft: true),
      _Row('Ortung', s.aprsLocMode == 'gps' ? 'nur GPS' : 'GPS+WLAN+BT', dimLeft: true),
      if (s.aprsOn && a.locationOff) _Row('Standort einschalten', '', icon: Icons.location_on_outlined, color: N8Colors.amber),
      _Row(
        'Rufzeichen',
        a.source.isNotEmpty ? a.source : (a.call.isEmpty ? 'fehlt im FRN-Konto' : 'nur N8-Server'),
        dimLeft: true,
        color: a.source.isEmpty ? N8Colors.amber : null,
      ),
      if (s.aprsOn)
        _Row(
          a.fixSource.isEmpty ? 'Ortung' : a.fixSource,
          !(a.wanted || app.demo)
              ? 'wartet auf FRN'
              : (a.gpsOk && f != null ? 'ok ±${f.accuracyM.round()} m ${f.speedKmh.round()} km/h' : a.gpsState),
          dimLeft: true,
          color: a.gpsOk ? null : N8Colors.amber,
        ),
      if (s.aprsOn && f != null) _Row('Position', '${aprsLat(f.lat).trim()} ${aprsLon(f.lon).trim()}', dimLeft: true, mono: true),
      if (s.aprsOn) _Row('Server', a.linkState, dimLeft: true, color: a.linkOk && a.verified ? null : l.textDim),
      if (s.aprsOn) _Row('Gemeldet', a.lastSentAt == null ? ago : '$ago · ${a.sent}×', dimLeft: true),
      _Row('Server-Adresse', s.aprsServer.isEmpty ? 'aprs.die-n8schicht.de' : s.aprsServer, dimLeft: true),
    ];
  }

  String _agoShort(DateTime t) {
    final sec = DateTime.now().difference(t).inSeconds;
    if (sec < 60) return 'vor $sec s';
    if (sec < 3600) return 'vor ${sec ~/ 60} min';
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  void _aprsOk() {
    final s = app.settings;
    switch (sel) {
      case 0:
        s.aprsOn = !s.aprsOn;
        app.aprsSettingsChanged();
        _say(s.aprsOn ? 'APRS an – Position wird öffentlich gemeldet' : 'APRS aus');
      case 1:
        if (app.demo) return _say('Position gemeldet');
        if (!s.aprsOn) return _say('Erst APRS einschalten');
        _say('Melde …');
        unawaited(
          app.aprs.sendNow().then((ok) {
            if (mounted) setState(() => _say(ok ? 'Position gemeldet' : 'Nicht gemeldet'));
          }),
        );
      case 2:
        s.aprsAmbiguity = (s.aprsAmbiguity + 1) % 5;
        app.aprsSettingsChanged();
        _say('Genauigkeit ${_ambig[s.aprsAmbiguity]}');
      case 3:
        s.aprsRoom = !s.aprsRoom;
        app.aprsSettingsChanged();
        _say('Raum senden ${s.aprsRoom ? 'an' : 'aus'}');
      case 4:
        s.aprsLocMode = s.aprsLocMode == 'gps' ? 'auto' : 'gps';
        app.aprsSettingsChanged();
        _say(s.aprsLocMode == 'gps' ? 'Ortung nur GPS' : 'Ortung GPS, WLAN und Bluetooth');
      case 5 when s.aprsOn && app.aprs.locationOff:
        _say('Standort wird eingeschaltet …');
        unawaited(
          app.aprs.switchLocationOn().then((_) {
            if (mounted) setState(() => _say(app.aprs.locationOff ? 'Standort bitte am Gerät einschalten' : 'Standort an'));
          }),
        );
    }
  }

  // ------------------------------------------------------------ 1.82.0: Bluetooth-PTT (Hytera P50, Tester Torsten DGN)
  List<BleFound> btFound = [];
  bool btScanning = false;
  String btLearning = '';

  /// Kurzer Zustand für Menü und Kopfzeile.
  String _btState() {
    if (app.demo) return 'verbunden';
    final s = app.settings;
    if (s.blePtt && s.bleDeviceId.isNotEmpty) return app.ble.connected ? 'verbunden' : app.ble.status;
    if (app.pocExtraKeys.isNotEmpty) return 'Taste ${app.settings.pocKeys}';
    return 'aus';
  }

  void openBtPtt() {
    setState(() {
      menu = 'btptt';
      sel = 0;
      top = 0;
    });
    if (btFound.isEmpty && !app.demo) unawaited(_btScan());
  }

  Future<void> _btScan() async {
    if (btScanning) return;
    setState(() {
      btScanning = true;
      _say('Suche Bluetooth-Knöpfe …');
    });
    final r = await app.ble.scan(
      seconds: 8,
      onUpdate: (l) {
        if (mounted) setState(() => btFound = l);
      },
    );
    if (!mounted) return;
    setState(() {
      btScanning = false;
      btFound = r;
      _say(r.isEmpty ? 'Nichts gefunden – Knopf drücken, dann suchen' : '${r.length} gefunden – Knopf wählen, OK');
    });
  }

  static const _btFixed = 6;

  List<_Row> _btRows(N8Look l) {
    final s = app.settings;
    final learned = s.bleDeviceId.isNotEmpty || app.demo;
    final rows = [
      _Row(
        'Benutzen',
        s.blePtt || app.demo ? _btState() : 'aus',
        icon: Icons.bluetooth,
        color: app.blePttReady || app.demo ? _green : (s.blePtt ? N8Colors.amber : null),
      ),
      _Row('Suchen', btScanning ? 'sucht …' : (btFound.isEmpty ? '' : '${btFound.length} gefunden'), icon: Icons.search),
      _Row('Taste lernen', app.pocLearning ? 'drücken …' : '', icon: Icons.fiber_manual_record),
      _Row('Verhalten', s.blePttMode == PttMode.toggle ? 'Umschalten' : 'Halten', dimLeft: true),
      _Row(
        'Angelernt',
        learned ? (app.demo ? 'PTT-Z' : s.bleDeviceName) : (app.pocExtraKeys.isEmpty ? '–' : 'Taste ${s.pocKeys}'),
        dimLeft: true,
      ),
      _Row('Zuletzt', app.lastPocAction.isEmpty ? '–' : app.lastPocAction, dimLeft: true),
    ];
    assert(rows.length == _btFixed);
    for (final d in btFound) {
      rows.add(
        _Row(
          d.name,
          btLearning == d.id ? 'lerne …' : (d.paired ? 'gekoppelt' : '${d.rssi} dBm'),
          mark: '›',
          markColor: btLearning == d.id ? N8Colors.amber : null,
        ),
      );
    }
    return rows;
  }

  void _btOk() {
    final s = app.settings;
    switch (sel) {
      case 0:
        if (s.bleDeviceId.isEmpty && !app.demo) return _say('Erst suchen und einen Knopf anlernen');
        unawaited(
          app.setBleEnabled(!s.blePtt).then((_) {
            if (mounted) setState(() => _say(s.blePtt ? 'Bluetooth-PTT an' : 'Bluetooth-PTT aus'));
          }),
        );
      case 1:
        if (!app.demo) unawaited(_btScan());
      case 2:
        if (app.pocLearning) return;
        _say('PTT-Knopf jetzt drücken …');
        unawaited(app.startPocLearn());
      case 3:
        s.blePttMode = s.blePttMode == PttMode.toggle ? PttMode.hold : PttMode.toggle;
        unawaited(s.save());
        _say(s.blePttMode == PttMode.toggle ? 'Druck: Senden an/aus' : 'Halten zum Senden');
      case 4 || 5:
        _say(_btRows(N8Scope.of(context))[sel].right);
      default:
        final i = sel - _btFixed;
        if (i < 0 || i >= btFound.length || btLearning.isNotEmpty) return;
        final d = btFound[i];
        setState(() {
          btLearning = d.id;
          _say('Verbinde mit ${d.name} …');
        });
        unawaited(
          app
              .learnBluetoothButton(
                d.id,
                d.name,
                progress: (p) {
                  if (mounted) setState(() => _say(p));
                },
              )
              .then((r) {
                if (!mounted) return;
                setState(() {
                  btLearning = '';
                  _say(r);
                });
              }),
        );
    }
  }

  // ------------------------------------------------------------ 1.71.0: Display (Helligkeit, Schoner, Tastenlicht, LED)
  void openDisplay() => setState(() {
    menu = 'display';
    sel = 0;
    top = 0;
  });

  Map<String, Object> get _opt => app.settings.miniLayout.options;

  List<_Row> _displayRows(N8Look l) {
    final o = _opt;
    final kl = app.keyLight;
    final keyOn = o['keyLight'] != false;
    final charge = kl['charging'] == true
        ? (kl['full'] == true ? 'voll · leuchtet' : 'lädt · ${o['keyStyle'] == 'pulse' ? 'pulsiert' : 'glimmt'}')
        : '';
    return [
      _Row('Helligkeit', miniBrightLabel((o['bright'] as int?) ?? 0), icon: Icons.brightness_6_outlined),
      _Row('Display aus', _screenOffText, icon: Icons.mobile_off_outlined),
      if (app.screenOffState.isNotEmpty && app.screenOffState['canWrite'] != true)
        const _Row('Gesperrt', 'CPS › Rechte', dimLeft: true, color: N8Colors.amber),
      _Row('Schoner', miniSaverLabel(_saverAfter), icon: Icons.bedtime_outlined),
      if (miniSaverTooLate(_saverAfter, (o['screenOff'] as int?) ?? 0))
        const _Row('Hinweis', 'kein Schoner', dimLeft: true, color: N8Colors.amber),
      _Row('Schoner-Stil', miniSaverStyles[o['saverStyle']] ?? 'Uhr', dimLeft: true),
      _Row('Schoner-Hell.', '${o['saverBright'] ?? 10} %', dimLeft: true),
      if (Platform.isAndroid || app.demo)
        _Row('Vollbild', const {'auto': 'Auto', 'on': 'Immer', 'off': 'Nie'}[app.settings.fullscreen]!, icon: Icons.fullscreen),
      _Row('Tastenlicht', keyOn ? 'an' : 'aus', icon: Icons.keyboard_outlined, color: keyOn ? _green : null),
      if (keyOn) _Row('Licht-Art', miniKeyStyles[o['keyStyle']] ?? 'Glimmen', dimLeft: true),
      if (keyOn) _Row('Nachleuchten', '${o['keyAfter'] ?? 5} s', dimLeft: true),
      if (keyOn && charge.isNotEmpty) _Row('Laden', charge, dimLeft: true),
      _Row(
        'Hinweis-LED',
        o['ledNotify'] != false ? (app.ownHints > 0 ? 'blinkt (${app.ownHints})' : 'gelb blinkt') : 'aus',
        icon: Icons.notifications_outlined,
        color: o['ledNotify'] != false ? N8Colors.amber : null,
      ),
      // 1.75.0: LED-Tests – je 4 s, über alle Wege (Firmware-Dienst, LED-Dateien, ELINK-Nachrichten)
      const _Row('Test: Senden', 'rot', icon: Icons.play_arrow_rounded, color: N8Colors.red),
      _Row('Test: Empfang', 'grün', icon: Icons.play_arrow_rounded, color: _green),
      const _Row('Test: Hinweis', 'gelb', icon: Icons.play_arrow_rounded, color: N8Colors.amber),
      const _Row('Test: Tastenlicht', 'an + faden', icon: Icons.play_arrow_rounded),
      if (kl['fwService'] == true) const _Row('LED-Steuerung', 'N8-Firmware', dimLeft: true),
      if (Platform.isAndroid && kl.isNotEmpty && kl['available'] != true && kl['fwService'] != true)
        const _Row('Tastenlicht gesperrt', 'CPS › Rechte', dimLeft: true, color: N8Colors.amber),
      if (Platform.isAndroid && o['ledNotify'] != false && kl.isNotEmpty && kl['listener'] != true && kl['lowRam'] != true)
        const _Row('Hinweise', 'Zugriff fehlt', dimLeft: true, color: N8Colors.amber),
    ];
  }

  /// Beschriftungen des Display-Menüs (für Tests).
  @visibleForTesting
  List<String> displayLabels() => [for (final r in _displayRows(N8Scope.of(context))) r.left];

  /// „System“ mit dem gerade eingestellten Systemwert, z. B. „System 30 s“.
  String get _screenOffText {
    final v = (_opt['screenOff'] as int?) ?? 0;
    final ms = app.screenOffState['value'];
    if (v != 0 || ms is! int || ms <= 0) return miniScreenOffLabel(v);
    return ms >= 86400000 ? 'System nie' : 'System ${miniSaverLabel(ms ~/ 1000)}';
  }

  void _displayOk() {
    final rows = _displayRows(N8Scope.of(context));
    if (sel >= rows.length) return;
    final o = _opt;
    final s = app.settings;
    void save() => unawaited(s.save());
    switch (rows[sel].left) {
      case 'Helligkeit':
        o['bright'] = miniNextStep(miniBrightSteps, (o['bright'] as int?) ?? 0);
        save();
        if (o['bright'] == 0) {
          unawaited(app.setScreenBrightness(-1));
        } else {
          unawaited(app.applyBrightness());
        }
        _say('Helligkeit ${miniBrightLabel(o['bright'] as int)}');
      case 'Display aus':
        o['screenOff'] = miniNextStep(miniScreenOffSteps, (o['screenOff'] as int?) ?? 0);
        save();
        unawaited(
          app.applyScreenOff().then((_) {
            if (mounted) setState(() {});
          }),
        );
        _say(
          o['screenOff'] == 0
              ? 'Display aus wie im System'
              : (o['screenOff'] == -1 ? 'Display geht nie aus' : 'Display aus nach ${miniScreenOffLabel(o['screenOff'] as int)}'),
        );
      case 'Schoner':
        _cycleSaver();
      case 'Schoner-Stil':
        _cycleSaverStyle();
      case 'Schoner-Hell.':
        o['saverBright'] = miniNextStep(miniSaverBrightSteps, (o['saverBright'] as int?) ?? 10);
        save();
        _say('Schoner-Helligkeit ${o['saverBright']} %');
      case 'Vollbild':
        s.fullscreen = const {'auto': 'on', 'on': 'off', 'off': 'auto'}[s.fullscreen]!;
        save();
        unawaited(app.applyFullscreen(app.wantFullscreen(true)));
        _say('Vollbild ${const {'auto': 'automatisch', 'on': 'immer', 'off': 'aus'}[s.fullscreen]}');
      case 'Tastenlicht':
        o['keyLight'] = o['keyLight'] == false;
        save();
        unawaited(app.applyKeyLight());
        _say('Tastenlicht ${o['keyLight'] == true ? 'an' : 'aus'}');
      case 'Licht-Art':
        final ks = miniKeyStyles.keys.toList();
        o['keyStyle'] = ks[(ks.indexOf('${o['keyStyle']}') + 1) % ks.length];
        save();
        unawaited(app.applyKeyLight());
        _say('Tastenlicht ${miniKeyStyles[o['keyStyle']]}');
      case 'Nachleuchten':
        o['keyAfter'] = miniNextStep(miniKeyAfterSteps, (o['keyAfter'] as int?) ?? 5);
        save();
        unawaited(app.applyKeyLight());
        _say('Nachleuchten ${o['keyAfter']} s');
      case 'Hinweis-LED':
        o['ledNotify'] = o['ledNotify'] == false;
        save();
        unawaited(app.applyKeyLight());
        _say(o['ledNotify'] == true ? 'Benachrichtigung: LED blinkt gelb' : 'Benachrichtigungs-LED aus');
      case 'Test: Senden':
        unawaited(app.ledTest('tx'));
        _say('Test: LED rot (4 s)');
      case 'Test: Empfang':
        unawaited(app.ledTest('rx'));
        _say('Test: LED grün (4 s)');
      case 'Test: Hinweis':
        unawaited(app.ledTest('notify', seconds: 6));
        _say('Test: LED blinkt gelb (6 s)');
      case 'Test: Tastenlicht':
        unawaited(app.ledTest('key'));
        _say('Test: Tastenlicht an, dann faden');
      case 'Hinweise':
        unawaited(app.openNotifyAccess());
        _say('Benachrichtigungszugriff für N8 Client erlauben');
    }
  }

  // ------------------------------------------------------------ 1.49.0: Systeminfo & Update
  void openSystem() => setState(() {
    menu = 'system';
    sel = 0;
    top = 0;
  });

  List<_Row> _systemRows(N8Look l) {
    final r = app.latest;
    final p = app.updateProgress;
    final d = app.deviceInfo;
    final dev = [d['manufacturer'], d['model']].where((x) => '${x ?? ''}'.isNotEmpty).join(' ');
    final busy = app.updater.busy;
    final String act;
    if (busy) {
      act = p == null ? 'Lade …' : p.text;
    } else if (app.updateAvailable && app.updater.readyPath != null && app.updater.readyVersion == r!.version) {
      act = 'Installieren ${r.version}';
    } else if (app.updateAvailable) {
      act = 'Update laden ${r!.version}';
    } else {
      act = 'Auf Update prüfen';
    }
    return [
      _Row(act, '', icon: Icons.system_update_alt, color: app.updateAvailable ? N8Colors.amber : _green),
      _Row('Version', 'v${app.version}', dimLeft: true),
      _Row('Neueste', r == null ? '–' : 'v${r.version}', dimLeft: true, color: app.updateAvailable ? N8Colors.amber : null),
      if (app.updateStatus.isNotEmpty) _Row('Status', app.updateStatus, dimLeft: true),
      if (p != null && p.phase == 'fehler') _Row('Fehler', p.text, dimLeft: true, color: N8Colors.red),
      _Row('Auto-Update', app.settings.autoUpdate ? 'an' : 'aus', dimLeft: true),
      if (dev.isNotEmpty) _Row('Gerät', dev, dimLeft: true),
      if ('${d['android'] ?? ''}'.isNotEmpty) _Row('Android', '${d['android']}', dimLeft: true),
      if (d['firmware'] == true) const _Row('Firmware', 'N8-Mini-Android', dimLeft: true), // 1.50.0
      if (d['silentInstall'] == true) const _Row('Updates', 'ohne Rückfrage', dimLeft: true), // 1.51.0
      if (d['systemCopy'] == 'outdated') // 1.55.0: System-Kopie vor 1.51.0 → Android fragt bei jedem Update
        const _Row('Updates', 'mit Rückfrage – System-Kopie alt (CPS › Rechte)', dimLeft: true, color: N8Colors.amber),
      if (app.display != null)
        _Row('Display', '${app.display!.widthPx}×${app.display!.heightPx} ${app.display!.densityDpi}dpi', dimLeft: true),
      if (app.poc.isPoc) _Row('PoC', app.poc.label.isEmpty ? 'erkannt' : app.poc.label, dimLeft: true),
      if (app.battery >= 0) _Row('Akku', '${app.battery} %${app.charging ? ' lädt' : ''}', dimLeft: true),
      if (app.battery >= 0 && app.batterySource.isNotEmpty) // 1.73.1: zur Kontrolle, ob live gelesen wird
        _Row('Akku-Quelle', BatteryReading(app.battery, app.charging, app.batterySource).label, dimLeft: true),
      _Row(
        'Berechtigungen',
        app.permBanner.isEmpty ? 'OK' : '${app.permBanner.length} offen',
        dimLeft: true,
        color: app.permBanner.isEmpty ? null : N8Colors.amber,
      ),
    ];
  }

  void _systemOk() {
    final rows = _systemRows(N8Scope.of(context));
    if (sel < rows.length && rows[sel].left == 'Auto-Update') {
      app.settings.autoUpdate = !app.settings.autoUpdate;
      unawaited(app.settings.save());
      _say('Auto-Update ${app.settings.autoUpdate ? 'an' : 'aus'}');
      return;
    }
    if (sel != 0 || app.updater.busy || app.demo) return;
    final r = app.latest;
    if (app.updateAvailable && app.updater.readyPath != null && app.updater.readyVersion == r!.version) {
      _say('Installiere ${r.version} …');
      unawaited(app.installUpdate());
    } else if (app.updateAvailable) {
      _say('Lade ${r!.version} …');
      unawaited(
        app.downloadUpdate(force: true).then((_) {
          if (mounted) setState(() => _say(app.updater.readyPath != null ? 'Geladen – OK installiert' : app.updateStatus));
        }),
      );
    } else {
      _say('Prüfe …');
      unawaited(
        app.checkUpdate(manual: true).then((_) {
          if (mounted) setState(() => _say(app.updateStatus));
        }),
      );
    }
  }

  Future<void> _wifiScan() async {
    if ((app.demo && app.wifi.call == null) || wifiScanning) return;
    setState(() => wifiScanning = true);
    final nets = await app.wifi.scan();
    if (!mounted) return;
    setState(() {
      wifiScanning = false;
      // 2,4-GHz-taugliche zuerst, gespeicherte vor fremden
      wifiNets = [...nets]
        ..sort((a, b) {
          final u = (b.usableWith(band5: wifi.band5) ? 1 : 0) - (a.usableWith(band5: wifi.band5) ? 1 : 0);
          if (u != 0) return u;
          final s = (b.saved ? 1 : 0) - (a.saved ? 1 : 0);
          return s != 0 ? s : b.rssi.compareTo(a.rssi);
        });
    });
  }

  /// Feste Zeilen oben im WLAN-Menü: Zustand, an/aus, suchen.
  static const _wifiFixed = 3;

  void _wifiOk() {
    if (sel == 0) return; // Zustandszeile
    if (sel == 1) {
      final on = !wifi.enabled;
      _say(on ? 'WLAN wird eingeschaltet' : 'WLAN aus');
      unawaited(app.wifi.enable(on).then((_) => Future<void>.delayed(const Duration(seconds: 2))).then((_) => _wifiRefresh()));
      return;
    }
    if (sel == 2) {
      _say('Suche Netze …');
      unawaited(_wifiScan());
      return;
    }
    final i = sel - _wifiFixed;
    if (i >= wifiNets.length) return;
    final n = wifiNets[i];
    if (!n.usableWith(band5: wifi.band5)) return _say('Nur ${wifiBandLabel(n.band)} – Gerät kann 2,4 GHz');
    if (wifi.connected && wifi.ssid == n.ssid) return _say('Schon verbunden');
    if (!n.noPassword) return _say('Kennwort am PC: Programmieren › WLAN');
    _say('Verbinde ${n.ssid} …');
    if (app.demo && app.wifi.call == null) return;
    final f = n.saved || wifi.saved.contains(n.ssid) ? app.wifi.select(n.ssid) : app.wifi.connect(n.ssid, '', security: 'open');
    unawaited(
      f.then((r) {
        if (!mounted) return;
        setState(() {
          wifi = r.state;
          _say(r.connected ? 'Verbunden: ${n.ssid}' : (r.error ?? 'Keine Verbindung'));
        });
      }),
    );
  }

  List<_Row> _wifiRows(N8Look l) {
    final st = wifi;
    return [
      _Row(
        st.connected ? st.ssid : (st.enabled ? 'nicht verbunden' : 'WLAN aus'),
        st.connected ? st.ip.split('.').skip(2).join('.') : '',
        icon: st.connected ? Icons.wifi : Icons.wifi_off,
        color: st.connected ? _green : l.textDim,
      ),
      _Row(st.enabled ? 'WLAN ausschalten' : 'WLAN einschalten', '', icon: Icons.power_settings_new),
      _Row(wifiScanning ? 'Suche läuft …' : 'Netze suchen', '', icon: Icons.radar),
      for (final n in wifiNets)
        () {
          final ok = n.usableWith(band5: st.band5);
          final cur = st.connected && st.ssid == n.ssid;
          return _Row(
            n.ssid,
            !ok ? '5G' : (n.noPassword ? '' : 'PW'),
            mark: cur ? '●' : (n.saved ? '★' : '${n.level}'),
            markColor: cur ? _green : (ok ? l.textDim : l.textFaint),
            color: ok ? null : l.textFaint,
            active: cur,
          );
        }(),
    ];
  }

  Future<void> _openApps() async {
    final l = await app.launcherApps();
    if (!mounted) return;
    setState(() {
      apps = l;
      menu = 'apps';
      sel = 0;
      top = 0;
    });
  }

  void _cycleStatus() {
    app.setStatus((app.settings.status + 1) % 3);
    _say('Betriebsart ${app.qCode}');
  }

  void _volume(double d) {
    final s = app.settings;
    s.rxVolume = ((s.rxVolume + d) * 10).round().clamp(0, 20) / 10;
    app.audio.volume = s.rxVolume;
    unawaited(s.save());
    _say('Lautstärke ${(s.rxVolume * 100).round()} %');
  }

  /// 1.46.0: sichtbare Seiten in der Reihenfolge aus „Gerät programmieren“ (Indizes in [miniPages]).
  List<int> get _order {
    final ids = miniPageIds.keys.toList();
    final o = [for (final p in app.settings.miniLayout.visible) ids.indexOf(p.id)];
    return o.isEmpty ? [0] : o;
  }

  /// Seite um [d] weiterblättern (nur sichtbare Seiten).
  void _flip(int d) {
    final o = _order;
    final i = math.max(0, o.indexOf(page));
    _goto(o[(i + d + o.length) % o.length]);
  }

  void _goto(int p) {
    menu = null;
    page = p.clamp(0, miniPages.length - 1);
    sel = page == 2 ? math.max(0, _chIndex) : 0;
    top = 0;
  }

  int _count() {
    if (menu == 'main') return _menuItems().length;
    if (menu == 'apps') return apps.length;
    if (menu == 'konto') return _fields.length + 1;
    if (menu == 'wlan') return _wifiFixed + wifiNets.length;
    if (menu == 'perm') return app.permissions.length + 1;
    if (menu == 'system') return _systemRows(N8Scope.of(context)).length;
    if (menu == 'aprs') return _aprsRows(N8Scope.of(context)).length;
    if (menu == 'display') return _displayRows(N8Scope.of(context)).length;
    if (menu == 'btptt') return _btRows(N8Scope.of(context)).length;
    return switch (page) {
      1 => _heard().length,
      2 => _chs.length,
      3 => app.stations.length,
      4 => _infoRows().length,
      _ => 0,
    };
  }

  List<CallRecord> _heard() => app.today.calls.reversed.where((r) => r.duration.inMilliseconds > 400 || r == app.currentCall).toList();

  /// Taste verarbeiten (Name wie im Ereignis „navkey“). Öffentlich für Tests.
  void key(String k, {int repeat = 0}) {
    if (!mounted) return;
    if (_pinOpen) {
      // 1.72.0: PIN fürs Programmieren – Zurück/OK blendet sie aus (sie bleibt im Menü › Info), PTT bleibt frei
      _idleSecs = 0;
      if (k == 'back' || k == 'ok' || k == 'menu') setState(() => _pinHidden = _pinNow);
      return;
    }
    if (locked) {
      lockKey(k, repeat: repeat); // 1.50.0: gesperrt – nur Entsperren
      return;
    }
    if (pinSet != null) {
      _idleSecs = 0;
      setState(() => _pinSetKey(k));
      return;
    }
    _idleSecs = 0;
    if (saver) {
      // Schoner läuft: die Taste weckt nur, sie löst nichts aus
      setState(() => saver = false);
      return;
    }
    final n = _count();
    setState(() {
      switch (k) {
        case 'up' || 'down':
          final d = k == 'up' ? -1 : 1;
          if (menu == null && page == 0) {
            app.keys.step(d, confirm: 'ok');
            if (chPreview != null && chPreview == _chIndex) app.keys.cancelPreselect();
          } else if (n > 0) {
            sel = (sel + d) % n;
            if (sel < 0) sel += n;
          }
        case 'left' || 'right':
          if (menu != null) {
            if (k == 'left') menu = _sub ? 'main' : null;
          } else {
            _flip(k == 'left' ? -1 : 1);
          }
        case 'ok':
          if (repeat > 0) return;
          _ok();
        case 'menu' || 'softLeft' || 'pound':
          if (repeat > 0) return;
          menu = menu == null ? 'main' : null;
          sel = 0;
          top = 0;
        case 'back' || 'softRight' || 'end':
          if (repeat > 0) return;
          if (chPreview != null && menu == null) {
            app.keys.cancelPreselect();
          } else if (_sub) {
            menu = 'main';
            sel = 0;
            top = 0;
          } else if (menu != null) {
            menu = null;
          } else if (page != 0) {
            _goto(0);
          } else if (!app.homeDefault && k == 'back') {
            unawaited(moveAppToBack()); // als normale App: in den Hintergrund, Verbindung bleibt
          }
        case 'star':
          if (repeat == 0) _cycleStatus();
        case 'call':
          if (repeat == 0 && !app.frn.online && !app.demo) unawaited(app.connect());
        case 'd1' || 'd2' || 'd3' || 'd4' || 'd5':
          final pi = int.parse(k.substring(1)) - 1;
          if (repeat == 0 && menu == null && pi < _order.length) _goto(_order[pi]);
      }
    });
  }

  void _ok() {
    if (menu == 'main') {
      final items = _menuItems();
      if (sel < items.length) {
        final it = items[sel];
        final keep =
            it.label == 'Raum wechseln' ||
            it.label == 'Apps' ||
            it.label.contains('Konto') ||
            it.label == 'WLAN' ||
            it.label.startsWith('Berechtigungen') ||
            it.label.startsWith('System') ||
            it.label.startsWith('APRS') ||
            it.label == 'Display' ||
            it.label.startsWith('Schoner') ||
            it.label.startsWith('Sperre') ||
            it.label.startsWith('PIN') ||
            it.label.startsWith('Betriebsart') ||
            it.label.startsWith('Lautstärke') ||
            it.label.startsWith('Beenden');
        if (!keep) menu = null;
        unawaited(
          Future.sync(it.run).then((_) {
            if (mounted) setState(() {});
          }),
        );
      }
      return;
    }
    if (menu == 'konto') {
      if (sel < _fields.length) {
        _startEdit(_fields[sel].$1);
      } else {
        menu = null;
        page = 0;
        if (app.settings.account.complete && !app.frn.online && !app.demo) unawaited(app.connect());
      }
      return;
    }
    if (menu == 'wlan') {
      _wifiOk();
      return;
    }
    if (menu == 'perm') {
      _permOk();
      return;
    }
    if (menu == 'system') {
      _systemOk();
      return;
    }
    if (menu == 'aprs') {
      _aprsOk();
      return;
    }
    if (menu == 'display') {
      _displayOk();
      return;
    }
    if (menu == 'btptt') {
      _btOk();
      return;
    }
    if (menu == 'apps') {
      if (sel < apps.length) {
        final a = apps[sel];
        menu = null;
        unawaited(app.launchApp(a.$2));
        _say('Öffne ${a.$1}');
      }
      return;
    }
    switch (page) {
      case 0:
        if (chPreview != null && chPreview! < _chs.length) {
          final n = chPreview!;
          final c = _chs[n];
          app.keys.commitPreselect();
          _say('Kanal ${_ch(n)} · ${c.label}');
        } else if (!app.settings.account.complete && !app.demo) {
          _openKonto();
        } else {
          menu = 'main';
          sel = 0;
          top = 0;
        }
      case 2:
        if (sel < _chs.length) {
          if (sel != _chIndex) {
            app.keys.select(sel, instant: true);
            _say('Kanal ${_ch(sel)} · ${_chs[sel].label}');
          }
          _goto(0);
        }
    }
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (edit != null) {
      if (e.logicalKey == LogicalKeyboardKey.escape) {
        setState(() => _endEdit(save: false));
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final repeat = e is KeyRepeatEvent ? 1 : 0;
    final k = e.logicalKey;
    final name = switch (k) {
      LogicalKeyboardKey.arrowUp => 'up',
      LogicalKeyboardKey.arrowDown => 'down',
      LogicalKeyboardKey.arrowLeft => 'left',
      LogicalKeyboardKey.arrowRight => 'right',
      LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter || LogicalKeyboardKey.select => 'ok',
      LogicalKeyboardKey.escape || LogicalKeyboardKey.goBack => 'back',
      LogicalKeyboardKey.f1 || LogicalKeyboardKey.contextMenu => 'menu',
      LogicalKeyboardKey.f2 => 'softRight',
      LogicalKeyboardKey.digit1 || LogicalKeyboardKey.numpad1 => 'd1',
      LogicalKeyboardKey.digit2 || LogicalKeyboardKey.numpad2 => 'd2',
      LogicalKeyboardKey.digit3 || LogicalKeyboardKey.numpad3 => 'd3',
      LogicalKeyboardKey.digit4 || LogicalKeyboardKey.numpad4 => 'd4',
      LogicalKeyboardKey.digit5 || LogicalKeyboardKey.numpad5 => 'd5',
      LogicalKeyboardKey.digit6 || LogicalKeyboardKey.numpad6 => 'd6',
      LogicalKeyboardKey.digit7 || LogicalKeyboardKey.numpad7 => 'd7',
      LogicalKeyboardKey.digit8 || LogicalKeyboardKey.numpad8 => 'd8',
      LogicalKeyboardKey.digit9 || LogicalKeyboardKey.numpad9 => 'd9',
      LogicalKeyboardKey.digit0 || LogicalKeyboardKey.numpad0 => 'd0',
      LogicalKeyboardKey.asterisk || LogicalKeyboardKey.numpadMultiply => 'star',
      _ => '',
    };
    if (name.isEmpty) return KeyEventResult.ignored;
    // Tastatur-PTT (z. B. Leertaste) bleibt unberührt – nur Navigationstasten
    key(name, repeat: repeat);
    return KeyEventResult.handled;
  }

  // ------------------------------------------------------------ Darstellung
  @override
  Widget build(BuildContext context) {
    // 1.67.0 (Daniel): Bildschirmschoner an → Beleuchtung dunkler, sonst wieder wie eingestellt
    // 1.71.0: Schoner-Helligkeit im Display-Menü einstellbar (Standard 10 %)
    final dim = saver && _quiet && pinSet == null && !_pinOpen;
    if ((app.screenDim >= 0) != dim) {
      final sb = ((_opt['saverBright'] as int?) ?? 10) / 100;
      WidgetsBinding.instance.addPostFrameCallback((_) => app.setScreenBrightness(dim ? sb : -1));
    }
    final l = N8Scope.of(context);
    final size = MediaQuery.sizeOf(context);
    // Maßstab: 160×128 = 1, größere Mini-Displays (z. B. 213×171 bei niedriger Pixeldichte) wachsen mit
    final k = math.min(size.width / 160, size.height / 128).clamp(1.0, 3.0);
    final tx = app.pttActive;
    final bg = l.light ? const Color(0xFFEFF2F8) : GdColors.bg;
    // Zurück ohne Tastenweiterleitung (Texteingabe) bzw. auf Geräten, die Zurück nicht als Taste melden
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (edit != null) {
          setState(() => _endEdit(save: false));
        } else {
          key('back');
        }
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Scaffold(
          backgroundColor: (saver || locked) && _quiet ? Colors.black : bg,
          body: _pinOpen
              ? GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => key('back'),
                  child: MiniPinScreen(pin: _pinNow, k: k),
                )
              : locked && !saver && _quiet
              ? GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onLongPress: () => lockKey('unlockKey'),
                  child: MiniLock(
                    now: DateTime.now(),
                    mode: _lockMode,
                    digits: pinDigits,
                    pos: pinPos,
                    hint: lockHint,
                    hold: lockHold,
                    k: k,
                  ),
                )
              : pinSet != null
              ? MiniLock(now: DateTime.now(), mode: 'pin', digits: pinSet, pos: pinPos, title: 'NEUE PIN', reveal: true, k: k)
              : saver && _quiet
              ? GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => key('wake'),
                  child: MiniSaver(
                    style: '${app.settings.miniLayout.options['saverStyle'] ?? 'clock'}',
                    now: DateTime.now(),
                    channel: app.currentRoom,
                    battery: app.battery,
                    k: k,
                  ),
                )
              : DefaultTextStyle(
                  style: TextStyle(color: l.text, fontFamily: l.family, fontSize: 10 * k, height: 1.15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _header(l, k, tx),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onHorizontalDragEnd: (d) => key((d.primaryVelocity ?? 0) < 0 ? 'right' : 'left'),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(3 * k, 2 * k, 3 * k, 2 * k),
                            child: edit != null
                                ? _editor(l, k)
                                : (menu != null
                                      ? _list(l, k, switch (menu) {
                                          'apps' => 'Apps',
                                          'konto' => 'FRN-Konto',
                                          'wlan' => 'WLAN${wifi.band5 ? '' : ' · 2,4 GHz'}',
                                          'perm' => 'Berechtigungen',
                                          'system' => 'System & Update',
                                          'aprs' => 'APRS-Position',
                                          'display' => 'Display',
                                          'btptt' => 'Bluetooth-PTT',
                                          _ => 'Menü',
                                        })
                                      : _page(l, k, tx)),
                          ),
                        ),
                      ),
                      _footer(l, k),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ Darstellung (1.40.0: Funkgerät-Stil)
  static const _rx = Color(0xFF6CB8FF);
  static const _tx = Color(0xFFFF4FD8);
  static const _green = Color(0xFF3DDC84);

  static String _ch(int i) => (i + 1).toString().padLeft(2, '0');

  static String _mmss(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  static String _hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inSeconds < 60) return 'jetzt';
    if (d.inMinutes < 60) return 'vor ${d.inMinutes} min';
    return _hhmm(t);
  }

  int get _chIndex => app.keys.current;

  Widget _header(N8Look l, double k, bool tx) => MiniStatusBar(_funkData(tx), layout: app.settings.miniLayout, k: k);

  /// Softkey-Leiste wie bei Tastentelefonen: links Menü, Mitte Seite bzw. Hinweis, rechts Zurück/Aktion.
  Widget _footer(N8Look l, double k) {
    final showToast = toast.isNotEmpty && DateTime.now().difference(_toastAt).inSeconds < 3;
    final String left, right;
    String mid;
    if (edit != null) {
      (left, mid, right) = ('', '', 'Zurück');
    } else if (menu != null) {
      (left, mid, right) = ('Wählen', '', 'Zurück');
    } else if (page == 0 && chPreview != null) {
      (left, mid, right) = ('OK', 'Kanal wechseln?', 'Nein');
    } else {
      final o = _order;
      // 1.49.0: Funk-Seite wie im Entwurf „OK Menü  * Status“, rechts die Seite
      (left, mid, right) = page == 0
          ? ('OK Menü', '* Status', '${o.indexOf(page) + 1}/${o.length}')
          : ('Menü', '${miniPages[page]} ${o.indexOf(page) + 1}/${o.length}', 'Funk');
    }
    if (showToast) mid = toast;
    return MiniSoftkeys(left, mid, right, hot: showToast || (chPreview != null && menu == null), k: k);
  }

  Widget _page(N8Look l, double k, bool tx) => switch (page) {
    1 => _list(l, k, 'Zuletzt gehört'),
    2 => _list(l, k, 'Kanäle · ${_chs.length}'),
    3 => _list(l, k, 'Im Kanal · ${app.stations.length}'),
    4 => _info(l, k),
    _ => _funk(l, k, tx),
  };

  /// 1.46.0: Statuszeile und Funk-Seite aus dem laufenden Client aufbereiten (Darstellung in widgets/mini_funk.dart).
  MiniFunkData _funkData(bool tx) {
    final frn = app.frn;
    final s = app.settings;
    // Vorführung aller Zustände (Screenshots): N8_MINI_STATE=offline|connecting|login|rejected|noaccount
    final demoState = app.demo ? (Platform.environment['N8_MINI_STATE'] ?? '') : '';
    final online = demoState.isNotEmpty ? false : (frn.online || app.demo);
    final fState = switch (demoState) {
      'connecting' => FrnState.connecting,
      'login' => FrnState.loggingIn,
      'rejected' => FrnState.error,
      'offline' => FrnState.offline,
      _ => frn.state,
    };
    final busy = fState == FrnState.connecting || fState == FrnState.loggingIn;
    final rx = app.talker != null && !tx;
    final n = _chs.length;
    final pre = chPreview != null && chPreview! < n;
    final ci = pre ? chPreview! : _chIndex;
    final idle = !tx && !rx && !pre;
    final bigFollows = s.miniLayout.funk.contains('speaker');
    final MiniSpeaker sp;
    if (pre) {
      final c = _chs[chPreview!];
      final cnt = c.server == s.serverIndex ? app.roomInfo[c.room]?.clients : null;
      sp = MiniSpeaker(
        big: c.label,
        bigColor: GdColors.amber,
        detail: c.server == s.serverIndex ? s.server.label : (c.server < s.servers.length ? s.servers[c.server].label : ''),
        badges: [
          if (cnt != null) MiniBadge('$cnt ●'),
          MiniBadge('jetzt ${math.max(0, _chIndex) + 1}', fg: GdColors.dim),
        ],
        state: 'KANALWAHL',
        stateColor: GdColors.amber,
        sub: s.encoder.confirm == 'delay' ? 'wechselt gleich' : 'OK wechseln · Zurück nein',
      );
    } else if (tx) {
      final dur = app.txStart == null ? Duration.zero : DateTime.now().difference(app.txStart!);
      final limit = s.txTimeoutSec;
      sp = MiniSpeaker(
        big: s.account.callsign.isEmpty ? 'SENDEN' : s.account.callsign,
        detail: '→ ${app.currentRoom}',
        badges: [MiniBadge('${app.stations.length} ●')],
        state: 'SPRICHT',
        stateColor: GdColors.red,
        time: _mmss(dur),
        sub: limit > 0
            ? '${_mmss(Duration(seconds: math.max(0, limit - dur.inSeconds)))} übrig von ${_mmss(Duration(seconds: limit))}'
            : '',
      );
    } else if ((!s.account.complete && !app.demo) || demoState == 'noaccount') {
      sp = const MiniSpeaker(
        big: 'Kein Konto',
        bigColor: GdColors.amber,
        detail: 'Rufzeichen fehlt',
        state: 'OK › Menü › FRN-Konto',
        stateColor: GdColors.amber,
      );
    } else if (!online) {
      sp = MiniSpeaker(
        big: busy ? (fState == FrnState.loggingIn ? 'Anmeldung' : 'Verbinde …') : (fState == FrnState.error ? 'Abgelehnt' : 'Getrennt'),
        bigColor: fState == FrnState.error ? GdColors.red : (busy ? GdColors.amber : Colors.white),
        // 1.71.0: Server steht schon in der Kanalzeile – hier, was los ist und was zu tun ist
        detail: busy ? s.server.host : (fState == FrnState.error ? 'Zugang abgelehnt' : 'Nicht verbunden'),
        state: busy ? (fState == FrnState.loggingIn ? 'Rufzeichen wird geprüft' : 'Bitte warten …') : 'Anruf-Taste: verbinden',
        stateColor: busy ? GdColors.amber : GdColors.dim,
        sub: fState == FrnState.error ? 'Konto prüfen: Menü › FRN-Konto' : '',
      );
    } else if (rx) {
      final t = app.talker!;
      final st = t.station;
      final prev = _heard().where((r) => !r.tx && r.callsign == t.callsign).skip(1).firstOrNull;
      sp = MiniSpeaker(
        big: t.callsign,
        detail: [t.name, st?.city ?? ''].where((x) => x.isNotEmpty).join(' · '),
        badges: [
          if ((st?.type ?? '').isNotEmpty) MiniBadge(st!.type),
          if ((st?.band ?? '').isNotEmpty && st!.band != st.type) MiniBadge(st.band),
          if ((st?.country ?? '').isNotEmpty) MiniBadge(st!.country, fg: GdColors.dim),
        ],
        state: 'Empfang',
        time: _mmss(DateTime.now().difference(t.start)),
        sub: prev == null
            ? 'heute zum 1. Mal'
            : 'zuletzt ${_hhmm(prev.start)} · ${app.today.rx.where((r) => r.callsign == t.callsign).length}× heute',
      );
    } else {
      sp = MiniSpeaker(
        prefix: _chIndex >= 0 ? '${_chIndex + 1}' : null,
        big: app.currentRoom,
        detail: '${app.stations.length} ${app.stations.length == 1 ? 'Station' : 'Stationen'} im Kanal',
        // 1.57.0: QRV- und VOL-Kästchen entfallen (Betriebsart steht in der Statuszeile)
        badges: [if (app.keys.locked) const MiniBadge('SPERRE', fg: GdColors.amber)],
        // 1.71.0: Mitte nicht mehr leer – Zustand in Worten (QRL/QRT erklärt)
        state: switch (s.status) {
          1 => 'QRL · nur hören',
          2 => 'QRT · stumm',
          _ => app.pttLocked ? 'PTT gesperrt' : 'Bereit · PTT frei',
        },
        stateColor: switch (s.status) {
          1 => GdColors.amber,
          2 => GdColors.red,
          _ => app.pttLocked ? GdColors.amber : GdColors.green,
        },
        sub: s.status != 0 ? '✱ Betriebsart wechseln' : '',
      );
    }
    final cur = app.talker?.callsign;
    final last = _heard().where((r) => !r.tx && r.callsign != cur).firstOrNull;
    final t = app.today;
    final zone = idle && bigFollows;
    return MiniFunkData(
      hdrState: tx ? 'TX' : (rx ? 'RX' : (online ? 'RUHE' : (busy ? '···' : 'AUS'))),
      qCode: app.qCode,
      status: s.status,
      locked: app.keys.locked,
      battery: app.battery,
      charging: app.charging,
      now: DateTime.now(),
      cell: app.signal.cell,
      cellGen: app.signal.gen,
      wifi: app.signal.wifi,
      bt: app.miniBtActive,
      gps: app.miniGps,
      chNum: !zone && ci >= 0 ? '${ci + 1}' : null,
      chLabel: zone ? s.server.label : (pre ? _chs[ci].label : app.currentRoom),
      chAmber: pre,
      chPos: ci >= 0 && n > 0 ? '${ci + 1}/$n' : '',
      speaker: sp,
      tx: tx,
      rx: rx,
      level: tx ? app.audio.mic.current : app.audio.rx.current,
      fixedLevel: app.demo ? (tx ? -12 : (rx ? -9 : -80)) : null,
      last: last == null ? '' : '${last.callsign}${last.name.isEmpty ? '' : ' ${last.name}'}',
      lastAgo: last == null ? '' : _ago(last.start),
      today: '${t.count}× · ${_mmss(t.airtime)} · TX ${_mmss(t.txTime)}',
      // 1.49.0: Hinweis auf ein Update bzw. fehlende Berechtigungen (nur in Ruhe, Details im Menü)
      notice: !idle
          ? ''
          : (app.updateAvailable || (app.demo && app.demoUpdate)
                ? 'Update ${app.updateAvailable ? app.latest!.version : (app.updateProgress?.version ?? '')} · Menü›System'
                : (app.permBanner.isNotEmpty ? '! ${app.permBanner.first.label} · Menü' : '')),
    );
  }

  Widget _funk(N8Look l, double k, bool tx) => MiniFunkBody(_funkData(tx), layout: app.settings.miniLayout, k: k);

  /// Info-Seite: eigene Station, Server, Kanal, Tageswerte, Akku, Version.
  List<_Row> _infoRows() {
    final t = app.today;
    return [
      // 1.47.1: wartende PIN für „Gerät programmieren“ über WLAN
      if (app.cps.pinShown.isNotEmpty) _Row('PIN', app.cps.pinShown, mono: true, active: true),
      _Row('Station', app.settings.account.callsign.isEmpty ? '–' : app.settings.account.callsign, dimLeft: true),
      _Row('Server', app.frn.connectedHost.isNotEmpty ? app.frn.connectedHost : app.settings.server.label, dimLeft: true),
      _Row('Kanal', _chIndex >= 0 ? 'CH${_ch(_chIndex)} ${app.currentRoom}' : app.currentRoom, dimLeft: true),
      _Row('Heute', '${t.count}× · ${_mmss(t.airtime)}', dimLeft: true),
      _Row('Eigene TX', _mmss(t.txTime), dimLeft: true),
      if (wifi.supported)
        _Row('WLAN', wifi.connected ? '${wifi.ssid} ${wifi.ip}' : (wifi.enabled ? 'nicht verbunden' : 'aus'), dimLeft: true),
      if (app.battery >= 0) _Row('Akku', '${app.battery} %${app.charging ? ' lädt' : ''}', dimLeft: true),
      _Row('Betrieb', app.qCode, dimLeft: true),
      _Row('Version', 'v${app.version}', dimLeft: true),
    ];
  }

  Widget _info(N8Look l, double k) => _rowsView(l, k, 'Info', _infoRows());

  Widget _editor(N8Look l, double k) {
    final f = _fields.firstWhere((e) => e.$1 == edit);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          f.$2.toUpperCase(),
          style: TextStyle(fontSize: 8 * k, fontWeight: FontWeight.w700, letterSpacing: .6, color: l.textDim),
        ),
        SizedBox(height: 3 * k),
        TextField(
          controller: _text,
          autofocus: true,
          obscureText: f.$1 == 'password',
          keyboardType: f.$1 == 'email' ? TextInputType.emailAddress : TextInputType.text,
          textCapitalization: f.$1 == 'callsign' ? TextCapitalization.characters : TextCapitalization.none,
          inputFormatters: f.$1 == 'callsign' ? const [CallsignFormatter()] : null,
          style: TextStyle(fontFamily: n8Mono, fontSize: 11 * k, color: l.text),
          decoration: InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 4 * k, vertical: 4 * k),
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (_) => setState(() => _endEdit(save: true)),
        ),
        SizedBox(height: 3 * k),
        Text(
          'OK speichern · Zurück abbrechen',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 8 * k, color: l.textDim),
        ),
      ],
    );
  }

  Widget _list(N8Look l, double k, String title) {
    final rows = <_Row>[];
    final items = menu == 'main' ? _menuItems() : const <_Item>[];
    if (menu == 'main') {
      for (final it in items) {
        rows.add(_Row(it.label, '', color: it.color, icon: it.icon));
      }
    } else if (menu == 'apps') {
      for (final a in apps) {
        rows.add(_Row(a.$1, '', icon: a.$2 == 'settings' ? Icons.settings_outlined : Icons.apps));
      }
    } else if (menu == 'wlan') {
      rows.addAll(_wifiRows(l));
    } else if (menu == 'perm') {
      rows.addAll(_permRows(l));
    } else if (menu == 'system') {
      rows.addAll(_systemRows(l));
    } else if (menu == 'aprs') {
      rows.addAll(_aprsRows(l));
    } else if (menu == 'display') {
      rows.addAll(_displayRows(l));
    } else if (menu == 'btptt') {
      rows.addAll(_btRows(l));
    } else if (menu == 'konto') {
      for (final f in _fields) {
        final v = _get(f.$1);
        final need = v.isEmpty && f.$1 != 'city' && f.$1 != 'country';
        rows.add(
          _Row(
            f.$2,
            f.$1 == 'password' ? (v.isEmpty ? '–' : '••••') : (v.isEmpty ? '–' : v),
            color: need ? N8Colors.amber : null,
            dimLeft: true,
          ),
        );
      }
      rows.add(
        _Row(
          app.settings.account.complete ? 'Fertig › Verbinden' : 'Fertig',
          '',
          color: app.settings.account.complete ? _green : null,
          icon: Icons.check,
        ),
      );
    } else if (page == 1) {
      for (final r in _heard()) {
        rows.add(
          _Row(r.callsign, '${_mmss(r.duration)} ${_hhmm(r.start)}', mark: r.tx ? '▲' : '▼', markColor: r.tx ? _tx : _rx, mono: true),
        );
      }
    } else if (page == 2) {
      final cur = _chIndex;
      for (final (i, c) in _chs.indexed) {
        final n = c.server == app.settings.serverIndex ? app.roomInfo[c.room]?.clients : null;
        rows.add(_Row(c.label, n == null ? '' : '$n', mark: _ch(i), markColor: i == cur ? _green : l.textDim, active: i == cur));
      }
    } else if (page == 3) {
      for (final s in app.stations) {
        final talking = app.talker?.station?.id == s.id;
        rows.add(
          _Row(
            s.callsign,
            s.city,
            mark: talking ? '◉' : (s.muted ? '×' : '·'),
            markColor: talking ? _rx : (s.muted ? N8Colors.red : l.textFaint),
            active: talking,
            mono: true,
          ),
        );
      }
    }
    final empty = switch (menu ?? '') {
      '' when page == 1 => 'Noch kein Durchgang',
      '' when page == 3 => 'Niemand im Kanal',
      _ => 'Keine Einträge',
    };
    return _rowsView(l, k, title, rows, empty: empty);
  }

  /// Liste mit Titelzeile, Auswahlbalken und Bildlaufanzeige – zeigt so viele Zeilen, wie in die Höhe passen.
  Widget _rowsView(N8Look l, double k, String title, List<_Row> rows, {bool selectable = true, String empty = 'Keine Einträge'}) {
    final rowH = 13.5 * k;
    return LayoutBuilder(
      builder: (_, c) {
        final capH = 11.0 * k;
        final visible = math.max(1, ((c.maxHeight - capH) / rowH).floor());
        if (selectable) {
          if (sel >= rows.length) sel = math.max(0, rows.length - 1);
          if (sel < top) top = sel;
          if (sel >= top + visible) top = sel - visible + 1;
          top = top.clamp(0, math.max(0, rows.length - visible));
        } else {
          top = 0;
        }
        final more = rows.length > visible;
        final cap = TextStyle(fontSize: 7.5 * k, fontWeight: FontWeight.w800, letterSpacing: .8 * k, color: l.textDim);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: capH,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(title.toUpperCase(), maxLines: 1, overflow: TextOverflow.clip, style: cap),
                        ),
                        if (more && selectable)
                          Text('${sel + 1}/${rows.length}', style: cap.copyWith(fontFamily: n8Mono, letterSpacing: 0)),
                      ],
                    ),
                  ),
                  if (rows.isEmpty)
                    SizedBox(
                      height: rowH,
                      child: Text(
                        empty,
                        style: TextStyle(fontSize: 9 * k, color: l.textDim),
                      ),
                    ),
                  for (var i = top; i < math.min(rows.length, top + visible); i++) _rowView(l, k, rows[i], i, rowH, selectable && i == sel),
                ],
              ),
            ),
            if (more)
              // Bildlaufanzeige rechts
              Container(
                width: 2 * k,
                margin: EdgeInsets.only(left: 2 * k, top: capH),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .08), borderRadius: BorderRadius.circular(1 * k)),
                child: LayoutBuilder(
                  builder: (_, b) {
                    final h = b.maxHeight * visible / rows.length;
                    final y = (b.maxHeight - h) * (top / math.max(1, rows.length - visible));
                    return Stack(
                      children: [
                        Positioned(
                          top: y,
                          left: 0,
                          right: 0,
                          height: h,
                          child: Container(
                            decoration: BoxDecoration(color: l.accent, borderRadius: BorderRadius.circular(1 * k)),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _rowView(N8Look l, double k, _Row r, int i, double rowH, bool selected) {
    final left = TextStyle(
      fontFamily: r.mono ? n8Mono : null,
      fontSize: 9.5 * k,
      fontWeight: r.dimLeft ? (selected ? FontWeight.w700 : FontWeight.w500) : (selected || r.active ? FontWeight.w800 : FontWeight.w500),
      color: r.color ?? (r.dimLeft ? l.textDim : l.text),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() {
        sel = i;
        if (menu != null || page == 2) _ok();
      }),
      child: Container(
        height: rowH,
        padding: EdgeInsets.only(left: 2 * k, right: 3 * k),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(2.5 * k),
          color: selected ? l.accent.withValues(alpha: .30) : (i.isOdd ? Colors.white.withValues(alpha: .025) : null),
          border: selected
              ? Border(
                  left: BorderSide(color: l.accent, width: 2 * k),
                )
              : null,
        ),
        child: Row(
          children: [
            if (r.icon != null) ...[Icon(r.icon, size: 10 * k, color: r.color ?? l.textDim), SizedBox(width: 3 * k)],
            if (r.mark.isNotEmpty) ...[
              SizedBox(
                width: (r.mark.length > 1 ? 12 : 8) * k,
                child: Text(
                  r.mark,
                  style: TextStyle(fontFamily: n8Mono, fontSize: 8.5 * k, fontWeight: FontWeight.w800, color: r.markColor ?? l.textDim),
                ),
              ),
              SizedBox(width: 2 * k),
            ],
            if (r.dimLeft)
              SizedBox(
                width: 60 * k,
                child: Text(r.left, maxLines: 1, overflow: TextOverflow.ellipsis, style: left),
              )
            else
              Expanded(
                child: Text(r.left, maxLines: 1, overflow: TextOverflow.ellipsis, style: left),
              ),
            if (r.dimLeft)
              Expanded(
                child: Text(
                  r.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(fontFamily: n8Mono, fontSize: 8.5 * k, color: r.color ?? l.text, fontWeight: FontWeight.w600),
                ),
              )
            else if (r.right.isNotEmpty && r.right.length <= 5)
              Text(
                r.right,
                style: TextStyle(fontFamily: n8Mono, fontSize: 8.5 * k, color: l.textDim),
              )
            else if (r.right.isNotEmpty)
              Flexible(
                child: Padding(
                  padding: EdgeInsets.only(left: 3 * k),
                  child: Text(
                    r.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(fontFamily: n8Mono, fontSize: 8.5 * k, color: l.textDim),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Zeile einer Liste der Mini-Ansicht.
class _Row {
  final String left, right, mark;
  final Color? color, markColor;
  final IconData? icon;
  final bool active, mono, dimLeft;
  const _Row(
    this.left,
    this.right, {
    this.mark = '',
    this.color,
    this.markColor,
    this.icon,
    this.active = false,
    this.mono = false,
    this.dimLeft = false,
  });
}
