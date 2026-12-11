// Anordnung der Mini-Ansicht (1.46.0): welche Seiten sichtbar sind, welche Module („Widgets“) die Funk-Seite in
// welcher Reihenfolge zeigt und einige Anzeige-Optionen. Für Geräte ohne Touch wird das am Rechner in
// „Gerät programmieren“ (N8 CPS) eingestellt; gespeichert als AppSettings.miniLayout (JSON, Teil des Codeplugs).
//
// Unbekannte Seiten/Module werden still ignoriert, fehlende Seiten hinten angehängt (aus), so bleibt das Format
// zwischen Client-Versionen austauschbar.

import 'dart:math' as math;

/// Seiten der Mini-Ansicht (ID → Bezeichnung).
const miniPageIds = <String, String>{'funk': 'Funk', 'heard': 'Gehört', 'channels': 'Kanäle', 'stations': 'Stationen', 'info': 'Info'};

/// Module der Mini-Ansicht: ID → (Bezeichnung, Erklärung, Seiten, auf denen es stehen darf).
const miniWidgets = <String, (String, String, Set<String>)>{
  'channel': ('Kanalzeile', 'Kanalnummer und -name, rechts RUHE/RX/TX', {'funk'}),
  'speaker': ('Sprecher', 'Großes Rufzeichen, Name, QTH, Gerät und Sprechdauer – beim Senden die eigene Station', {'funk'}),
  'meter': ('Voice-Pegel / MIC', 'Empfangspegel als Voice-Pegel (VP, Stufen 1…9+), beim Senden Mikrofonpegel in dB', {'funk'}),
  'lastHeard': ('Zuletzt gehört', 'Feld „B“: letzte Station mit Uhrzeit', {'funk'}),
  'today': ('Heute', 'Durchgänge, Sendezeit und Stationen im Kanal', {'funk'}),
  'hints': ('Tastenhinweise', 'Kurzhilfe ▲▼ Kanal · OK · PTT', {'funk'}),
  'heard': ('Liste „Gehört“', 'Letzte Durchgänge', {'heard'}),
  'channels': ('Kanalliste', 'Kanäle bzw. Räume des Servers', {'channels'}),
  'stations': ('Stationsliste', 'Stationen im aktuellen Kanal', {'stations'}),
  'info': ('Info', 'Station, Server, WLAN, Akku, Version', {'info'}),
};

/// Standardreihenfolge der Funk-Seite.
const miniFunkDefault = ['channel', 'speaker', 'meter', 'lastHeard'];

/// Optionen (Schlüssel → Standardwert).
const miniOptionDefaults = <String, Object>{
  'clock': true, // Uhr in der Statuszeile
  'battery': true, // Akku in der Statuszeile
  'qcode': true, // Betriebsart (QRV/QRL/QRT) als Kästchen im Funkdisplay (1.63.0)
  'cell': true, // 1.57.0: Mobilfunk-Empfang in der Statuszeile (nur mit SIM)
  'wifi': true, // 1.57.0: WLAN-Empfang in der Statuszeile (nur bei eingeschaltetem WLAN)
  'bt': true, // 1.67.0: Bluetooth-Zeichen, solange Bluetooth benutzt wird
  'gps': true, // 1.67.0: Standort-Zeichen, solange der Standort abgefragt wird (APRS)
  'meterScale': 'db', // 'db' = dBFS (Standard ab 1.63.0, Wunsch Daniel), 's' = Voice-Pegel in Stufen 1…9+40
  'peak': true, // Spitzenwert-Marke am Pegel
  'saver': 120, // 1.49.1: Bildschirmschoner nach so vielen Sekunden Ruhe ohne Taste, 0 = aus
  'saverStyle': 'clock', // 'clock' = große Uhr, 'zzz' = wanderndes zZz, 'black' = schwarz
  // 1.50.0: Sperrbildschirm – sperrt, sobald der Schoner startet oder das Display ausgeht
  'lock': 'off', // 'off' = keine Sperre, 'key' = OK lang drücken, 'pin' = PIN (4 Ziffern)
  'lockPin': '', // PIN für 'pin' (genau 4 Ziffern); leer = wie 'key'
  // 1.71.0 (Daniel): Display-Menü – Helligkeit, Schoner-Helligkeit, Tastenbeleuchtung, Benachrichtigungs-LED
  'bright': 0, // Display-Helligkeit in % (10…100), 0 = wie im System
  'saverBright': 10, // Helligkeit beim Bildschirmschoner in % (1…50), bisher fest 10 %
  'keyLight': true, // Tastenbeleuchtung: Laden glimmt, voll leuchtet, Taste = an + ausfaden
  'keyStyle': 'glow', // 'glow' = glimmen/faden (schnelles Takten), 'pulse' = langsam blinken, hart aus
  'keyAfter': 5, // Nachleuchten nach dem letzten Tastendruck in Sekunden
  'ledNotify': true, // Benachrichtigungen: Status-LED blinkt gelb (Rot + Grün)
  // 1.76.0 (Daniel): Zeit bis das Display ausgeht (Android-Systemeinstellung), Sekunden; 0 = wie im System, -1 = nie
  'screenOff': 0,
};

/// 1.71.0: Stufen fürs Durchschalten im Display-Menü.
const miniBrightSteps = [0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100];
const miniSaverBrightSteps = [1, 5, 10, 20, 30, 50];
const miniKeyAfterSteps = [3, 5, 10, 20, 30];
const miniKeyStyles = <String, String>{'glow': 'Glimmen', 'pulse': 'Pulsieren'};

/// 1.76.0: Zeiten bis „Display aus“ in Sekunden – 0 = wie im System (unverändert), -1 = nie.
const miniScreenOffSteps = [0, 15, 30, 60, 120, 300, 600, 1800, -1];

/// Anzeige „Display aus“: 0 = System, -1 = nie.
String miniScreenOffLabel(int s) => s == 0 ? 'System' : (s < 0 ? 'nie' : miniSaverLabel(s));

/// Schoner kommt nie, weil das Display vorher ausgeht.
bool miniSaverTooLate(int saver, int screenOff) => saver > 0 && screenOff > 0 && saver >= screenOff;

/// Anzeige „Helligkeit“: 0 = System.
String miniBrightLabel(int v) => v <= 0 ? 'System' : '$v %';

/// Nächster Wert in einer Stufenliste (unbekannte Werte springen auf den ersten).
int miniNextStep(List<int> steps, int v) => steps[(steps.indexOf(v) + 1) % steps.length];

/// 1.50.0: Arten der Sperre – Reihenfolge fürs Durchschalten im Menü.
const miniLockModes = <String, String>{'off': 'aus', 'key': 'OK lang', 'pin': 'PIN'};

/// Gültige PIN der Sperre: genau 4 Ziffern.
bool miniPinValid(String p) => RegExp(r'^\d{4}$').hasMatch(p);

/// Wartezeiten des Bildschirmschoners (Sekunden, 0 = aus) und Stile – Reihenfolge fürs Durchschalten im Menü.
const miniSaverTimes = [0, 30, 60, 120, 300, 600];
const miniSaverStyles = <String, String>{'clock': 'Uhr', 'zzz': 'zZz', 'black': 'Schwarz'};

String miniSaverLabel(int s) => s <= 0 ? 'aus' : (s < 60 ? '$s s' : '${s ~/ 60} min');

class MiniPage {
  final String id;
  bool on;
  List<String> widgets;
  MiniPage(this.id, {this.on = true, List<String>? widgets}) : widgets = widgets ?? [id];

  String get label => miniPageIds[id] ?? id;

  Map<String, dynamic> toJson() => {'id': id, 'on': on, 'widgets': widgets};
}

class MiniLayout {
  // 2 (1.63.0): Pegel standardmäßig in dB – ältere Layouts werden einmalig umgestellt
  static const version = 2;
  List<MiniPage> pages;
  Map<String, Object> options;
  MiniLayout(this.pages, this.options);

  static MiniLayout defaults() => MiniLayout([
    for (final id in miniPageIds.keys) MiniPage(id, widgets: id == 'funk' ? [...miniFunkDefault] : [id]),
  ], Map.of(miniOptionDefaults));

  factory MiniLayout.fromJson(Map<String, dynamic>? j) {
    final d = defaults();
    if (j == null) return d;
    final pages = <MiniPage>[];
    final seen = <String>{};
    for (final p in (j['pages'] is List ? j['pages'] as List : const [])) {
      if (p is! Map) continue;
      final id = '${p['id']}';
      if (!miniPageIds.containsKey(id) || !seen.add(id)) continue;
      final w = <String>[];
      for (final x in (p['widgets'] is List ? p['widgets'] as List : const [])) {
        final s = '$x';
        if (miniWidgets[s]?.$3.contains(id) == true && !w.contains(s)) w.add(s);
      }
      // Listen-Seiten haben genau ihr eine Modul
      pages.add(MiniPage(id, on: p['on'] != false, widgets: id == 'funk' ? (p['widgets'] is List ? w : [...miniFunkDefault]) : [id]));
    }
    final none = pages.isEmpty; // ohne gültige Seitenliste: Standard
    for (final p in d.pages) {
      if (!seen.contains(p.id)) pages.add(MiniPage(p.id, on: none, widgets: p.widgets));
    }
    // Funk-Seite ist immer da (PTT-Anzeige) und steht vorn
    final f = pages.firstWhere((p) => p.id == 'funk');
    f.on = true;
    pages
      ..remove(f)
      ..insert(0, f);
    final o = Map<String, Object>.of(miniOptionDefaults);
    final jo = j['options'];
    if (jo is Map) {
      for (final e in miniOptionDefaults.entries) {
        final v = jo[e.key];
        if (v != null && v.runtimeType == e.value.runtimeType) o[e.key] = v as Object;
      }
      if (o['meterScale'] != 's' && o['meterScale'] != 'db') o['meterScale'] = 'db';
      // 1.63.0 (Daniel): „S-Meter auf PoC ist dann ein dB-Meter“ – gespeicherte Layouts vor v2 auf dB umstellen
      if (((j['v'] as num?) ?? 1) < 2) o['meterScale'] = 'db';
      if (!miniSaverStyles.containsKey(o['saverStyle'])) o['saverStyle'] = 'clock';
      if ((o['saver'] as int) < 0) o['saver'] = 0;
      if (!miniLockModes.containsKey(o['lock'])) o['lock'] = 'off';
      if (!miniPinValid('${o['lockPin']}')) o['lockPin'] = '';
      if (!miniBrightSteps.contains(o['bright'])) o['bright'] = 0;
      if (!miniSaverBrightSteps.contains(o['saverBright'])) o['saverBright'] = 10;
      if (!miniKeyAfterSteps.contains(o['keyAfter'])) o['keyAfter'] = 5;
      if (!miniKeyStyles.containsKey(o['keyStyle'])) o['keyStyle'] = 'glow';
      if (!miniScreenOffSteps.contains(o['screenOff'])) o['screenOff'] = 0;
    }
    return MiniLayout(pages, o);
  }

  Map<String, dynamic> toJson() => {
    'v': version,
    'pages': [for (final p in pages) p.toJson()],
    'options': options,
  };

  /// Sichtbare Seiten in Reihenfolge.
  List<MiniPage> get visible => [
    for (final p in pages)
      if (p.on) p,
  ];

  List<String> get funk => pages.first.widgets;

  bool opt(String k) => options[k] == true;
}

// ------------------------------------------------------------ S-Meter aus dem Audiopegel (FRN hat kein HF-Signal)
//
// Wie im N8-GD-88 ersetzt der Empfangs-Audiopegel das S-Meter: S1 = −66 dBFS, 6 dB je S-Stufe, S9 = −18 dBFS,
// darüber +10 … +40 dB (+18 dB = 0 dBFS, Rest wird bei Übersteuerung geklemmt).

/// S-Meter-Wert 0…13 (0 = unter S1, 1…9 = S1…S9, 9…13 = S9 bis S9+40) aus dBFS.
double sUnits(double dbfs) {
  if (dbfs.isNaN || dbfs <= -72) return 0;
  if (dbfs <= -18) return ((dbfs + 72) / 6).clamp(0.0, 9.0);
  // über S9: 10 dB je Teilstrich (S9+10 … +40), 0 dBFS = S9+18
  return math.min(13.0, 9 + (dbfs + 18) / 10);
}

/// Anzeige wie am Funkgerät: „S0“, „S5“, „S9“, „S9+12“.
String sLabel(double dbfs) {
  final s = sUnits(dbfs);
  if (s <= 9) return 'S${s.floor()}';
  final over = ((s - 9) * 10).round();
  return over <= 0 ? 'S9' : 'S9+$over';
}

/// 1.49.1: Voice-Pegel („VP“) – FRN hat keine Feldstärke, darum ohne „S“: „--“ (unter Stufe 1), „5“, „9“, „9+12“.
String vpLabel(double dbfs) {
  final s = sUnits(dbfs);
  if (s < 1) return '--';
  return sLabel(dbfs).substring(1);
}

/// MIC-Pegel wie beim N8-GD-88: Skala −30…0 dB, blau = gut, gelb = laut, rot = übersteuert.
enum MicZone { low, good, loud, clip }

MicZone micZone(double dbfs) {
  if (dbfs < -24) return MicZone.low;
  if (dbfs < -9) return MicZone.good;
  if (dbfs < -3) return MicZone.loud;
  return MicZone.clip;
}
