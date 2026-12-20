// N8 CPS (1.40.0): „Gerät programmieren“ im Desktop-Client – wie die Programmier-Software eines Funkgeräts.
// Codeplug vom Gerät lesen, bearbeiten, aufs Gerät schreiben; als Profil (.n8cp) speichern; FRN-Daten aus diesem
// Client übernehmen. Verbindung per USB (ADB) oder WLAN, jede Sitzung wird am Gerät bestätigt.
//
// 1.68.0: Geräte im Netz finden (cps_discovery.dart) und schmale Ansicht fürs Smartphone (Android/iOS, nur WLAN):
// erst die Übersicht der Seiten, dann die Seite – wie die Einstellungen am Handy.
//
// Vorführung/Screenshots (N8_DEMO=1): N8_CPS_PHONE=1 (wie am Handy: ohne USB), N8_CPS_LIST=1 (Handy: Übersicht), N8_CPS_PAGE=<Seite> (led: N8_CPS_LEDSCAN=1 zeigt eine Beispiel-Suche), N8_CPS_DIALOG=connect|write|learn|profiles|takeover, N8_CPS_KEY=<Index>.

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_controller.dart';
import '../../core/codeplug.dart';
import '../../core/cps_client.dart';
import '../../core/poc_device.dart';
import '../../core/cps_discovery.dart';
import '../../core/embo/embo_usb.dart';
import '../../core/device_led.dart';
import '../../core/settings.dart';
import '../../core/settings_schema.dart';
import '../../core/wifi.dart';
import '../../frn/dashboard.dart';
import '../../theme/n8_theme.dart';
import '../widgets/led_editor.dart';
import 'cps_device_tools.dart';
import '../widgets/n8_widgets.dart';
import 'cps_all_settings.dart';

class CpsPage extends StatefulWidget {
  final AppController app;
  const CpsPage(this.app, {super.key});
  @override
  State<CpsPage> createState() => _CpsPageState();
}

class _CpsPageState extends State<CpsPage> {
  AppController get app => widget.app;
  final env = Platform.environment;

  late Codeplug cp = _fresh();
  Codeplug? onDevice; // zuletzt vom Gerät gelesen (für die Unterschiede)
  CpsLink? link;
  String adbPath = '';
  String profileName = '';
  bool storePassword = false;
  bool busy = false;
  String status = '';
  bool dirty = false;
  late String page = env['N8_CPS_PAGE'] ?? 'device';
  late int selKey = int.tryParse(env['N8_CPS_KEY'] ?? '') ?? 0;
  final open = {'dev', 'frn', 'hw', 'tools', 'sys', 'all'};
  late final tools = DeviceTools(app);

  // 1.43.0: WLAN einrichten – direkt am Gerät, nicht Teil des Codeplugs
  WifiState? wState;
  List<WifiNet>? wNets;
  String wSsid = '', wPass = '', wSec = 'wpa', wMsg = '';
  bool wHidden = false, wBusy = false, wMsgBad = false;

  /// Schmale Ansicht (Handy) – Tabellen werden zu Karten, Felder untereinander.
  bool narrow = false;

  /// USB/ADB gibt es nur am Rechner – am Handy (Android/iOS) wird nur über WLAN programmiert.
  late final bool desk = (Platform.isLinux || Platform.isWindows || Platform.isMacOS) && env['N8_CPS_PHONE'] != '1';

  /// Schmale Ansicht (Handy): Übersicht der Seiten statt Baum daneben.
  late bool listOpen = env['N8_CPS_LIST'] == '1' || (env['N8_CPS_PAGE'] == null && !app.demo);

  List<TreeGroup> get _groups => desk ? groups : [for (final g in groups) if (g.key != 'tools') g];

  static const groups = [
    TreeGroup('dev', 'Gerät', Icons.developer_board, [
      TreeLeaf('device', 'Gerät & Verbindung', Icons.developer_board),
      TreeLeaf('wifi', 'WLAN', Icons.wifi),
    ]),
    TreeGroup('frn', 'FRN', Icons.cell_tower, [
      TreeLeaf('account', 'FRN-Konto', Icons.badge_outlined),
      TreeLeaf('servers', 'Server', Icons.dns_outlined),
      TreeLeaf('channels', 'Kanäle (Räume)', Icons.format_list_numbered),
    ]),
    TreeGroup('hw', 'Bedienung', Icons.keyboard_alt_outlined, [
      TreeLeaf('keys', 'Tasten', Icons.smart_button_outlined),
      TreeLeaf('encoder', 'Drehknopf & Kanalwechsel', Icons.settings_input_component_outlined),
      TreeLeaf('led', 'Status-LED', Icons.emoji_objects_outlined),
    ]),
    // 1.46.0: direkt per ADB – auch ohne Programmier-Sitzung
    TreeGroup('tools', 'Gerät & Wartung', Icons.build_circle_outlined, [
      TreeLeaf('setup', 'Gerät einrichten', Icons.swap_horiz),
      TreeLeaf('remote', 'Fernwartung', Icons.cast_connected),
    ]),
    TreeGroup('sys', 'Einstellungen', Icons.tune, [
      TreeLeaf('display', 'Anzeige', Icons.crop_landscape),
      TreeLeaf('mini', 'Mini-Ansicht', Icons.view_quilt_outlined),
      TreeLeaf('system', 'System', Icons.settings_outlined),
    ]),
    // 1.47.0: alles, was der Client kennt – für PoC-Geräte ohne Touch
    TreeGroup('all', 'Alle Einstellungen', Icons.settings_suggest_outlined, [
      TreeLeaf('s_server', 'Verbindung', Icons.cell_tower),
      TreeLeaf('s_aprs', 'APRS & Position', Icons.satellite_alt_outlined),
      TreeLeaf('s_audio', 'Audio', Icons.graphic_eq),
      TreeLeaf('s_ptt', 'PTT & Senden', Icons.mic_none),
      TreeLeaf('s_mode', 'Betriebsart', Icons.settings_input_antenna),
      TreeLeaf('s_look', 'Darstellung', Icons.palette_outlined),
      TreeLeaf('s_system', 'System', Icons.settings_outlined),
    ]),
  ];

  @override
  void initState() {
    super.initState();
    if (app.demo) {
      if (page.startsWith('s_')) open.removeWhere((g) => g != 'all'); // Vorführung: Gruppe sichtbar
      cp = demoCodeplug();
      onDevice = Codeplug.decode(cp.encode());
      onDevice!.settings['encoder'] = EncoderCfg(enabled: true, cw: 131, ccw: 132, confirm: 'instant').toJson();
      // Vorführung „Alle Einstellungen“: ein paar Werte weichen vom Gerät ab
      onDevice!.settings
        ..['uiScale'] = 1.0
        ..['preset'] = 'n8'
        ..['rogerBeep'] = false
        ..['txGainDb'] = 0.0;
      cp.settings
        ..['uiScale'] = 1.1
        ..['preset'] = 'ocean'
        ..['rogerBeep'] = true
        ..['txGainDb'] = 6.0;
      link = CpsLink('http://127.0.0.1:0', usb: desk, label: 'ELINK YM-258')..info = cp.device;
      profileName = 'YM-258 Auto';
      dirty = true;
      wState = const WifiState(enabled: true, ssid: 'Shack', ip: '192.168.178.57', freq: 2437, rssi: -58, level: 3, linkMbps: 65, sdk: 27, saved: ['Shack', 'Auto-Hotspot']);
      wNets = const [
        WifiNet(ssid: 'Shack', freq: 2437, rssi: -58, level: 3, saved: true),
        WifiNet(ssid: 'Auto-Hotspot', freq: 2462, rssi: -67, level: 2, saved: true),
        WifiNet(ssid: 'FRITZ!Box 7590 5G', freq: 5180, rssi: -61, level: 3),
        WifiNet(ssid: 'Gast', freq: 2412, rssi: -74, level: 2, security: 'open'),
      ];
      if (page == 'led') {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          await _ledProbe();
          if (env['N8_CPS_LEDSCAN'] == '1') await _ledScan();
        });
      }
      final d = env['N8_CPS_DIALOG'];
      if (d != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          switch (d) {
            case 'connect':
              link = null;
              setState(() {});
              _connect();
            case 'write':
              _write();
            case 'learn':
              _learn(null);
            case 'profiles':
              _profiles();
            case 'takeover':
              _takeOver();
          }
        });
      }
    }
  }

  @override
  void dispose() {
    tools.dispose();
    unawaited(link?.close());
    super.dispose();
  }

  /// Leerer Codeplug mit den Standardwerten des N8-Clients (Konto leer).
  Codeplug _fresh() {
    final c = Codeplug.fromSettingsJson(AppSettings().toJson());
    c.account.updateAll((k, v) => k == 'country' ? 'Germany' : (k == 'band' ? 'PC Only' : (k == 'description' ? 'N8 Client' : '')));
    return c;
  }

  // ------------------------------------------------------------ Werte lesen/schreiben
  T g<T>(String k, T d) => cp.settings[k] is T ? cp.settings[k] as T : d;
  void s(String k, Object? v) => setState(() {
        cp.settings[k] = v;
        dirty = true;
      });
  void edit(VoidCallback f) => setState(() {
        f();
        dirty = true;
      });

  void _say(String t, {bool warn = false}) {
    if (!mounted) return;
    setState(() => status = t);
    app.notice(t, warn: warn);
  }

  String get _model => '${link?.info['model'] ?? cp.device['model'] ?? ''}';

  void _select(String k) {
    setState(() {
      page = k;
      listOpen = false;
    });
    if (k == 'wifi' && wNets == null && !wBusy) unawaited(_wifiLoad(scan: true));
    if (k == 'setup' || k == 'remote') _toolsOpen(k);
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return LayoutBuilder(builder: (context, c) {
      narrow = c.maxWidth < 760;
      return narrow ? _narrow(l) : _wide(l);
    });
  }

  // ------------------------------------------------------------ Handy (1.68.0)
  String get _pageLabel {
    for (final g in _groups) {
      for (final i in g.items) {
        if (i.key == page) return i.label;
      }
    }
    return 'Gerät & Verbindung';
  }

  IconData get _pageIcon {
    for (final g in _groups) {
      for (final i in g.items) {
        if (i.key == page) return i.icon;
      }
    }
    return Icons.developer_board;
  }

  Widget _narrow(N8Look l) {
    final on = link != null;
    Widget act(IconData i, String tip, VoidCallback? f, {bool primary = false}) => Tooltip(
          message: tip,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: f,
              child: Container(
                width: 42,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: primary && f != null ? l.accentGradient : null,
                  border: Border.all(color: l.glassBorder),
                ),
                child: Icon(i, size: 20, color: f == null ? l.textFaint : (primary ? Colors.white : l.text)),
              ),
            ),
          ),
        );
    final more = PopupMenuButton<String>(
      tooltip: 'Mehr',
      position: PopupMenuPosition.under,
      color: l.light ? Colors.white : const Color(0xFF1A2030),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: l.glassBorder)),
      enabled: !busy,
      onSelected: (v) => switch (v) {
        'new' => _new(),
        'profiles' => _profiles(),
        'save' => _saveProfile(),
        'take' => _takeOver(),
        'learn' => _learn(null),
        _ => null,
      },
      itemBuilder: (_) => [
        for (final (k, t, i, en) in [
          ('new', 'Neu', Icons.note_add_outlined, true),
          ('profiles', 'Profile', Icons.folder_open_outlined, true),
          ('save', 'Als Profil speichern', Icons.save_outlined, true),
          ('take', 'Aus diesem Client', Icons.move_down, true),
          ('learn', 'Tasten lernen', Icons.touch_app_outlined, on),
        ])
          PopupMenuItem(
            value: k,
            enabled: en,
            child: Row(children: [Icon(i, size: 18, color: l.textDim), const SizedBox(width: 10), Text(t, style: TextStyle(color: en ? l.text : l.textFaint))]),
          ),
      ],
      child: Container(
        width: 42,
        height: 40,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: l.glassBorder)),
        child: Icon(Icons.more_vert, size: 20, color: l.text),
      ),
    );
    final head = Row(children: [
      Expanded(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => listOpen = !listOpen),
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: l.glassBorder)),
              child: Row(children: [
                Icon(listOpen ? Icons.menu_open : Icons.chevron_left, size: 20, color: l.textDim),
                const SizedBox(width: 6),
                if (!listOpen) ...[Icon(_pageIcon, size: 17, color: l.accent), const SizedBox(width: 6)],
                Expanded(
                  child: Text(listOpen ? 'Gerät programmieren' : _pageLabel,
                      overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: l.text)),
                ),
              ]),
            ),
          ),
        ),
      ),
      const SizedBox(width: 6),
      act(Icons.download_outlined, 'Vom Gerät lesen', busy || !on ? null : _read),
      const SizedBox(width: 6),
      act(Icons.upload_outlined, 'Aufs Gerät schreiben', busy || !on ? null : _write, primary: true),
      const SizedBox(width: 6),
      more,
    ]);
    final body = listOpen
        ? ListView(padding: EdgeInsets.zero, children: [
            _connCard(l),
            const SizedBox(height: 10),
            Glass(
              padding: const EdgeInsets.all(8),
              radius: 18,
              child: N8Tree(
                groups: _groups,
                open: const {'dev', 'frn', 'hw', 'tools', 'sys', 'all'},
                active: page,
                onToggle: (_) {},
                onSelect: _select,
              ),
            ),
          ])
        : Glass(radius: 18, padding: const EdgeInsets.fromLTRB(14, 14, 14, 14), child: _page(l));
    return PopScope(
      canPop: listOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !listOpen) setState(() => listOpen = true);
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        head,
        const SizedBox(height: 8),
        Expanded(child: body),
        const SizedBox(height: 6),
        _statusBar(l),
      ]),
    );
  }

  /// Handy: Verbindungs-Karte oben in der Übersicht.
  Widget _connCard(N8Look l) {
    final on = link != null;
    return Glass(
      radius: 18,
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(children: [
        Icon(on ? Icons.wifi : Icons.wifi_find, color: on ? toneColor(N8Tone.ok) : l.textDim),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(on ? link!.label : 'Kein Gerät verbunden', overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: l.text)),
            Text(on ? 'WLAN · ${link!.appText}' : 'Geräte im selben WLAN werden automatisch gesucht.',
                style: TextStyle(fontSize: 12, color: l.textDim)),
          ]),
        ),
        const SizedBox(width: 8),
        N8Button(on ? 'Trennen' : 'Suchen', icon: on ? Icons.link_off : Icons.search, small: true, kind: on ? N8BtnKind.normal : N8BtnKind.primary,
            onPressed: busy ? null : (on ? _disconnect : _connect)),
      ]),
    );
  }

  // ------------------------------------------------------------ Rechner
  Widget _wide(N8Look l) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _toolbar(l),
      const SizedBox(height: 10),
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 250,
            child: Glass(
              padding: const EdgeInsets.all(10),
              radius: 18,
              child: SingleChildScrollView(
                child: N8Tree(
                  groups: _groups,
                  open: open,
                  active: page,
                  onToggle: (k) => setState(() => open.contains(k) ? open.remove(k) : open.add(k)),
                  onSelect: _select,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Glass(radius: 18, padding: const EdgeInsets.fromLTRB(22, 18, 22, 18), child: _page(l))),
        ]),
      ),
      const SizedBox(height: 8),
      _statusBar(l),
    ]);
  }

  Widget _toolbar(N8Look l) {
    Widget sep() => Container(width: 1, height: 26, margin: const EdgeInsets.symmetric(horizontal: 6), color: l.glassBorder);
    final on = link != null;
    return Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
      N8Button('Neu', icon: Icons.note_add_outlined, small: true, onPressed: busy ? null : _new),
      N8Button('Profile', icon: Icons.folder_open_outlined, small: true, onPressed: busy ? null : _profiles),
      N8Button('Als Profil speichern', icon: Icons.save_outlined, small: true, onPressed: busy ? null : _saveProfile),
      N8Button('Aus diesem Client', icon: Icons.move_down, small: true, onPressed: busy ? null : _takeOver),
      sep(),
      N8Button('Vom Gerät lesen', icon: Icons.download_outlined, small: true, onPressed: busy || !on ? null : _read),
      N8Button('Aufs Gerät schreiben', icon: Icons.upload_outlined, small: true, kind: N8BtnKind.primary, onPressed: busy || !on ? null : _write),
      N8Button('Tasten lernen', icon: Icons.touch_app_outlined, small: true, onPressed: busy || !on ? null : () => _learn(null)),
      sep(),
      N8Button(on ? 'Trennen' : 'Verbinden', icon: on ? Icons.link_off : (desk ? Icons.usb : Icons.wifi_find), small: true, onPressed: busy ? null : (on ? _disconnect : _connect)),
    ]);
  }

  Widget _statusBar(N8Look l) {
    final on = link != null;
    final txt = on
        ? (narrow ? '${link!.usb ? 'USB' : 'WLAN'} · ${link!.label}' : 'Verbunden über ${link!.usb ? 'USB' : 'WLAN'} · ${link!.label} · ${link!.appText}')
        : 'Kein Gerät verbunden';
    return Row(children: [
      Icon(Icons.circle, size: 9, color: toneColor(on ? N8Tone.ok : N8Tone.idle)),
      const SizedBox(width: 8),
      Flexible(child: Text(busy ? status : txt, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: l.textDim))),
      const Spacer(),
      if (profileName.isNotEmpty && !narrow) Text('Profil: $profileName   ', style: TextStyle(fontSize: 12, color: l.textFaint)),
      if (dirty) Text('Nicht geschrieben', style: TextStyle(fontSize: 12, color: N8Colors.amber)),
    ]);
  }

  // ------------------------------------------------------------ Seiten
  Widget _page(N8Look l) => switch (page) {
        'account' => _account(l),
        'servers' => _servers(l),
        'channels' => _channels(l),
        'keys' => _keys(l),
        'encoder' => _encoder(l),
        'led' => _led(l),
        'display' => _display(l),
        'system' => _system(l),
        'wifi' => _wifi(l),
        'mini' => CpsMiniLayoutPage(value: cp.settings['miniLayout'], onChanged: (v) => s('miniLayout', v)),
        final p when p.startsWith('s_') => CpsSchemaPage(
            group: settingsSchema.firstWhere((e) => e.id == p),
            values: cp.settings,
            device: onDevice?.settings,
            onSet: s,
          ),
        'setup' => DeviceSetupView(tools),
        'remote' => RemoteView(tools),
        _ => _device(l),
      };

  /// Gerät einrichten / Fernwartung: ADB und Gerät von der Programmier-Verbindung übernehmen, sonst suchen.
  void _toolsOpen(String k) {
    if (app.demo || tools.busy) return;
    if (link?.adbPath != null && link?.serial != null) {
      tools.adbPath = link!.adbPath!;
      if (tools.serial.isEmpty) tools.serial = link!.serial!;
    } else if (tools.adbPath.isEmpty && adbPath.isNotEmpty) {
      tools.adbPath = adbPath;
    }
    if (k == 'setup' && tools.report == null) {
      unawaited(tools.scan());
    } else if (tools.devices.isEmpty) {
      unawaited(tools.findDevices());
    }
  }

  Widget _title(N8Look l, String t, String sub, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: l.text)),
              const SizedBox(height: 3),
              Text(sub, style: TextStyle(fontSize: 13, color: l.textDim)),
            ]),
          ),
          ?trailing,
        ]),
      );

  Widget _scroll(List<Widget> c) => SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: c));

  Widget _two(Widget a, Widget b) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: narrow
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 10), b])
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 14), Expanded(child: b)]),
      );

  Widget _gap(Widget w) => Padding(padding: const EdgeInsets.only(bottom: 10), child: w);

  Widget _info(N8Look l, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          SizedBox(width: 150, child: Text(label, style: TextStyle(fontSize: 13, color: l.textDim))),
          Expanded(child: Text(value.isEmpty ? '–' : value, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: l.text, fontFamily: n8Mono))),
        ]),
      );

  Widget _head(N8Look l, List<(String, int?)> cols) {
    final h = TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: l.textDim, letterSpacing: .4);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: l.inputBg, borderRadius: BorderRadius.circular(10)),
      child: Row(children: [
        for (final (t, w) in cols) w == null ? Expanded(child: Text(t, style: h)) : SizedBox(width: w.toDouble(), child: Text(t, style: h)),
      ]),
    );
  }

  /// Kleines Eingabefeld für Tabellen.
  Widget _cell(N8Look l, String v, ValueChanged<String> f, {bool mono = false, String? hint, int? max, bool digits = false}) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: _CellField(value: v, onChanged: f, mono: mono, hint: hint, max: max, digits: digits),
      );

  // ---- Gerät & Verbindung
  Widget _device(N8Look l) {
    final i = link?.info ?? cp.device;
    return _scroll([
      _title(l, 'Gerät & Verbindung', 'Welches Gerät programmiert wird und wie der Client es erreicht.'),
      Flex(direction: narrow ? Axis.vertical : Axis.horizontal, crossAxisAlignment: narrow ? CrossAxisAlignment.stretch : CrossAxisAlignment.start, children: [
        _flex(
          Glass(
            blur: false,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SectionHeader('Gerät', icon: Icons.developer_board),
              _info(l, 'Modell', [i['vendor'], i['model']].where((e) => '${e ?? ''}'.isNotEmpty).join(' ')),
              if (i['firmware'] != null) ...[
                // 1.85.0: Embo Zero (T-Embed) – keine Android-Version, eigene FRN-App statt N8 Client
                _info(l, 'Firmware', '${i['firmware']}'),
                _info(l, '${i['app'] ?? 'App'}', '${i['version'] ?? ''}'),
              ] else ...[
                _info(l, 'Android', '${i['android'] ?? ''}'),
                _info(l, 'N8 Client', '${i['version'] ?? ''}'),
              ],
              _info(l, 'PoC-Funkgerät', i['poc'] == true ? 'ja' : (i.isEmpty ? '' : 'nein')),
              _info(l, 'Mini-Display', i['mini'] == true ? (i['firmware'] != null ? 'ja (320 × 170, Drehrad)' : 'ja (160 × 128, ohne Touch)') : (i.isEmpty ? '' : 'nein')),
              if (i['display'] case final Map d) ...[
                _info(l, 'Display', '${d['label'] ?? ''}'),
                _info(l, 'Ansicht (automatisch)', switch ('${d['class']}') {
                  'mini' => 'Mini-Ansicht',
                  'poc' => 'PoC-Ansicht',
                  'tablet' => 'Tablet',
                  _ => 'Handy',
                }),
              ],
              const SizedBox(height: 8),
              N8Field(
                label: 'Gerätename',
                hint: 'z. B. YM-258 Auto',
                value: g('deviceAlias', ''),
                onChanged: (v) => s('deviceAlias', v),
                icon: Icons.label_outline,
                help: 'Erscheint hier und in der Geräteliste beim Verbinden.',
              ),
            ]),
          ),
        ),
        const SizedBox(width: 16, height: 12),
        _flex(
          Glass(
            blur: false,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SectionHeader('Verbindung', icon: desk ? Icons.usb : Icons.wifi),
              if (desk) _way(l, Icons.usb, 'USB-Kabel (ADB)', 'Empfohlen. Geht ohne WLAN, auch bei der Ersteinrichtung. Am Gerät einmal USB-Debugging einschalten.'),
              _way(l, Icons.wifi_find, 'WLAN', desk
                  ? 'Gerät und Rechner im selben Netz; am Gerät „Programmieren über WLAN“ erlauben. Geräte im Netz werden automatisch gefunden. Das Gerät zeigt eine PIN. Das FRN-Kennwort geht nie über WLAN.'
                  : 'Funkgerät und Handy im selben WLAN; am Funkgerät „Programmieren über WLAN“ erlauben. Geräte werden automatisch gefunden, das Funkgerät zeigt eine PIN. '
                      'FRN- und WLAN-Kennwort gehen nie über WLAN – die überträgt der Rechner per USB.'),
              _way(l, Icons.insert_drive_file_outlined, 'Profil (.n8cp)', 'Ohne Gerät vorbereiten, sichern und für weitere Geräte wiederverwenden.'),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                N8Button(link == null ? 'Verbinden …' : 'Trennen', icon: link == null ? Icons.link : Icons.link_off, small: true, kind: N8BtnKind.primary,
                    onPressed: busy ? null : (link == null ? _connect : _disconnect)),
                if (link != null) N8Button('Letzten Stand zurückholen', icon: Icons.undo, small: true, onPressed: busy ? null : _undo),
              ]),
            ]),
          ),
        ),
      ]),
    ]);
  }

  /// Breit: teilt sich die Zeile; schmal: volle Breite untereinander.
  Widget _flex(Widget w) => narrow ? w : Expanded(child: w);

  Widget _way(N8Look l, IconData icon, String t, String sub) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: l.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: TextStyle(fontWeight: FontWeight.w700, color: l.text)),
              Text(sub, style: TextStyle(fontSize: 12, color: l.textDim, height: 1.35)),
            ]),
          ),
        ]),
      );

  // ---- FRN-Konto
  Widget _account(N8Look l) {
    final a = cp.account;
    void set(String k, String v) => edit(() => a[k] = v);
    return _scroll([
      _title(l, 'FRN-Konto', 'Anmeldung des Geräts beim FRN-Server. Am Gerät muss nichts getippt werden.',
          trailing: N8Button('Aus diesem Client übernehmen', icon: Icons.move_down, small: true, onPressed: _takeOver)),
      _two(N8Field(label: 'Rufzeichen', value: '${a['callsign'] ?? ''}', mono: true, callsign: true, onChanged: (v) => set('callsign', v)),
          N8Field(label: 'Name', value: '${a['opName'] ?? ''}', onChanged: (v) => set('opName', v))),
      _two(
        N8Field(label: 'E-Mail', value: '${a['email'] ?? ''}', onChanged: (v) => set('email', v)),
        N8Field(
          label: 'Kennwort',
          value: cp.password ?? '',
          password: true,
          onChanged: (v) => edit(() => cp.password = v),
          help: 'Leer lassen = Kennwort am Gerät bleibt unverändert. Geht nur über USB aufs Gerät (Embo Zero: auch über WLAN, wenn am T-Embed erlaubt).',
        ),
      ),
      _two(N8Field(label: 'Ort – Ortsteil', value: '${a['city'] ?? ''}', onChanged: (v) => set('city', v)),
          N8Field(label: 'Land', value: '${a['country'] ?? ''}', onChanged: (v) => set('country', v))),
      _two(N8Field(label: 'Band / Gerät', value: '${a['band'] ?? ''}', onChanged: (v) => set('band', v)),
          N8Field(label: 'Beschreibung', value: '${a['description'] ?? ''}', onChanged: (v) => set('description', v))),
      N8Switch(
        label: 'Kennwort im Profil mitspeichern',
        help: 'Aus (empfohlen): In der .n8cp-Datei steht kein Kennwort.',
        value: storePassword,
        onChanged: (v) => setState(() => storePassword = v),
      ),
    ]);
  }

  // ---- Server
  Widget _servers(N8Look l) {
    final list = cp.servers;
    final idx = g<int>('serverIndex', 0);
    void put() => s('servers', list);
    return _scroll([
      _title(l, 'Server', 'FRN-Server, auf die sich die Kanäle beziehen. Der markierte ist der Startserver.'),
      for (final (i, sv) in list.indexed)
        _gap(Glass(
          blur: false,
          child: Column(children: [
            Row(children: [
              N8Chip('S${i + 1}', small: true, tone: i == idx ? N8Tone.ok : N8Tone.info),
              const SizedBox(width: 10),
              Expanded(child: Text('${sv['name'] ?? ''}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: l.text))),
              if (i != idx) N8Button('Als Start', small: true, onPressed: () => s('serverIndex', i)) else N8Chip('Start', small: true, tone: N8Tone.ok),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'Server entfernen',
                onPressed: list.length <= 1 ? null : () => edit(() {
                      list.removeAt(i);
                      cp.servers = list;
                      cp.settings['serverIndex'] = idx >= list.length ? 0 : idx;
                      cp.channels = [for (final c in cp.channels) if (c.server != i) c..server = c.server > i ? c.server - 1 : c.server];
                    }),
                icon: Icon(Icons.delete_outline, size: 19, color: l.textDim),
              ),
            ]),
            const SizedBox(height: 10),
            _two(N8Field(label: 'Name', value: '${sv['name'] ?? ''}', onChanged: (v) => edit(() { sv['name'] = v; put(); })),
                N8Field(label: 'Raum beim Start', value: '${sv['room'] ?? ''}', onChanged: (v) => edit(() { sv['room'] = v; put(); }))),
            _two(N8Field(label: 'Adresse', value: '${sv['host'] ?? ''}', mono: true, onChanged: (v) => edit(() { sv['host'] = v.trim(); put(); })),
                N8Field(label: 'Port', value: '${sv['port'] ?? 10024}', mono: true, onChanged: (v) => edit(() { sv['port'] = int.tryParse(v) ?? 10024; put(); }))),
            _two(N8Field(label: 'Ersatzserver', value: '${sv['backupHost'] ?? ''}', mono: true, onChanged: (v) => edit(() { sv['backupHost'] = v.trim(); put(); })),
                N8Field(label: 'Port', value: '${sv['backupPort'] ?? 10024}', mono: true, onChanged: (v) => edit(() { sv['backupPort'] = int.tryParse(v) ?? 10024; put(); }))),
          ]),
        )),
      Row(children: [
        N8Button('Server hinzufügen', icon: Icons.add, small: true, onPressed: () => edit(() => cp.servers = [...list, ServerProfile(name: 'Neuer Server', host: '', backupHost: '').toJson()])),
        const SizedBox(width: 8),
        N8Button('Server aus diesem Client', icon: Icons.move_down, small: true, onPressed: () => _copyFromClient(account: false, password: false, servers: true)),
      ]),
      N8Switch(label: 'Ersatzserver verwenden, wenn der Hauptserver nicht antwortet', value: g('useBackup', true), onChanged: (v) => s('useBackup', v)),
    ]);
  }

  // ---- Kanäle
  Widget _channels(N8Look l) {
    final list = cp.channels;
    final servers = cp.servers;
    final home = g<int>('homeChannel', 0);
    void put() => edit(() => cp.channels = list);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _title(l, 'Kanäle (Räume)', 'Wie Speicherplätze am Funkgerät: Drehknopf und Kanaltasten schalten durch diese Liste. '
          'Leer = alle Räume des aktuellen Servers.'),
      if (!narrow) _head(l, [('NR.', 46), ('NAME (max. 12)', null), ('SERVER', 190), ('RAUM', null), ('ÜBERSPR.', 80), ('HEIM', 50), ('', 96)]),
      Expanded(
        child: ListView(children: [
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(18),
              child: Text('Noch keine Kanäle. „Räume vom Server holen“ füllt die Liste.', style: TextStyle(color: l.textDim)),
            ),
          if (narrow)
            for (final (i, c) in list.indexed) _channelCard(l, list, i, c, home, put)
          else
          for (final (i, c) in list.indexed)
            Container(
              key: ValueKey('ch$i${c.room}'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: l.glassBorder))),
              child: Row(children: [
                SizedBox(width: 46, child: Text('${i + 1}'.padLeft(2, '0'), style: TextStyle(fontFamily: n8Mono, fontWeight: FontWeight.w800, color: c.skip ? l.textFaint : l.accent))),
                Expanded(child: _cell(l, c.name, (v) { c.name = v; put(); }, max: 12)),
                SizedBox(
                  width: 190,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _MiniSelect<int>(
                      value: c.server.clamp(0, servers.isEmpty ? 0 : servers.length - 1),
                      items: [for (final (si, sv) in servers.indexed) (si, '${sv['name'] ?? sv['host']}')],
                      onChanged: (v) { c.server = v; put(); },
                    ),
                  ),
                ),
                Expanded(child: _cell(l, c.room, (v) { c.room = v; put(); })),
                SizedBox(width: 80, child: Align(alignment: Alignment.centerLeft, child: Switch(value: c.skip, onChanged: (v) { c.skip = v; put(); }))),
                SizedBox(
                  width: 50,
                  child: IconButton(
                    tooltip: 'Heimkanal',
                    onPressed: () => s('homeChannel', i),
                    icon: Icon(home == i ? Icons.home : Icons.home_outlined, size: 20, color: home == i ? l.accent : l.textFaint),
                  ),
                ),
                SizedBox(
                  width: 96,
                  child: Row(children: [
                    IconButton(
                      tooltip: 'nach oben',
                      onPressed: i == 0 ? null : () => edit(() => cp.channels = list..insert(i - 1, list.removeAt(i))),
                      icon: const Icon(Icons.arrow_upward, size: 17),
                    ),
                    IconButton(
                      tooltip: 'entfernen',
                      onPressed: () => edit(() => cp.channels = list..removeAt(i)),
                      icon: Icon(Icons.close, size: 17, color: l.textDim),
                    ),
                  ]),
                ),
              ]),
            ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            N8Button('Kanal hinzufügen', icon: Icons.add, small: true, onPressed: () => edit(() => cp.channels = [...list, Channel('', g<int>('serverIndex', 0), '')])),
            N8Button('Räume vom Server holen', icon: Icons.sync, small: true, onPressed: busy ? null : _fetchRooms),
            N8Button('Nach Name sortieren', icon: Icons.sort_by_alpha, small: true, onPressed: list.length < 2 ? null : () => edit(() => cp.channels = list..sort((a, b) => a.label.compareTo(b.label)))),
          ]),
        ]),
      ),
    ]);
  }

  /// Handy: ein Kanal als Karte (Name, Heimkanal, Server, Raum, Überspringen).
  Widget _channelCard(N8Look l, List<Channel> list, int i, Channel c, int home, VoidCallback put) {
    final servers = cp.servers;
    return Container(
      key: ValueKey('chn$i${c.room}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 6, 4, 8),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: l.glassBorder)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          SizedBox(width: 30, child: Text('${i + 1}'.padLeft(2, '0'), style: TextStyle(fontFamily: n8Mono, fontWeight: FontWeight.w800, color: c.skip ? l.textFaint : l.accent))),
          Expanded(child: _cell(l, c.name, (v) { c.name = v; put(); }, max: 12, hint: 'Name (max. 12)')),
          IconButton(
            tooltip: 'Heimkanal',
            visualDensity: VisualDensity.compact,
            onPressed: () => s('homeChannel', i),
            icon: Icon(home == i ? Icons.home : Icons.home_outlined, size: 20, color: home == i ? l.accent : l.textFaint),
          ),
          IconButton(
            tooltip: 'nach oben',
            visualDensity: VisualDensity.compact,
            onPressed: i == 0 ? null : () => edit(() => cp.channels = list..insert(i - 1, list.removeAt(i))),
            icon: const Icon(Icons.arrow_upward, size: 17),
          ),
          IconButton(
            tooltip: 'entfernen',
            visualDensity: VisualDensity.compact,
            onPressed: () => edit(() => cp.channels = list..removeAt(i)),
            icon: Icon(Icons.close, size: 17, color: l.textDim),
          ),
        ]),
        const SizedBox(height: 4),
        Row(children: [
          const SizedBox(width: 30),
          Expanded(
            child: _MiniSelect<int>(
              value: c.server.clamp(0, servers.isEmpty ? 0 : servers.length - 1),
              items: [for (final (si, sv) in servers.indexed) (si, '${sv['name'] ?? sv['host']}')],
              onChanged: (v) { c.server = v; put(); },
            ),
          ),
        ]),
        const SizedBox(height: 4),
        Row(children: [
          const SizedBox(width: 30),
          Expanded(child: _cell(l, c.room, (v) { c.room = v; put(); }, hint: 'Raum')),
          const SizedBox(width: 6),
          Text('Übersp.', style: TextStyle(fontSize: 11.5, color: l.textDim)),
          Switch(value: c.skip, onChanged: (v) { c.skip = v; put(); }),
        ]),
      ]),
    );
  }

  Future<void> _fetchRooms() async {
    final servers = cp.servers;
    if (servers.isEmpty) return;
    final si = g<int>('serverIndex', 0).clamp(0, servers.length - 1);
    final host = '${servers[si]['host'] ?? ''}'.trim();
    setState(() => busy = true);
    try {
      var rooms = <String>[];
      if (app.demo) {
        rooms = ['Lobby', 'Technik', 'Nachtschicht', 'Echo-Test', 'Hessen'];
      } else {
        rooms = (await fetchRoomInfo(host)).keys.toList();
        if (rooms.isEmpty && app.settings.server.host.trim() == host) rooms = [...app.rooms];
      }
      if (rooms.isEmpty) {
        _say('Keine Räume von $host bekommen – Server ohne Dashboard? Räume dann von Hand eintragen.', warn: true);
        return;
      }
      final list = cp.channels;
      var n = 0;
      for (final r in rooms) {
        if (list.any((c) => c.server == si && c.room == r)) continue;
        list.add(Channel(r.length > 12 ? r.substring(0, 12) : r, si, r));
        n++;
      }
      edit(() => cp.channels = list);
      _say('$n Räume von ${servers[si]['name'] ?? host} übernommen');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  // ---- Tasten
  List<(String, String)> get _fnItems => [
        for (final f in keyFunctions) if (f.id != 'app') (f.id, f.label),
        for (var i = 1; i <= 16; i++) ('ch:$i', 'Kanal $i direkt'),
        ('app:', 'App starten …'),
      ];

  Widget _fnSelect(String label, String value, ValueChanged<String> f) {
    final items = _fnItems;
    final v = value.startsWith('app:') ? 'app:' : value;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      N8Select<String>(label: label, value: items.any((e) => e.$1 == v) ? v : 'none', items: items, onChanged: (x) => f(x ?? 'none')),
      if (value.startsWith('app:')) ...[
        const SizedBox(height: 6),
        N8Field(label: 'Paketname der App', hint: 'z. B. com.android.settings', value: value.substring(4), mono: true, onChanged: (x) => f('app:${x.trim()}')),
      ],
    ]);
  }

  Widget _keys(N8Look l) {
    final list = cp.keys;
    if (selKey >= list.length) selKey = list.isEmpty ? 0 : list.length - 1;
    void put() => edit(() => cp.keys = list);
    final k = list.isEmpty ? null : list[selKey];
    final sketch = _model.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '').contains('YM258');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _title(l, 'Tasten', 'Jede Taste bekommt eine Funktion für kurzes und langes Drücken (ab 0,8 s). Tasten ohne Eintrag behalten ihre normale Aufgabe.'),
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (sketch && !narrow) ...[
            SizedBox(width: 280, child: DeviceSketch(keys: list, selected: selKey, channel: cp.channels.isEmpty ? '' : cp.channels.first.label, onSelect: (i) => setState(() => selKey = i))),
            const SizedBox(width: 16),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _head(l, [('TASTE', null), ('CODE', 64), ('KURZ', null), ('LANG', null), ('', 40)]),
              Expanded(
                child: ListView(children: [
                  if (list.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Text('Noch keine Tasten. „Tasten lernen“ (verbunden) oder „Taste hinzufügen“.', style: TextStyle(color: l.textDim)),
                    ),
                  for (final (i, sk) in list.indexed)
                    InkWell(
                      onTap: () => setState(() => selKey = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                        decoration: BoxDecoration(color: i == selKey ? l.accentSoft : null, border: Border(bottom: BorderSide(color: l.glassBorder))),
                        child: Row(children: [
                          Expanded(child: Text(sk.name.isEmpty ? 'Taste ${keyCodeLabel(sk.code)}' : sk.name, style: TextStyle(fontWeight: FontWeight.w700, color: l.text))),
                          SizedBox(width: 64, child: Text(keyCodeLabel(sk.code), style: TextStyle(fontFamily: n8Mono, color: l.textDim))),
                          Expanded(child: Text(keyFunctionLabel(sk.short), style: TextStyle(color: sk.short == 'none' ? l.textFaint : l.text))),
                          Expanded(child: Text(keyFunctionLabel(sk.long), style: TextStyle(color: sk.long == 'none' ? l.textFaint : l.text))),
                          SizedBox(
                            width: 40,
                            child: IconButton(
                              tooltip: 'entfernen',
                              onPressed: () => edit(() => cp.keys = list..removeAt(i)),
                              icon: Icon(Icons.close, size: 17, color: l.textDim),
                            ),
                          ),
                        ]),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 10),
              Glass(
                blur: false,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (k != null) ...[
                    SectionHeader('Belegung: ${k.name.isEmpty ? 'Taste ${keyCodeLabel(k.code)}' : k.name}', icon: Icons.smart_button_outlined),
                    _two(N8Field(label: 'Name', value: k.name, onChanged: (v) { k.name = v; put(); }),
                        N8Field(label: 'Android-Keycode (s… = Scancode)', value: keyCodeLabel(k.code), mono: true, onChanged: (v) { k.code = parseKeyCode(v) ?? k.code; put(); })),
                    _two(_fnSelect('Kurz drücken', k.short, (v) { k.short = v; put(); }), _fnSelect('Lang drücken (≥ 0,8 s)', k.long, (v) { k.long = v; put(); })),
                    Text(keyFunctionOf(k.short).help, style: TextStyle(fontSize: 12, color: l.textDim)),
                    const SizedBox(height: 10),
                  ],
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    N8Button('Tasten am Gerät lernen', icon: Icons.touch_app_outlined, small: true, onPressed: link == null || busy ? null : () => _learn(null)),
                    N8Button('Taste hinzufügen', icon: Icons.add, small: true, onPressed: () => edit(() {
                          cp.keys = [...list, KeySlot(0, 'Neue Taste', 'none')];
                          selKey = list.length;
                        })),
                    N8Button('Vorschlag fürs Gerät', icon: Icons.auto_fix_high, small: true, onPressed: defaultKeysFor(_model).isEmpty ? null : () => edit(() => cp.keys = defaultKeysFor(_model))),
                  ]),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    ]);
  }

  // ---- Drehknopf & Kanalwechsel
  Widget _encoder(N8Look l) {
    final e = cp.encoder;
    void put() => edit(() => cp.encoder = e);
    return _scroll([
      _title(l, 'Drehknopf & Kanalwechsel', 'Drehknopf (Rotary-Encoder) und wie ein neuer Kanal übernommen wird – gilt auch für die Tasten „Kanal +/−“.'),
      N8Switch(label: 'Drehknopf verwenden', value: e.enabled, onChanged: (v) { e.enabled = v; put(); }),
      const SizedBox(height: 10),
      if (e.enabled) ...[
        _two(
          N8Field(label: 'Code rechts herum', value: '${e.cw}', mono: true, help: '0 = Drehknopf meldet sich als Scrollrad', onChanged: (v) { e.cw = int.tryParse(v) ?? 0; put(); }),
          N8Field(label: 'Code links herum', value: '${e.ccw}', mono: true, onChanged: (v) { e.ccw = int.tryParse(v) ?? 0; put(); }),
        ),
        _gap(Align(
          alignment: Alignment.centerLeft,
          child: N8Button('Am Gerät drehen und lernen', icon: Icons.touch_app_outlined, small: true, onPressed: link == null || busy ? null : () => _learn('encoder')),
        )),
        _gap(Row(children: [
          SizedBox(width: 130, child: Text('Drehknopf ändert', style: TextStyle(color: l.textDim))),
          N8Seg<String>(items: const [('room', 'Kanal / Raum'), ('volume', 'Lautstärke')], value: e.mode, onChanged: (v) { e.mode = v; put(); }),
        ])),
      ],
      _gap(Row(children: [
        SizedBox(width: 130, child: Text('Kanalwechsel', style: TextStyle(color: l.textDim))),
        N8Seg<String>(items: const [('instant', 'sofort'), ('delay', 'nach Pause'), ('ok', 'mit OK')], value: e.confirm, onChanged: (v) { e.confirm = v; put(); }),
      ])),
      Text(
        switch (e.confirm) {
          'instant' => 'Jeder Schritt wechselt sofort den Raum (FRN meldet dabei jedes Mal neu an).',
          'ok' => 'Der Kanal wird nur vorgewählt (gelb). OK übernimmt, Zurück oder 6 s ohne Taste verwirft.',
          _ => 'Der Kanal wird vorgewählt; gewechselt wird erst, wenn so lange nichts gedreht/gedrückt wird. '
              'So wird beim schnellen Durchdrehen nicht jeder Raum kurz betreten.',
        },
        style: TextStyle(fontSize: 12, color: l.textDim, height: 1.35),
      ),
      const SizedBox(height: 10),
      if (e.confirm == 'delay')
        N8Slider(
          label: 'Pause bis zum Wechsel',
          valueText: '${(e.delayMs / 1000).toStringAsFixed(1)} s',
          value: e.delayMs.toDouble(),
          min: 300,
          max: 3000,
          divisions: 27,
          onChanged: (v) { e.delayMs = v.round(); put(); },
        ),
      N8Switch(label: 'Nach dem letzten Kanal wieder bei 1 beginnen', value: e.wrap, onChanged: (v) { e.wrap = v; put(); }),
      Text('Während gesendet wird, ändert der Drehknopf nichts.', style: TextStyle(fontSize: 12, color: l.textFaint)),
    ]);
  }

  // ---- Status-LED (1.44.0)
  String ledProbeText = '';
  List<String> ledHintList = const []; // 1.69.0
  List<LedNode> ledNodes = [];
  List<(String, String)>? ledFound; // (Aktion, Empfänger) aus „LED-Schnittstellen suchen“
  List<(String, String)> ledLs = [];

  Widget _led(N8Look l) {
    final usb = link?.usb == true && (link?.adbPath != null || app.demo);
    final found = ledFound;
    final editor = LedEditor(
      get: (k) => cp.settings[k] ?? (ledDefaults[k] ?? (k == 'ledMode' ? 'auto' : (k == 'ledOnlyPoc' ? true : ''))),
      set: s,
      compact: true,
      onTest: link == null ? null : (spec, mode) => _ledTest(spec.toString(), mode),
    );
    final check = <Widget>[
      Glass(
        blur: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SectionHeader('Am Gerät prüfen', icon: Icons.science_outlined),
          Text(
            link == null
                ? 'Mit einem Gerät verbinden, dann zeigt es hier, welche LED-Wege gehen, und die Farben lassen sich direkt am Gerät testen.'
                : (ledProbeText.isEmpty ? 'Noch nicht geprüft.' : ledProbeText),
            style: TextStyle(fontSize: 12.5, color: l.textDim, height: 1.35),
          ),
          for (final n in ledNodes)
            LedNodeRow(
              n,
              assigned: parseLedMap('${cp.settings['ledMap'] ?? ''}')[n.name] ?? '',
              onAssign: (v) {
                final m = parseLedMap('${cp.settings['ledMap'] ?? ''}');
                v.isEmpty ? m.remove(n.name) : m[n.name] = v;
                s('ledMap', formatLedMap(m));
              },
              onTest: link == null || busy ? null : () => _ledTestNode(n.name),
            ),
          if (ledNodes.any((n) => n.assignable))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Farbe passt nicht? Mit 🔦 jede LED einzeln einschalten und ihr die echte Farbe zuordnen, dann aufs Gerät schreiben.',
                  style: TextStyle(fontSize: 12, color: l.textDim)),
            ),
          for (final h in ledHintList)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.info_outline, size: 15, color: Color(0xFFFFB020)),
                const SizedBox(width: 6),
                Expanded(child: Text(h, style: TextStyle(fontSize: 12, color: l.text, height: 1.3))),
              ]),
            ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            N8Button('Gerät prüfen', icon: Icons.refresh, small: true, onPressed: link == null || busy ? null : _ledProbe),
            N8Button('Alle Farben zeigen', icon: Icons.play_arrow_rounded, small: true, onPressed: link == null || busy ? null : _ledCycle),
            for (final m in const ['sysfs', 'input', 'notify', 'broadcast'])
              N8Button('nur ${ledModeLabel(m)}', icon: Icons.science_outlined, small: true, onPressed: link == null || busy ? null : () => _ledTest('red:blink', m)),
            N8Button('LED-Schnittstellen suchen (USB)', icon: Icons.manage_search, small: true, kind: N8BtnKind.primary, onPressed: !usb || busy ? null : _ledScan),
          ]),
          if (found != null) ...[
            const SizedBox(height: 10),
            Text(
              found.isEmpty
                  ? 'Die Firmware meldet keine Empfänger für LED-Nachrichten.'
                  : 'Gefundene LED-Nachrichten der Firmware (${found.length}) – „übernehmen“ trägt eine Vorlage ein, dann am Gerät testen:',
              style: TextStyle(fontSize: 12.5, color: l.text, fontWeight: FontWeight.w600),
            ),
            for (final (a, r) in found)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SelectableText(a, style: TextStyle(fontFamily: n8Mono, fontSize: 12, color: l.text)),
                      Text(r, style: TextStyle(fontFamily: n8Mono, fontSize: 11, color: l.textFaint)),
                    ]),
                  ),
                  N8Button('übernehmen', icon: Icons.add, small: true, onPressed: () {
                    final cur = '${cp.settings['ledIntents'] ?? ''}'.trim();
                    if (cur.contains(a)) return;
                    s('ledIntents', [if (cur.isNotEmpty) cur, ledIntentSuggestion(a)].join(' ; '));
                  }),
                ]),
              ),
            if (ledLs.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Rechte der LED-Dateien (für Apps schaltbar nur mit Schreibrecht für alle, z. B. -rw-rw-rw-):',
                  style: TextStyle(fontSize: 12, color: l.textDim)),
              for (final (n, m) in ledLs) Text('$m  $n', style: TextStyle(fontFamily: n8Mono, fontSize: 11.5, color: l.text)),
            ],
          ],
        ]),
      ),
      const SizedBox(height: 8),
      Text(
        'Android hat keine offizielle LED-Schnittstelle für Apps. Welche Nachricht die LED der Firmware schaltet, ist je Hersteller anders '
        'und nirgends dokumentiert – die Suche liest die Empfänger aus dem Gerät (adb shell dumpsys package r) und zeigt alles mit '
        '„led“, „light“ oder „indicator“ im Namen. Feldnamen der Vorlage sind ein Vorschlag; am Gerät testen.',
        style: TextStyle(fontSize: 12, color: l.textFaint, height: 1.35),
      ),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _title(l, 'Status-LED', 'Farbe und Muster der Geräte-LED je Zustand – wie bei Handfunkgeräten: rot senden, grün empfangen.'),
      Expanded(
        child: narrow
            ? ListView(children: [editor, const SizedBox(height: 16), ...check])
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 10, child: SingleChildScrollView(child: editor)),
                const SizedBox(width: 16),
                Expanded(flex: 11, child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: check))),
              ]),
      ),
    ]);
  }

  Future<void> _ledProbe() async {
    final ln = link;
    if (ln == null) return;
    if (app.demo) {
      await app.led.runProbe();
      setState(() {
        ledProbeText = app.led.describe();
        ledNodes = app.led.probe.nodes;
        ledHintList = app.led.hints;
      });
      return;
    }
    setState(() => busy = true);
    try {
      final j = await ln.ledProbe();
      final p = LedProbe.fromJson(j);
      setState(() {
        ledProbeText = '${j['text'] ?? ''}';
        ledNodes = p.nodes;
        ledHintList = [for (final h in (j['hints'] as List? ?? const [])) '$h'];
      });
    } catch (e) {
      _say('$e', warn: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _ledTest(String spec, String mode) async {
    final ln = link;
    if (ln == null || app.demo) return _say('LED am Gerät: ${LedSpec.parse(spec).label}');
    try {
      final r = await ln.ledTest(spec, mode: mode, intents: '${cp.settings['ledIntents'] ?? ''}');
      final res = (r['results'] as Map? ?? const {}).entries.map((e) => '${ledModeLabel('${e.key}')}: ${e.value}').join(' · ');
      _say('LED am Gerät: ${LedSpec.parse(spec).label}${res.isEmpty ? ' – kein Weg verfügbar' : ' ($res)'}');
    } catch (e) {
      _say('$e', warn: true);
    }
  }

  Future<void> _ledTestNode(String name) async {
    final ln = link;
    if (ln == null || app.demo) return _say('LED „$name“ am Gerät eingeschaltet (3 s)');
    try {
      await ln.ledTestNode(name);
      _say('LED „$name“ am Gerät eingeschaltet (3 s) – welche Farbe leuchtet?');
    } catch (e) {
      _say('$e', warn: true);
    }
  }

  Future<void> _ledCycle() async {
    for (final c in ledColors.skip(1)) {
      if (!mounted || link == null) return;
      await _ledTest('${c.$1}:on', 'auto');
      await Future<void>.delayed(const Duration(milliseconds: 1800));
    }
  }

  Future<void> _ledScan() async {
    if (app.demo) {
      setState(() {
        ledFound = parseLedReceivers(demoLedDump);
        ledLs = parseLedLs(demoLedLs);
      });
      return;
    }
    setState(() {
      busy = true;
      status = 'Suche LED-Schnittstellen im Gerät …';
    });
    try {
      final (f, ls) = await link!.ledScan();
      setState(() {
        ledFound = f;
        ledLs = ls;
        status = f.isEmpty ? 'Keine LED-Nachrichten in der Firmware gefunden' : '${f.length} LED-Nachricht(en) gefunden';
      });
    } catch (e) {
      _say('$e', warn: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  // ---- Anzeige
  Widget _display(N8Look l) => _scroll([
        _title(l, 'Anzeige', 'Mini-Ansicht und Display des Geräts.'),
        _two(
          N8Select<String>(
            label: 'Mini-Ansicht (Tastenbedienung)',
            value: g('miniView', 'auto'),
            items: const [('auto', 'automatisch (kleine Displays)'), ('on', 'immer'), ('off', 'nie')],
            onChanged: (v) => s('miniView', v ?? 'auto'),
          ),
          N8Select<String>(
            label: 'Informationsgrad',
            value: g('infoLevel', 'auto'),
            items: const [('auto', 'nach Displaygröße'), ('low', 'knapp'), ('mid', 'mittel'), ('high', 'ausführlich')],
            onChanged: (v) => s('infoLevel', v ?? 'auto'),
          ),
        ),
        N8Switch(label: 'Display bleibt an', help: 'Aus: Display geht nach der Zeit des Geräts aus, der Client läuft weiter.', value: g('screenOn', false), onChanged: (v) => s('screenOn', v)),
        N8Switch(label: 'Effekte reduzieren', help: 'Ohne Glas-Unschärfe – schont schwache Geräte und Akku.', value: g('reduceEffects', false), onChanged: (v) => s('reduceEffects', v)),
      ]);

  // ---- System
  Widget _system(N8Look l) {
    final vol = (g<num>('rxVolume', 1.0)).toDouble();
    return _scroll([
      _title(l, 'System', 'Verhalten beim Start, Ton, Senden und Programmieren.'),
      _two(
        N8Select<int>(
          label: 'Betriebsart',
          value: g('status', 0),
          items: const [(0, 'QRV – verfügbar'), (1, 'QRL – beschäftigt'), (2, 'QRT – abwesend')],
          onChanged: (v) => s('status', v ?? 0),
        ),
        N8Select<int>(
          label: 'Sendezeit höchstens',
          value: g('txTimeoutSec', 180),
          items: const [(60, '1 min'), (120, '2 min'), (180, '3 min'), (300, '5 min'), (600, '10 min')],
          onChanged: (v) => s('txTimeoutSec', v ?? 180),
        ),
      ),
      N8Slider(label: 'Lautstärke', valueText: '${(vol * 100).round()} %', value: vol.clamp(0, 2), min: 0, max: 2, divisions: 20, onChanged: (v) => s('rxVolume', (v * 10).round() / 10)),
      N8Switch(label: 'Beim Start automatisch verbinden', value: g('autoConnect', false), onChanged: (v) => s('autoConnect', v)),
      N8Switch(
        label: 'N8 Client als Startbildschirm (Home-App)',
        help: 'Das Gerät startet direkt in den Client. Android fragt beim Schreiben einmal nach.',
        value: cp.homeApp,
        onChanged: (v) => edit(() => cp.homeApp = v),
      ),
      N8Switch(label: 'Freigabeton (Grant-Beep)', value: g('grantBeep', true), onChanged: (v) => s('grantBeep', v)),
      N8Switch(label: 'Roger-Beep', value: g('rogerBeep', false), onChanged: (v) => s('rogerBeep', v)),
      _two(
        N8Select<String>(
          label: 'PoC-Funkgerät',
          value: g('pocMode', 'auto'),
          items: const [('auto', 'automatisch erkennen'), ('on', 'immer'), ('off', 'nie')],
          onChanged: (v) => s('pocMode', v ?? 'auto'),
        ),
        N8Field(label: 'Zusätzliche PTT-Codes', hint: 'z. B. 634, 228, s744', value: g('pocKeys', ''), mono: true, onChanged: (v) => s('pocKeys', v)),
      ),
      N8Switch(label: 'PTT-Schaltfläche auf PoC-Geräten ausblenden', value: g('hidePttOnPoc', true), onChanged: (v) => s('hidePttOnPoc', v)),
      N8Switch(label: 'Dann trotzdem PTT-Leiste am Touchscreen zeigen', value: g('pocPttBar', true), onChanged: (v) => s('pocPttBar', v)),
      // 1.46.0: PTT-Taste, wenn der Client nicht vorne ist / Autostart
      N8Switch(label: 'Bei PTT nach vorne holen', value: g('pttFront', true), onChanged: (v) => s('pttFront', v)),
      N8Switch(label: 'Geschlossenen Client mit PTT starten', value: g('pttWake', true), onChanged: (v) => s('pttWake', v)),
      N8Switch(label: 'Nach dem Einschalten starten (Autostart)', value: g('bootStart', false), onChanged: (v) => s('bootStart', v)),
      N8Switch(label: 'Als N8 Client am Portal melden (Rollen)', value: g('n8Hello', true), onChanged: (v) => s('n8Hello', v)),
      N8Switch(
        label: 'Programmieren über WLAN erlauben',
        help: 'USB geht immer. WLAN nur im selben Netz, nach Bestätigung am Gerät und mit PIN; das Kennwort geht nie über WLAN.',
        value: g('cpsWlan', false),
        onChanged: (v) => s('cpsWlan', v),
      ),
      N8Switch(
        label: 'Updates nur über WLAN oder LAN laden',
        help: 'Über Mobilfunk und getaktete Verbindungen (z. B. Handy-Hotspot) wartet das Gerät mit dem Update, bis wieder WLAN da ist.',
        value: g('updateWifiOnly', true),
        onChanged: (v) => s('updateWifiOnly', v),
      ),
    ]);
  }


  // ---- WLAN (1.43.0): Zugangsdaten an das Gerät übergeben
  Widget _wifi(N8Look l) {
    final st = wState;
    final band5 = st?.band5 ?? false;
    final usb = link?.usb ?? false;
    final nets = wNets ?? const <WifiNet>[];
    Widget netRow(WifiNet n) {
      final ok = n.usableWith(band5: band5);
      final cur = st?.ssid == n.ssid && (st?.connected ?? false);
      final c = ok ? l.text : l.textFaint;
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: !ok || wBusy
            ? null
            : () => setState(() {
                  wSsid = n.ssid;
                  wSec = n.security == 'eap' ? 'wpa' : n.security;
                  wPass = '';
                  wHidden = false;
                }),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(children: [
            Icon(n.level >= 3 ? Icons.wifi : (n.level >= 1 ? Icons.wifi_2_bar : Icons.wifi_1_bar), size: 18, color: ok ? l.accent : l.textFaint),
            const SizedBox(width: 10),
            Expanded(
              child: Text(n.ssid, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: cur ? FontWeight.w800 : FontWeight.w600, color: c)),
            ),
            SizedBox(width: 70, child: Text(wifiBandLabel(n.band), style: TextStyle(fontSize: 12, color: c))),
            SizedBox(width: 44, child: Text(n.freq == 0 ? '' : 'K${wifiChannel(n.freq)}', style: TextStyle(fontSize: 12, color: c, fontFamily: n8Mono))),
            SizedBox(width: 120, child: Text(wifiSecurityLabel(n.security), style: TextStyle(fontSize: 12, color: c))),
            SizedBox(width: 70, child: Text('${n.rssi} dBm', style: TextStyle(fontSize: 12, color: c, fontFamily: n8Mono))),
            SizedBox(
              width: 150,
              child: Text(
                !ok ? 'nur 5/6 GHz – Gerät kann nur 2,4 GHz' : (cur ? 'verbunden' : (n.saved ? 'gespeichert' : '')),
                style: TextStyle(fontSize: 11.5, color: ok ? l.accent : l.textFaint),
              ),
            ),
          ]),
        ),
      );
    }

    return _scroll([
      _title(l, 'WLAN', 'Zugangsdaten an das Gerät übergeben – wirkt sofort am Gerät, nicht über „Schreiben“.',
          trailing: N8Button('Aktualisieren', icon: Icons.refresh, small: true, onPressed: link == null || wBusy ? null : () => _wifiLoad(scan: true))),
      if (link == null)
        _gap(Text('Erst unter „Gerät & Verbindung“ mit dem Gerät verbinden – am besten per USB.', style: TextStyle(color: l.textDim))),
      Flex(direction: narrow ? Axis.vertical : Axis.horizontal, crossAxisAlignment: narrow ? CrossAxisAlignment.stretch : CrossAxisAlignment.start, children: [
        _flex(
          Glass(
            blur: false,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SectionHeader('Am Gerät', icon: Icons.developer_board),
              _info(l, 'WLAN', st == null ? '' : (!st.supported ? 'nicht verfügbar' : (st.enabled ? 'an' : 'aus'))),
              _info(l, 'Verbunden mit', st?.ssid ?? ''),
              _info(l, 'IP-Adresse', st?.ip ?? ''),
              _info(l, 'Signal', st == null || st.ssid.isEmpty ? '' : '${st.rssi} dBm (${st.level}/4)'),
              _info(l, 'Band / Kanal', st == null || st.freq == 0 ? '' : '${wifiBandLabel(wifiBand(st.freq))} · Kanal ${wifiChannel(st.freq)}'),
              _info(l, 'Gerät kann', st == null ? '' : (st.band5 ? '2,4 und 5 GHz' : 'nur 2,4 GHz')),
              if ((st?.saved ?? const []).isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Gespeicherte Netze', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: l.textDim)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final n in st!.saved)
                    InputChip(
                      label: Text(n),
                      onDeleted: usb && !wBusy ? () => _wifiForget(n) : null,
                      deleteButtonTooltipMessage: 'Am Gerät vergessen',
                    ),
                ]),
              ],
            ]),
          ),
        ),
        const SizedBox(width: 16, height: 12),
        _flex(
          Glass(
            blur: false,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SectionHeader('Netz einrichten', icon: Icons.wifi_password),
              N8Field(label: 'SSID (Netzname)', value: wSsid, icon: Icons.wifi, onChanged: (v) => setState(() => wSsid = v)),
              const SizedBox(height: 8),
              N8Select<String>(
                label: 'Sicherheit',
                value: wSec,
                items: const [('wpa', 'WPA/WPA2 (Kennwort)'), ('sae', 'WPA3 (ab Android 10)'), ('wep', 'WEP (veraltet)'), ('open', 'offen, ohne Kennwort')],
                onChanged: (v) => setState(() => wSec = v ?? 'wpa'),
              ),
              if (wSec != 'open') ...[
                const SizedBox(height: 8),
                N8Field(label: 'WLAN-Kennwort', value: wPass, password: true, icon: Icons.key, onChanged: (v) => setState(() => wPass = v)),
              ],
              N8Switch(label: 'Verstecktes Netz (SSID wird nicht gesendet)', value: wHidden, onChanged: (v) => setState(() => wHidden = v)),
              const SizedBox(height: 6),
              Row(children: [
                N8Button(wBusy ? 'Verbinde …' : 'Am Gerät verbinden', icon: Icons.wifi_tethering, small: true, kind: N8BtnKind.primary,
                    onPressed: link == null || !usb || wBusy ? null : _wifiConnect),
              ]),
              const SizedBox(height: 8),
              Text(
                link != null && !usb
                    ? 'Über WLAN verbunden: WLAN-Daten lassen sich nur per USB übertragen (das Kennwort geht nie über WLAN, und die Verbindung würde beim Netzwechsel abreißen).'
                    : 'Das Kennwort geht nur über USB. ${band5 ? '' : 'Das Gerät kann nur 2,4 GHz – ein reines 5-GHz-Netz findet es nicht. '}Bei Dualband-Routern mit getrennten Namen den 2,4-GHz-Namen nehmen.',
                style: TextStyle(fontSize: 12, color: l.textDim, height: 1.35),
              ),
              if (wMsg.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(wMsg, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: wMsgBad ? Colors.redAccent : l.accent)),
              ],
            ]),
          ),
        ),
      ]),
      const SizedBox(height: 16),
      SectionHeader('Netze in Reichweite des Geräts', icon: Icons.radar, count: wNets == null ? null : '${nets.length}'),
      if (wNets == null)
        Text(link == null ? '' : '„Aktualisieren“ sucht Netze (dauert bis 10 s).', style: TextStyle(color: l.textDim))
      else if (nets.isEmpty)
        Text('Keine Netze gefunden. Ist am Gerät der Standort erlaubt? Android liefert ohne Standort-Berechtigung keine Suchergebnisse.',
            style: TextStyle(color: l.textDim))
      else if (narrow)
        Text('${nets.length} Netze in Reichweite – die Liste mit Signal und Kanal zeigt der Rechner (WLAN einrichten geht nur per USB).',
            style: TextStyle(color: l.textDim))
      else ...[
        _head(l, [('', 28), ('SSID', null), ('Band', 70), ('Kanal', 44), ('Sicherheit', 120), ('Signal', 70), ('', 150)]),
        for (final n in nets) netRow(n),
        const SizedBox(height: 6),
        Text('Netz anklicken, um es oben einzutragen.', style: TextStyle(fontSize: 12, color: l.textDim)),
      ],
    ]);
  }

  void _wifiSay(String t, {bool bad = false}) {
    if (!mounted) return;
    setState(() {
      wMsg = t;
      wMsgBad = bad;
    });
    _say(t, warn: bad);
  }

  Future<void> _wifiLoad({bool scan = false}) async {
    final k = link;
    if (k == null || app.demo) return;
    setState(() => wBusy = true);
    try {
      final (st, nets) = await k.wifi(scan: scan);
      if (!mounted) return;
      setState(() {
        wState = st;
        if (nets != null) wNets = nets;
      });
    } on CpsException catch (e) {
      _wifiSay('WLAN: ${e.message}', bad: true);
    } finally {
      if (mounted) setState(() => wBusy = false);
    }
  }

  Future<void> _wifiConnect() async {
    final k = link;
    if (k == null) return;
    final bad = wifiCheck(wSsid, wPass, wSec);
    if (bad != null) return _wifiSay(bad, bad: true);
    final n = wNets?.where((e) => e.ssid == wSsid).firstOrNull;
    if (n != null && !n.usableWith(band5: wState?.band5 ?? false)) {
      return _wifiSay('„$wSsid“ sendet nur auf ${wifiBandLabel(n.band)} – das Gerät kann nur 2,4 GHz', bad: true);
    }
    setState(() {
      wBusy = true;
      wMsg = 'Verbinde „$wSsid“ am Gerät …';
      wMsgBad = false;
    });
    try {
      final r = await k.wifiConnect(wSsid.trim(), wPass, security: wSec, hidden: wHidden);
      if (!mounted) return;
      setState(() => wState = r.state);
      _wifiSay(r.message, bad: !r.ok || (!r.connected && r.way != 'suggestion'));
      if (r.connected) setState(() => wPass = '');
    } on CpsException catch (e) {
      _wifiSay('WLAN: ${e.message}', bad: true);
    } finally {
      if (mounted) setState(() => wBusy = false);
    }
  }

  Future<void> _wifiForget(String ssid) async {
    final k = link;
    if (k == null) return;
    setState(() => wBusy = true);
    try {
      final st = await k.wifiForget(ssid);
      if (!mounted) return;
      setState(() => wState = st);
      _wifiSay(st.saved.contains(ssid) ? '„$ssid“ ließ sich nicht entfernen (von anderer App angelegt)' : '„$ssid“ am Gerät vergessen', bad: st.saved.contains(ssid));
    } on CpsException catch (e) {
      _wifiSay('WLAN: ${e.message}', bad: true);
    } finally {
      if (mounted) setState(() => wBusy = false);
    }
  }

  // ------------------------------------------------------------ Aktionen
  void _new() => setState(() {
        cp = _fresh();
        profileName = '';
        dirty = true;
        status = 'Neuer, leerer Codeplug';
      });

  /// FRN-Daten dieses Desktop-Clients in den Codeplug kopieren.
  void _copyFromClient({required bool account, required bool password, required bool servers}) {
    final j = app.settings.toJson();
    edit(() {
      if (account) cp.settings['account'] = Map<String, dynamic>.from(j['account'] as Map);
      if (password) cp.password = app.settings.account.password;
      if (servers) {
        cp.settings['servers'] = [for (final s in j['servers'] as List) Map<String, dynamic>.from(s as Map)];
        cp.settings['serverIndex'] = app.settings.serverIndex;
      }
    });
    _say('Aus diesem Client übernommen: ${[if (account) 'Konto', if (password) 'Kennwort', if (servers) 'Server'].join(', ')}');
  }

  Future<void> _takeOver() async {
    var account = true, password = false, servers = true;
    final a = app.settings.account;
    await _dialog('Aus diesem Client übernehmen', Icons.move_down, (l, set) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Diese Daten aus dem N8 Client auf diesem Rechner in den Codeplug kopieren:', style: TextStyle(color: l.textDim)),
        const SizedBox(height: 10),
        N8Switch(label: 'FRN-Konto (${a.callsign.isEmpty ? 'leer' : '${a.callsign}, ${a.opName}'})', value: account, onChanged: (v) => set(() => account = v)),
        N8Switch(label: 'Kennwort', help: 'Gleiches Konto auf zwei Geräten: FRN erlaubt nur eine Anmeldung je Konto gleichzeitig.', value: password, onChanged: (v) => set(() => password = v)),
        N8Switch(label: 'Server (${app.settings.servers.length})', value: servers, onChanged: (v) => set(() => servers = v)),
      ]);
    }, ok: 'Übernehmen', onOk: () => _copyFromClient(account: account, password: password, servers: servers));
  }

  Future<Directory> _profileDir() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}${Platform.pathSeparator}N8-CPS');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  Future<void> _saveProfile() async {
    var name = profileName.isNotEmpty ? profileName : g<String>('deviceAlias', '').trim();
    await _dialog('Als Profil speichern', Icons.save_outlined, (l, set) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        N8Field(label: 'Name des Profils', hint: 'z. B. YM-258 Auto', value: name, onChanged: (v) => name = v),
        const SizedBox(height: 8),
        Text(storePassword ? 'Das Kennwort wird mitgespeichert.' : 'Ohne Kennwort (einstellbar unter FRN-Konto).', style: TextStyle(fontSize: 12, color: l.textDim)),
      ]);
    }, ok: 'Speichern', onOk: () async {
      final n = name.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      if (n.isEmpty) return;
      final f = File('${(await _profileDir()).path}${Platform.pathSeparator}$n.n8cp');
      await f.writeAsString(cp.encode(withPassword: storePassword));
      setState(() => profileName = n);
      _say('Profil „$n“ gespeichert: ${f.path}');
    });
  }

  Future<void> _profiles() async {
    final dir = await _profileDir();
    var files = app.demo
        ? <File>[File('YM-258 Auto.n8cp'), File('YM-258 Werkstatt.n8cp'), File('Hytera PNC380 Einsatz.n8cp')]
        : (await dir.list().where((e) => e is File && e.path.endsWith('.n8cp')).cast<File>().toList()..sort((a, b) => a.path.compareTo(b.path)));
    String nameOf(File f) => f.uri.pathSegments.last.replaceAll('.n8cp', '').replaceAll('%20', ' ');
    if (!mounted) return;
    await _dialog('Profile', Icons.folder_open_outlined, (l, set) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Gespeicherte Codeplugs – fertige Einstellungen für ein Gerät oder eine Gerätegruppe.', style: TextStyle(color: l.textDim)),
        const SizedBox(height: 10),
        if (files.isEmpty) Text('Noch keine Profile. „Als Profil speichern“ legt eins an.', style: TextStyle(color: l.textFaint)),
        for (final f in files)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: l.glassBorder)),
            child: Row(children: [
              Icon(Icons.description_outlined, size: 18, color: l.accent),
              const SizedBox(width: 10),
              Expanded(child: Text(nameOf(f), style: TextStyle(fontWeight: FontWeight.w700, color: l.text))),
              N8Button('Laden', small: true, onPressed: () async {
                try {
                  final c = app.demo ? demoCodeplug() : Codeplug.decode(await f.readAsString());
                  setState(() {
                    cp = c;
                    storePassword = (c.password ?? '').isNotEmpty;
                    profileName = nameOf(f);
                    dirty = true;
                  });
                  if (mounted) Navigator.pop(context);
                  _say('Profil „${nameOf(f)}“ geladen');
                } catch (e) {
                  _say('Profil lässt sich nicht lesen: $e', warn: true);
                }
              }),
              IconButton(
                tooltip: 'löschen',
                onPressed: app.demo ? null : () async {
                  await f.delete();
                  set(() => files.remove(f));
                },
                icon: Icon(Icons.delete_outline, size: 18, color: l.textDim),
              ),
            ]),
          ),
        const SizedBox(height: 6),
        Text('Ordner: ${dir.path}', style: TextStyle(fontSize: 11.5, color: l.textFaint, fontFamily: n8Mono)),
      ]);
    }, extra: N8Button('Ordner öffnen', icon: Icons.open_in_new, small: true, onPressed: () => launchUrl(Uri.file(dir.path))));
  }

  // ---- Verbinden
  /// Zuletzt im Netz gefundene Geräte (bleiben bis zur nächsten Suche stehen).
  List<FoundDevice> found = [];

  static const demoFound = [
    FoundDevice(ip: '192.168.178.57', model: 'YM-258', label: 'ELINK YM-258', alias: 'Funk Auto', version: '1.68.0', poc: true),
    FoundDevice(ip: '192.168.178.63', model: 'PNC380', label: 'Hytera PNC380', version: '1.68.0', poc: true),
    FoundDevice(ip: '192.168.178.71', model: 'T320', label: 'Inrico T320', version: '1.66.0', poc: true, via: 'scan'),
  ];

  Future<void> _connect() async {
    List<AdbDevice> usb = [];
    List<EmboPort> embo = [];
    String? adb;
    String scanNote = '';
    String ip = '';
    bool scanning = desk;
    bool netScan = true;
    CpsDiscovery? disc;
    if (app.demo) {
      usb = const [AdbDevice('0A41C7', 'device', 'YM-258'), AdbDevice('R58M31XY', 'unauthorized', 'SM A515F')];
      adb = '/usr/bin/adb';
      scanning = false;
      netScan = env['N8_CPS_SCANNING'] == '1';
      found = netScan ? [demoFound.first] : demoFound;
      ip = '';
    }

    Future<void> scan(void Function(VoidCallback) set) async {
      if (!desk) return;
      set(() => scanning = true);
      // 1.85.0: Embo Zero (T-Embed) am USB – ohne ADB, über die serielle Schnittstelle
      embo = findEmboPorts().take(1).toList();
      try {
        adb = await findAdb(custom: adbPath);
        usb = adb == null ? [] : await Adb(adb!).devices();
        scanNote = adb == null
            ? (embo.isEmpty ? 'ADB nicht gefunden' : '')
            : (usb.isEmpty && embo.isEmpty ? 'Kein Gerät am USB – Kabel und USB-Debugging prüfen' : '');
      } catch (e) {
        scanNote = 'ADB: $e';
      }
      set(() => scanning = false);
    }

    // 1.68.0: Geräte im Netz suchen – die Liste füllt sich, sobald ein Gerät antwortet
    var alive = true;
    Future<void> netFind(void Function(VoidCallback) set) async {
      disc?.stop();
      void safe(VoidCallback f) {
        if (alive) set(f);
      }

      final d = disc = CpsDiscovery();
      safe(() {
        netScan = true;
        found = [];
      });
      d.onFoundList = () => safe(() => found = d.found);
      final list = await d.run();
      if (disc != d) return;
      found = list;
      safe(() => netScan = false);
    }

    var started = false;
    if (!mounted) return;
    await _dialog('Mit Gerät verbinden', desk ? Icons.usb : Icons.wifi_find, (l, set) {
      if (!started && !app.demo) {
        started = true;
        unawaited(scan(set));
        unawaited(netFind(set));
      }
      Widget row(String name, String sub, N8Tone tone, String chip, VoidCallback? go, {IconData? icon}) => Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: l.glassBorder)),
            child: Row(children: [
              if (icon != null) ...[Icon(icon, size: 20, color: l.textDim), const SizedBox(width: 10)],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: l.text)),
                  Text(sub, style: TextStyle(fontSize: 12, color: l.textDim, fontFamily: n8Mono)),
                ]),
              ),
              if (chip.isNotEmpty) ...[N8Chip(chip, small: true, tone: tone), const SizedBox(width: 8)],
              narrow
                  ? IconButton.filled(tooltip: 'Verbinden', onPressed: go, icon: const Icon(Icons.link, size: 20))
                  : N8Button('Verbinden', icon: Icons.link, small: true, kind: N8BtnKind.primary, onPressed: go),
            ]),
          );
      final usbPart = <Widget>[
        SectionHeader('USB', icon: Icons.usb, trailing: scanning ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : null),
        for (final d in usb)
          row(d.model.isEmpty ? 'Android-Gerät' : d.model, 'USB · ${d.serial}', d.ready ? N8Tone.ok : N8Tone.warn, d.stateText,
              d.ready ? () {
                disc?.stop();
                Navigator.pop(context);
                _openUsb(adb!, d);
              } : null),
        for (final e in embo)
          row('Embo Zero (T-Embed)', 'USB · ${e.path}', N8Tone.ok, e.stateText, () {
            disc?.stop();
            Navigator.pop(context);
            _openEmbo(e);
          }, icon: Icons.settings_input_antenna),
        if (scanNote.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(scanNote, style: TextStyle(fontSize: 12.5, color: N8Colors.amber))),
        if (adb == null && !scanning) ...[
          Text('Für Android-Geräte am USB braucht der Client die „Android SDK Platform-Tools“ (ADB) von Google. Ein Embo Zero (T-Embed) geht ohne. Herunterladen, entpacken und hier den Pfad zu adb angeben:',
              style: TextStyle(fontSize: 12.5, color: l.textDim)),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: N8Field(label: 'Pfad zu adb', value: adbPath, mono: true, onChanged: (v) => adbPath = v)),
            const SizedBox(width: 8),
            Padding(padding: const EdgeInsets.only(top: 18), child: N8Button('Platform-Tools laden', icon: Icons.open_in_new, small: true, onPressed: () => launchUrl(Uri.parse('https://developer.android.com/tools/releases/platform-tools')))),
          ]),
        ],
        Align(alignment: Alignment.centerLeft, child: N8Button('Neu suchen', icon: Icons.refresh, small: true, onPressed: scanning ? null : () => scan(set))),
        const SizedBox(height: 12),
      ];
      final netPart = <Widget>[
        SectionHeader(narrow ? 'Im Netz' : 'Im Netz gefunden (WLAN)', icon: Icons.wifi_find,
            trailing: netScan ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : null),
        for (final d in found)
          row(d.title, d.detail, d.poc ? N8Tone.info : N8Tone.plain, d.poc && !narrow ? 'PoC' : '', () {
            disc?.stop();
            Navigator.pop(context);
            _openWlan(d.ip, port: d.port, label: d.name);
          }, icon: d.poc ? Icons.settings_input_antenna : Icons.smartphone),
        if (!netScan && found.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('Kein Gerät gefunden. Am Gerät muss „Programmieren über WLAN erlauben“ an sein (System), und es muss im selben WLAN sein. '
                'Gastnetze lassen Geräte oft nicht miteinander sprechen.', style: TextStyle(fontSize: 12.5, color: N8Colors.amber)),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: N8Button(netScan ? 'Suche läuft …' : 'Neu suchen', icon: Icons.refresh, small: true, onPressed: netScan || app.demo ? null : () => netFind(set)),
        ),
        const SizedBox(height: 12),
        Text('Adresse von Hand', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: l.textDim)),
        const SizedBox(height: 4),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: N8Field(label: 'IP-Adresse des Geräts', hint: 'z. B. 192.168.1.64', value: ip, mono: true, onChanged: (v) => ip = v.trim())),
          const SizedBox(width: 8),
          N8Button('Verbinden', icon: Icons.link, small: true, onPressed: () {
            if (ip.isEmpty) return;
            disc?.stop();
            Navigator.pop(context);
            _openWlan(ip);
          }),
        ]),
      ];
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (desk) ...usbPart,
        ...netPart,
        const SizedBox(height: 10),
        Text(
            desk
                ? 'Am Gerät erscheint „Gerät programmieren?“ – „Erlauben“ wählen und OK drücken. Über WLAN zeigt das Gerät dazu eine PIN.'
                : 'Am Funkgerät erscheint „Gerät programmieren?“ – „Erlauben“ wählen, dann die PIN vom Display hier eingeben. '
                    'FRN- und WLAN-Kennwort gehen nie über WLAN; dafür das Gerät am Rechner per USB programmieren.',
            style: TextStyle(fontSize: 12.5, color: l.textDim)),
      ]);
    });
    alive = false;
    disc?.stop();
    disc = null;
  }

  Future<void> _openUsb(String adbPath, AdbDevice d) async {
    if (app.demo) return;
    final adb = Adb(adbPath);
    setState(() {
      busy = true;
      status = 'Verbinde mit ${d.model} …';
    });
    int? port;
    try {
      if (!d.ready) throw CpsException('${d.model.isEmpty ? d.serial : d.model}: ${d.stateText}');
      if (!await adb.hasClient(d.serial)) throw CpsException('Auf dem Gerät ist der N8 Client nicht installiert.');
      port = await adb.forward(d.serial);
      final ln = CpsLink('http://127.0.0.1:$port', usb: true, label: d.model.isEmpty ? d.serial : d.model)
        ..adbPath = adbPath
        ..serial = d.serial;
      // Client am Gerät nach vorn holen und Display einschalten – die Bestätigung muss man dort sehen
      setState(() => status = 'Hole den N8 Client auf dem Gerät nach vorn …');
      await adb.startClient(d.serial);
      try {
        await ln.waitInfo(max: const Duration(seconds: 25));
      } on CpsException {
        throw CpsException('Der N8 Client auf dem Gerät antwortet nicht. Ist dort Version 1.41 oder neuer installiert und '
            'die App geöffnet?');
      }
      final p = port;
      ln.onClose = () => adb.unforward(d.serial, p);
      await _session(ln);
    } catch (e) {
      if (port != null) await adb.unforward(d.serial, port);
      _say('$e', warn: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// 1.85.0: Embo Zero (T-Embed) am USB-Kabel: Codeplug direkt auf der SD-Karte über das Flipper-RPC.
  Future<void> _openEmbo(EmboPort p) async {
    if (app.demo) return;
    setState(() {
      busy = true;
      status = 'Verbinde mit dem T-Embed …';
    });
    final ln = EmboUsbLink(p.path);
    try {
      await ln.connect(status: (s) {
        if (mounted) setState(() => status = s);
      });
      await ln.readInfo();
      await _session(ln);
    } catch (e) {
      await ln.close();
      _say('$e', warn: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _openWlan(String ip, {int port = 47800, String? label}) async {
    if (app.demo) return;
    setState(() {
      busy = true;
      status = 'Verbinde mit ${label ?? ip} …';
    });
    try {
      final ln = CpsLink('http://$ip:$port', usb: false, label: label == null ? ip : '$label ($ip)');
      await ln.readInfo();
      await _session(ln);
    } catch (e) {
      _say('$e', warn: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _session(CpsLink ln) async {
    setState(() => status = 'Bitte am Gerät „Erlauben“ wählen …');
    final done = await ln.open(Platform.localHostname);
    if (!done) {
      var pin = '';
      var ok = false;
      for (var i = 0; i < 3 && !ok; i++) {
        pin = '';
        var go = false;
        await _dialog('PIN eingeben', Icons.pin_outlined, (l, set) {
          return N8Field(
            label: 'PIN vom Display des Geräts',
            help: 'Steht nach „Erlauben“ groß im Display des Geräts (und in der Mini-Ansicht unter Info). '
                'Bis 1.47.0 stand sie nur im Bestätigungsdialog („PIN …“).',
            value: pin,
            mono: true,
            onChanged: (v) => pin = v,
          );
        }, ok: 'Weiter', onOk: () => go = true);
        if (!go) throw CpsException('Abgebrochen');
        try {
          await ln.pin(pin);
          ok = true;
        } on CpsException catch (e) {
          if (!e.message.contains('PIN falsch')) rethrow;
          _say('PIN falsch', warn: true);
        }
      }
      if (!ok) throw CpsException('PIN dreimal falsch');
    }
    final r = await ln.read();
    setState(() {
      link = ln;
      onDevice = r;
      cp = Codeplug.decode(r.encode());
      if (cp.keys.isEmpty) cp.keys = defaultKeysFor('${ln.info['model']}');
      profileName = '';
      dirty = false;
      page = 'device';
      wState = null;
      wNets = null;
      wMsg = '';
    });
    _say('Verbunden mit ${ln.label} – Codeplug gelesen');
    unawaited(_wifiLoad());
  }

  Future<void> _disconnect() async {
    await link?.close();
    setState(() {
      link = null;
      wState = null;
      wNets = null;
      wMsg = '';
    });
    _say('Getrennt');
  }

  Future<void> _read() async {
    final ln = link;
    if (ln == null || app.demo) return;
    setState(() => busy = true);
    try {
      final r = await ln.read();
      setState(() {
        onDevice = r;
        cp = Codeplug.decode(r.encode());
        dirty = false;
      });
      _say('Codeplug vom Gerät gelesen');
    } catch (e) {
      _say('Lesen: $e', warn: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _write() async {
    final ln = link;
    if (ln == null) return;
    final diff = cp.diff(onDevice ?? Codeplug());
    if (!ln.sendsPassword && (cp.password ?? '').isNotEmpty) diff['FRN-Konto'] = '${diff['FRN-Konto'] ?? 'unverändert'} · Kennwort nur über USB';
    var writing = app.demo && env['N8_CPS_DIALOG'] == 'write';
    if (!mounted) return;
    await _dialog('Aufs Gerät schreiben', Icons.upload_outlined, (l, set) {
      Widget line(String t, String? v) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Icon(v != null ? Icons.change_circle_outlined : Icons.check_circle_outline, size: 16, color: v != null ? N8Colors.amber : l.textFaint),
              const SizedBox(width: 8),
              Expanded(child: Text(t, style: TextStyle(color: l.text))),
              Text(v ?? 'unverändert', style: TextStyle(fontSize: 12.5, color: l.textDim)),
            ]),
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Unterschiede zu „${ln.info['alias']?.toString().isNotEmpty == true ? ln.info['alias'] : ln.label}“:', style: TextStyle(color: l.textDim)),
        const SizedBox(height: 8),
        for (final t in ['FRN-Konto', 'Server', 'Kanäle', 'Tasten', 'Drehknopf', 'Anzeige', 'System', 'Startbildschirm'])
          if (diff.containsKey(t) || t != 'Startbildschirm') line(t, diff[t]),
        const SizedBox(height: 12),
        if (writing) ...[
          ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(minHeight: 8, backgroundColor: l.inputBg, color: l.accent)),
          const SizedBox(height: 6),
        ],
        Text('Der bisherige Stand wird auf dem Gerät gesichert („Letzten Stand zurückholen“).', style: TextStyle(fontSize: 12.5, color: l.textDim)),
      ]);
    }, ok: 'Schreiben', onOk: () async {
      if (app.demo) return;
      setState(() {
        busy = true;
        status = 'Schreibe aufs Gerät …';
      });
      try {
        await ln.write(cp);
        onDevice = await ln.read();
        setState(() => dirty = false);
        _say('Aufs Gerät geschrieben');
      } catch (e) {
        _say('Schreiben: $e', warn: true);
      } finally {
        if (mounted) setState(() => busy = false);
      }
    });
  }

  Future<void> _undo() async {
    final ln = link;
    if (ln == null || app.demo) return;
    setState(() => busy = true);
    try {
      await ln.undo();
      final r = await ln.read();
      setState(() {
        onDevice = r;
        cp = Codeplug.decode(r.encode());
        dirty = false;
      });
      _say('Letzter Stand wiederhergestellt');
    } catch (e) {
      _say('Zurückholen: $e', warn: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Tasten lernen: das Gerät meldet jede gedrückte Taste. [target] 'encoder' = die ersten zwei Ereignisse sind rechts/links.
  Future<void> _learn(String? target) async {
    final ln = link;
    if (ln == null) return;
    final seen = <(int, String)>[];
    if (app.demo) seen.addAll(const [(230, 'key'), (301, 'key'), (131, 'key'), (132, 'key'), (286, 'key')]);
    var n = 0;
    var active = true;
    void Function(VoidCallback)? setD;
    Future<void> poll() async {
      try {
        await ln.learn(true);
        while (active && mounted) {
          final (nn, ks) = await ln.keys(n);
          n = nn;
          if (ks.isNotEmpty) setD?.call(() => seen.addAll(ks));
        }
      } catch (e) {
        if (active) _say('Tasten lernen: $e', warn: true);
      }
    }

    if (!app.demo) unawaited(poll());
    if (!mounted) return;
    await _dialog(target == 'encoder' ? 'Drehknopf lernen' : 'Tasten lernen', Icons.touch_app_outlined, (l, set) {
      setD = set;
      final known = {for (final k in cp.keys) k.code: k.name};
      final enc = cp.encoder;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          target == 'encoder'
              ? 'Knopf am Gerät einen Schritt nach rechts drehen, dann einen nach links.'
              : 'Am Gerät nacheinander die Tasten drücken. Jede erscheint hier mit ihrem Code. Während des Lernens sind die Tasten am Gerät ohne Funktion.',
          style: TextStyle(color: l.textDim),
        ),
        const SizedBox(height: 12),
        if (seen.isEmpty) Text('Warte auf Tasten …', style: TextStyle(color: l.textFaint)),
        for (final (code, src) in seen.reversed.toSet().take(8))
          Container(
            margin: const EdgeInsets.only(bottom: 5),
            padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: known.containsKey(code) || code == enc.cw || code == enc.ccw ? null : l.accentSoft,
              border: Border.all(color: known.containsKey(code) ? l.glassBorder : l.accentBorder),
            ),
            child: Row(children: [
              SizedBox(width: 70, child: Text(src == 'scroll' ? 'Rad ${code > 0 ? '→' : '←'}' : keyCodeLabel(code), style: TextStyle(fontFamily: n8Mono, fontWeight: FontWeight.w800, color: l.accent))),
              Expanded(
                child: Text(
                  src == 'scroll'
                      ? 'Drehknopf als Scrollrad'
                      : (known[code] ?? (code == enc.cw ? 'Drehknopf rechts' : (code == enc.ccw ? 'Drehknopf links' : 'neu – noch nicht belegt'))),
                  style: TextStyle(color: l.text),
                ),
              ),
              if (src != 'scroll' && target != 'encoder' && !known.containsKey(code))
                N8Button('Übernehmen', icon: Icons.add, small: true, onPressed: () {
                  edit(() => cp.keys = [...cp.keys, KeySlot(code, 'Taste ${keyCodeLabel(code)}', 'none')]);
                  set(() {});
                }),
            ]),
          ),
      ]);
    }, ok: 'Fertig', onOk: () {
      if (target == 'encoder') {
        final e = cp.encoder;
        final scroll = seen.any((k) => k.$2 == 'scroll');
        final codes = [for (final k in seen) if (k.$2 != 'scroll') k.$1];
        if (scroll) {
          e
            ..cw = 0
            ..ccw = 0;
        } else if (codes.length >= 2) {
          e
            ..cw = codes[0]
            ..ccw = codes[1];
        }
        edit(() => cp.encoder = e..enabled = true);
      }
    });
    active = false;
    if (!app.demo) unawaited(ln.learn(false).catchError((_) {}));
  }

  // ------------------------------------------------------------ Dialog-Rahmen
  Future<void> _dialog(
    String title,
    IconData icon,
    Widget Function(N8Look l, void Function(VoidCallback) set) body, {
    String? ok,
    FutureOr<void> Function()? onOk,
    Widget? extra,
  }) =>
      showDialog<void>(
        context: context,
        builder: (c) => StatefulBuilder(builder: (c, set) {
          final l = N8Scope.of(c);
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600, maxHeight: 640),
              child: Material(
                color: Colors.transparent,
                child: Glass(
                  color: l.popupBg,
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Icon(icon, color: l.accent),
                      const SizedBox(width: 10),
                      Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: l.text)),
                    ]),
                    const SizedBox(height: 14),
                    Flexible(child: SingleChildScrollView(child: body(l, set))),
                    const SizedBox(height: 16),
                    Row(children: [
                      ?extra,
                      const Spacer(),
                      N8Button(ok == null ? 'Schließen' : 'Abbrechen', small: true, onPressed: () => Navigator.pop(c)),
                      if (ok != null) ...[
                        const SizedBox(width: 8),
                        N8Button(ok, small: true, kind: N8BtnKind.primary, onPressed: () {
                          Navigator.pop(c);
                          onOk?.call();
                        }),
                      ],
                    ]),
                  ]),
                ),
              ),
            ),
          );
        }),
      );
}

/// Vorführ-Codeplug (Screenshots, N8_DEMO=1): ELINK YM-258 mit Seitentasten und Drehknopf.
Codeplug demoCodeplug() {
  final st = AppSettings()
    ..account.callsign = 'DL1ABC'
    ..account.opName = 'Max'
    ..account.email = 'max@example.org'
    ..account.city = 'Musterstadt - Mitte'
    ..account.description = 'YM-258 Auto'
    ..deviceAlias = 'YM-258 Auto'
    ..autoConnect = true
    ..miniView = 'on'
    ..channels = [
      Channel('N8 Lobby', 0, 'Lobby'),
      Channel('N8 Technik', 0, 'Technik'),
      Channel('N8 Nacht', 0, 'Nachtschicht'),
      Channel('N8 Test', 0, 'Echo-Test', skip: true),
      Channel('DE Hessen', 1, 'Hessen'),
    ]
    ..keyMap = [
      KeySlot(228, 'PTT (seitlich)', 'ptt'),
      KeySlot(230, 'Seitentaste 1', 'status', long: 'lock'),
      KeySlot(301, 'Seitentaste 2', 'lastHeard', long: 'torch'),
      KeySlot(381, 'Orange Taste', 'chHome', long: 'connect'),
      KeySlot(17, 'Stern *', 'mute', long: 'none'),
    ]
    ..encoder = EncoderCfg(enabled: true, cw: 131, ccw: 132, confirm: 'delay', delayMs: 1200);
  st.servers = [ServerProfile(name: 'Auf der NachtSchicht'), ServerProfile(name: 'FRN Hessen', host: 'frn-hessen.example.net', backupHost: '')];
  return Codeplug.fromSettingsJson(st.toJson(), device: {
    'app': 'N8 Client',
    'version': '1.47.0',
    'vendor': 'ELINK',
    'model': 'YM-258',
    'android': '8.1',
    'display': {'widthPx': 160, 'heightPx': 128, 'density': .75, 'densityDpi': 120, 'xdpi': 112.0, 'ydpi': 112.0, 'label': '160 × 128 px · 120 dpi · 1,8″', 'class': 'mini'},
    'poc': true,
    'mini': true,
    'alias': 'YM-258 Auto',
  });
}

/// Kompaktes Eingabefeld für Tabellenzellen.
class _CellField extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChanged;
  final bool mono, digits;
  final String? hint;
  final int? max;
  const _CellField({required this.value, required this.onChanged, this.mono = false, this.hint, this.max, this.digits = false});
  @override
  State<_CellField> createState() => _CellFieldState();
}

class _CellFieldState extends State<_CellField> {
  late final _c = TextEditingController(text: widget.value);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return TextField(
      controller: _c,
      onChanged: widget.onChanged,
      inputFormatters: [
        if (widget.max != null) LengthLimitingTextInputFormatter(widget.max),
        if (widget.digits) FilteringTextInputFormatter.digitsOnly,
      ],
      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: l.text, fontFamily: widget.mono ? n8Mono : l.family),
      cursorColor: l.accent,
      decoration: InputDecoration(
        isDense: true,
        hintText: widget.hint,
        hintStyle: TextStyle(color: l.textFaint),
        filled: true,
        fillColor: l.inputBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: l.glassBorder)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: l.accent, width: 1.3)),
      ),
    );
  }
}

/// Kompakte Auswahl für Tabellenzellen.
class _MiniSelect<T> extends StatelessWidget {
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;
  const _MiniSelect({super.key, required this.value, required this.items, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(color: l.inputBg, borderRadius: BorderRadius.circular(9), border: Border.all(color: l.glassBorder)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          isExpanded: true,
          isDense: true,
          value: items.any((e) => e.$1 == value) ? value : null,
          dropdownColor: l.popupBg,
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: l.text, fontFamily: l.family),
          items: [for (final (v, t) in items) DropdownMenuItem(value: v, child: Text(t, overflow: TextOverflow.ellipsis))],
          onChanged: (v) => v == null ? null : onChanged(v),
        ),
      ),
    );
  }
}

/// Schematische Ansicht des ELINK YM-258: Seitentasten links, Drehknopf und orange Taste oben.
/// Ein Klick auf eine Taste wählt sie in der Liste aus.
class DeviceSketch extends StatelessWidget {
  final List<KeySlot> keys;
  final int selected;
  final String channel;
  final ValueChanged<int> onSelect;
  const DeviceSketch({super.key, required this.keys, required this.selected, required this.channel, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    int idx(int code) => keys.indexWhere((k) => k.code == code);
    Widget key(int code, double x, double y, double w, double h, {double r = 6, Color? color, String? text}) {
      final i = idx(code);
      final on = i == selected && i >= 0;
      return Positioned(
        left: x,
        top: y,
        width: w,
        height: h,
        child: GestureDetector(
          onTap: i < 0 ? null : () => onSelect(i),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? l.accent : (color ?? const Color(0xFF2A3146)),
              borderRadius: BorderRadius.circular(r),
              border: Border.all(color: on ? Colors.white : (i >= 0 ? Colors.white54 : Colors.white24)),
              boxShadow: on ? [BoxShadow(color: l.accent.withValues(alpha: .6), blurRadius: 12)] : null,
            ),
            child: text == null ? null : Text(text, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
          ),
        ),
      );
    }

    Widget box(Color c, double r, {Color? border}) =>
        Container(decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(r), border: border == null ? null : Border.all(color: border)));
    Widget label(String t, double right, double y) => Positioned(right: 280 - right, top: y, child: Text(t, style: TextStyle(fontSize: 10.5, color: l.textDim)));
    final sel = selected >= 0 && selected < keys.length ? keys[selected] : null;
    return Column(children: [
      SizedBox(
        width: 280,
        height: 420,
        child: Stack(children: [
          Positioned(left: 158, top: 8, width: 20, height: 50, child: box(const Color(0xFF1B2030), 6)),
          Positioned(
            left: 112,
            top: 22,
            width: 34,
            height: 38,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white30),
                gradient: const LinearGradient(colors: [Color(0xFF4B546E), Color(0xFF262C3D)]),
              ),
              child: const Icon(Icons.sync, size: 18, color: Colors.white70),
            ),
          ),
          key(381, 186, 40, 34, 18, r: 5, color: const Color(0xFFE8731A)),
          Positioned(left: 88, top: 56, width: 148, height: 352, child: box(const Color(0xFF151A28), 22, border: Colors.white24)),
          Positioned(
            left: 100,
            top: 74,
            width: 124,
            height: 99,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: const Color(0xFF05070D), borderRadius: BorderRadius.circular(4), border: Border.all(color: Colors.white24)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('CH01', style: TextStyle(fontSize: 9, fontFamily: n8Mono, color: l.accent, fontWeight: FontWeight.w800)),
                Text(channel, maxLines: 1, overflow: TextOverflow.clip, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
                const Spacer(),
                const Text('QRV', style: TextStyle(fontSize: 9, color: Colors.white60)),
              ]),
            ),
          ),
          key(82, 102, 186, 34, 18, text: 'M'),
          key(4, 188, 186, 34, 18, text: '↩'),
          key(5, 102, 211, 34, 18, color: const Color(0xFF1E6B3A)),
          key(6, 188, 211, 34, 18, color: const Color(0xFF6B1E1E)),
          Positioned(left: 143, top: 186, width: 38, height: 43, child: box(const Color(0xFF2A3146), 10, border: Colors.white24)),
          for (var r = 0; r < 4; r++)
            for (var c = 0; c < 3; c++)
              key(const [[8, 9, 10], [11, 12, 13], [14, 15, 16], [17, 7, 18]][r][c], 106 + c * 40.0, 242 + r * 34.0, 34, 26,
                  color: const Color(0xFF232A3C), text: const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9'], ['*', '0', '#']][r][c]),
          key(228, 76, 118, 14, 70, r: 4, color: const Color(0xFF39425A)),
          key(230, 76, 198, 14, 30, r: 4),
          key(301, 76, 236, 14, 30, r: 4),
          label('PTT', 70, 146),
          label('Seite 1', 70, 206),
          label('Seite 2', 70, 244),
          Positioned(left: 108, top: 4, child: Text('Drehknopf', style: TextStyle(fontSize: 10.5, color: l.textDim))),
          Positioned(left: 186, top: 22, child: Text('Orange', style: TextStyle(fontSize: 10.5, color: l.textDim))),
        ]),
      ),
      const SizedBox(height: 6),
      Text(sel == null ? 'Taste anklicken' : '${sel.name} · Code ${keyCodeLabel(sel.code)}', style: TextStyle(fontSize: 12.5, color: l.textDim)),
    ]);
  }
}
