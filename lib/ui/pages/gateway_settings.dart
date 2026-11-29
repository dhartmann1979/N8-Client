// Einstellungen „Betriebsart“ (Client · Crosslink · Gateway) und „Gateway“ (Funkgerät an der Soundkarte:
// PTT und Squelch über COM-Port, CM108/CM119-GPIO oder VOX).

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../gateway/cm108.dart';
import '../../gateway/serial_port.dart';
import '../../theme/n8_theme.dart';
import '../widgets/n8_widgets.dart';
import 'settings_page.dart' show SettingsSection, settingsJump;

Widget _note(N8Look l, Color c, IconData i, String t) => Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.withValues(alpha: .4)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(i, size: 18, color: c),
        const SizedBox(width: 10),
        Expanded(child: Text(t, softWrap: true, style: TextStyle(fontSize: 12.5, height: 1.45, color: l.text))),
      ]),
    );

Widget _label(N8Look l, String t) => Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Text(t, style: TextStyle(fontSize: 11, letterSpacing: 1.1, fontWeight: FontWeight.w800, color: l.textDim)),
    );

/// Kleine Statusanzeige (LED mit Text).
class GwLed extends StatelessWidget {
  final String label;
  final bool on;
  final Color color;
  const GwLed(this.label, this.on, this.color, {super.key});
  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: on ? color.withValues(alpha: .16) : l.inputBg,
        border: Border.all(color: on ? color.withValues(alpha: .8) : l.glassBorder),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on ? color : l.textFaint,
            boxShadow: on ? [BoxShadow(color: color.withValues(alpha: .7), blurRadius: 10)] : null,
          ),
        ),
        const SizedBox(width: 8),
        Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: l.text)),
      ]),
    );
  }
}

// ------------------------------------------------------------------ Betriebsart
class ModeSettings extends StatefulWidget {
  final AppController app;
  const ModeSettings(this.app, {super.key});
  @override
  State<ModeSettings> createState() => _ModeSettingsState();
}

class _ModeSettingsState extends State<ModeSettings> {
  AppController get app => widget.app;

  Future<void> _set(void Function() f) async {
    setState(f);
    await app.saveSettings();
    await app.applyGateway();
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final s = app.settings;
    final modes = <(String, String, IconData, String, String)>[
      ('client', 'Client', Icons.person_outline, 'Am Rechner oder Handy funken – Mikrofon, Lautsprecher, PTT-Taste.', 'Client-Typ 2 · Band „PC Only“'),
      ('crosslink', 'Crosslink', Icons.link_rounded, 'Verbindung zu einem anderen Netz oder Server (z. B. über ein zweites Programm oder Funkgerät).', 'Client-Typ 0 · Band „Crosslink“'),
      ('gateway', 'Gateway', Icons.cell_tower_rounded, 'Ein Funkgerät hängt an der Soundkarte: Empfang aus FRN wird gesendet, was das Funkgerät empfängt, geht nach FRN.', 'Client-Typ 1 · Band mit Frequenz'),
    ];
    final online = app.frn.online;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LayoutBuilder(builder: (_, c) {
        final cols = c.maxWidth >= 720 ? 3 : 1;
        final w = (c.maxWidth - (cols - 1) * 10) / cols;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final m in modes)
            SizedBox(
              width: w,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => unawaited(_set(() => s.opMode = m.$1)),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: s.opMode == m.$1 ? l.accentSoft : l.inputBg,
                      border: Border.all(color: s.opMode == m.$1 ? l.accent : l.glassBorder, width: s.opMode == m.$1 ? 2 : 1),
                    ),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(m.$3, size: 28, color: s.opMode == m.$1 ? l.accent : l.textDim),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text(m.$2, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: l.text))),
                            if (s.opMode == m.$1) Icon(Icons.check_circle, size: 18, color: l.accent),
                          ]),
                          const SizedBox(height: 4),
                          Text(m.$4, softWrap: true, style: TextStyle(fontSize: 12.5, color: l.textDim, height: 1.4)),
                          const SizedBox(height: 6),
                          Text(m.$5, style: TextStyle(fontFamily: n8Mono, fontSize: 11, color: l.accent)),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
        ]);
      }),
      if (s.opMode == 'gateway') ...[
        const SizedBox(height: 16),
        _label(l, 'FREQUENZ DES GATEWAYS (BAND-ANGABE IN FRN)'),
        LayoutBuilder(builder: (_, c) {
          final wide = c.maxWidth >= 600;
          final f = N8Field(
            label: 'Frequenz (MHz)',
            icon: Icons.radio_outlined,
            value: s.gwFreq,
            hint: 'z. B. 446.00625',
            mono: true,
            keyboard: const TextInputType.numberWithOptions(decimal: true),
            formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            onChanged: (v) => unawaited(_set(() => s.gwFreq = v)),
          );
          final tone = N8Field(
            label: s.gwTone == 'DCS' ? 'DCS-Code' : 'CTCSS (Hz)',
            icon: Icons.graphic_eq,
            value: s.gwToneVal,
            hint: s.gwTone == 'DCS' ? 'z. B. 023' : 'z. B. 88.5',
            mono: true,
            onChanged: (v) => unawaited(_set(() => s.gwToneVal = v)),
          );
          final mod = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Betriebsart', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: l.textDim)),
            const SizedBox(height: 6),
            N8Seg<String>(items: const [('FM', 'FM'), ('AM', 'AM'), ('DIG', 'Digital')], value: s.gwMod, onChanged: (v) => unawaited(_set(() => s.gwMod = v))),
            const SizedBox(height: 12),
            Text('Rufton / Squelch', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: l.textDim)),
            const SizedBox(height: 6),
            N8Seg<String>(items: const [('CTC', 'CTCSS'), ('DCS', 'DCS'), ('NONE', 'ohne')], value: s.gwTone, onChanged: (v) => unawaited(_set(() => s.gwTone = v))),
          ]);
          if (!wide) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [f, const SizedBox(height: 10), mod, const SizedBox(height: 10), if (s.gwTone != 'NONE') tone]);
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(children: [f, const SizedBox(height: 10), if (s.gwTone != 'NONE') tone])),
            const SizedBox(width: 16),
            Expanded(child: mod),
          ]);
        }),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          N8Chip('Band: ${s.gatewayBand}', icon: Icons.sell_outlined, tone: N8Tone.info),
        ]),
      ],
      const SizedBox(height: 14),
      _note(
        l,
        N8Colors.blue,
        Icons.info_outline,
        'Die Betriebsart wird beim Anmelden an den Server übermittelt (Client-Typ und Band). Ob ein Konto als Gateway oder '
        'Crosslink zugelassen ist, entscheidet der Server bzw. sein Betreiber. '
        '${s.opMode == 'client' ? '' : 'PTT, Squelch und VOX stellt ihr unter „Gateway“ ein.'}',
      ),
      if (online) ...[
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: N8Button('Neu verbinden, um zu übernehmen', small: true, icon: Icons.sync_rounded, onPressed: () async {
            await app.disconnect();
            unawaited(app.connect());
          }),
        ),
      ],
    ]);
  }
}

// ------------------------------------------------------------------ Gateway
class GatewaySettings extends StatefulWidget {
  final AppController app;
  final VoidCallback? onJump;
  const GatewaySettings(this.app, {super.key, this.onJump});
  @override
  State<GatewaySettings> createState() => _GatewaySettingsState();
}

class _GatewaySettingsState extends State<GatewaySettings> {
  AppController get app => widget.app;
  List<String> ports = [];
  List<Cm108Device> cards = [];
  bool loading = false;

  @override
  void initState() {
    super.initState();
    unawaited(_scan());
  }

  Future<void> _scan() async {
    setState(() => loading = true);
    final p = await listSerialPorts();
    final c = await listCm108();
    if (!mounted) return;
    setState(() {
      ports = p;
      cards = c;
      loading = false;
    });
  }

  Future<void> _set(void Function() f, {bool reopen = true}) async {
    setState(f);
    await app.saveSettings();
    if (reopen) await app.applyGateway();
  }

  bool get _serialOk => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final s = app.settings;
    final g = app.gateway;
    final narrow = MediaQuery.sizeOf(context).width < 700;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (s.opMode == 'client')
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _note(l, N8Colors.amber, Icons.info_outline,
                'Die Betriebsart ist „Client“ – das Gateway ist aus. Unter „Betriebsart“ auf Gateway (oder Crosslink) umstellen.'),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: N8Button('Als Gateway betreiben', small: true, kind: N8BtnKind.primary, icon: Icons.cell_tower_rounded, onPressed: () async {
                await _set(() => s.opMode = 'gateway');
              }),
            ),
          ]),
        ),
      SettingsSection('gwstatus', 'Status', Icons.monitor_heart_outlined, 'Interface, Squelch, Funkgeräte-PTT und Eingangspegel live',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              GwLed(g.enabled ? (g.ready ? g.ifName : 'Interface: Fehler') : 'aus', g.enabled && g.ready, N8Colors.green),
              GwLed('Squelch offen', g.cosRaw, N8Colors.blue),
              GwLed('Sende nach FRN', app.pttActive && app.pttSource == 'gateway', N8Colors.violet),
              GwLed('Funkgerät PTT', g.radioPtt, N8Colors.red),
            ]),
            if (g.error.isNotEmpty) ...[
              const SizedBox(height: 10),
              _note(l, N8Colors.red, Icons.error_outline, g.error),
            ],
            const SizedBox(height: 12),
            Row(children: [
              SizedBox(width: 120, child: Text('Eingang (ungeregelt)', style: TextStyle(fontSize: 12, color: l.textDim))),
              Expanded(child: LevelMeter(read: () => g.level, height: 12, segments: 36, showDb: true)),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              N8Button('PTT testen (2 s)', small: true, icon: Icons.podcasts_rounded, onPressed: g.enabled ? () => unawaited(g.testPtt()) : null),
              N8Button('Interface neu öffnen', small: true, icon: Icons.refresh, onPressed: g.enabled ? () => unawaited(app.applyGateway()) : null),
              N8Button('Soundkarte wählen (Audio)', small: true, icon: Icons.graphic_eq, onPressed: () {
                settingsJump = 'audio';
                widget.onJump?.call();
              }),
            ]),
          ])),
      SettingsSection('gwif', 'Interface', Icons.cable_rounded, 'COM-Port, USB-Soundkarte (CM108/CM119) oder ohne Steuerleitung',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: N8Seg<String>(
                items: [
                  if (_serialOk) ('serial', 'COM-Port'),
                  if (cm108Supported) ('cm108', 'USB-Soundkarte (CM108)'),
                  ('vox', 'Ohne Steuerleitung'),
                ],
                value: s.gwIf,
                onChanged: (v) => unawaited(_set(() => s.gwIf = v)),
              ),
            ),
            const SizedBox(height: 12),
            if (s.gwIf == 'serial') ..._serial(l),
            if (s.gwIf == 'cm108') ..._cm108(l),
            if (s.gwIf == 'vox')
              _note(l, N8Colors.amber, Icons.warning_amber_rounded,
                  'Notlösung ohne Steuerleitungen: Mit eingeschalteter VOX (unten) sendet der Client nach FRN, sobald am Eingang Ton anliegt – '
                  'ist sie aus, geht nur Ton aus FRN zum Funkgerät. '
                  'Das Funkgerät muss selbst per VOX senden, wenn Ton aus FRN kommt – oder die PTT über ein anderes Interface. '
                  'Der Squelch des Funkgeräts sollte geschlossen sein, sonst sendet Rauschen dauerhaft nach FRN.'),
          ])),
      SettingsSection('gwvox', 'VOX', Icons.multitrack_audio_rounded,
          !s.gwVox
              ? 'Aus'
              : g.usesVox
                  ? 'Aktiv: Squelch aus dem Eingangspegel'
                  : 'Eingeschaltet – wirkt erst ohne Squelch-Leitung',
          open: s.gwVox || g.noCosLine,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            N8Switch(
              label: 'VOX verwenden',
              help: 'Squelch aus dem Eingangspegel statt über eine Leitung – nur wirksam, wenn keine Squelch-Leitung gewählt ist. '
                  'Standard: aus. Solange die VOX aus ist, hört der Client die Soundkarte nicht dauerhaft ab.',
              value: s.gwVox,
              onChanged: (v) => unawaited(_set(() => s.gwVox = v)),
            ),
            const SizedBox(height: 8),
            if (g.noCosLine && !s.gwVox)
              _note(l, N8Colors.amber, Icons.info_outline,
                  'Keine Squelch-Leitung gewählt und VOX aus: Ton aus FRN geht zum Funkgerät, aber nichts wird nach FRN gesendet.'),
            if (s.gwVox) ...[
            N8Slider(
              label: 'Schwelle',
              valueText: '${s.gwVoxDb.round()} dBFS',
              value: s.gwVoxDb,
              min: -70,
              max: -10,
              divisions: 60,
              help: 'Liegt der Eingang darüber, gilt der Squelch als offen. Am Pegel oben einstellen: knapp über dem Rauschen.',
              onChanged: (v) => setState(() => s.gwVoxDb = v),
              onChangeEnd: (_) => unawaited(_set(() {}, reopen: false)),
            ),
            N8Slider(
              label: 'Ansprechzeit',
              valueText: '${s.gwVoxAttackMs} ms',
              value: s.gwVoxAttackMs.toDouble(),
              min: 20,
              max: 500,
              divisions: 24,
              help: 'So lange muss der Pegel anliegen – verhindert Auslösen durch Knackser.',
              onChanged: (v) => setState(() => s.gwVoxAttackMs = v.round()),
              onChangeEnd: (_) => unawaited(_set(() {}, reopen: false)),
            ),
            N8Slider(
              label: 'Haltezeit',
              valueText: '${(s.gwVoxHangMs / 1000).toStringAsFixed(1)} s',
              value: s.gwVoxHangMs.toDouble(),
              min: 200,
              max: 5000,
              divisions: 24,
              help: 'So lange bleibt gesendet, nachdem der Pegel abgefallen ist – überbrückt Sprechpausen.',
              onChanged: (v) => setState(() => s.gwVoxHangMs = v.round()),
              onChangeEnd: (_) => unawaited(_set(() {}, reopen: false)),
            ),
            ],
          ])),
      SettingsSection('gwtimes', 'Zeiten & Schutz', Icons.timer_outlined, 'Nachlauf, Sperre nach dem Senden, Höchstdauer',
          open: !narrow,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            N8Slider(
              label: 'PTT-Nachlauf am Funkgerät',
              valueText: '${s.gwTailMs} ms',
              value: s.gwTailMs.toDouble(),
              min: 0,
              max: 2000,
              divisions: 40,
              help: 'So lange bleibt das Funkgerät nach Empfangsende getastet – damit das Ende nicht abgeschnitten wird.',
              onChanged: (v) => setState(() => s.gwTailMs = v.round()),
              onChangeEnd: (_) => unawaited(_set(() {}, reopen: false)),
            ),
            N8Slider(
              label: 'Squelch-Nachlauf (Leitung)',
              valueText: '${s.gwSqlHangMs} ms',
              value: s.gwSqlHangMs.toDouble(),
              min: 0,
              max: 2000,
              divisions: 40,
              help: 'Überbrückt kurzes Flattern der Squelch-Leitung.',
              onChanged: (v) => setState(() => s.gwSqlHangMs = v.round()),
              onChangeEnd: (_) => unawaited(_set(() {}, reopen: false)),
            ),
            N8Slider(
              label: 'Sperre nach eigenem Senden',
              valueText: '${s.gwLockoutMs} ms',
              value: s.gwLockoutMs.toDouble(),
              min: 0,
              max: 3000,
              divisions: 30,
              help: 'Nach dem Tasten des Funkgeräts wird der Squelch so lange ignoriert (Ausklingen, Rauschschwanz) – keine Rückkopplung.',
              onChanged: (v) => setState(() => s.gwLockoutMs = v.round()),
              onChangeEnd: (_) => unawaited(_set(() {}, reopen: false)),
            ),
            N8Slider(
              label: 'Funkgerät höchstens tasten',
              valueText: s.gwRadioTimeoutSec == 0 ? 'unbegrenzt' : '${s.gwRadioTimeoutSec} s',
              value: s.gwRadioTimeoutSec.toDouble(),
              min: 0,
              max: 600,
              divisions: 20,
              help: 'Schutz für Sender und Frequenz. Die Sendezeitbegrenzung nach FRN steht unter PTT & Tasten.',
              onChanged: (v) => setState(() => s.gwRadioTimeoutSec = v.round()),
              onChangeEnd: (_) => unawaited(_set(() {}, reopen: false)),
            ),
          ])),
    ]);
  }

  List<Widget> _serial(N8Look l) {
    final s = app.settings;
    final items = <(String, String)>[
      for (final p in {...ports, if (s.gwPort.isNotEmpty) s.gwPort}) (p, p),
    ];
    return [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: N8Select<String>(
            label: 'COM-Port',
            value: s.gwPort,
            items: items.isEmpty ? [('', 'Kein COM-Port gefunden')] : items,
            onChanged: (v) => unawaited(_set(() => s.gwPort = v ?? '')),
          ),
        ),
        const SizedBox(width: 8),
        N8Button(loading ? '…' : 'Suchen', icon: Icons.refresh, onPressed: loading ? null : _scan),
      ]),
      const SizedBox(height: 14),
      Text('PTT (Ausgang)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: l.textDim)),
      const SizedBox(height: 6),
      N8Seg<String>(
        items: const [('rts', 'RTS'), ('dtr', 'DTR'), ('none', 'keine')],
        value: s.gwPttLine,
        onChanged: (v) => unawaited(_set(() => s.gwPttLine = v)),
      ),
      N8Switch(
        label: 'PTT umkehren',
        help: 'Für Interfaces, die bei abgeschalteter Leitung senden.',
        value: s.gwPttInvert,
        onChanged: (v) => unawaited(_set(() => s.gwPttInvert = v)),
      ),
      const SizedBox(height: 6),
      Text('Squelch / COS (Eingang)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: l.textDim)),
      const SizedBox(height: 6),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: N8Seg<String>(
          items: const [('cts', 'CTS'), ('dsr', 'DSR'), ('dcd', 'DCD'), ('ri', 'RI'), ('none', 'keine')],
          value: s.gwCosLine,
          onChanged: (v) => unawaited(_set(() => s.gwCosLine = v)),
        ),
      ),
      N8Switch(
        label: 'Squelch umkehren',
        help: 'Wenn die Leitung bei geschlossenem Squelch aktiv ist.',
        value: s.gwCosInvert,
        onChanged: (v) => unawaited(_set(() => s.gwCosInvert = v)),
      ),
      if (Platform.isLinux)
        _note(l, N8Colors.blue, Icons.info_outline,
            'Linux: Zugriff auf /dev/ttyUSB… bzw. /dev/ttyACM… braucht die Gruppe „dialout“ – System → Berechtigungen prüft und korrigiert das.'),
    ];
  }

  List<Widget> _cm108(N8Look l) {
    final s = app.settings;
    final items = <(String, String)>[
      for (final c in cards) (c.id, c.name),
      if (s.gwHid.isNotEmpty && !cards.any((c) => c.id == s.gwHid)) (s.gwHid, s.gwHidName.isEmpty ? s.gwHid : '${s.gwHidName} (nicht verbunden)'),
    ];
    return [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: N8Select<String>(
            label: 'USB-Soundkarte mit CM108/CM119',
            value: s.gwHid,
            items: items.isEmpty ? [('', 'Keine CM108-Soundkarte gefunden')] : items,
            onChanged: (v) => unawaited(_set(() {
              s.gwHid = v ?? '';
              s.gwHidName = cards.where((c) => c.id == v).map((c) => c.name).firstOrNull ?? '';
            })),
          ),
        ),
        const SizedBox(width: 8),
        N8Button(loading ? '…' : 'Suchen', icon: Icons.refresh, onPressed: loading ? null : _scan),
      ]),
      const SizedBox(height: 14),
      Text('PTT-Ausgang', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: l.textDim)),
      const SizedBox(height: 6),
      N8Seg<int>(
        items: const [(1, 'GPIO 1'), (2, 'GPIO 2'), (3, 'GPIO 3'), (4, 'GPIO 4')],
        value: s.gwGpio,
        onChanged: (v) => unawaited(_set(() => s.gwGpio = v)),
      ),
      const SizedBox(height: 4),
      Text('Üblich ist GPIO 3 (URI, AIOC, Digirig Lite, die meisten Selbstbauten).', style: TextStyle(fontSize: 11.5, color: l.textDim)),
      N8Switch(label: 'PTT umkehren', value: s.gwGpioInvert, onChanged: (v) => unawaited(_set(() => s.gwGpioInvert = v))),
      const SizedBox(height: 6),
      N8Select<String>(
        label: 'Squelch-Eingang',
        value: s.gwCmCos,
        items: [for (final i in cm108Inputs) (i.$1, i.$2), ('none', 'keiner')],
        onChanged: (v) => unawaited(_set(() => s.gwCmCos = v ?? 'voldn')),
      ),
      N8Switch(label: 'Squelch umkehren', value: s.gwCmCosInvert, onChanged: (v) => unawaited(_set(() => s.gwCmCosInvert = v))),
      if (Platform.isLinux)
        _note(l, N8Colors.blue, Icons.info_outline,
            'Linux: Die Soundkarte erscheint als /dev/hidraw…; der Zugriff braucht eine udev-Regel – System → Berechtigungen richtet sie ein.'),
      if (Platform.isAndroid)
        _note(l, N8Colors.blue, Icons.info_outline,
            'Android: Soundkarte per USB-OTG anschließen. Beim ersten Öffnen fragt Android, ob der N8 Client darauf zugreifen darf – „Zulassen“.'),
    ];
  }
}
