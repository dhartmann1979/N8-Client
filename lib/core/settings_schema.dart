// Alle Einstellungen des N8-Clients als Beschreibung (1.47.0): Bezeichnung, Art, Wertebereich, Hilfe.
//
// Daraus baut „Gerät programmieren“ (CPS) die Seiten „Alle Einstellungen“ – damit lässt sich ein PoC-Gerät ohne Touch
// vollständig am Rechner einstellen. Die Gruppen folgen den Einstellungsseiten des Clients. Was nur zu einem Rechner bzw.
// einem gekoppelten Gerät gehört (Audiogeräte, Bluetooth-Kopplungen, COM-Port, Fenster), steht bewusst nicht darin.
// Konto, Server, Kanäle, Tasten, Drehknopf und Status-LED haben eigene CPS-Seiten.

import '../theme/n8_theme.dart' show n8Presets, n8Fonts;
import '../theme/radio_skins.dart' show radioSkins;

enum SKind { toggle, integer, decimal, choice, text }

class SField {
  final String key, label, help;
  final SKind kind;
  final double min, max, step;
  final String unit;
  final List<(String, String)> options; // (Wert, Bezeichnung)
  final bool android; // wirkt nur unter Android
  const SField(this.key, this.label, this.kind,
      {this.help = '', this.min = 0, this.max = 100, this.step = 1, this.unit = '', this.options = const [], this.android = false});
  const SField.toggle(this.key, this.label, {this.help = '', this.android = false})
      : kind = SKind.toggle,
        min = 0,
        max = 1,
        step = 1,
        unit = '',
        options = const [];
}

class SSection {
  final String id, title;
  final List<SField> fields;
  const SSection(this.id, this.title, this.fields);
}

class SGroup {
  final String id, title, help;
  final List<SSection> sections;
  const SGroup(this.id, this.title, this.help, this.sections);
}

List<(String, String)> _opts(String s) => [
      for (final p in s.split('|'))
        if (p.contains('=')) (p.split('=').first, p.split('=').last) else (p, p),
    ];

/// Gruppen → Abschnitte → Felder. Optionen für Farbprofil, Schrift und Funkgerät-Design kommen aus dem Theme.
final List<SGroup> settingsSchema = [
  SGroup('s_server', 'Verbindung', 'Wie der Client verbindet und sich meldet.', [
    SSection('server', 'Server & Anmeldung', [
      const SField.toggle('autoConnect', 'Beim Start verbinden', help: 'Nach dem Einschalten des Geräts automatisch am FRN-Server anmelden.'),
      const SField.toggle('useBackup', 'Ersatzserver verwenden', help: 'Ist der Server nicht erreichbar, den eingetragenen Ersatzserver nehmen.'),
      const SField.toggle('roomCountsFromDashboard', 'Stationszahlen aus dem Dashboard', help: 'Zahl der Stationen je Raum über das Server-Dashboard holen.'),
      const SField.toggle('n8Hello', 'Als N8 Client zu erkennen geben', help: 'Meldet sich beim N8-Portal – nötig für Rollen und N8-Abzeichen.'),
      const SField('n8Portal', 'N8-Portal-Adresse', SKind.text, help: 'Leer = Adresse des FRN-Servers.'),
      SField('status', 'Status nach dem Verbinden', SKind.choice, options: _opts('0=Verfügbar|1=Nicht verfügbar|2=Abwesend')),
    ]),
    SSection('sysman', 'Systemverwaltung (Passwort anfordern)', [
      const SField('sysmanHost', 'Sysman-Server', SKind.text),
      const SField('sysmanPort', 'Sysman-Port', SKind.integer, min: 1, max: 65535),
    ]),
  ]),
  SGroup('s_aprs', 'APRS & Position', 'GPS-Position smart an APRS melden – mit FRN-Raum, Gerät und Version.', [
    SSection('aprs', 'APRS-Positionsmeldung', [
      const SField.toggle('aprsOn', 'Position an APRS melden',
          help: 'Rufzeichen kommt aus dem FRN-Konto. Die Position ist danach öffentlich (z. B. auf aprs.fi) sichtbar.'),
      const SField('aprsCall', 'APRS-Rufzeichen', SKind.text, help: 'Leer = aus dem FRN-Konto übernehmen.'),
      SField('aprsLocMode', 'Ortung', SKind.choice, options: _opts('auto=GPS + WLAN/Bluetooth/Mobilfunk|gps=Nur GPS')),
      const SField.toggle('aprsAutoLoc', 'Standort bei Bedarf einschalten', help: 'Schaltet GPS und WLAN-/Bluetooth-Suche ein (PoC mit Root), sonst öffnet sich die Standort-Einstellung.', android: true),
      const SField('aprsServer', 'APRS-IS-Server', SKind.text, help: 'Voreingestellt: aprs.die-n8schicht.de'),
      const SField('aprsPort', 'Port', SKind.integer, min: 1, max: 65535),
      SField('aprsSsid', 'SSID', SKind.choice,
          options: _opts('-1=Automatisch (Handy 9, Rechner 10)|0=ohne|1|2|3|4|5|6|7=7 (Handfunkgerät)|8|9=9 (mobil)|10=10 (Internet)|11|12|13|14|15')),
      const SField('aprsPasscode', 'Passcode', SKind.text, help: 'Leer = aus dem Rufzeichen berechnen.'),
      SField('aprsSymbol', 'Symbol', SKind.choice, options: _opts('auto=Automatisch (Person/Fahrzeug)|person=Person|car=Auto|bike=Fahrrad|house=Haus|phone=Telefon')),
      const SField('aprsComment', 'Kommentar', SKind.text, help: 'Leer = „N8-Client FRN <Raum>“.'),
      const SField.toggle('aprsRoom', 'FRN-Raum und Server mitsenden'),
      const SField.toggle('aprsOnlyOnline', 'Nur melden, solange mit FRN verbunden'),
      SField('aprsAmbiguity', 'Genauigkeit', SKind.choice,
          options: _opts('0=Genau|1=~200 m|2=~2 km|3=~20 km|4=~100 km')),
      const SField('aprsMaxAccM', 'Ungenauere Positionen nicht melden', SKind.integer, min: 5, max: 1000, step: 5, unit: 'm'),
    ]),
    SSection('aprssb', 'SmartBeaconing', [
      const SField('aprsSlowMin', 'Im Stand alle', SKind.integer, min: 5, max: 120, step: 5, unit: 'min'),
      const SField('aprsFastSec', 'Bei hoher Geschwindigkeit alle', SKind.integer, min: 20, max: 600, step: 10, unit: 's'),
      const SField('aprsLowKmh', 'Langsam unter', SKind.integer, min: 1, max: 30, unit: 'km/h'),
      const SField('aprsHighKmh', 'Schnell ab', SKind.integer, min: 20, max: 200, step: 5, unit: 'km/h'),
      const SField('aprsTurnDeg', 'Kurve ab', SKind.integer, min: 5, max: 90, unit: '°'),
      const SField('aprsTurnSlope', 'Kurven-Steigung', SKind.integer, min: 0, max: 1000, step: 10, unit: '°·km/h'),
      const SField('aprsTurnSec', 'Kurvenmeldung frühestens nach', SKind.integer, min: 5, max: 120, step: 5, unit: 's'),
    ]),
  ]),
  SGroup('s_audio', 'Audio', 'Lautstärke, Mikrofon und Töne.', [
    SSection('output', 'Wiedergabe', [
      const SField('rxVolume', 'Lautstärke', SKind.decimal, min: 0, max: 2, step: .05, unit: '×'),
      const SField.toggle('grantBeep', 'Freigabeton', help: 'Kurzer Ton, wenn der Server die Sendefreigabe gibt.'),
      const SField.toggle('rogerBeep', 'Roger-Piep', help: 'Ton am Ende des eigenen Durchgangs.'),
    ]),
    SSection('input', 'Mikrofon', [
      const SField('txGainDb', 'Mikrofon-Verstärkung', SKind.decimal, min: -20, max: 30, step: 1, unit: 'dB'),
      const SField.toggle('agc', 'Automatische Pegelregelung'),
      const SField.toggle('noiseGate', 'Rauschsperre'),
      const SField('noiseGateDb', 'Schwelle der Rauschsperre', SKind.decimal, min: -80, max: -20, step: 1, unit: 'dBFS'),
      const SField.toggle('micCompat', 'Robuster Aufnahmeweg', help: 'Für Geräte, bei denen das Mikrofon stumm bleibt oder knackt.', android: true),
    ]),
    SSection('btaudio', 'Bluetooth-Headset', [
      const SField.toggle('btOnDemand', 'Sprachverbindung nur bei Bedarf', help: 'Headset nur bei Empfang/Senden verbinden – schont den Akku.', android: true),
      const SField('btHangMs', 'Nachlauf', SKind.integer, min: 0, max: 10000, step: 250, unit: 'ms', android: true),
    ]),
  ]),
  SGroup('s_ptt', 'PTT & Senden', 'Sendebetrieb, VOX und PoC-Taste.', [
    SSection('pttmode', 'Senden', [
      SField('pttMode', 'PTT-Taste', SKind.choice, options: _opts('hold=Halten|toggle=Umschalten (einmal drücken)')),
      const SField('txTimeoutSec', 'Sendezeit höchstens', SKind.integer, min: 10, max: 600, step: 10, unit: 's'),
    ]),
    SSection('vox', 'Sprachsteuerung (VOX)', [
      const SField.toggle('vox', 'Senden per Stimme (VOX)'),
      const SField('voxDb', 'VOX-Schwelle', SKind.decimal, min: -70, max: -10, step: 1, unit: 'dBFS'),
      const SField('voxAttackMs', 'Ansprechzeit', SKind.integer, min: 0, max: 1000, step: 20, unit: 'ms'),
      const SField('voxHangMs', 'Nachlauf', SKind.integer, min: 200, max: 5000, step: 100, unit: 'ms'),
    ]),
    SSection('ble', 'Bluetooth-PTT', [
      SField('blePttMode', 'Bluetooth-Taste', SKind.choice, options: _opts('hold=Halten|toggle=Umschalten')),
      const SField.toggle('hidePttWithBle', 'PTT-Schaltfläche ausblenden, solange die Taste verbunden ist'),
    ]),
    SSection('poc', 'PoC-Funkgerät', [
      SField('pocMode', 'PoC-Modus', SKind.choice, options: _opts('auto=Automatisch erkennen|on=Immer PoC|off=Nie PoC'), android: true),
      const SField.toggle('hidePttOnPoc', 'PTT-Schaltfläche auf PoC-Geräten ausblenden', android: true),
      const SField.toggle('pocPttBar', 'PTT-Leiste am Touchscreen zeigen',
          help: 'Auch mit eigener PTT-Taste: unten eine flache PTT-Leiste zum Antippen (z. B. Hytera P50). Display-Layout bleibt.', android: true),
      const SField('pocKeys', 'Zusätzliche PTT-Tastencodes', SKind.text, help: 'Durch Komma getrennt, z. B. 228, 634.', android: true),
      const SField('pocDown', 'PTT-Nachrichten „gedrückt“', SKind.text, help: 'Android-Broadcasts, durch Komma getrennt.', android: true),
      const SField('pocUp', 'PTT-Nachrichten „losgelassen“', SKind.text, android: true),
      const SField.toggle('pttFront', 'Bei PTT nach vorne holen', help: 'Gesendet wird so oder so – an: der N8 Client erscheint dabei auf dem Display.', android: true),
      const SField.toggle('pttWake', 'Geschlossenen Client mit PTT starten',
          help: 'Läuft der Client gar nicht, startet ihn die PTT-Taste. Bleibt sie gedrückt, sendet er, sobald er verbunden ist.', android: true),
    ]),
  ]),
  SGroup('s_mode', 'Betriebsart', 'Client, Crosslink oder Gateway mit Funkgerät.', [
    SSection('mode', 'Betriebsart', [
      SField('opMode', 'Betriebsart', SKind.choice, options: _opts('client=Client|crosslink=Crosslink|gateway=Gateway')),
      const SField('gwFreq', 'Frequenz (MHz)', SKind.text),
      SField('gwMod', 'Modulation', SKind.choice, options: _opts('FM|AM|DIG')),
      SField('gwTone', 'Ton', SKind.choice, options: _opts('CTC=CTCSS|DCS=DCS|NONE=kein')),
      const SField('gwToneVal', 'Tonwert', SKind.text),
    ]),
    SSection('gwvox', 'Gateway-VOX', [
      const SField.toggle('gwVox', 'VOX statt Squelch-Leitung'),
      const SField('gwVoxDb', 'VOX-Schwelle', SKind.decimal, min: -70, max: -10, step: 1, unit: 'dBFS'),
      const SField('gwVoxAttackMs', 'Ansprechzeit', SKind.integer, min: 0, max: 1000, step: 20, unit: 'ms'),
      const SField('gwVoxHangMs', 'Nachlauf', SKind.integer, min: 200, max: 5000, step: 100, unit: 'ms'),
    ]),
    SSection('gwtimes', 'Gateway-Zeiten', [
      const SField('gwSqlHangMs', 'Squelch-Nachlauf', SKind.integer, min: 0, max: 3000, step: 50, unit: 'ms'),
      const SField('gwTailMs', 'PTT-Nachlauf', SKind.integer, min: 0, max: 3000, step: 50, unit: 'ms'),
      const SField('gwLockoutMs', 'Sperre nach eigenem Senden', SKind.integer, min: 0, max: 5000, step: 100, unit: 'ms'),
      const SField('gwRadioTimeoutSec', 'Funkgerät höchstens tasten', SKind.integer, min: 30, max: 1800, step: 30, unit: 's'),
    ]),
  ]),
  SGroup('s_look', 'Darstellung', 'Aussehen, Funkgerät und Anzeige.', [
    SSection('styles', 'Farben & Schrift', [
      SField('preset', 'Farbprofil', SKind.choice, options: [for (final p in n8Presets) (p.key, p.name)]),
      SField('font', 'Schrift', SKind.choice, options: [for (final f in n8Fonts) (f.key, f.name)]),
      SField('radioSkin', 'Funkgerät-Design', SKind.choice, options: [for (final s in radioSkins) (s.id, s.name)]),
      SField('vizStyle', 'Pegel-Anzeige', SKind.choice, options: _opts('wave=Welle|spectrum=Spektrum|waterfall=Wasserfall|vu=VU-Meter|scope=Oszilloskop')),
    ]),
    SSection('radiocontent', 'Inhalt des Funkgeräts', [
      const SField.toggle('rcLeds', 'LEDs (RX, TX, NET, BT)'),
      const SField.toggle('rcLast', 'ZULETZT gehört'),
      const SField.toggle('rcBt', 'Bluetooth-Zustand'),
      const SField.toggle('rcStats', 'Statistik'),
      SField('rcLevel', 'Pegel-Display', SKind.choice, options: _opts('auto=Automatisch|on=Immer|off=Nie')),
    ]),
    SSection('display', 'Oberfläche', [
      const SField('uiScale', 'Größe der Oberfläche', SKind.decimal, min: .8, max: 1.4, step: .05, unit: '×'),
      const SField.toggle('reduceEffects', 'Effekte reduzieren', help: 'Glas-Unschärfe aus – schneller auf schwachen Geräten.'),
      const SField.toggle('screenOn', 'Bildschirm anlassen, solange verbunden'),
      const SField.toggle('chatNotify', 'Hinweis bei neuen Chat-Nachrichten'),
      SField('infoLevel', 'Informationsgrad kleiner Displays', SKind.choice, options: _opts('auto=Automatisch|low=Knapp|mid=Mittel|high=Ausführlich')),
      SField('miniView', 'Mini-Ansicht', SKind.choice, options: _opts('auto=Automatisch|on=Immer|off=Nie')),
      SField('fullscreen', 'Vollbild (Android-Leisten ausblenden)', SKind.choice, options: _opts('auto=Automatisch|on=Immer|off=Nie'), help: 'Automatisch: auf PoC-Geräten mit kleinem Display und in der Mini-Ansicht.'),
      const SField('deviceAlias', 'Gerätename', SKind.text),
    ]),
  ]),
  SGroup('s_system', 'System', 'Updates, Daten und Hintergrund.', [
    SSection('update', 'Updates', [
      const SField.toggle('updateCheck', 'Nach Updates suchen'),
      const SField.toggle('autoUpdate', 'Updates selbst installieren'),
      const SField.toggle('updateWifiOnly', 'Updates nur über WLAN oder LAN'),
      const SField.toggle('resumeAfterUpdate', 'Nach dem Update wieder verbinden'),
    ]),
    SSection('cache', 'Daten & Cache', [
      const SField('cacheDays', 'Durchgänge und Chat aufheben', SKind.integer, min: 1, max: 365, step: 1, unit: 'Tage'),
      const SField.toggle('cacheChat', 'Chat-Verlauf speichern'),
      const SField.toggle('fridLookup', 'Stammdaten von FreeRadioID.net'),
      const SField.toggle('fridAvatars', 'Profilbilder von FreeRadioID.net'),
    ]),
    SSection('background', 'Hintergrund', [
      const SField.toggle('backgroundMode', 'Im Hintergrund weiterlaufen', android: true),
      const SField.toggle('bootStart', 'Nach dem Einschalten starten (Autostart)',
          help: 'Startet den Client, sobald das Gerät hochgefahren ist (als Startbildschirm ohnehin).', android: true),
      const SField.toggle('cpsWlan', 'Programmieren über WLAN erlauben', android: true),
    ]),
  ]),
];

/// Alle Schlüssel, die die Seiten „Alle Einstellungen“ bearbeiten.
List<String> get schemaKeys => [
      for (final g in settingsSchema)
        for (final s in g.sections)
          for (final f in s.fields) f.key,
    ];

SField? schemaField(String key) {
  for (final g in settingsSchema) {
    for (final s in g.sections) {
      for (final f in s.fields) {
        if (f.key == key) return f;
      }
    }
  }
  return null;
}

/// Wert passend zur Art des Feldes (JSON liefert 1 statt 1.0 usw.).
Object? coerce(SField f, Object? v) => switch (f.kind) {
      SKind.toggle => v == true,
      SKind.integer => (v is num ? v : num.tryParse('$v') ?? f.min).round().clamp(f.min.round(), f.max.round()),
      SKind.decimal => (v is num ? v : num.tryParse('$v'.replaceAll(',', '.')) ?? f.min).toDouble().clamp(f.min, f.max),
      // Auswahl mit Zahlen (z. B. Status 0/1/2) bleibt eine Zahl
      SKind.choice => f.options.every((o) => int.tryParse(o.$1) != null) ? int.tryParse('$v') ?? 0 : '$v',
      SKind.text => '${v ?? ''}',
    };
