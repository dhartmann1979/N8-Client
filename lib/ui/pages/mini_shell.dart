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
import '../../core/codeplug.dart' show Channel;
import '../../core/stats.dart';
import '../../core/wifi.dart';
import '../../frn/frn_client.dart';
import '../../theme/n8_theme.dart';
import '../widgets/n8_widgets.dart';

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
      if (_ticks++ % 60 == 0) unawaited(app.readBattery());
      if (_ticks % 10 == 1 && (menu == 'wlan' || page == 4)) unawaited(_wifiRefresh());
      // Vorwahl verfällt nach 6 s ohne Bestätigung (wie am Funkgerät)
      setState(() {});
    });
    app.onNavKey = _nav;
    app.onHomeKey = _home;
    unawaited(app.setMiniKeys(true));
    unawaited(_wifiRefresh());
    // Vorführung/Screenshots: N8_MINI_MENU=main|apps, N8_MINI_PAGE=0–3
    if (app.demo) {
      final m = Platform.environment['N8_MINI_MENU'] ?? '';
      if (m == 'main') menu = 'main';
      if (m == 'apps') unawaited(_openApps());
      if (m == 'konto') _openKonto();
      if (m == 'edit') _startEdit('callsign');
      if (m == 'wlan') {
        menu = 'wlan';
        wifi = const WifiState(enabled: true, ssid: 'Shack', ip: '192.168.178.57', freq: 2437, rssi: -58, level: 3, saved: ['Shack', 'Auto-Hotspot']);
        wifiNets = const [
          WifiNet(ssid: 'Shack', freq: 2437, level: 3, saved: true),
          WifiNet(ssid: 'Auto-Hotspot', freq: 2462, level: 2, saved: true),
          WifiNet(ssid: 'Gast', freq: 2412, level: 2, security: 'open'),
          WifiNet(ssid: 'FRITZ!Box 5G', freq: 5180, level: 3),
        ];
      }
      page = int.tryParse(Platform.environment['N8_MINI_PAGE'] ?? '') ?? page;
      final ch = int.tryParse(Platform.environment['N8_MINI_CH'] ?? '');
      if (ch != null) {
        app.keys.preselect = ch;
      }
      sel = int.tryParse(Platform.environment['N8_MINI_SEL'] ?? '') ?? (page == 2 ? math.max(0, _chIndex) : 0);
    }
  }

  void _nav(String k, int repeat) => key(k, repeat: repeat);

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
    // nur abmelden, wenn keine neuere Mini-Ansicht übernommen hat
    if (app.onNavKey == _nav) {
      app.onNavKey = null;
      app.onHomeKey = null;
      unawaited(app.setMiniKeys(false));
    }
    _focus.dispose();
    _text.dispose();
    super.dispose();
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
      _Item('Lautstärke ${(app.settings.rxVolume * 100).round()} %', Icons.volume_up_outlined, () => _volume(app.settings.rxVolume >= 1.95 ? -app.settings.rxVolume : .1)),
      if (app.homeDefault || app.demo) _Item('Apps', Icons.apps, _openApps),
      _Item(
        app.homeDefault ? 'Startbildschirm: aktiv' : 'Als Startbildschirm',
        Icons.home_outlined,
        () => app.homeOffered || app.homeDefault ? app.openHomeSettings() : app.setHomeApp(true),
      ),
      if (app.homeOffered && !app.homeDefault) _Item('Startbildschirm aus', Icons.home_work_outlined, () => app.setHomeApp(false)),
      if (app.settings.account.complete || app.demo) _Item('FRN-Konto', Icons.person_outline, _openKonto),
      if (app.wifi.available || app.demo) _Item('WLAN', Icons.wifi, openWifi),
      _Item('Volle Ansicht', Icons.open_in_full, () => widget.onFullView('settings')),
      _Item('Schließen', Icons.close, () => setState(() => menu = null)),
    ];
  }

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
        a.callsign = v.trim().toUpperCase();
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

  Future<void> _wifiScan() async {
    if ((app.demo && app.wifi.call == null) || wifiScanning) return;
    setState(() => wifiScanning = true);
    final nets = await app.wifi.scan();
    if (!mounted) return;
    setState(() {
      wifiScanning = false;
      // 2,4-GHz-taugliche zuerst, gespeicherte vor fremden
      wifiNets = [...nets]..sort((a, b) {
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
    unawaited(f.then((r) {
      if (!mounted) return;
      setState(() {
        wifi = r.state;
        _say(r.connected ? 'Verbunden: ${n.ssid}' : (r.error ?? 'Keine Verbindung'));
      });
    }));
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
            if (k == 'left') menu = menu == 'apps' || menu == 'konto' || menu == 'wlan' ? 'main' : null;
          } else {
            _goto((page + (k == 'left' ? -1 : 1) + miniPages.length) % miniPages.length);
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
          } else if (menu == 'apps' || menu == 'konto' || menu == 'wlan') {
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
          if (repeat == 0 && menu == null) _goto(int.parse(k.substring(1)) - 1);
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
            it.label.startsWith('Betriebsart') ||
            it.label.startsWith('Lautstärke');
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
    final l = N8Scope.of(context);
    final size = MediaQuery.sizeOf(context);
    // Maßstab: 160×128 = 1, größere Mini-Displays (z. B. 213×171 bei niedriger Pixeldichte) wachsen mit
    final k = math.min(size.width / 160, size.height / 128).clamp(1.0, 1.7);
    final tx = app.pttActive;
    final bg = l.light ? const Color(0xFFEFF2F8) : const Color(0xFF0A0F1E);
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
          backgroundColor: bg,
          body: DefaultTextStyle(
            style: TextStyle(color: l.text, fontSize: 10 * k, height: 1.15),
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

  /// Statusleiste wie am Funkgerät: Empfang (Verbindung), Kanalnummer, Betriebsart, Akku, Uhr.
  Widget _header(N8Look l, double k, bool tx) {
    final frn = app.frn;
    final online = frn.online || app.demo;
    final busy = frn.state == FrnState.connecting || frn.state == FrnState.loggingIn;
    final sig = online ? _green : (busy ? N8Colors.amber : (frn.state == FrnState.error ? N8Colors.red : N8Colors.grey));
    final bars = online ? 4 : (busy ? 2 : 0);
    final now = DateTime.now();
    final mono = TextStyle(fontFamily: n8Mono, fontSize: 9 * k, fontWeight: FontWeight.w700, color: l.text);
    final rxOn = app.talker != null && !tx;
    return Container(
      height: 14 * k,
      padding: EdgeInsets.symmetric(horizontal: 3 * k),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: tx
              ? [_tx.withValues(alpha: .55), _tx.withValues(alpha: .25)]
              : rxOn
              ? [_rx.withValues(alpha: .35), _rx.withValues(alpha: .12)]
              : [Colors.white.withValues(alpha: .10), Colors.white.withValues(alpha: .04)],
        ),
        border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: .08))),
      ),
      child: Row(
        children: [
          // Empfangsbalken = Zustand der FRN-Verbindung
          SizedBox(
            width: 12 * k,
            height: 8 * k,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 4; i++)
                  Container(
                    width: 2 * k,
                    height: (2.5 + i * 1.8) * k,
                    margin: EdgeInsets.only(right: .8 * k),
                    color: i < bars ? sig : Colors.white.withValues(alpha: .18),
                  ),
              ],
            ),
          ),
          SizedBox(width: 3 * k),
          if (tx || rxOn)
            _chip(tx ? 'TX' : 'RX', tx ? _tx : _rx, k)
          else
            Text(online && _chIndex >= 0 ? 'CH${_ch(_chIndex)}' : (busy ? '···' : 'OFF'), style: mono.copyWith(color: online ? l.text : l.textDim)),
          const Spacer(),
          if (app.keys.locked) ...[Icon(Icons.lock, size: 9 * k, color: N8Colors.amber), SizedBox(width: 3 * k)],
          if (app.settings.status != 0) ...[_chip(app.qCode, app.qrt ? N8Colors.red : N8Colors.amber, k), SizedBox(width: 3 * k)],
          if (app.battery >= 0) ...[_battery(k), SizedBox(width: 3 * k)],
          Text(_hhmm(now), style: mono),
        ],
      ),
    );
  }

  Widget _chip(String t, Color c, double k) => Container(
    padding: EdgeInsets.symmetric(horizontal: 3 * k),
    height: 9.5 * k,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2 * k)),
    child: Text(
      t,
      style: TextStyle(fontFamily: n8Mono, fontSize: 7.5 * k, fontWeight: FontWeight.w900, color: const Color(0xFF0A0F1E), height: 1),
    ),
  );

  Widget _battery(double k) {
    final p = app.battery.clamp(0, 100);
    final c = app.charging ? _green : (p <= 15 ? N8Colors.red : (p <= 30 ? N8Colors.amber : Colors.white));
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 13 * k,
          height: 7 * k,
          padding: EdgeInsets.all(1 * k),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.white.withValues(alpha: .7), width: .8 * k),
            borderRadius: BorderRadius.circular(1.5 * k),
          ),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(widthFactor: math.max(.08, p / 100), child: Container(color: c)),
        ),
        Container(width: 1.2 * k, height: 3 * k, color: Colors.white.withValues(alpha: .7)),
      ],
    );
  }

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
      (left, mid, right) = ('Menü', '${miniPages[page]} ${page + 1}/${miniPages.length}', page == 0 ? (app.homeDefault ? '' : 'Zurück') : 'Funk');
    }
    if (showToast) mid = toast;
    final soft = TextStyle(fontSize: 8.5 * k, fontWeight: FontWeight.w800, color: l.text);
    return Container(
      height: 13 * k,
      padding: EdgeInsets.symmetric(horizontal: 3 * k),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .35),
        border: Border(top: BorderSide(color: Colors.white.withValues(alpha: .08))),
      ),
      child: Row(
        children: [
          SizedBox(width: 36 * k, child: Text(left, maxLines: 1, style: soft)),
          Expanded(
            child: Text(
              mid,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 8 * k,
                fontWeight: showToast || chPreview != null ? FontWeight.w800 : FontWeight.w500,
                color: showToast || (chPreview != null && menu == null) ? N8Colors.amber : l.textDim,
              ),
            ),
          ),
          SizedBox(width: 36 * k, child: Text(right, maxLines: 1, textAlign: TextAlign.right, style: soft)),
        ],
      ),
    );
  }

  Widget _page(N8Look l, double k, bool tx) => switch (page) {
    1 => _list(l, k, 'Zuletzt gehört'),
    2 => _list(l, k, 'Kanäle · ${_chs.length}'),
    3 => _list(l, k, 'Im Kanal · ${app.stations.length}'),
    4 => _info(l, k),
    _ => _funk(l, k, tx),
  };

  Widget _meter(bool tx, double k) => app.demo
      ? LevelMeter(onLcd: false, fixed: tx ? -12 : -16, height: 5 * k, segments: 16)
      : LevelMeter(onLcd: false, read: tx ? app.audio.mic.current : app.audio.rx.current, height: 5 * k, segments: 16);

  /// Funk-Seite: oben Kanal und Zustand, Mitte groß die Hauptsache (Sprecher / SENDET / Kanalname), unten Detailzeile.
  Widget _funk(N8Look l, double k, bool tx) {
    final frn = app.frn;
    final online = frn.online || app.demo;
    final cap = TextStyle(fontSize: 7.5 * k, fontWeight: FontWeight.w800, letterSpacing: .8 * k, color: l.textDim);
    final big = TextStyle(fontFamily: n8Mono, fontSize: 19 * k, fontWeight: FontWeight.w800, height: 1.0, letterSpacing: -.3 * k);
    final sub = TextStyle(fontSize: 9 * k, color: l.text, height: 1.1);
    final dim = TextStyle(fontSize: 8.5 * k, color: l.textDim, height: 1.1);
    final monoDim = TextStyle(fontFamily: n8Mono, fontSize: 8.5 * k, color: l.textDim, fontWeight: FontWeight.w600);

    String capLeft, capRight = '';
    Color accent;
    final List<Widget> body;
    Widget? bottom;

    if (chPreview != null && chPreview! < _chs.length) {
      // Kanal-Vorwahl (▲▼, Drehknopf): wie am Funkgerät – OK übernimmt
      final c = _chs[chPreview!];
      final r = c.label;
      final n = c.server == app.settings.serverIndex ? app.roomInfo[c.room]?.clients : null;
      accent = N8Colors.amber;
      capLeft = 'KANAL ${_ch(chPreview!)}';
      capRight = '▲▼';
      body = [
        Text(r, maxLines: 1, overflow: TextOverflow.ellipsis, style: big.copyWith(fontFamily: null, fontSize: 16 * k, color: N8Colors.amber)),
        SizedBox(height: 2 * k),
        Text(
          '${n == null ? '' : '$n ${n == 1 ? 'Station' : 'Stationen'} · '}${app.settings.encoder.confirm == 'delay' ? 'gleich' : 'OK: wechseln'}',
          style: dim,
        ),
      ];
      bottom = Text('jetzt CH${_ch(math.max(0, _chIndex))} ${app.currentRoom}', maxLines: 1, overflow: TextOverflow.ellipsis, style: dim);
    } else if (tx) {
      final dur = app.txStart == null ? Duration.zero : DateTime.now().difference(app.txStart!);
      final limit = app.settings.txTimeoutSec;
      accent = _tx;
      capLeft = 'SENDEN';
      capRight = _mmss(dur);
      body = [
        Text('SENDET', style: big.copyWith(color: _tx, letterSpacing: 2 * k)),
        SizedBox(height: 2 * k),
        Text(
          '${app.settings.account.callsign}${limit > 0 ? ' · noch ${_mmss(Duration(seconds: math.max(0, limit - dur.inSeconds)))}' : ''}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: sub,
        ),
      ];
      bottom = _meter(true, k);
    } else if (!app.settings.account.complete && !app.demo) {
      accent = N8Colors.amber;
      capLeft = 'EINRICHTEN';
      body = [
        Text('Kein Konto', style: big.copyWith(fontFamily: null, fontSize: 15 * k)),
        SizedBox(height: 2 * k),
        Text('OK: FRN-Konto eintragen', style: dim),
      ];
    } else if (!online) {
      final busy = frn.state == FrnState.connecting || frn.state == FrnState.loggingIn;
      accent = frn.state == FrnState.error ? N8Colors.red : (busy ? N8Colors.amber : N8Colors.grey);
      capLeft = 'FRN';
      body = [
        Text(
          busy ? (frn.state == FrnState.loggingIn ? 'Anmeldung' : 'Verbinde …') : (frn.state == FrnState.error ? 'Abgelehnt' : 'Getrennt'),
          style: big.copyWith(fontFamily: null, fontSize: 15 * k, color: accent == N8Colors.grey ? l.text : accent),
        ),
        SizedBox(height: 2 * k),
        Text(busy ? app.settings.server.label : 'Menü › Verbinden', maxLines: 1, overflow: TextOverflow.ellipsis, style: dim),
      ];
    } else if (app.talker != null) {
      final t = app.talker!;
      final st = t.station;
      accent = _rx;
      capLeft = 'EMPFANG';
      capRight = _mmss(DateTime.now().difference(t.start));
      body = [
        Text(t.callsign, maxLines: 1, overflow: TextOverflow.ellipsis, style: big.copyWith(color: _rx)),
        SizedBox(height: 2 * k),
        Text(t.name.isEmpty ? '–' : t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: sub.copyWith(fontWeight: FontWeight.w700)),
        if ((st?.city ?? '').isNotEmpty) Text(st!.city, maxLines: 1, overflow: TextOverflow.ellipsis, style: dim),
      ];
      bottom = _meter(false, k);
    } else {
      final last = _heard().where((r) => !r.tx).firstOrNull;
      accent = app.pttLocked ? N8Colors.amber : _green;
      capLeft = 'KANAL ${_ch(math.max(0, _chIndex))}';
      capRight = '${app.stations.length} ●';
      body = [
        Text(app.currentRoom, maxLines: 1, overflow: TextOverflow.ellipsis, style: big.copyWith(fontFamily: null, fontSize: 16 * k)),
        SizedBox(height: 2 * k),
        Text(
          app.pttLocked ? '${app.qCode} · PTT gesperrt' : 'Bereit · PTT drücken',
          style: dim.copyWith(color: accent, fontWeight: FontWeight.w700),
        ),
      ];
      if (last != null) {
        bottom = Row(
          children: [
            Text('▼ ', style: monoDim.copyWith(color: _rx)),
            Expanded(
              child: Text(last.callsign, maxLines: 1, overflow: TextOverflow.ellipsis, style: monoDim.copyWith(color: l.text)),
            ),
            Text(_ago(last.start), style: monoDim),
          ],
        );
      }
    }

    return Container(
      padding: EdgeInsets.fromLTRB(5 * k, 3 * k, 5 * k, 4 * k),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5 * k),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [accent.withValues(alpha: .16), accent.withValues(alpha: .04)],
        ),
        border: Border.all(color: accent.withValues(alpha: .55), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(width: 3 * k, height: 7 * k, color: accent),
              SizedBox(width: 3 * k),
              Expanded(child: Text(capLeft, maxLines: 1, style: cap)),
              Text(capRight, style: cap.copyWith(fontFamily: n8Mono, letterSpacing: 0)),
            ],
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (_, c) => FittedBox(
                // falls die Schrift größer eingestellt ist: verkleinern statt überlaufen
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: c.maxWidth,
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: body),
                ),
              ),
            ),
          ),
          ?bottom,
        ],
      ),
    );
  }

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
      if (wifi.supported) _Row('WLAN', wifi.connected ? '${wifi.ssid} ${wifi.ip}' : (wifi.enabled ? 'nicht verbunden' : 'aus'), dimLeft: true),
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
    } else if (menu == 'konto') {
      for (final f in _fields) {
        final v = _get(f.$1);
        final need = v.isEmpty && f.$1 != 'city' && f.$1 != 'country';
        rows.add(_Row(f.$2, f.$1 == 'password' ? (v.isEmpty ? '–' : '••••') : (v.isEmpty ? '–' : v), color: need ? N8Colors.amber : null, dimLeft: true));
      }
      rows.add(_Row(app.settings.account.complete ? 'Fertig › Verbinden' : 'Fertig', '', color: app.settings.account.complete ? _green : null, icon: Icons.check));
    } else if (page == 1) {
      for (final r in _heard()) {
        rows.add(_Row(r.callsign, '${_mmss(r.duration)} ${_hhmm(r.start)}', mark: r.tx ? '▲' : '▼', markColor: r.tx ? _tx : _rx, mono: true));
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
                        Expanded(child: Text(title.toUpperCase(), maxLines: 1, overflow: TextOverflow.clip, style: cap)),
                        if (more && selectable) Text('${sel + 1}/${rows.length}', style: cap.copyWith(fontFamily: n8Mono, letterSpacing: 0)),
                      ],
                    ),
                  ),
                  if (rows.isEmpty) SizedBox(height: rowH, child: Text(empty, style: TextStyle(fontSize: 9 * k, color: l.textDim))),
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
                          child: Container(decoration: BoxDecoration(color: l.accent, borderRadius: BorderRadius.circular(1 * k))),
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
          border: selected ? Border(left: BorderSide(color: l.accent, width: 2 * k)) : null,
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
              SizedBox(width: 60 * k, child: Text(r.left, maxLines: 1, overflow: TextOverflow.ellipsis, style: left))
            else
              Expanded(child: Text(r.left, maxLines: 1, overflow: TextOverflow.ellipsis, style: left)),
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
              Text(r.right, style: TextStyle(fontFamily: n8Mono, fontSize: 8.5 * k, color: l.textDim))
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
  const _Row(this.left, this.right, {this.mark = '', this.color, this.markColor, this.icon, this.active = false, this.mono = false, this.dimLeft = false});
}
