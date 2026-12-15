// Kuando Busylight (1.79.0): Einstellungen – Licht je Zustand, Töne je Ereignis, Helligkeit, Lautstärke, Tests.
// Kompakt: je Zustand bzw. Ereignis eine Kachel (Vorschau, aktuelle Wahl, ▶ am Gerät). Antippen öffnet die Auswahl
// mit Farbtupfern bzw. Klingeltönen – das Busylight zeigt bzw. spielt die Wahl dabei sofort.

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
        final on = bl.enabled;
        final ready = on && bl.connected;
        void save() {
          unawaited(app.saveSettings());
          bl.reapply();
        }

        Widget heading(String t) => Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 8),
              child: Text(t, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: l.textDim)),
            );

        final stateLabel = busylightStates.firstWhere((e) => e.$1 == bl.state, orElse: () => busylightStates.last).$2;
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

        final bright = N8Slider(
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
        );
        final volume = N8Slider(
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
          onChangeEnd: (_) {
            save();
            if (ready) bl.play(const BusylightSound('quiet', 1), label: 'Lautstärke');
          },
        );

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // ------------------------------------------------ Kopf: Gerät und was es gerade zeigt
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
          _Columns([
            N8Switch(
              label: 'Busylight verwenden',
              help: 'Alpha und Omega am USB – wird beim Einstecken erkannt.',
              value: s.busylight,
              onChanged: (v) {
                s.busylight = v;
                save();
              },
            ),
            N8Switch(
              label: 'Töne bei Ereignissen',
              help: 'Klingelton für die eingestellte Dauer, dann Ruhe.',
              value: s.blSound,
              onChanged: !s.busylight
                  ? null
                  : (v) {
                      s.blSound = v;
                      if (!v) bl.stopSound();
                      save();
                    },
            ),
          ]),
          if (s.busylight) ...[
            const SizedBox(height: 4),
            _Columns([bright, if (s.blSound) volume]),
            heading('LICHT JE ZUSTAND'),
            _Grid([
              for (final (id, label, key) in busylightStates)
                Builder(builder: (_) {
                  final spec = LedSpec.parse(s.blSpec(key));
                  return _Tile(
                    lead: LedDot(spec, size: 18),
                    title: label,
                    value: spec.label,
                    now: ready && bl.testing == null && bl.state == id,
                    onTap: () => _pickLight(context, app, key, label),
                    onPlay: ready && !spec.isOff ? () => bl.test(spec, label: label) : null,
                    playTip: 'am Busylight zeigen',
                  );
                }),
            ]),
            if (s.blSound) ...[
              heading('TÖNE BEI EREIGNISSEN'),
              _Grid([
                for (final (_, label, key) in busylightEvents)
                  Builder(builder: (_) {
                    final snd = BusylightSound.parse(s.blSpec(key));
                    return _Tile(
                      lead: Icon(snd.isOff ? Icons.notifications_off_outlined : Icons.notifications_active_outlined, size: 19, color: snd.isOff ? l.textFaint : l.accent),
                      title: label,
                      value: snd.label,
                      now: ready && bl.playing == label,
                      onTap: () => _pickSound(context, app, key, label),
                      onPlay: ready && !snd.isOff ? () => bl.play(snd, label: label) : null,
                      playTip: 'Ton abspielen',
                    );
                  }),
              ]),
            ],
            const SizedBox(height: 12),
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

/// Zwei Bedienelemente nebeneinander (schmal: untereinander).
class _Columns extends StatelessWidget {
  final List<Widget> children;
  const _Columns(this.children);
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 560 || children.length < 2) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(width: 24), Expanded(child: children[i])],
        ]);
      });
}

/// Kacheln in 1–3 Spalten (je nach Breite).
class _Grid extends StatelessWidget {
  final List<Widget> tiles;
  const _Grid(this.tiles);
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final cols = c.maxWidth >= 840 ? 3 : (c.maxWidth >= 500 ? 2 : 1);
        final w = ((c.maxWidth - (cols - 1) * 8) / cols).floorToDouble();
        return Wrap(spacing: 8, runSpacing: 8, children: [for (final t in tiles) SizedBox(width: w, child: t)]);
      });
}

class _Tile extends StatelessWidget {
  final Widget lead;
  final String title, value, playTip;
  final bool now;
  final VoidCallback onTap;
  final VoidCallback? onPlay;
  const _Tile({required this.lead, required this.title, required this.value, required this.now, required this.onTap, this.onPlay, this.playTip = ''});

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 2, 8),
          decoration: BoxDecoration(
            color: now ? l.accentSoft : l.inputBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: now ? l.accentBorder : l.glassBorder),
          ),
          child: Row(children: [
            SizedBox(width: 22, child: Center(child: lead)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: l.text))),
                  if (now) ...[const SizedBox(width: 6), const N8Chip('jetzt', tone: N8Tone.ok, small: true)],
                ]),
                const SizedBox(height: 1),
                Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: l.textDim)),
              ]),
            ),
            IconButton(
              tooltip: playTip,
              visualDensity: VisualDensity.compact,
              onPressed: onPlay,
              icon: Icon(Icons.play_arrow_rounded, color: onPlay == null ? l.textFaint : l.accent),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Runder Farbtupfer zum Auswählen.
class _Swatch extends StatelessWidget {
  final Color? color;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Swatch(this.color, this.label, this.selected, this.onTap);
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return Tooltip(
      message: label,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color ?? const Color(0xFF2A2E35),
            border: Border.all(color: selected ? l.text : l.glassBorder, width: selected ? 3 : 1),
            boxShadow: color != null && selected ? [BoxShadow(color: color!.withValues(alpha: .6), blurRadius: 14)] : null,
          ),
          child: color == null ? Icon(Icons.block_rounded, size: 18, color: l.textDim) : (selected ? const Icon(Icons.check_rounded, size: 20, color: Colors.black87) : null),
        ),
      ),
    );
  }
}

/// Auswahl Farbe + Muster für einen Zustand. Jede Wahl zeigt das Busylight 3 s lang.
Future<void> _pickLight(BuildContext context, AppController app, String key, String label) => showN8Dialog<void>(
      context,
      title: label,
      subtitle: 'Farbe und Muster des Busylight',
      width: 420,
      body: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final l = N8Scope.of(context);
        final spec = LedSpec.parse(app.settings.blSpec(key));
        void apply(LedSpec n) {
          app.settings.bl[key] = '$n';
          unawaited(app.saveSettings());
          app.busylight.reapply();
          if (!n.isOff && app.busylight.connected) app.busylight.test(n, label: label);
          set(() {});
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: LedDot(spec, size: 34)),
          const SizedBox(height: 14),
          Text('Farbe', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: l.textDim)),
          const SizedBox(height: 6),
          Wrap(alignment: WrapAlignment.center, children: [
            for (final (id, name, rgb) in ledColors) _Swatch(id == 'off' ? null : Color(0xFF000000 | rgb), name, spec.color == id, () => apply(LedSpec(id, spec.pattern))),
          ]),
          const SizedBox(height: 14),
          Text('Muster', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: l.textDim)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (id, name, _, _) in ledPatterns)
              ChoiceChip(label: Text(name), selected: spec.pattern == id, onSelected: spec.isOff ? null : (_) => apply(LedSpec(spec.color, id))),
          ]),
        ]);
      }),
      actions: (ctx) => [N8Button('Fertig', kind: N8BtnKind.primary, onPressed: () => Navigator.pop(ctx))],
    );

/// Auswahl Klingelton + Dauer für ein Ereignis. Jede Wahl spielt den Ton kurz an.
Future<void> _pickSound(BuildContext context, AppController app, String key, String label) => showN8Dialog<void>(
      context,
      title: label,
      subtitle: 'Klingelton des Busylight',
      width: 440,
      body: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final l = N8Scope.of(context);
        final snd = BusylightSound.parse(app.settings.blSpec(key));
        void apply(BusylightSound n, {bool preview = true}) {
          app.settings.bl[key] = '$n';
          unawaited(app.saveSettings());
          app.busylight.reapply();
          if (n.isOff) {
            app.busylight.stopSound();
          } else if (preview && app.busylight.connected) {
            app.busylight.play(BusylightSound(n.tone, n.seconds.clamp(1, 3)), label: label);
          }
          set(() {});
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (id, name, _) in busylightTones)
              ChoiceChip(
                avatar: Icon(id == 'off' ? Icons.notifications_off_outlined : Icons.music_note_rounded, size: 16),
                label: Text(name),
                selected: snd.tone == id,
                onSelected: (_) => apply(BusylightSound(id, snd.seconds)),
              ),
          ]),
          const SizedBox(height: 14),
          Text('Dauer', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: l.textDim)),
          const SizedBox(height: 6),
          N8Seg<int>(items: _durations, value: snd.seconds, onChanged: (v) => apply(BusylightSound(snd.tone, v), preview: false)),
        ]);
      }),
      actions: (ctx) => [
        N8Button('Ton stoppen', icon: Icons.stop_rounded, onPressed: () => app.busylight.stopSound()),
        N8Button('Fertig', kind: N8BtnKind.primary, onPressed: () {
          app.busylight.stopSound();
          Navigator.pop(ctx);
        }),
      ],
    );
