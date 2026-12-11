// N8 CPS (1.47.0): „Alle Einstellungen“ und „Mini-Ansicht“ – PoC-Geräte ohne Touch vollständig am Rechner einstellen.
//
// Die Seiten entstehen aus lib/core/settings_schema.dart (eine Gruppe = eine Seite). Werte, die vom Stand auf dem Gerät
// abweichen, sind markiert. Die Mini-Ansicht (Seiten, Widgets, Reihenfolge, Statusleiste) wird als `miniLayout`
// geschrieben – Format siehe lib/core/mini_layout.dart.

import 'dart:convert';
import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/mini_layout.dart';
import '../../core/settings_schema.dart';
import '../../theme/n8_theme.dart';
import '../widgets/mini_funk.dart';
import '../widgets/n8_widgets.dart';

/// Eine Seite „Alle Einstellungen“ (eine Gruppe des Schemas).
class CpsSchemaPage extends StatelessWidget {
  final SGroup group;
  final Map<String, dynamic> values; // Codeplug-Einstellungen
  final Map<String, dynamic>? device; // Stand auf dem Gerät (zum Markieren), null = unbekannt
  final void Function(String key, Object? value) onSet;
  const CpsSchemaPage({super.key, required this.group, required this.values, required this.onSet, this.device});

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final changed = [
      for (final s in group.sections)
        for (final f in s.fields)
          if (device != null && '${device![f.key]}' != '${values[f.key]}') f.key,
    ];
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(group.title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: l.text)),
              const SizedBox(height: 2),
              Text('${group.help} Wie im Client unter Einstellungen – hier für das Gerät ohne Touch.',
                  style: TextStyle(fontSize: 12.5, color: l.textDim)),
            ]),
          ),
          if (changed.isNotEmpty) N8Chip('${changed.length} geändert', tone: N8Tone.warn),
        ]),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (context, c) {
          final cols = c.maxWidth > 900 ? 2 : 1;
          final w = (c.maxWidth - (cols - 1) * 14) / cols;
          return Wrap(spacing: 14, runSpacing: 14, children: [
            for (final s in group.sections)
              SizedBox(
                width: w,
                child: Glass(
                  blur: false,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SectionHeader(s.title, icon: Icons.tune),
                    for (final f in s.fields) _field(l, f, changed.contains(f.key)),
                  ]),
                ),
              ),
          ]);
        }),
      ]),
    );
  }

  Widget _field(N8Look l, SField f, bool changed) {
    final v = values[f.key];
    final help = [if (f.help.isNotEmpty) f.help, if (f.android) 'Nur Android.', if (changed) 'Weicht vom Gerät ab.'].join(' ');
    void set(Object? x) => onSet(f.key, coerce(f, x));
    final Widget w = switch (f.kind) {
      SKind.toggle => N8Switch(label: f.label, help: help.isEmpty ? null : help, value: v == true, onChanged: set),
      SKind.choice => N8Select<String>(
          label: f.label,
          help: help.isEmpty ? null : help,
          value: f.options.any((o) => o.$1 == '$v') ? '$v' : f.options.first.$1,
          items: f.options,
          onChanged: (x) => set(x),
        ),
      SKind.integer || SKind.decimal when (f.max - f.min) / f.step <= 400 => N8Slider(
          label: f.label,
          valueText: _num(f, v),
          value: ((v as num?) ?? f.min).toDouble().clamp(f.min, f.max),
          min: f.min,
          max: f.max,
          divisions: ((f.max - f.min) / f.step).round(),
          onChanged: (x) => set(f.kind == SKind.decimal ? (x / f.step).round() * f.step : x),
        ),
      _ => N8Field(
          key: ValueKey('cps-${f.key}'),
          label: f.unit.isEmpty ? f.label : '${f.label} (${f.unit})',
          help: help.isEmpty ? null : help,
          value: '${v ?? ''}',
          mono: f.kind != SKind.text,
          onChanged: set,
        ),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.only(left: 8),
      decoration: BoxDecoration(border: Border(left: BorderSide(color: changed ? N8Colors.amber : Colors.transparent, width: 3))),
      child: w,
    );
  }

  static String _num(SField f, Object? v) {
    final n = (v as num?) ?? f.min;
    final t = f.kind == SKind.decimal && f.step < 1 ? n.toStringAsFixed(2).replaceAll('.', ',') : n.round().toString();
    return f.unit.isEmpty ? t : '$t ${f.unit}';
  }
}

// ------------------------------------------------------------ Mini-Ansicht
/// Bausteine der Mini-Ansicht (IDs abgestimmt mit lib/core/mini_layout.dart). Höhe = Anteil in der Vorschau.
const miniCatalog = <String, (String label, String help, double h)>{
  'channel': ('Kanalzeile', 'Kanalnummer, Raum, RX/TX-Kennung', .14),
  'speaker': ('Sprecher', 'Rufzeichen groß, Name, QTH – beim Senden eigenes Rufzeichen und Restzeit', .34),
  'meter': ('Voice-Pegel / MIC', 'Empfang: Audiopegel als Voice-Pegel (VP) · Senden: Mikrofonpegel, mit Spitzenmarke', .14),
  'lastHeard': ('Zuletzt gehört', 'zweites Feld wie Kanal B beim GD-88', .14),
  'today': ('Tageswerte', 'Durchgänge, Sprechzeit, eigene Sendezeit', .10),
  'hints': ('Tastenhinweise', 'Softtasten unten (Menü · Zurück)', .08),
};
const miniPages = <String, String>{
  'funk': 'Funk',
  'heard': 'Gehört',
  'channels': 'Kanäle',
  'stations': 'Stationen',
  'info': 'Info',
};

/// Standard, falls das Gerät noch keinen Aufbau mitliefert – derselbe wie am Gerät (lib/core/mini_layout.dart).
Map<String, dynamic> miniDefaults() => jsonDecode(jsonEncode(MiniLayout.defaults().toJson())) as Map<String, dynamic>;

/// Aufbau lesen und um fehlende Seiten ergänzen (unbekannte IDs bleiben erhalten, die Ansicht übergeht sie).
Map<String, dynamic> miniNormalize(Object? raw) {
  final d = miniDefaults();
  if (raw is! Map) return d;
  final pages = <Map<String, dynamic>>[
    for (final p in (raw['pages'] as List? ?? const []).whereType<Map>())
      {'id': '${p['id']}', 'on': p['on'] != false, 'widgets': [for (final w in (p['widgets'] as List? ?? const [])) '$w']},
  ];
  for (final p in (d['pages'] as List).cast<Map<String, dynamic>>()) {
    if (!pages.any((e) => e['id'] == p['id'])) pages.add(p);
  }
  return {
    'v': raw['v'] ?? 1,
    'pages': pages,
    'options': {...(d['options'] as Map), ...?(raw['options'] as Map?)?.cast<String, dynamic>()},
  };
}

class CpsMiniLayoutPage extends StatefulWidget {
  final Object? value;
  final ValueChanged<Map<String, dynamic>> onChanged;
  const CpsMiniLayoutPage({super.key, required this.value, required this.onChanged});
  @override
  State<CpsMiniLayoutPage> createState() => _CpsMiniLayoutPageState();
}

class _CpsMiniLayoutPageState extends State<CpsMiniLayoutPage> {
  String sel = 'funk';
  String demo = Platform.environment['N8_CPS_MINI'] ?? 'rx'; // Vorschau: idle, rx, tx

  Map<String, dynamic> get m => miniNormalize(widget.value);
  List<Map<String, dynamic>> _pages(Map<String, dynamic> x) => (x['pages'] as List).cast<Map<String, dynamic>>();

  void _put(void Function(Map<String, dynamic> x) f) {
    final x = m;
    f(x);
    widget.onChanged(x);
  }

  void _move<T>(List<T> list, int i, int d) {
    final j = i + d;
    if (j < 0 || j >= list.length) return;
    final t = list[i];
    list[i] = list[j];
    list[j] = t;
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final x = m;
    final pages = _pages(x);
    final page = pages.firstWhere((p) => p['id'] == sel, orElse: () => pages.first);
    final opts = (x['options'] as Map).cast<String, dynamic>();
    final ws = (page['widgets'] as List).cast<String>();
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Mini-Ansicht', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: l.text)),
        const SizedBox(height: 2),
        Text('Welche Seiten das Gerät zeigt, in welcher Reihenfolge, und welche Bausteine auf der Funk-Seite stehen. '
            'Mit ◀ ▶ blättert man am Gerät durch die eingeschalteten Seiten.',
            style: TextStyle(fontSize: 12.5, color: l.textDim)),
        const SizedBox(height: 14),
        // 1.68.0: am Handy untereinander (Vorschau oben)
        LayoutBuilder(builder: (context, c) {
          final nar = c.maxWidth < 700;
          return Flex(direction: nar ? Axis.vertical : Axis.horizontal, crossAxisAlignment: nar ? CrossAxisAlignment.stretch : CrossAxisAlignment.start, children: [
          if (nar) ...[Center(child: _preview(l, page, opts, x)), const SizedBox(height: 12)],
          // Seiten
          SizedBox(
            width: nar ? null : 300,
            child: Glass(
              blur: false,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const SectionHeader('Seiten', icon: Icons.view_carousel_outlined),
                for (var i = 0; i < pages.length; i++)
                  _row(
                    l,
                    selected: pages[i]['id'] == sel,
                    on: pages[i]['on'] == true,
                    label: '${i + 1}  ${miniPages[pages[i]['id']] ?? pages[i]['id']}',
                    onTap: () => setState(() => sel = '${pages[i]['id']}'),
                    onToggle: pages[i]['id'] == 'funk' ? null : (v) => _put((y) => _pages(y)[i]['on'] = v),
                    onUp: () => _put((y) => _move(_pages(y), i, -1)),
                    onDown: () => _put((y) => _move(_pages(y), i, 1)),
                  ),
                const SizedBox(height: 6),
                Text('Die Funk-Seite bleibt immer an.', style: TextStyle(fontSize: 11.5, color: l.textFaint)),
              ]),
            ),
          ),
          const SizedBox(width: 14, height: 12),
          // Bausteine der gewählten Seite
          (nar ? (Widget w) => w : (Widget w) => Expanded(child: w))(
            Glass(
              blur: false,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SectionHeader('Bausteine – ${miniPages[page['id']] ?? page['id']}', icon: Icons.widgets_outlined),
                if (page['id'] != 'funk')
                  Text('Diese Seite hat einen festen Baustein (die Liste füllt das Display).', style: TextStyle(fontSize: 12.5, color: l.textDim))
                else ...[
                  for (var i = 0; i < ws.length; i++)
                    if (miniCatalog.containsKey(ws[i]))
                      _row(
                        l,
                        on: true,
                        label: miniCatalog[ws[i]]!.$1,
                        help: miniCatalog[ws[i]]!.$2,
                        onToggle: ws[i] == 'speaker' ? null : (v) => _put((y) => (_pages(y).firstWhere((p) => p['id'] == 'funk')['widgets'] as List).remove(ws[i])),
                        onUp: () => _put((y) => _move(_pages(y).firstWhere((p) => p['id'] == 'funk')['widgets'] as List, i, -1)),
                        onDown: () => _put((y) => _move(_pages(y).firstWhere((p) => p['id'] == 'funk')['widgets'] as List, i, 1)),
                      ),
                  for (final e in miniCatalog.entries)
                    if (!ws.contains(e.key))
                      _row(l,
                          on: false,
                          label: e.value.$1,
                          help: e.value.$2,
                          onToggle: (v) => _put((y) => (_pages(y).firstWhere((p) => p['id'] == 'funk')['widgets'] as List).add(e.key))),
                  const SizedBox(height: 10),
                  const SectionHeader('Statusleiste & Anzeige', icon: Icons.linear_scale),
                  Wrap(spacing: 18, children: [
                    for (final (k, t) in const [('clock', 'Uhr'), ('battery', 'Akku'), ('cell', 'Mobilfunk'), ('wifi', 'WLAN'), ('bt', 'Bluetooth'), ('gps', 'Standort (GPS)'), ('qcode', 'QRV-Kästchen'), ('peak', 'Spitzenwert am Pegel')])
                      SizedBox(width: 180, child: N8Switch(label: t, value: opts[k] != false, onChanged: (v) => _put((y) => (y['options'] as Map)[k] = v))),
                  ]),
                  N8Seg<String>(
                    items: const [('db', 'dB-Meter'), ('s', 'Voice-Pegel (1…9+)')],
                    value: '${opts['meterScale'] ?? 'db'}',
                    onChanged: (v) => _put((y) => (y['options'] as Map)['meterScale'] = v),
                  ),
                  // 1.76.0 (Daniel): Display – Helligkeit und Zeit bis Display aus (wie Menü → Display am Gerät)
                  const SizedBox(height: 10),
                  const SectionHeader('Display', icon: Icons.brightness_6_outlined),
                  Row(children: [
                    Expanded(
                      child: N8Select<int>(
                        label: 'Display aus nach',
                        items: [for (final t in miniScreenOffSteps) (t, t == 0 ? 'System (unverändert)' : miniScreenOffLabel(t))],
                        value: (opts['screenOff'] as int?) ?? 0,
                        onChanged: (v) => _put((y) => (y['options'] as Map)['screenOff'] = v ?? 0),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: N8Select<int>(
                        label: 'Helligkeit',
                        items: [for (final t in miniBrightSteps) (t, miniBrightLabel(t))],
                        value: (opts['bright'] as int?) ?? 0,
                        onChanged: (v) => _put((y) => (y['options'] as Map)['bright'] = v ?? 0),
                      ),
                    ),
                  ]),
                  if (miniSaverTooLate((opts['saver'] as int?) ?? 120, (opts['screenOff'] as int?) ?? 0))
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('Der Schoner kommt nie: das Display geht vorher aus.', style: TextStyle(fontSize: 11, color: N8Colors.amber)),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Ändert die Android-Systemeinstellung (gilt auch außerhalb des Clients). „System“ lässt sie unverändert '
                        'bzw. stellt den Wert von vor der ersten Änderung wieder her. Braucht das Recht „Display-Helligkeit und '
                        'Abschaltzeit“ (Rechte-Check). Am Gerät im Menü → Display.', style: TextStyle(fontSize: 11, color: l.textFaint)),
                  ),
                  // 1.49.1: Bildschirmschoner – Wartezeit und Stil; die Vorschau rechts wechselt auf „Schoner“
                  const SizedBox(height: 10),
                  const SectionHeader('Bildschirmschoner', icon: Icons.bedtime_outlined),
                  N8Seg<String>(
                    items: [for (final t in miniSaverTimes) ('$t', miniSaverLabel(t))],
                    value: '${opts['saver'] ?? 120}',
                    onChanged: (v) => _put((y) => (y['options'] as Map)['saver'] = int.parse(v)),
                  ),
                  const SizedBox(height: 6),
                  N8Seg<String>(
                    items: [for (final e in miniSaverStyles.entries) (e.key, e.value)],
                    value: '${opts['saverStyle'] ?? 'clock'}',
                    onChanged: (v) {
                      setState(() => demo = 'saver');
                      _put((y) => (y['options'] as Map)['saverStyle'] = v);
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Nach der Wartezeit ohne Taste in Ruhe (kein Empfang, nicht senden). Jede Taste weckt, die erste Taste '
                        'löst nichts aus. Am Gerät auch im Menü einstellbar.', style: TextStyle(fontSize: 11, color: l.textFaint)),
                  ),
                  // 1.50.0: Sperrbildschirm – sperrt mit dem Schoner und beim Ausschalten des Displays
                  const SizedBox(height: 10),
                  const SectionHeader('Sperrbildschirm', icon: Icons.lock_outline),
                  N8Seg<String>(
                    items: [for (final e in miniLockModes.entries) (e.key, e.key == 'off' ? 'Keine Sperre' : e.value)],
                    value: '${opts['lock'] ?? 'off'}',
                    onChanged: (v) {
                      setState(() => demo = 'lock');
                      _put((y) => (y['options'] as Map)['lock'] = v);
                    },
                  ),
                  if (opts['lock'] == 'pin') ...[
                    const SizedBox(height: 6),
                    SizedBox(
                      width: 200,
                      child: N8Field(
                        label: 'PIN (4 Ziffern)',
                        value: '${opts['lockPin'] ?? ''}',
                        mono: true,
                        password: true,
                        keyboard: TextInputType.number,
                        formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                        onChanged: (v) {
                          if (miniPinValid(v)) _put((y) => (y['options'] as Map)['lockPin'] = v);
                        },
                      ),
                    ),
                    if (!miniPinValid('${opts['lockPin'] ?? ''}'))
                      Text('Ohne gültige PIN entsperrt „OK lang“.', style: TextStyle(fontSize: 11, color: N8Colors.amber)),
                  ],
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Sperrt, sobald der Schoner startet oder das Display ausgeht. Entsperren: OK 1,2 s halten bzw. PIN mit '
                        'Drehknopf/▲▼ und OK. PTT und Empfang bleiben immer frei. Am Gerät auch im Menü (Sperre, PIN ändern, Jetzt sperren).',
                        style: TextStyle(fontSize: 11, color: l.textFaint)),
                  ),
                ],
              ]),
            ),
          ),
          if (!nar) ...[const SizedBox(width: 14), _preview(l, page, opts, x)],
        ]);
        }),
      ]),
    );
  }

  Widget _row(N8Look l,
      {required bool on,
      required String label,
      String? help,
      bool selected = false,
      VoidCallback? onTap,
      ValueChanged<bool>? onToggle,
      VoidCallback? onUp,
      VoidCallback? onDown}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? l.accentSoft : null,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? l.accentBorder : l.glassBorder),
        ),
        child: Row(children: [
          SizedBox(
            width: 40,
            child: Checkbox(value: on, onChanged: onToggle == null ? null : (v) => onToggle(v == true)),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: on ? l.text : l.textFaint)),
              if (help != null) Text(help, style: TextStyle(fontSize: 11.5, color: l.textDim)),
            ]),
          ),
          if (on && onUp != null) ...[
            IconButton(tooltip: 'nach oben', icon: const Icon(Icons.keyboard_arrow_up, size: 20), onPressed: onUp),
            IconButton(tooltip: 'nach unten', icon: const Icon(Icons.keyboard_arrow_down, size: 20), onPressed: onDown),
          ],
        ]),
      ),
    );
  }

  /// Vorschau 160×128 (doppelt groß) mit Vorführdaten – Bereit, Empfang oder Senden.
  Widget _preview(N8Look l, Map<String, dynamic> page, Map<String, dynamic> opts, Map<String, dynamic> layout) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Vorschau 160 × 128', style: TextStyle(fontSize: 12, color: l.textDim)),
      const SizedBox(height: 6),
      SizedBox(
        width: 336,
        child: N8Seg<String>(
          items: const [('idle', 'Bereit'), ('rx', 'Empfang'), ('tx', 'Senden'), ('saver', 'Schoner'), ('lock', 'Sperre')],
          value: demo,
          onChanged: (v) => setState(() => demo = v),
        ),
      ),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFF151A22),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF3A4250), width: 2),
        ),
        child: SizedBox(
          width: 320,
          height: 256,
          child: FittedBox(
            child: SizedBox(
              width: 160,
              height: 128,
              // 1.48.0: Funk-Seite mit dem echten Code der Mini-Ansicht (N8-GD-88-Stil), Listen-Seiten nachgebaut
              // 1.49.1: Bildschirmschoner mit dem echten Code der Mini-Ansicht
              child: demo == 'lock'
                  ? MiniLock(
                      now: DateTime(2026, 12, 9, 14, 5),
                      mode: '${opts['lock'] ?? 'key'}' == 'pin' ? 'pin' : 'key',
                      digits: '${opts['lock']}' == 'pin' ? [4, 7, 0, 0] : null,
                      pos: 1,
                      hold: .4,
                    )
                  : demo == 'saver'
                  ? MiniSaver(
                      style: '${opts['saverStyle'] ?? 'clock'}',
                      now: DateTime(2026, 12, 9, 14, 5),
                      channel: 'Allgemein',
                      battery: 78,
                    )
                  : page['id'] == 'funk'
                  ? MiniFunkPreview(layout: layout, state: MiniDemoState.values.firstWhere((v) => v.name == demo, orElse: () => MiniDemoState.rx))
                  : MiniPreview(page: page, options: opts, state: demo),
            ),
          ),
        ),
      ),
      const SizedBox(height: 6),
      SizedBox(
        width: 336,
        child: Text('Mit Vorführdaten. Ändert sich sofort mit der Auswahl links.', style: TextStyle(fontSize: 11, color: l.textFaint)),
      ),
    ]);
  }
}


/// Nachgebaute Mini-Ansicht in 160×128 logischen Punkten (Vorführdaten) für die CPS-Vorschau.
class MiniPreview extends StatelessWidget {
  final Map<String, dynamic> page;
  final Map<String, dynamic> options;
  final String state; // idle, rx, tx
  const MiniPreview({super.key, required this.page, required this.options, this.state = 'rx'});

  static const _bg = Color(0xFF05080F), _fg = Color(0xFFE8ECFF), _dim = Color(0xFF7D8AA6), _acc = Color(0xFF5AC8FA);
  static const _rx = Color(0xFF32D74B), _tx = Color(0xFFFF453A);

  TextStyle _t(double size, {Color c = _fg, FontWeight w = FontWeight.w500, bool mono = false}) =>
      TextStyle(fontSize: size, color: c, fontWeight: w, height: 1.1, fontFamily: mono ? n8Mono : null);

  @override
  Widget build(BuildContext context) {
    final id = '${page['id']}';
    final ws = [for (final x in (page['widgets'] as List? ?? const []).cast<String>()) if (id != 'funk' || miniCatalog.containsKey(x)) x];
    final tx = state == 'tx', rx = state == 'rx';
    return Container(
      color: _bg,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Statusleiste (immer da)
        Container(
          height: 11,
          padding: const EdgeInsets.symmetric(horizontal: 3),
          color: const Color(0xFF0C1A2C),
          child: Row(children: [
            if (tx) Text('TX', style: _t(7, c: _tx, w: FontWeight.w800)) else if (rx) Text('RX', style: _t(7, c: _rx, w: FontWeight.w800)) else Text('zZz', style: _t(7, c: _acc, w: FontWeight.w800)),
            // 1.59.0: rechts WLAN, Mobilfunk, Akku, Uhr – verkleinert sich statt überzulaufen
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (options['wifi'] != false) ...[Icon(Icons.wifi, size: 8, color: _fg), const SizedBox(width: 2)],
                  if (options['cell'] != false) Text('4G▂▄▆ ', style: _t(7, mono: true)),
                  if (options['battery'] != false) Text('82% ', style: _t(7, mono: true)),
                  if (options['clock'] != false) Text('01:45', style: _t(7, mono: true)),
                ]),
              ),
            ),
          ]),
        ),
        if (id != 'funk')
          Expanded(child: _list(id))
        else
          for (final x in ws)
            if (x == 'speaker') Expanded(child: _block(x, tx, rx)) else _block(x, tx, rx),
        if (id == 'funk' && !ws.contains('speaker')) const Spacer(),
      ]),
    );
  }

  Widget _block(String x, bool tx, bool rx) {
    switch (x) {
      case 'channel':
        return Container(
          padding: const EdgeInsets.fromLTRB(3, 2, 3, 1),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              color: _acc,
              child: Text('CH01', style: _t(7, c: _bg, w: FontWeight.w800, mono: true)),
            ),
            const SizedBox(width: 3),
            Expanded(child: Text('Nachtschicht', overflow: TextOverflow.ellipsis, style: _t(8, w: FontWeight.w700))),
            Text(tx ? 'TX' : (rx ? 'RX' : '··'), style: _t(7, c: tx ? _tx : (rx ? _rx : _dim), w: FontWeight.w800)),
          ]),
        );
      case 'speaker':
        final call = tx ? 'DO1ADN' : (rx ? 'DL2XYZ' : '— — —');
        final sub = tx ? 'SENDEN · 2:46' : (rx ? 'Anke · Bielefeld' : 'Bereit · 7 Stationen');
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
          decoration: BoxDecoration(border: Border.all(color: tx ? _tx : const Color(0xFF1E3A5F)), borderRadius: BorderRadius.circular(3)),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(call, style: _t(20, c: tx ? _tx : _acc, w: FontWeight.w800, mono: true)),
              Text(sub, style: _t(7.5, c: _dim)),
            ]),
          ),
        );
      case 'meter':
        final v = (options['meterScale'] != 's');
        final level = state == 'idle' ? 0 : (state == 'tx' ? 9 : 12);
        return Container(
          height: 13,
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
          child: Row(children: [
            SizedBox(width: 16, child: Text(state == 'tx' ? 'MIC' : (v ? 'dB' : 'S'), style: _t(6.5, c: _dim, w: FontWeight.w700))),
            for (var i = 0; i < 15; i++)
              Expanded(
                child: Container(
                  margin: const EdgeInsets.only(right: 1),
                  color: i < level ? (i >= 11 ? _tx : (state == 'tx' ? const Color(0xFFFFB020) : _rx)) : const Color(0xFF16202E),
                ),
              ),
            SizedBox(
              width: 22,
              child: Text(state == 'idle' ? '' : (state == 'tx' ? '-12dB' : (v ? '-18dB' : 'S9+5')), textAlign: TextAlign.right, style: _t(6, mono: true)),
            ),
          ]),
        );
      case 'lastHeard':
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
          color: const Color(0xFF0B1220),
          child: Row(children: [
            Text('B ', style: _t(7, c: _dim, w: FontWeight.w800)),
            Expanded(child: Text('DB0NS  Relais Süd', overflow: TextOverflow.ellipsis, style: _t(7, mono: true))),
            Text('2m', style: _t(7, c: _dim)),
          ]),
        );
      case 'today':
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('42×', style: _t(7, mono: true)),
            Text('1:12 h', style: _t(7, mono: true)),
            Text('TX 6:40', style: _t(7, c: _dim, mono: true)),
          ]),
        );
      case 'hints':
        return Container(
          height: 10,
          padding: const EdgeInsets.symmetric(horizontal: 3),
          color: const Color(0xFF0C1A2C),
          child: Row(children: [
            Text('Menü', style: _t(7, w: FontWeight.w700)),
            const Spacer(),
            Text('Funk 1/5', style: _t(6.5, c: _dim)),
            const Spacer(),
            Text('Zurück', style: _t(7, w: FontWeight.w700)),
          ]),
        );
    }
    return const SizedBox.shrink();
  }

  Widget _list(String id) {
    final rows = switch (id) {
      'heard' => ['DL2XYZ  Anke      0:25', 'DB0NS   Relais    2m', 'DO1ADN  ich       5m', 'DK7AB   Bernd    12m'],
      'channels' => ['01 Nachtschicht  ◀', '02 Talkgroup DL', '03 Notfunk', '04 Ruhrgebiet'],
      'stations' => ['DL2XYZ  Bielefeld', 'DB0NS   Relais Süd', 'DK7AB   Essen', 'DO1ADN  Hamm'],
      _ => ['N8 Client 1.47.0', 'FRN verbunden', 'Server n8schicht', 'Akku 82 % · WLAN'],
    };
    return Padding(
      padding: const EdgeInsets.all(3),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(miniPages[id] ?? id, style: _t(8, c: _acc, w: FontWeight.w800)),
        const SizedBox(height: 2),
        for (var i = 0; i < rows.length; i++)
          Container(
            color: i == 0 ? const Color(0xFF12324F) : null,
            padding: const EdgeInsets.symmetric(vertical: 1, horizontal: 1),
            child: Text(rows[i], overflow: TextOverflow.ellipsis, style: _t(7.5, mono: true)),
          ),
      ]),
    );
  }
}
