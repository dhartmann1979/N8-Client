// Einstellungen „APRS-Position“ (1.56.0): GPS-Position smart an APRS-IS melden – Konto & Server.
// 1.64.0: Rufzeichen aus dem FRN-Konto (oder eigenes), Ortung GPS + WLAN/Bluetooth/Mobilfunk, Standort einschalten.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/aprs.dart';
import '../../theme/n8_theme.dart';
import '../widgets/n8_widgets.dart';

class AprsSettings extends StatefulWidget {
  final AppController app;
  const AprsSettings(this.app, {super.key});
  @override
  State<AprsSettings> createState() => _AprsSettingsState();
}

class _AprsSettingsState extends State<AprsSettings> {
  AppController get app => widget.app;

  void _set(VoidCallback f) {
    setState(f);
    app.aprsSettingsChanged();
  }

  Widget _grid(List<Widget> children, {double min = 300}) => LayoutBuilder(builder: (_, c) {
        final cols = (c.maxWidth / min).floor().clamp(1, 3);
        final w = (c.maxWidth - (cols - 1) * 16) / cols;
        return Wrap(spacing: 16, runSpacing: 14, children: [for (final ch in children) SizedBox(width: w, child: ch)]);
      });

  String _ago(DateTime? t) {
    if (t == null) return 'noch nie';
    final s = DateTime.now().difference(t).inSeconds;
    if (s < 60) return 'vor $s s';
    if (s < 3600) return 'vor ${s ~/ 60} min';
    return 'um ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final l = N8Scope.of(context);
    final s = app.settings;
    final a = app.aprs;
    final frnCall = aprsFrnCall(s.account.callsign);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: N8Colors.amber.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: N8Colors.amber.withValues(alpha: .4)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.privacy_tip_outlined, size: 18, color: N8Colors.amber),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Mit GPS meldet der N8-Client deine Position „smart“ ins APRS-Netz: im Stand selten, in Fahrt und in Kurven öfter – '
              'zusammen mit FRN-Raum, Gerät und Version. Die Position ist danach öffentlich sichtbar (z. B. auf aprs.fi). '
              'Das Rufzeichen kommt aus deinem FRN-Konto. Standard: aus.',
              softWrap: true,
              style: TextStyle(fontSize: 12.5, height: 1.45, color: l.text),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      N8Switch(
        label: 'GPS-Position an APRS melden',
        help: a.callProblem.isNotEmpty
            ? '${a.callProblem} – APRS bleibt stumm.'
            : 'Meldet als ${a.source} an ${a.server}${a.callFromFrn ? ' (Rufzeichen aus dem FRN-Konto)' : ''}.',
        value: s.aprsOn,
        onChanged: (v) => _set(() => s.aprsOn = v),
      ),
      if (s.aprsOn) ...[
        const SizedBox(height: 6),
        ListenableBuilder(listenable: app, builder: (context, _) => _status(context, l)),
      ],
      const SizedBox(height: 14),
      _grid([
        N8Field(
          label: 'APRS-Rufzeichen (leer = aus FRN-Konto)',
          icon: Icons.badge_outlined,
          value: s.aprsCall,
          hint: frnCall.isEmpty ? 'z. B. DO1ABC' : frnCall.call,
          help: frnCall.isEmpty
              ? 'Im FRN-Konto steht kein brauchbares Rufzeichen – hier eintragen.'
              : frnCall.ham
                  ? 'Aus dem FRN-Konto: ${frnCall.call}. Nur ausfüllen, wenn APRS anders heißen soll.'
                  : 'Aus dem FRN-Konto: ${frnCall.call} (kein Amateurfunk-Rufzeichen – geht nur an den N8-Server, nicht an aprs2.net).',
          formatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9/\-]'))],
          onChanged: (v) {
            s.aprsCall = v.trim().toUpperCase();
            app.aprsSettingsChanged();
          },
        ),
        N8Select<String>(
          label: 'Ortung',
          value: s.aprsLocMode,
          items: const [
            ('auto', 'GPS + WLAN/Bluetooth/Mobilfunk'),
            ('gps', 'Nur GPS'),
          ],
          help: 'WLAN, Bluetooth und Mobilfunk helfen drinnen und beim Start; GPS hat immer Vorrang.',
          onChanged: (v) => _set(() => s.aprsLocMode = v ?? 'auto'),
        ),
        N8Field(
          label: 'APRS-IS-Server',
          icon: Icons.dns_outlined,
          value: s.aprsServer,
          hint: aprsDefaultServer,
          help: 'Voreingestellt: $aprsDefaultServer (APRS-Server der N8schicht).',
          keyboard: TextInputType.url,
          onChanged: (v) {
            s.aprsServer = v.trim();
            app.aprsSettingsChanged();
          },
        ),
        N8Field(
          label: 'Port',
          icon: Icons.numbers,
          value: '${s.aprsPort}',
          keyboard: TextInputType.number,
          formatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (v) {
            s.aprsPort = int.tryParse(v) ?? aprsDefaultPort;
            app.aprsSettingsChanged();
          },
        ),
        N8Select<int>(
          label: 'SSID',
          value: s.aprsSsid,
          items: [
            (-1, 'Automatisch (${app.mobileDevice ? 9 : 10})'),
            (0, 'ohne'),
            for (var i = 1; i <= 15; i++) (i, '-$i${switch (i) { 7 => ' Handfunkgerät', 9 => ' mobil', 10 => ' Internet', _ => '' }}'),
          ],
          onChanged: (v) => _set(() => s.aprsSsid = v ?? -1),
        ),
        N8Select<String>(
          label: 'Symbol auf der Karte',
          value: s.aprsSymbol,
          items: const [
            ('auto', 'Automatisch (Person / ab 15 km/h Auto)'),
            ('person', 'Person'),
            ('car', 'Auto'),
            ('bike', 'Fahrrad'),
            ('house', 'Haus'),
            ('phone', 'Telefon'),
          ],
          onChanged: (v) => _set(() => s.aprsSymbol = v ?? 'auto'),
        ),
        N8Field(
          label: 'Kommentar (leer = automatisch)',
          icon: Icons.short_text,
          value: s.aprsComment,
          hint: 'N8-Client FRN <Raum>',
          onChanged: (v) {
            s.aprsComment = v;
            app.aprsSettingsChanged();
          },
        ),
        N8Field(
          label: 'Passcode (leer = berechnen)',
          icon: Icons.key_outlined,
          value: s.aprsPasscode,
          password: true,
          keyboard: TextInputType.number,
          formatters: [FilteringTextInputFormatter.allow(RegExp(r'[-0-9]'))],
          onChanged: (v) {
            s.aprsPasscode = v.trim();
            app.aprsSettingsChanged();
          },
        ),
        N8Select<int>(
          label: 'Genauigkeit der Position',
          value: s.aprsAmbiguity,
          items: const [(0, 'Genau'), (1, 'ungefähr 200 m'), (2, 'ungefähr 2 km'), (3, 'ungefähr 20 km'), (4, 'ungefähr 100 km')],
          help: 'Verschleiert die gemeldete Position (APRS-Mehrdeutigkeit). Kurs, Tempo und Höhe entfallen dann.',
          onChanged: (v) => _set(() => s.aprsAmbiguity = v ?? 0),
        ),
      ]),
      const SizedBox(height: 10),
      N8Switch(
        label: 'FRN-Raum und Server mitsenden',
        help: 'Status-Meldung z. B. „FRN Nachtschicht @ frn.example.org - N8-Client ${app.version} ${app.deviceLabel}“.',
        value: s.aprsRoom,
        onChanged: (v) => _set(() => s.aprsRoom = v),
      ),
      if (Platform.isAndroid || app.demo)
        N8Switch(
          label: 'Standort bei Bedarf einschalten',
          help: 'Ist der Standort aus, schaltet der Client GPS sowie WLAN- und Bluetooth-Suche ein (PoC-Funkgeräte mit Root). '
              'Sonst öffnet „Standort einschalten“ die Einstellung.',
          value: s.aprsAutoLoc,
          onChanged: (v) => _set(() => s.aprsAutoLoc = v),
        ),
      N8Switch(
        label: 'Nur melden, solange mit FRN verbunden',
        help: 'Aus: auch ohne FRN-Verbindung melden (GPS läuft dann, solange der Client läuft).',
        value: s.aprsOnlyOnline,
        onChanged: (v) => _set(() => s.aprsOnlyOnline = v),
      ),
      N8Slider(
        label: 'Ungenauere Positionen nicht melden',
        valueText: '± ${s.aprsMaxAccM} m',
        value: s.aprsMaxAccM.toDouble(),
        min: 5,
        max: 500,
        divisions: 99,
        help: 'WLAN-Ortung liegt meist bei 15–60 m, Mobilfunk bei mehreren 100 m. Ungenaueres wird nicht gemeldet.',
        onChanged: (v) => setState(() => s.aprsMaxAccM = v.round()),
        onChangeEnd: (_) => app.aprsSettingsChanged(),
      ),
      const SizedBox(height: 8),
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('SmartBeaconing', style: TextStyle(fontWeight: FontWeight.w700, color: l.text)),
          subtitle: Text(
            'Im Stand alle ${s.aprsSlowMin} min, ab ${s.aprsHighKmh} km/h alle ${s.aprsFastSec} s, Kurven ab ${s.aprsTurnDeg}°',
            style: TextStyle(fontSize: 12, color: l.textDim),
          ),
          children: [
            _grid([
              _slider('Im Stand bzw. langsam alle', '${s.aprsSlowMin} min', s.aprsSlowMin, 5, 120, 23, (v) => s.aprsSlowMin = v),
              _slider('Bei hoher Geschwindigkeit alle', '${s.aprsFastSec} s', s.aprsFastSec, 20, 600, 58, (v) => s.aprsFastSec = v),
              _slider('Langsam unter', '${s.aprsLowKmh} km/h', s.aprsLowKmh, 1, 30, 29, (v) => s.aprsLowKmh = v),
              _slider('Schnell ab', '${s.aprsHighKmh} km/h', s.aprsHighKmh, 20, 200, 36, (v) => s.aprsHighKmh = v),
              _slider('Kurve ab', '${s.aprsTurnDeg}°', s.aprsTurnDeg, 5, 90, 85, (v) => s.aprsTurnDeg = v),
              _slider('Kurven-Steigung', '${s.aprsTurnSlope} °·km/h', s.aprsTurnSlope, 0, 1000, 100, (v) => s.aprsTurnSlope = v,
                  help: 'Bei langsamer Fahrt braucht es eine stärkere Kurve: Kurve ab + Steigung ÷ Tempo.'),
              _slider('Kurvenmeldung frühestens nach', '${s.aprsTurnSec} s', s.aprsTurnSec, 5, 120, 23, (v) => s.aprsTurnSec = v),
            ]),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ]);
  }

  Widget _slider(String label, String text, int value, int min, int max, int div, void Function(int) set, {String? help}) => N8Slider(
        label: label,
        valueText: text,
        value: value.toDouble().clamp(min.toDouble(), max.toDouble()),
        min: min.toDouble(),
        max: max.toDouble(),
        divisions: div,
        help: help,
        onChanged: (v) => setState(() => set(v.round())),
        onChangeEnd: (_) => app.aprsSettingsChanged(),
      );

  Widget _status(BuildContext context, N8Look l) {
    final a = app.aprs;
    final s = app.settings;
    Widget row(IconData i, bool ok, String label, String text, {bool mono = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(i, size: 16, color: ok ? N8Colors.green : l.textDim),
            const SizedBox(width: 8),
            SizedBox(width: 110, child: Text(label, style: TextStyle(fontSize: 12.5, color: l.textDim))),
            Expanded(
              child: Text(text,
                  softWrap: true,
                  style: TextStyle(fontSize: 12.5, color: l.text, fontFamily: mono ? 'monospace' : null, height: 1.35)),
            ),
          ]),
        );
    final waiting = !a.wanted && s.aprsOnlyOnline && !app.frnOnline;
    final f = a.fix;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: l.inputBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: l.glassBorder),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (waiting)
          row(Icons.pause_circle_outline, false, 'Zustand', 'Wartet auf die FRN-Verbindung')
        else ...[
          row(Icons.satellite_alt_outlined, a.gpsOk, a.fixSource.isEmpty ? 'Ortung' : a.fixSource, a.gpsState),
          if (f != null)
            row(Icons.place_outlined, a.gpsOk, 'Position',
                '${aprsLat(f.lat).trim()} ${aprsLon(f.lon).trim()}${f.altM == null ? '' : ' · ${f.altM!.round()} m'}'
                '${f.course == null || f.speedKmh < 3 ? '' : ' · Kurs ${f.course!.round()}°'}'),
          row(Icons.cloud_upload_outlined, a.linkOk && a.verified, 'Server', a.linkState),
          row(Icons.history, a.lastSentAt != null, 'Letzte Meldung',
              a.lastSentAt == null ? 'noch keine' : '${_ago(a.lastSentAt)} (${a.lastReason}) · ${a.sent} seit Start'),
          if (a.lastPacket.isNotEmpty) row(Icons.code, true, 'Paket', a.lastPacket, mono: true),
        ],
        const SizedBox(height: 8),
        Wrap(spacing: 10, runSpacing: 8, children: [
          if (a.locationOff)
            N8Button('Standort einschalten', icon: Icons.location_on_outlined, small: true, onPressed: () => a.switchLocationOn()),
          N8Button('Jetzt melden',
              icon: Icons.send_rounded,
              small: true,
              onPressed: a.fix == null || !a.gpsOk
                  ? null
                  : () async {
                      final ok = await a.sendNow();
                      if (!context.mounted) return;
                      ScaffoldMessenger.maybeOf(context)
                          ?.showSnackBar(SnackBar(content: Text(ok ? 'Position an APRS gemeldet' : 'Nicht gemeldet: ${a.linkState}')));
                    }),
        ]),
      ]),
    );
  }
}

