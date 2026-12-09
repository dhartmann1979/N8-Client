// Mini-Ansicht (1.39.0) für PoC-Funkgeräte mit sehr kleinem Display ohne Touch – Vorbild ELINK YM-258 mit
// 1,77″-Display 160×128 (quer). Alles ist mit den Gerätetasten bedienbar und passt ohne Blättern auf das Display:
//
//   ◀ ▶        Seite wechseln: Funk · Gehört · Räume · Stationen
//   ▲ ▼        Funk: Lautstärke · Listen: Auswahl
//   OK         Funk: Menü · Räume: Raum wechseln · Menü: ausführen
//   Menü/Soft-L Menü öffnen/schließen        Zurück/Soft-R  Menü schließen bzw. zur Funk-Seite
//   1–4        Seite direkt                   *              Betriebsart QRV → QRL → QRT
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
import '../../core/stats.dart';
import '../../frn/frn_client.dart';
import '../../theme/n8_theme.dart';
import '../widgets/n8_widgets.dart';

/// Seiten der Mini-Ansicht.
const miniPages = ['Funk', 'Gehört', 'Räume', 'Stationen'];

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
  String? menu; // null = zu, 'main' = Hauptmenü, 'apps' = App-Liste, 'konto' = FRN-Konto
  String? edit; // Konto-Feld, das gerade bearbeitet wird
  final TextEditingController _text = TextEditingController();
  List<(String, String)> apps = const [];
  String toast = '';
  DateTime _toastAt = DateTime(0);
  Timer? _tick;
  final FocusNode _focus = FocusNode(debugLabel: 'mini');

  AppController get app => widget.app;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    app.onNavKey = _nav;
    app.onHomeKey = _home;
    unawaited(app.setMiniKeys(true));
    // Vorführung/Screenshots: N8_MINI_MENU=main|apps, N8_MINI_PAGE=0–3
    if (app.demo) {
      final m = Platform.environment['N8_MINI_MENU'] ?? '';
      if (m == 'main') menu = 'main';
      if (m == 'apps') unawaited(_openApps());
      if (m == 'konto') _openKonto();
      if (m == 'edit') _startEdit('callsign');
      page = int.tryParse(Platform.environment['N8_MINI_PAGE'] ?? '') ?? page;
      sel = int.tryParse(Platform.environment['N8_MINI_SEL'] ?? '') ?? (page == 2 ? math.max(0, app.rooms.indexOf(app.currentRoom)) : 0);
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
      _Item('Raum wechseln', Icons.meeting_room_outlined, () => _goto(2)),
      _Item('Betriebsart: ${app.qCode}', Icons.tune, _cycleStatus),
      _Item('Lautstärke ${(app.settings.rxVolume * 100).round()} %', Icons.volume_up_outlined, () => _volume(.1)),
      if (app.homeDefault || app.demo) _Item('Apps', Icons.apps, _openApps),
      _Item(
        app.homeDefault ? 'Startbildschirm: aktiv' : 'Als Startbildschirm',
        Icons.home_outlined,
        () => app.homeOffered || app.homeDefault ? app.openHomeSettings() : app.setHomeApp(true),
      ),
      if (app.homeOffered && !app.homeDefault) _Item('Startbildschirm aus', Icons.home_work_outlined, () => app.setHomeApp(false)),
      if (app.settings.account.complete || app.demo) _Item('FRN-Konto', Icons.person_outline, _openKonto),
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
    ('city', 'Ort - Locator'),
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
    sel = page == 2 ? math.max(0, app.rooms.indexOf(app.currentRoom)) : 0;
    top = 0;
  }

  int _count() {
    if (menu == 'main') return _menuItems().length;
    if (menu == 'apps') return apps.length;
    if (menu == 'konto') return _fields.length + 1;
    return switch (page) {
      1 => _heard().length,
      2 => app.rooms.length,
      3 => app.stations.length,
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
            _volume(d * .1);
          } else if (n > 0) {
            sel = (sel + d) % n;
            if (sel < 0) sel += n;
          }
        case 'left' || 'right':
          if (menu != null) {
            if (k == 'left') menu = menu == 'apps' || menu == 'konto' ? 'main' : null;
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
          if (menu == 'apps' || menu == 'konto') {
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
        case 'd1' || 'd2' || 'd3' || 'd4':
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
        if (!app.settings.account.complete && !app.demo) {
          _openKonto();
        } else {
          menu = 'main';
          sel = 0;
          top = 0;
        }
      case 2:
        if (sel < app.rooms.length) {
          final r = app.rooms[sel];
          if (r != app.currentRoom) {
            unawaited(app.switchRoom(r));
            _say('Raum $r');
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
                      padding: EdgeInsets.fromLTRB(4 * k, 2 * k, 4 * k, 1 * k),
                      child: edit != null
                          ? _editor(l, k)
                          : (menu != null
                                ? _list(l, k, switch (menu) {
                                    'apps' => 'APPS',
                                    'konto' => 'FRN-KONTO',
                                    _ => 'MENÜ',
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

  Widget _header(N8Look l, double k, bool tx) {
    final frn = app.frn;
    final online = frn.online || app.demo;
    final dot = online
        ? N8Colors.green
        : (frn.state == FrnState.connecting || frn.state == FrnState.loggingIn ? N8Colors.amber : (frn.state == FrnState.error ? N8Colors.red : N8Colors.grey));
    final now = DateTime.now();
    final clock = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    return Container(
      height: 15 * k,
      padding: EdgeInsets.symmetric(horizontal: 4 * k),
      color: tx ? const Color(0xFFFF2DD1).withValues(alpha: .35) : (l.light ? Colors.black.withValues(alpha: .06) : Colors.white.withValues(alpha: .07)),
      child: Row(
        children: [
          Container(
            width: 6 * k,
            height: 6 * k,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          SizedBox(width: 3 * k),
          Expanded(
            child: Text(
              app.currentRoom.isEmpty ? 'N8 Client' : app.currentRoom,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10 * k, fontWeight: FontWeight.w700),
            ),
          ),
          if (app.settings.status != 0) ...[
            Text(
              app.qCode,
              style: TextStyle(fontSize: 9 * k, fontWeight: FontWeight.w800, color: app.qrt ? N8Colors.red : N8Colors.amber),
            ),
            SizedBox(width: 3 * k),
          ],
          Text(
            clock,
            style: TextStyle(fontFamily: n8Mono, fontSize: 9.5 * k, color: l.textDim),
          ),
        ],
      ),
    );
  }

  Widget _footer(N8Look l, double k) {
    final showToast = toast.isNotEmpty && DateTime.now().difference(_toastAt).inSeconds < 3;
    final String left;
    if (showToast) {
      left = toast;
    } else if (menu != null) {
      left = 'OK wählen · ◀ zurück';
    } else {
      left = switch (page) {
        0 => app.frn.online || app.demo ? '${app.stations.length} Stat. · OK Menü' : 'OK Menü',
        2 => 'OK = Raum wechseln',
        _ => '▲▼ blättern',
      };
    }
    return Container(
      height: 13 * k,
      padding: EdgeInsets.symmetric(horizontal: 4 * k),
      color: l.light ? Colors.black.withValues(alpha: .05) : Colors.white.withValues(alpha: .05),
      child: Row(
        children: [
          Expanded(
            child: Text(
              left,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 8.5 * k, color: showToast ? N8Colors.amber : l.textDim, fontWeight: showToast ? FontWeight.w700 : FontWeight.w400),
            ),
          ),
          if (menu == null)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < miniPages.length; i++)
                  Container(
                    width: (i == page ? 9 : 4) * k,
                    height: 4 * k,
                    margin: EdgeInsets.only(left: 2 * k),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(2 * k), color: i == page ? l.accent : l.textFaint),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  static String _mmss(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  static String _hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Widget _page(N8Look l, double k, bool tx) => switch (page) {
    1 => _list(l, k, 'ZULETZT GEHÖRT'),
    2 => _list(l, k, 'RÄUME'),
    3 => _list(l, k, 'IM RAUM · ${app.stations.length}'),
    _ => _funk(l, k, tx),
  };

  Widget _funk(N8Look l, double k, bool tx) {
    final frn = app.frn;
    final online = frn.online || app.demo;
    const txCol = Color(0xFFFF2DD1);
    final big = TextStyle(fontFamily: n8Mono, fontSize: 19 * k, fontWeight: FontWeight.w800, height: 1.05);
    final small = TextStyle(fontSize: 9.5 * k, color: l.textDim);
    Widget meter(bool tx) => app.demo
        ? LevelMeter(onLcd: false, fixed: tx ? -12 : -16, height: 6 * k, segments: 14)
        : LevelMeter(onLcd: false, read: tx ? app.audio.mic.current : app.audio.rx.current, height: 6 * k, segments: 14);

    final List<Widget> lines;
    Color? frame;
    if (tx) {
      final dur = app.txStart == null ? Duration.zero : DateTime.now().difference(app.txStart!);
      frame = txCol;
      lines = [
        Text('SENDET', style: big.copyWith(color: const Color(0xFFFF7AE4), letterSpacing: 1.5)),
        Text(
          '${app.settings.account.callsign} · ${_mmss(dur)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: small.copyWith(color: l.text),
        ),
        SizedBox(height: 4 * k),
        meter(true),
      ];
    } else if (!app.settings.account.complete && !app.demo) {
      lines = [Text('Kein Konto', style: big.copyWith(fontSize: 15 * k)), Text('OK: FRN-Konto einrichten', style: small)];
    } else if (!online) {
      final busy = frn.state == FrnState.connecting || frn.state == FrnState.loggingIn;
      lines = [
        Text(
          busy ? (frn.state == FrnState.loggingIn ? 'Anmeldung' : 'Verbinde …') : (frn.state == FrnState.error ? 'Abgelehnt' : 'Getrennt'),
          style: big.copyWith(fontSize: 15 * k, color: frn.state == FrnState.error ? N8Colors.red : null),
        ),
        Text(busy ? app.settings.server.label : 'OK › Verbinden', maxLines: 2, overflow: TextOverflow.ellipsis, style: small),
      ];
    } else if (app.talker != null) {
      final t = app.talker!;
      final st = t.station;
      final dur = DateTime.now().difference(t.start);
      frame = const Color(0xFF8CC4FF);
      lines = [
        Text(
          t.callsign,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: big.copyWith(color: const Color(0xFF8CC4FF)),
        ),
        Text(
          [if (t.name.isNotEmpty) t.name, if ((st?.city ?? '').isNotEmpty) st!.city].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: small.copyWith(color: l.text),
        ),
        SizedBox(height: 3 * k),
        Row(
          children: [
            Expanded(child: meter(false)),
            SizedBox(width: 4 * k),
            Text(
              _mmss(dur),
              style: TextStyle(fontFamily: n8Mono, fontSize: 9 * k, color: l.textDim),
            ),
          ],
        ),
      ];
    } else {
      final last = _heard().where((r) => !r.tx).firstOrNull;
      lines = [
        Text(
          app.pttLocked ? app.qCode : 'Bereit',
          style: big.copyWith(color: app.pttLocked ? N8Colors.amber : N8Colors.green, fontSize: 17 * k),
        ),
        Text(app.pttLocked ? 'PTT gesperrt · * ändern' : 'PTT-Taste drücken', style: small),
        if (last != null) ...[
          SizedBox(height: 3 * k),
          Text('Zuletzt ${last.callsign} ${_hhmm(last.start)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
        ],
      ];
    }
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 5 * k, vertical: 3 * k),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6 * k),
        color: frame?.withValues(alpha: tx ? .20 : .10),
        border: frame == null ? null : Border.all(color: frame.withValues(alpha: .7), width: 1),
      ),
      child: LayoutBuilder(
        builder: (_, c) => FittedBox(
          // falls die Schrift größer eingestellt ist: verkleinern statt überlaufen
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: c.maxWidth,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: lines),
          ),
        ),
      ),
    );
  }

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
    final rowH = 14.0 * k;
    final rows = <(String, String, Color?, bool)>[]; // links, rechts, Farbe, aktiv
    final List<_Item> items = menu == 'main' ? _menuItems() : const [];
    if (menu == 'main') {
      for (final it in items) {
        rows.add((it.label, '', it.color, false));
      }
    } else if (menu == 'apps') {
      for (final a in apps) {
        rows.add((a.$1, '', null, false));
      }
    } else if (menu == 'konto') {
      for (final f in _fields) {
        final v = _get(f.$1);
        rows.add((
          f.$2,
          f.$1 == 'password' ? (v.isEmpty ? '–' : '••••') : (v.isEmpty ? '–' : v),
          v.isEmpty && f.$1 != 'city' && f.$1 != 'country' ? N8Colors.amber : null,
          false,
        ));
      }
      rows.add((app.settings.account.complete ? 'Fertig › Verbinden' : 'Fertig', '', app.settings.account.complete ? N8Colors.green : null, false));
    } else if (page == 1) {
      for (final r in _heard()) {
        rows.add(('${r.tx ? '▲' : '▼'} ${r.callsign}', '${_mmss(r.duration)} ${_hhmm(r.start)}', r.tx ? const Color(0xFFFF7AE4) : null, false));
      }
    } else if (page == 2) {
      for (final r in app.rooms) {
        final n = app.roomInfo[r]?.clients;
        rows.add((r, n == null ? '' : '$n', null, r == app.currentRoom));
      }
    } else if (page == 3) {
      for (final s in app.stations) {
        rows.add((s.callsign, s.city, null, app.talker?.station?.id == s.id));
      }
    }
    final selectable = menu != null || page == 2 || page == 3 || page == 1;
    return LayoutBuilder(
      builder: (_, c) {
        final capH = 11.0 * k;
        final visible = math.max(1, ((c.maxHeight - capH) / rowH).floor());
        if (sel >= rows.length) sel = math.max(0, rows.length - 1);
        if (sel < top) top = sel;
        if (sel >= top + visible) top = sel - visible + 1;
        top = top.clamp(0, math.max(0, rows.length - visible));
        final more = rows.length > visible;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: capH,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: TextStyle(fontSize: 8 * k, fontWeight: FontWeight.w700, letterSpacing: .6, color: l.textDim),
                    ),
                  ),
                  if (more)
                    Text(
                      '${sel + 1}/${rows.length}',
                      style: TextStyle(fontFamily: n8Mono, fontSize: 8 * k, color: l.textFaint),
                    ),
                ],
              ),
            ),
            if (rows.isEmpty)
              SizedBox(
                height: rowH,
                child: Text(
                  page == 1 ? 'Noch kein Durchgang' : 'Keine Einträge',
                  style: TextStyle(fontSize: 9.5 * k, color: l.textDim),
                ),
              ),
            for (var i = top; i < math.min(rows.length, top + visible); i++)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() {
                  sel = i;
                  if (menu != null || page == 2) _ok();
                }),
                child: Container(
                  height: rowH,
                  padding: EdgeInsets.symmetric(horizontal: 3 * k),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(3 * k), color: selectable && i == sel ? l.accent.withValues(alpha: .32) : null),
                  child: Row(
                    children: [
                      if (menu == 'main' && i < items.length) ...[
                        Icon(items[i].icon, size: 10 * k, color: items[i].color ?? l.textDim),
                        SizedBox(width: 3 * k),
                      ],
                      if (rows[i].$4) ...[Icon(Icons.circle, size: 5 * k, color: N8Colors.green), SizedBox(width: 2 * k)],
                      Expanded(
                        child: Text(
                          rows[i].$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: menu == null && page != 2 ? n8Mono : null,
                            fontSize: 9.5 * k,
                            fontWeight: i == sel || rows[i].$4 ? FontWeight.w700 : FontWeight.w500,
                            color: rows[i].$3 ?? l.text,
                          ),
                        ),
                      ),
                      if (rows[i].$2.isNotEmpty && rows[i].$2.length <= 4)
                        Text(
                          rows[i].$2,
                          style: TextStyle(fontFamily: n8Mono, fontSize: 8.5 * k, color: l.textDim),
                        )
                      else if (rows[i].$2.isNotEmpty)
                        Flexible(
                          child: Padding(
                            padding: EdgeInsets.only(left: 3 * k),
                            child: Text(
                              rows[i].$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: n8Mono, fontSize: 8.5 * k, color: l.textDim),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
