// Status-LED (1.44.0): Bearbeiten von Weg, Farben und Mustern je Zustand – gemeinsam für Einstellungen (am Gerät)
// und „Gerät programmieren“ (CPS am Rechner). Dazu eine LED-Vorschau, die wie die echte LED blinkt.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/device_led.dart';
import '../../theme/n8_theme.dart';
import 'n8_widgets.dart';

Color ledColorOf(LedSpec s) => s.isOff ? const Color(0xFF3A3F47) : Color(s.argb);

/// Runde LED, die Farbe und Muster vorführt (Dauerlicht, Blinken, Aufblitzen).
class LedDot extends StatefulWidget {
  final LedSpec spec;
  final double size;
  const LedDot(this.spec, {super.key, this.size = 16});
  @override
  State<LedDot> createState() => _LedDotState();
}

class _LedDotState extends State<LedDot> {
  bool on = true;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void didUpdateWidget(LedDot old) {
    super.didUpdateWidget(old);
    if (old.spec != widget.spec) _run();
  }

  void _run() {
    _t?.cancel();
    on = true;
    final s = widget.spec;
    if (s.isOff || s.offMs == 0) return;
    void step() {
      if (!mounted) return;
      setState(() => on = !on);
      _t = Timer(Duration(milliseconds: on ? s.onMs : s.offMs), step);
    }

    _t = Timer(Duration(milliseconds: s.onMs), step);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lit = on && !widget.spec.isOff;
    final c = ledColorOf(widget.spec);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 60),
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: lit ? c : const Color(0xFF2A2E35),
        border: Border.all(color: Colors.black.withValues(alpha: .45), width: 1),
        boxShadow: lit ? [BoxShadow(color: c.withValues(alpha: .75), blurRadius: widget.size * .9, spreadRadius: widget.size * .08)] : null,
      ),
    );
  }
}

/// Editor für die LED-Einstellungen. [get]/[set] lesen/schreiben die Einstellungs-Schlüssel (ledMode, ledTx …).
class LedEditor extends StatelessWidget {
  final Object? Function(String key) get;
  final void Function(String key, Object value) set;

  /// Optional: Zustand, der gerade am Gerät angezeigt wird (hebt die Zeile hervor).
  final String? current;

  /// Optional: Farbe/Weg am Gerät testen.
  final void Function(LedSpec spec, String mode)? onTest;
  final bool compact;
  const LedEditor({super.key, required this.get, required this.set, this.current, this.onTest, this.compact = false});

  String _s(String k, String d) => get(k) is String ? get(k) as String : d;

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final mode = _s('ledMode', 'auto');
    final colorItems = [for (final c in ledColors) (c.$1, c.$2)];
    final patItems = [for (final p in ledPatterns) (p.$1, p.$2)];
    Widget row(String id, String label, String key) {
      final spec = LedSpec.parse(_s(key, ledDefaults[key]!));
      final hi = current == id;
      final selects = [
        Expanded(
          child: N8Select<String>(
            label: 'Farbe',
            value: spec.color,
            items: colorItems,
            onChanged: (v) => set(key, '${v ?? 'off'}:${spec.pattern}'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: N8Select<String>(
            label: 'Muster',
            value: spec.pattern,
            items: patItems,
            onChanged: (v) => set(key, '${spec.color}:${v ?? 'on'}'),
          ),
        ),
      ];
      return Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
        decoration: BoxDecoration(
          color: hi ? l.accentSoft : null,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: hi ? l.accent.withValues(alpha: .5) : l.glassBorder),
        ),
        child: compact
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  LedDot(spec),
                  const SizedBox(width: 10),
                  Expanded(child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: l.text))),
                  if (hi) N8Chip('jetzt', tone: N8Tone.ok, small: true),
                  if (onTest != null)
                    IconButton(
                      tooltip: 'am Gerät zeigen',
                      onPressed: spec.isOff ? null : () => onTest!(spec, mode),
                      icon: Icon(Icons.play_arrow_rounded, color: l.accent),
                    ),
                ]),
                Row(children: selects),
              ])
            : Row(children: [
                LedDot(spec),
                const SizedBox(width: 12),
                SizedBox(
                  width: 150,
                  child: Row(children: [
                    Flexible(child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: l.text))),
                    if (hi) ...[const SizedBox(width: 6), N8Chip('jetzt', tone: N8Tone.ok, small: true)],
                  ]),
                ),
                const SizedBox(width: 8),
                ...selects,
                SizedBox(
                  width: 44,
                  child: onTest == null
                      ? null
                      : IconButton(
                          tooltip: 'am Gerät zeigen',
                          onPressed: spec.isOff ? null : () => onTest!(spec, mode),
                          icon: Icon(Icons.play_arrow_rounded, color: l.accent),
                        ),
                ),
              ]),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      N8Select<String>(
        label: 'Ansteuerung',
        value: mode,
        items: ledModes,
        onChanged: (v) => set('ledMode', v ?? 'auto'),
        help: switch (mode) {
          'auto' => 'Nimmt den ersten Weg, der am Gerät geht: Funkgerät-Firmware (ELINK) → LED-Treiber → Tasten-LED → Benachrichtigungs-LED. '
              'Hersteller-Nachrichten gehen zusätzlich raus, wenn welche eingetragen oder gefunden sind.',
          'sysfs' => 'Schreibt direkt in /sys/class/leds. Geht nur, wenn die Firmware das für Apps erlaubt.',
          'input' => 'LEDs am Tastenfeld/Eingabegerät (ab Android 12).',
          'notify' => 'Benachrichtigungs-LED über eine stille Benachrichtigung. Viele Geräte zeigen sie nur bei dunklem Display.',
          'broadcast' => 'Nur Systemnachrichten an die Hersteller-Firmware (Vorlagen unten).',
          'firmware' => 'ELINK-Geräte (YM-258 u. a.): Der Client meldet der Firmware Senden, Empfang und Verbindung, sie schaltet '
              'selbst Rot (Senden) und Grün (Empfang). Farben und Muster bestimmt die Firmware.',
          _ => 'Der Client lässt die LED in Ruhe.',
        },
      ),
      const SizedBox(height: 4),
      N8Switch(
        label: 'Nur auf PoC-Funkgeräten',
        help: 'Aus: auch auf normalen Handys mit Benachrichtigungs-LED.',
        value: get('ledOnlyPoc') != false,
        onChanged: (v) => set('ledOnlyPoc', v),
      ),
      const SizedBox(height: 6),
      for (final (id, label, key) in ledStates) row(id, label, key),
      const SizedBox(height: 6),
      N8Field(
        label: 'Hersteller-Nachrichten (Vorlagen)',
        hint: 'com.hersteller.LED color={color} on={on}  ;  weitere mit ;',
        value: _s('ledIntents', ''),
        mono: true,
        onChanged: (v) => set('ledIntents', v),
        help: 'Eine Vorlage je Eintrag: AKTION feld=wert … @paket. Platzhalter {state} {color} {on} {r} {g} {b} {argb} '
            '{pattern} {onMs} {offMs}. Die Namen kennt nur die Firmware – „LED-Schnittstellen suchen“ in „Gerät programmieren“ '
            'liest sie per USB aus.',
      ),
    ]);
  }
}


/// Eine LED des Treibers: Name, Farbkanal (automatisch oder von Hand) und Einzeltest.
/// [assigned] = aktuelle Zuordnung von Hand (leer = automatisch).
class LedNodeRow extends StatelessWidget {
  final LedNode node;
  final String assigned;
  final ValueChanged<String>? onAssign;
  final VoidCallback? onTest;
  final bool lit;
  const LedNodeRow(this.node, {super.key, this.assigned = '', this.onAssign, this.onTest, this.lit = false});

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final eff = node.withAssigned(assigned.isEmpty ? null : assigned);
    final dot = switch (eff.channel) {
      'r' => const LedSpec('red', 'on'),
      'g' => const LedSpec('green', 'on'),
      'b' => const LedSpec('blue', 'on'),
      'w' => const LedSpec('white', 'on'),
      _ => LedSpec.off,
    };
    final info = Text(
      '${node.writable ? '✓' : '✗'} ${node.path}  (max ${node.max})${node.kernelDriven && !node.name.contains('backlight') ? '  · Kernel: ${node.trigger}' : ''}',
      style: TextStyle(fontSize: 11.5, fontFamily: n8Mono, color: node.writable ? l.text : l.textFaint),
    );
    if (!node.assignable || onAssign == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(children: [
          Expanded(child: info),
          Text(node.writable ? ledChannelLabel(eff.channel) : 'gesperrt', style: TextStyle(fontSize: 11.5, color: l.textFaint)),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(children: [
        LedDot(lit ? const LedSpec('white', 'on') : dot, size: 12),
        const SizedBox(width: 8),
        Expanded(child: info),
        const SizedBox(width: 8),
        SizedBox(
          width: 170,
          child: N8Select<String>(
            label: 'Farbe dieser LED',
            value: assigned,
            items: [
              for (final (id, label) in ledChannelItems)
                (id, id.isEmpty ? 'automatisch (${node.autoChannel.isEmpty ? 'aus' : ledChannelLabel(node.autoChannel)})' : label),
            ],
            onChanged: (v) => onAssign!(v ?? ''),
          ),
        ),
        IconButton(
          tooltip: 'nur diese LED 3 s einschalten',
          onPressed: onTest,
          icon: Icon(Icons.flashlight_on_outlined, color: l.accent, size: 20),
        ),
      ]),
    );
  }
}
