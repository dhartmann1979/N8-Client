// Android Auto (1.83.0): Einstellungen mit Live-Vorschau.
//
// Die Vorschau zeigt den Bildschirm so, wie Android Auto ihn aufbaut: links die Leiste des Fahrzeugs, daneben das
// Funkbild des Clients (genau das Bild, das ins Auto geht), Titel, Play/Pause und die eingestellten Knöpfe –
// bzw. die Listen im Menü. Knöpfe und Listen zeichnet im Auto das Fahrzeug selbst (Schrift und Form können dort etwas
// anders aussehen), das Funkbild ist 1:1.

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/car_auto.dart';
import '../../core/car_bridge.dart';
import '../../frn/frn_client.dart';
import '../../theme/n8_theme.dart';
import '../widgets/car_art.dart';
import '../widgets/n8_widgets.dart';

/// Vorschau-Zustände.
const _previewStates = <(String, String)>[('live', 'Live'), ('idle', 'Bereit'), ('rx', 'Empfang'), ('tx', 'Senden'), ('offline', 'Getrennt')];

/// Beispiel-Inhalt für die Vorschau (Bereit / Empfang / Senden / Getrennt).
CarSnapshot carSample(String state, {String own = 'DL0NAC'}) {
  final now = DateTime(2026, 12, 18, 14, 5);
  return switch (state) {
    'tx' => CarSnapshot(
        radio: CarRadio.tx, channelLabel: 'OV Rhein', channelNo: 3, channelCount: 12, server: 'N8schicht', call: own, //
        elapsed: const Duration(seconds: 9), level: .62, last: 'DL1ABC · 14:04', stations: 7, now: now, own: own),
    'idle' => CarSnapshot(
        radio: CarRadio.idle, channelLabel: 'OV Rhein', channelNo: 3, channelCount: 12, server: 'N8schicht', //
        last: 'DL1ABC · 14:04', stations: 7, now: now, own: own),
    'offline' => CarSnapshot(radio: CarRadio.offline, channelLabel: 'OV Rhein', channelNo: 3, channelCount: 12, server: 'N8schicht', now: now, own: own),
    _ => CarSnapshot(
        radio: CarRadio.rx, channelLabel: 'OV Rhein', channelNo: 3, channelCount: 12, server: 'N8schicht', call: 'DL1ABC', //
        name: 'Peter · Berlin', elapsed: const Duration(seconds: 14), level: .74, last: 'DO2XYZ · 14:03', stations: 7, now: now, own: own),
  };
}

/// Beispiel-Listen für die Vorschau.
Map<String, List<CarItem>> carSampleLists(List<String> tabs) => {
      for (final t in tabs)
        t: switch (t) {
          'channels' => const [
              CarItem('ch:0', '1 · N8schicht', '12 Stationen', 'channel'),
              CarItem('ch:1', '2 · Bayern', '4 Stationen', 'channel'),
              CarItem('ch:2', '3 · OV Rhein', 'aktiv · 7 Stationen', 'channel_on'),
              CarItem('ch:3', '4 · Notfunk', '1 Station', 'channel'),
              CarItem('ch:4', '5 · Test', '0 Stationen', 'channel'),
            ],
          'rooms' => const [
              CarItem('room:a', 'Lobby', '18 Stationen', 'room'),
              CarItem('room:b', 'OV Rhein', 'aktiv · 7 Stationen', 'channel_on'),
              CarItem('room:c', 'Technik', '3 Stationen', 'room'),
            ],
          'stations' => const [
              CarItem('st:1', 'DL1ABC', 'Peter · Berlin', 'station_talk', playable: false),
              CarItem('st:2', 'DO2XYZ', 'Anna · Köln', 'station', playable: false),
              CarItem('st:3', 'DK7QW', 'Jens · Bonn', 'station', playable: false),
              CarItem('st:4', 'DM5RT', 'Uwe · Mainz', 'station', playable: false),
            ],
          _ => const [
              CarItem('h:1', 'DL1ABC', '14:04 · Peter · 22 s', 'heard', playable: false),
              CarItem('h:2', 'DO2XYZ', '14:03 · Anna · 41 s', 'heard', playable: false),
              CarItem('h:3', 'DK7QW', '13:58 · Jens · 9 s', 'heard', playable: false),
            ],
        },
    };

/// Symbol je Knopf/Listeneintrag (dieselben Zeichen wie die Android-Symbole des Dienstes).
IconData carIcon(String id) => switch (id) {
      'ptt' => Icons.mic_rounded,
      'ptt_on' => Icons.stop_circle_rounded,
      'status_qrv' => Icons.sensors_rounded,
      'status_qrl' => Icons.hearing_rounded,
      'status_qrt' => Icons.do_not_disturb_on_rounded,
      'home' => Icons.home_rounded,
      'link' => Icons.link_rounded,
      'link_off' => Icons.link_off_rounded,
      'aprs' => Icons.location_on_rounded,
      'channel' => Icons.radio_rounded,
      'channel_on' => Icons.graphic_eq_rounded,
      'room' => Icons.forum_rounded,
      'station' => Icons.person_rounded,
      'station_talk' => Icons.record_voice_over_rounded,
      _ => Icons.history_rounded,
    };

// ============================================================ Vorschau im Android-Auto-Stil
class CarPreviewBox extends StatefulWidget {
  final AppController app;
  const CarPreviewBox(this.app, {super.key});
  @override
  State<CarPreviewBox> createState() => _CarPreviewBoxState();
}

class _CarPreviewBoxState extends State<CarPreviewBox> {
  late String state = Platform.environment['N8_CAR_STATE'] ?? 'live';
  String view = Platform.environment['N8_CAR_VIEW'] ?? 'play';
  late String tab = widget.app.settings.carAuto.tabs.firstOrNull ?? 'channels';
  Timer? _t;

  @override
  void initState() {
    super.initState();
    unawaited(CarBridge.loadLogo().then((_) {
      if (mounted) setState(() {});
    }));
    _t = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted && state == 'live') setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final app = widget.app;
    final c = app.settings.carAuto;
    final own = app.settings.account.callsign.isEmpty ? 'DL0NAC' : app.settings.account.callsign;
    final s = state == 'live' ? CarBridge.snapshotOf(app) : carSample(state, own: own);
    final lists = state == 'live' && app.frn.state == FrnState.online ? CarBridge.listsOf(app) : carSampleLists(c.tabs);
    if (!c.tabs.contains(tab) && c.tabs.isNotEmpty) tab = c.tabs.first;
    final theme = CarArtTheme.of(c, profileAccent: l.accent, font: l.family, logo: CarBridge.logo);
    final car = app.car;
    final status = !Platform.isAndroid && !app.demo
        ? const N8Chip('Vorschau – Android Auto gibt es nur am Android-Handy', tone: N8Tone.idle, icon: Icons.info_outline)
        : !c.enabled
            ? const N8Chip('ausgeschaltet', tone: N8Tone.idle, icon: Icons.power_settings_new_rounded)
            : car.connected || (app.demo && Platform.environment['N8_CAR'] == '1')
                ? N8Chip('mit dem Auto verbunden${car.host.isEmpty ? '' : ' · ${car.host}'}', tone: N8Tone.ok, icon: Icons.directions_car_rounded)
                : const N8Chip('bereit – wartet auf Android Auto', tone: N8Tone.info, icon: Icons.directions_car_outlined);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        status,
        N8Seg<String>(items: _previewStates, value: state, onChanged: (v) => setState(() => state = v)),
        N8Seg<String>(items: const [('play', 'Wiedergabe'), ('list', 'Menü')], value: view, onChanged: (v) => setState(() => view = v)),
      ]),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth.clamp(0.0, 900.0);
        return Center(
          child: SizedBox(
            width: w,
            height: w * 9 / 20,
            child: FittedBox(
              child: SizedBox(
                width: 900,
                height: 405,
                child: _AutoScreen(
                  s: s,
                  c: c,
                  theme: theme,
                  view: view,
                  lists: lists,
                  tab: tab,
                  onTab: (t) => setState(() => tab = t),
                  aprsOn: app.settings.aprsOn,
                ),
              ),
            ),
          ),
        );
      }),
      const SizedBox(height: 6),
      Text(
        'Das Funkbild links geht genau so ins Auto. Knöpfe, Titel und Listen zeichnet das Fahrzeug selbst – '
        'Schrift und Form können dort leicht anders aussehen.',
        style: TextStyle(fontSize: 11.5, color: l.textDim, height: 1.3),
      ),
    ]);
  }
}

/// Nachbau des Android-Auto-Bildschirms (Medien-App, Design „Coolwalk“).
class _AutoScreen extends StatelessWidget {
  final CarSnapshot s;
  final CarConfig c;
  final CarArtTheme theme;
  final String view;
  final Map<String, List<CarItem>> lists;
  final String tab;
  final ValueChanged<String> onTab;
  final bool aprsOn;
  const _AutoScreen(
      {required this.s, required this.c, required this.theme, required this.view, required this.lists, required this.tab, required this.onTab, required this.aprsOn});

  static const _bg = Color(0xFF0F1013);
  static const _rail = Color(0xFF1B1C20);
  static const _fg = Color(0xFFE8EAED);
  static const _dim = Color(0xFF9AA0A6);

  @override
  Widget build(BuildContext context) {
    final clock = '${s.now.hour.toString().padLeft(2, '0')}:${s.now.minute.toString().padLeft(2, '0')}';
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: DefaultTextStyle(
        style: const TextStyle(fontFamily: 'Inter', color: _fg),
        child: ColoredBox(
          color: _bg,
          child: Row(children: [
            // Leiste des Fahrzeugs
            Container(
              width: 84,
              color: _rail,
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(children: [
                Text(clock, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                const Icon(Icons.signal_cellular_alt_rounded, size: 16, color: _dim),
                const Spacer(),
                _railIcon(Icons.navigation_rounded, const Color(0xFF34A853)),
                _railIcon(Icons.radio_rounded, theme.accent, active: true),
                _railIcon(Icons.phone_rounded, const Color(0xFF4285F4)),
                _railIcon(Icons.apps_rounded, _dim),
                const Spacer(),
                const Icon(Icons.mic_none_rounded, color: _fg, size: 26),
                const SizedBox(height: 14),
                const Icon(Icons.notifications_none_rounded, color: _dim, size: 24),
              ]),
            ),
            Expanded(child: view == 'list' ? _list() : _playing()),
          ]),
        ),
      ),
    );
  }

  Widget _railIcon(IconData i, Color c, {bool active = false}) => Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: c.withValues(alpha: active ? 1 : .18),
          border: active ? Border.all(color: Colors.white, width: 2) : null,
        ),
        child: Icon(i, color: active ? Colors.white : c, size: 26),
      );

  Widget _header({bool back = false}) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 4),
        child: Row(children: [
          Icon(back ? Icons.arrow_back_rounded : Icons.menu_rounded, color: _fg, size: 28),
          const SizedBox(width: 16),
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), color: theme.accent),
            alignment: Alignment.center,
            child: const Text('N8', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
          ),
          const SizedBox(width: 10),
          const Text('N8 Client', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
          const Spacer(),
          const Icon(Icons.search_rounded, color: _dim, size: 26),
        ]),
      );

  Widget _playing() {
    final buttons = carButtonList(c, s, aprsOn: aprsOn);
    final skip = c.skipKeys == 'channel';
    Widget round(IconData i, {double size = 58, Color? bg, Color fg = _fg, String? label}) => Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(shape: BoxShape.circle, color: bg ?? Colors.white.withValues(alpha: .08)),
            child: Icon(i, color: fg, size: size * .5),
          ),
          if (label != null) ...[
            const SizedBox(height: 4),
            SizedBox(width: 82, child: Text(label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: _dim))),
          ],
        ]);
    return Column(children: [
      _header(),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 18),
          child: Row(children: [
            AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(borderRadius: BorderRadius.circular(14), child: CustomPaint(painter: CarArtPainter(s, c, theme))),
            ),
            const SizedBox(width: 26),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(s.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, color: _dim)),
                const SizedBox(height: 4),
                Text(s.server, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, color: _dim)),
                const SizedBox(height: 18),
                // Live-Sendung: kein Fortschrittsbalken, nur die „LIVE“-Linie
                Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), color: s.radio == CarRadio.tx ? CarArtTheme.tx : Colors.white.withValues(alpha: .14)),
                    child: const Text('LIVE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .6)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Container(height: 4, decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), color: theme.accent.withValues(alpha: .55)))),
                ]),
                const SizedBox(height: 20),
                Row(children: [
                  if (skip) round(Icons.skip_previous_rounded),
                  if (skip) const SizedBox(width: 14),
                  round(s.muted ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 70, bg: theme.accent, fg: Colors.white),
                  if (skip) const SizedBox(width: 14),
                  if (skip) round(Icons.skip_next_rounded),
                  const SizedBox(width: 18),
                  for (final b in buttons.take(skip ? 2 : 4)) ...[
                    round(carIcon('${b['icon']}'),
                        bg: b['id'] == 'ptt' && s.radio == CarRadio.tx ? CarArtTheme.tx : null, fg: b['id'] == 'ptt' && s.radio != CarRadio.tx ? CarArtTheme.tx : _fg),
                    const SizedBox(width: 12),
                  ],
                  if (buttons.length > (skip ? 2 : 4)) round(Icons.more_horiz_rounded),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    ]);
  }

  Widget _list() {
    final items = lists[tab] ?? const <CarItem>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _header(back: true),
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 6),
        child: Row(children: [
          for (final t in c.tabs)
            GestureDetector(
              onTap: () => onTab(t),
              child: Container(
                margin: const EdgeInsets.only(right: 10),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: t == tab ? theme.accent.withValues(alpha: .3) : Colors.white.withValues(alpha: .06),
                ),
                child: Text(carTabs[t]!.$1, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: t == tab ? Colors.white : _dim)),
              ),
            ),
        ]),
      ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 10),
          physics: const NeverScrollableScrollPhysics(),
          children: [
            if (items.isEmpty)
              const Padding(padding: EdgeInsets.all(20), child: Text('Keine Einträge', style: TextStyle(color: _dim, fontSize: 16))),
            for (final it in items)
              Container(
                height: 62,
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), color: Colors.white.withValues(alpha: .05)),
                child: Row(children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: it.icon == 'channel_on' || it.icon == 'station_talk' ? theme.accent : Colors.white.withValues(alpha: .1),
                    ),
                    child: Icon(carIcon(it.icon), color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(it.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                      if (it.subtitle.isNotEmpty)
                        Text(it.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: _dim)),
                    ]),
                  ),
                  if (it.icon == 'channel_on' || it.icon == 'station_talk') Icon(Icons.graphic_eq_rounded, color: theme.accent, size: 22),
                ]),
              ),
          ],
        ),
      ),
    ]);
  }
}

// ============================================================ Einstellungen
/// Speichern und sofort ins Auto übernehmen.
void _save(AppController app) {
  unawaited(app.saveSettings());
  unawaited(app.car.applyConfig());
  app.refresh();
}

Widget _heading(N8Look l, String t) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: Text(t.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim)),
    );

/// Bild: Stil, Farbe, Hintergrund, Inhalt.
class CarLookBox extends StatelessWidget {
  final AppController app;
  const CarLookBox(this.app, {super.key});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final c = app.settings.carAuto;
    // Live-Inhalt, sobald jemand spricht – sonst das Beispiel „Empfang“
    final live = CarBridge.snapshotOf(app);
    final sample = live.radio == CarRadio.rx || live.radio == CarRadio.tx
        ? live
        : carSample('rx', own: app.settings.account.callsign.isEmpty ? 'DL0NAC' : app.settings.account.callsign);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _heading(l, 'Stil'),
      Wrap(spacing: 12, runSpacing: 12, children: [
        for (final e in carStyles.entries)
          _StyleTile(
            title: e.value.$1,
            help: e.value.$2,
            selected: c.style == e.key,
            art: CarArt(sample, CarConfig.fromJson({...c.toJson(), 'style': e.key}),
                CarArtTheme.of(c, profileAccent: l.accent, font: l.family, logo: CarBridge.logo), size: 132),
            onTap: () {
              c.style = e.key;
              _save(app);
            },
          ),
      ]),
      _heading(l, 'Akzentfarbe'),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final e in carAccents.entries)
          _ColorDot(
            label: e.value.$1,
            color: e.value.$2 == 0 ? l.accent : Color(e.value.$2),
            auto: e.value.$2 == 0,
            selected: c.accent == e.key,
            onTap: () {
              c.accent = e.key;
              _save(app);
            },
          ),
      ]),
      _heading(l, 'Hintergrund'),
      Align(
        alignment: Alignment.centerLeft,
        child: N8Seg<String>(
          items: [for (final e in carBackgrounds.entries) (e.key, e.value)],
          value: c.background,
          onChanged: (v) {
            c.background = v;
            _save(app);
          },
        ),
      ),
      _heading(l, 'Was das Bild zeigt'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in carShowItems.entries)
          FilterChip(
            label: Text(e.value, style: const TextStyle(fontSize: 12.5)),
            selected: c.show.contains(e.key),
            onSelected: (on) {
              on ? c.show.add(e.key) : c.show.remove(e.key);
              c.show.sort((a, b) => carShowItems.keys.toList().indexOf(a).compareTo(carShowItems.keys.toList().indexOf(b)));
              _save(app);
            },
          ),
      ]),
      const SizedBox(height: 10),
      N8Switch(
        label: 'Rufzeichen extra groß',
        help: 'Noch größer – auf kleinen Auto-Displays gut ablesbar.',
        value: c.bigCall,
        onChanged: (v) {
          c.bigCall = v;
          _save(app);
        },
      ),
      N8Switch(
        label: 'Roter Rahmen beim Senden',
        help: 'Unübersehbar, solange das Mikrofon offen ist.',
        value: c.txBorder,
        onChanged: (v) {
          c.txBorder = v;
          _save(app);
        },
      ),
    ]);
  }
}

class _StyleTile extends StatelessWidget {
  final String title, help;
  final bool selected;
  final Widget art;
  final VoidCallback onTap;
  const _StyleTile({required this.title, required this.help, required this.selected, required this.art, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        width: 156,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: selected ? l.accentSoft : l.glassBg,
          border: Border.all(color: selected ? l.accent : l.glassBorder, width: selected ? 2 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(borderRadius: BorderRadius.circular(10), child: art),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: l.text))),
            if (selected) Icon(Icons.check_circle_rounded, size: 18, color: l.accent),
          ]),
          const SizedBox(height: 2),
          Text(help, maxLines: 3, style: TextStyle(fontSize: 11, color: l.textDim, height: 1.25)),
        ]),
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  final String label;
  final Color color;
  final bool auto, selected;
  final VoidCallback onTap;
  const _ColorDot({required this.label, required this.color, required this.auto, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: selected ? l.accentSoft : l.glassBg,
          border: Border.all(color: selected ? l.accent : l.glassBorder),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color, border: Border.all(color: Colors.white.withValues(alpha: .5), width: 2)),
            child: auto ? const Icon(Icons.auto_awesome_rounded, size: 12, color: Colors.white) : null,
          ),
          const SizedBox(width: 8),
          Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: l.text)),
        ]),
      ),
    );
  }
}

/// Reihenfolge + an/aus für eine Liste von IDs (Knöpfe, Reiter).
class _OrderList extends StatelessWidget {
  final Map<String, (String, String)> all;
  final List<String> chosen;
  final int max;
  final IconData Function(String id) icon;
  final VoidCallback onChanged;
  const _OrderList({required this.all, required this.chosen, required this.max, required this.icon, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final rest = all.keys.where((k) => !chosen.contains(k)).toList();
    Widget row(String id, {required bool on, int? pos}) => Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: on ? l.glassStrong : Colors.transparent,
            border: Border.all(color: l.glassBorder),
          ),
          child: Row(children: [
            SizedBox(
              width: 22,
              child: Text(pos == null ? '' : '$pos', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: l.accent)),
            ),
            Icon(icon(id), size: 20, color: on ? l.text : l.textFaint),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(all[id]!.$1, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: on ? l.text : l.textDim)),
                Text(all[id]!.$2, style: TextStyle(fontSize: 11, color: l.textDim, height: 1.25)),
              ]),
            ),
            if (on) ...[
              IconButton(
                tooltip: 'nach vorne',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.arrow_upward_rounded, size: 18, color: pos == 1 ? l.textFaint : l.text),
                onPressed: pos == 1
                    ? null
                    : () {
                        final i = chosen.indexOf(id);
                        chosen
                          ..removeAt(i)
                          ..insert(i - 1, id);
                        onChanged();
                      },
              ),
              IconButton(
                tooltip: 'ausblenden',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.remove_circle_outline_rounded, size: 18, color: l.textDim),
                onPressed: () {
                  chosen.remove(id);
                  onChanged();
                },
              ),
            ] else
              IconButton(
                tooltip: chosen.length >= max ? 'höchstens $max' : 'einblenden',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.add_circle_outline_rounded, size: 18, color: chosen.length >= max ? l.textFaint : l.accent),
                onPressed: chosen.length >= max
                    ? null
                    : () {
                        chosen.add(id);
                        onChanged();
                      },
              ),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, id) in chosen.indexed) row(id, on: true, pos: i + 1),
      for (final id in rest) row(id, on: false),
    ]);
  }
}

/// Knöpfe und Lenkradtasten.
class CarControlsBox extends StatelessWidget {
  final AppController app;
  const CarControlsBox(this.app, {super.key});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final c = app.settings.carAuto;
    final left = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _heading(l, 'Knöpfe neben Play/Pause'),
      _OrderList(
        all: carButtons,
        chosen: c.buttons,
        max: 4,
        icon: (id) => carIcon(id == 'status' ? 'status_qrv' : (id == 'connect' ? 'link' : id)),
        onChanged: () => _save(app),
      ),
      Text(
        c.skipKeys == 'channel'
            ? 'Mit Weiter/Zurück für den Kanal passen meist 2 Knöpfe in die Leiste, der Rest liegt unter „…“.'
            : 'Ohne Weiter/Zurück passen bis zu 4 Knöpfe in die Leiste.',
        style: TextStyle(fontSize: 11.5, color: l.textDim),
      ),
    ]);
    final right = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _heading(l, 'Lenkrad und Display'),
      N8Select<String>(
        label: 'Play/Pause am Lenkrad',
        value: c.playKey,
        items: [for (final e in carPlayKeys.entries) (e.key, e.value)],
        help: 'Play/Pause auf dem Display schaltet immer den Ton.',
        onChanged: (v) {
          c.playKey = v ?? 'ptt';
          _save(app);
        },
      ),
      const SizedBox(height: 12),
      N8Select<String>(
        label: 'Weiter/Zurück (Lenkrad und Display)',
        value: c.skipKeys,
        items: [for (final e in carSkipKeys.entries) (e.key, e.value)],
        onChanged: (v) {
          c.skipKeys = v ?? 'channel';
          _save(app);
        },
      ),
      const SizedBox(height: 12),
      N8Select<int>(
        label: 'Senden per Knopf endet spätestens nach',
        value: c.txLimit,
        items: [for (final s in carTxLimits) (s, s < 60 ? '$s Sekunden' : (s % 60 == 0 ? '${s ~/ 60} Minute${s == 60 ? '' : 'n'}' : '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')} Minuten'))],
        help: 'Sicherheit, falls man das Ausschalten vergisst.',
        onChanged: (v) {
          c.txLimit = v ?? 120;
          _save(app);
        },
      ),
    ]);
    return LayoutBuilder(builder: (context, b) {
      if (b.maxWidth < 640) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [left, right]);
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: left), const SizedBox(width: 24), Expanded(child: right)]);
    });
  }
}

/// Menü (Reiter) und Verbindung.
class CarMenuBox extends StatelessWidget {
  final AppController app;
  const CarMenuBox(this.app, {super.key});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final c = app.settings.carAuto;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      N8Switch(
        label: 'Android Auto verwenden',
        help: 'Der N8 Client erscheint im Auto bei den Audio-Apps.',
        value: c.enabled,
        onChanged: (v) {
          c.enabled = v;
          _save(app);
        },
      ),
      N8Switch(
        label: 'Beim Start von Android Auto verbinden',
        help: 'Baut die FRN-Verbindung auf, sobald das Handy mit dem Auto verbunden ist.',
        value: c.autoConnect,
        onChanged: (v) {
          c.autoConnect = v;
          _save(app);
        },
      ),
      _heading(l, 'Reiter im Menü (höchstens 4)'),
      _OrderList(
        all: carTabs,
        chosen: c.tabs,
        max: 4,
        icon: (id) => switch (id) {
          'channels' => Icons.radio_rounded,
          'rooms' => Icons.forum_rounded,
          'stations' => Icons.people_alt_rounded,
          _ => Icons.history_rounded,
        },
        onChanged: () => _save(app),
      ),
    ]);
  }
}

/// Einrichtung: Was man am Handy einmal tun muss.
class CarSetupBox extends StatelessWidget {
  const CarSetupBox({super.key});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    Widget step(String n, String t) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: l.accentSoft, border: Border.all(color: l.accentBorder)),
              child: Text(n, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: l.text)),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(t, style: TextStyle(fontSize: 12.5, color: l.text, height: 1.4))),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(
        'Android Auto zeigt von sich aus nur Apps aus dem Play Store. Für den N8 Client einmalig am Handy:',
        style: TextStyle(fontSize: 12.5, color: l.text, height: 1.4),
      ),
      const SizedBox(height: 10),
      step('1', 'Einstellungen → Android Auto öffnen, ganz unten zehnmal auf „Version“ tippen (Entwickleroptionen).'),
      step('2', 'Oben rechts ⋮ → „Entwicklereinstellungen“ → „Unbekannte Quellen“ einschalten.'),
      step('3', 'Handy mit dem Auto verbinden: Der N8 Client steht bei den Apps (ggf. über „Launcher anpassen“ einblenden).'),
      step('4', 'Gesprochen wird über das Mikrofon des Handys – das Auto-Mikrofon gibt Android Auto nur an Telefonie-Apps.'),
    ]);
  }
}
