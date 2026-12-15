// Kuando Busylight (1.79.0): Einstellungen – Licht je Zustand, Töne je Ereignis, Helligkeit, Lautstärke, Tests.
// Kompakt: eine Zeile je Zustand bzw. Ereignis mit Vorschau-LED und ▶ zum Ausprobieren am Gerät.

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/busylight.dart';
import '../../core/device_led.dart';
import '../../theme/n8_theme.dart';
import '../widgets/led_editor.dart';
import '../widgets/n8_widgets.dart';

const _durations = <(int, String)>[(1, '1 s'), (2, '2 s'), (3, '3 s'), (5, '5 s'), (10, '10 s')];

class BusylightBox extends StatelessWidget {
  final AppController app;
  const BusylightBox(this.app, {super.key});

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return ListenableBuilder(
      listenable: app.busylight,
      builder: (context, _) {
        final bl = app.busylight;
        final s = app.settings;
        final narrow = MediaQuery.sizeOf(context).width < 620;
        final on = bl.enabled;
        final ready = on && bl.connected;
        void save() {
          unawaited(app.saveSettings());
          bl.reapply();
        }

        void setSpec(String key, String v) {
          s.bl[key] = v;
          save();
        }

        final stateLabel = busylightStates.firstWhere((e) => e.$1 == bl.state, orElse: () => busylightStates.last).$2;
        final colorItems = [for (final c in ledColors) (c.$1, c.$2)];
        final patItems = [for (final p in ledPatterns) (p.$1, p.$2)];
        final toneItems = [for (final t in busylightTones) (t.$1, t.$2)];

        Widget heading(String t) => Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 6),
              child: Text(t, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim)),
            );

        Widget row({required Widget lead, required String label, required bool hi, required List<Widget> selects, VoidCallback? onPlay, String playTip = 'am Busylight zeigen'}) {
          final play = SizedBox(
            width: 40,
            child: IconButton(
              tooltip: playTip,
              visualDensity: VisualDensity.compact,
              onPressed: ready ? onPlay : null,
              icon: Icon(Icons.play_arrow_rounded, color: onPlay == null || !ready ? l.textFaint : l.accent),
            ),
          );
          final title = Row(children: [
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: l.text))),
            if (hi) ...[const SizedBox(width: 6), N8Chip('jetzt', tone: N8Tone.ok, small: true)],
          ]);
          final sel = Row(children: [
            Expanded(child: selects[0]),
            const SizedBox(width: 8),
            Expanded(child: selects[1]),
          ]);
          return Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
            decoration: BoxDecoration(
              color: hi ? l.accentSoft : null,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: hi ? l.accent.withValues(alpha: .5) : l.glassBorder),
            ),
            child: narrow
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [lead, const SizedBox(width: 10), Expanded(child: title), play]),
                    Padding(padding: const EdgeInsets.only(right: 6), child: sel),
                  ])
                : Row(children: [
                    lead,
                    const SizedBox(width: 12),
                    SizedBox(width: 170, child: title),
                    const SizedBox(width: 8),
                    Expanded(child: sel),
                    play,
                  ]),
          );
        }

        // ------------------------------------------------ Kopf: Gerät und was es gerade zeigt
        final status = !busylightSupported && !app.demo
            ? const N8Chip('nur unter Linux und Windows', tone: N8Tone.idle, icon: Icons.info_outline)
            : !s.busylight
                ? const N8Chip('ausgeschaltet', tone: N8Tone.idle, icon: Icons.power_settings_new_rounded)
                : bl.connected
                    ? N8Chip('${bl.deviceName.replaceAll(RegExp(r' \(.*\)$'), '')} · ${bl.testing != null ? 'Test: ${bl.shown.label}' : '$stateLabel → ${bl.shown.label}'}',
                        tone: N8Tone.ok, icon: Icons.usb_rounded)
                    : bl.denied.isNotEmpty
                        ? const N8Chip('gefunden – kein Zugriff', tone: N8Tone.warn, icon: Icons.lock_outline_rounded)
                        : const N8Chip('kein Busylight angeschlossen', tone: N8Tone.idle, icon: Icons.usb_off_rounded);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            LedDot(ready ? bl.shown : LedSpec.off, size: 20),
            status,
            if (ready && bl.playing != null) N8Chip('♪ ${bl.playing}', tone: N8Tone.info, icon: Icons.music_note_rounded),
          ]),
          if (on && bl.denied.isNotEmpty && (Platform.isLinux || app.demo)) ...[
            const SizedBox(height: 8),
            Row(children: [
              const Icon(Icons.info_outline, size: 16, color: Color(0xFFFFB020)),
              const SizedBox(width: 6),
              Expanded(
                  child: Text('Linux braucht eine udev-Regel, damit der Client das Busylight schalten darf (einmalig, Admin-Kennwort).',
                      style: TextStyle(fontSize: 12.5, color: l.text, height: 1.3))),
              const SizedBox(width: 8),
              N8Button('Freigeben', icon: Icons.lock_open_rounded, small: true, kind: N8BtnKind.primary, onPressed: () async {
                final m = await app.permChecker.fix('busylight');
                if (context.mounted && m.isNotEmpty) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(m)));
              }),
            ]),
          ],
          const SizedBox(height: 4),
          N8Switch(
            label: 'Busylight verwenden',
            help: 'Kuando Busylight Alpha und Omega am USB – wird beim Einstecken automatisch erkannt.',
            value: s.busylight,
            onChanged: (v) {
              s.busylight = v;
              save();
            },
          ),
          if (s.busylight) ...[
            N8Slider(
              label: 'Helligkeit',
              valueText: '${s.blBright} %',
              value: s.blBright.toDouble(),
              min: 10,
              max: 100,
              divisions: 18,
              onChanged: (v) {
                s.blBright = v.round();
                bl.reapply();
              },
              onChangeEnd: (_) => save(),
            ),
            heading('LICHT JE ZUSTAND'),
            for (final (id, label, key) in busylightStates)
              Builder(builder: (_) {
                final spec = LedSpec.parse(s.blSpec(key));
                return row(
                  lead: LedDot(spec),
                  label: label,
                  hi: ready && bl.testing == null && bl.state == id,
                  selects: [
                    N8Select<String>(label: 'Farbe', value: spec.color, items: colorItems, onChanged: (v) => setSpec(key, '${v ?? 'off'}:${spec.pattern}')),
                    N8Select<String>(label: 'Muster', value: spec.pattern, items: patItems, onChanged: (v) => setSpec(key, '${spec.color}:${v ?? 'on'}')),
                  ],
                  onPlay: spec.isOff ? null : () => bl.test(spec, label: label),
                );
              }),
            heading('TÖNE BEI EREIGNISSEN'),
            N8Switch(
              label: 'Töne abspielen',
              help: 'Der Klingelton läuft so lange wie eingestellt und hört dann von selbst auf.',
              value: s.blSound,
              onChanged: (v) {
                s.blSound = v;
                if (!v) bl.stopSound();
                save();
              },
            ),
            if (s.blSound) ...[
              N8Slider(
                label: 'Lautstärke',
                valueText: '${s.blVolume} von 7',
                value: s.blVolume.toDouble(),
                min: 1,
                max: 7,
                divisions: 6,
                onChanged: (v) {
                  s.blVolume = v.round();
                  bl.reapply();
                },
                onChangeEnd: (_) => save(),
              ),
              for (final (_, label, key) in busylightEvents)
                Builder(builder: (_) {
                  final snd = BusylightSound.parse(s.blSpec(key));
                  return row(
                    lead: Icon(snd.isOff ? Icons.notifications_off_outlined : Icons.notifications_active_outlined, size: 18, color: snd.isOff ? l.textFaint : l.accent),
                    label: label,
                    hi: ready && bl.playing == label,
                    selects: [
                      N8Select<String>(label: 'Ton', value: snd.tone, items: toneItems, onChanged: (v) => setSpec(key, '${v ?? 'off'}:${snd.seconds}')),
                      N8Select<int>(label: 'Dauer', value: snd.seconds, items: _durations, onChanged: (v) => setSpec(key, '${snd.tone}:${v ?? 1}')),
                    ],
                    onPlay: snd.isOff ? null : () => bl.play(snd, label: label),
                    playTip: 'Ton am Busylight abspielen',
                  );
                }),
            ],
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              N8Button('Alle Farben testen', icon: Icons.palette_outlined, small: true, kind: N8BtnKind.primary, onPressed: ready && bl.testing == null ? () => bl.cycle() : null),
              N8Button('Ton stoppen', icon: Icons.stop_rounded, small: true, onPressed: ready && bl.playing != null ? bl.stopSound : null),
              N8Button('Neu suchen', icon: Icons.refresh_rounded, small: true, onPressed: () => bl.rescan(force: true)),
            ]),
            const SizedBox(height: 8),
            Text(bl.describe(), style: TextStyle(fontSize: 12, color: l.textDim, height: 1.35)),
          ],
        ]);
      },
    );
  }
}
