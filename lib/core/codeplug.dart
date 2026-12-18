// N8 CPS (1.40.0): Codeplug – der Datensatz, den „Gerät programmieren“ im Desktop-Client von einem Gerät liest,
// bearbeitet und wieder aufs Gerät schreibt (USB/ADB, WLAN oder Datei `.n8cp`).
//
// Der Codeplug ist eine Teilmenge der Einstellungen (AppSettings.toJson) plus Kanäle, Tastenbelegung und Drehknopf.
// So übernimmt das Gerät ihn ohne Umrechnung, und der Desktop-Client kann seine eigenen FRN-Daten hineinkopieren.

import 'dart:convert';

import 'settings_schema.dart';

/// Funktionen, die eine Taste (kurz/lang) auslösen kann. Dieselben IDs nutzt die Mini-Ansicht.
class KeyFunction {
  final String id, label, help;
  const KeyFunction(this.id, this.label, this.help);
}

const keyFunctions = <KeyFunction>[
  KeyFunction('none', '— keine —', 'Taste tut nichts (bzw. ihre normale Aufgabe in der Mini-Ansicht).'),
  KeyFunction('ptt', 'PTT (Senden)', 'Senden, solange die Taste gedrückt ist.'),
  KeyFunction('chUp', 'Kanal +', 'Nächster Kanal aus der Kanalliste.'),
  KeyFunction('chDown', 'Kanal −', 'Voriger Kanal aus der Kanalliste.'),
  KeyFunction('chHome', 'Heimkanal', 'Zurück auf den Heimkanal.'),
  KeyFunction('volUp', 'Lauter', 'Lautstärke um 10 % höher.'),
  KeyFunction('volDown', 'Leiser', 'Lautstärke um 10 % niedriger.'),
  KeyFunction('mute', 'Ton aus/an', 'Empfang stumm schalten und wieder an.'),
  KeyFunction('status', 'Status QRV → QRL → QRT', 'Betriebsart weiterschalten.'),
  KeyFunction('connect', 'Verbinden / Trennen', 'Mit dem FRN-Server verbinden bzw. trennen.'),
  KeyFunction('lastHeard', 'Zuletzt gehört', 'Seite „Gehört“ der Mini-Ansicht öffnen.'),
  KeyFunction('pageNext', 'Nächste Seite', 'Mini-Ansicht: eine Seite weiter.'),
  KeyFunction('pagePrev', 'Vorige Seite', 'Mini-Ansicht: eine Seite zurück.'),
  KeyFunction('menu', 'Menü', 'Menü der Mini-Ansicht öffnen/schließen.'),
  KeyFunction('back', 'Zurück', 'Menü schließen bzw. zur Funk-Seite.'),
  KeyFunction('lock', 'Tastensperre', 'Alle Tasten außer PTT sperren; dieselbe Taste entsperrt.'),
  KeyFunction('torch', 'Taschenlampe', 'Kamera-Licht an/aus (falls vorhanden).'),
  KeyFunction('app', 'App starten …', 'Startet eine App des Geräts (Paketname angeben).'),
];

KeyFunction keyFunctionOf(String id) {
  if (id.startsWith('ch:')) return KeyFunction(id, 'Kanal ${id.substring(3)} direkt', 'Springt direkt auf diesen Kanal.');
  if (id.startsWith('app:')) return KeyFunction(id, 'App: ${id.substring(4)}', 'Startet diese App.');
  return keyFunctions.firstWhere((f) => f.id == id, orElse: () => KeyFunction(id, id, ''));
}

String keyFunctionLabel(String id) => keyFunctionOf(id).label;

/// Eine Taste des Geräts: Android-Keycode, Name, Belegung kurz/lang.
class KeySlot {
  int code;
  String name;
  String short, long;
  KeySlot(this.code, this.name, this.short, {this.long = 'none'});

  Map<String, dynamic> toJson() => {'code': code, 'name': name, 'short': short, 'long': long};
  factory KeySlot.fromJson(Map<String, dynamic> j) => KeySlot(
        (j['code'] as num?)?.toInt() ?? 0,
        '${j['name'] ?? ''}',
        '${j['short'] ?? 'none'}',
        long: '${j['long'] ?? 'none'}',
      );
  KeySlot copy() => KeySlot.fromJson(toJson());
}

/// Kanal = Server-Profil + Raum, wie ein Speicherplatz am Funkgerät.
class Channel {
  String name; // kurz, passt auf 160×128
  int server; // Index in AppSettings.servers
  String room;
  bool skip; // beim Weiterschalten überspringen
  Channel(this.name, this.server, this.room, {this.skip = false});
  Map<String, dynamic> toJson() => {'name': name, 'server': server, 'room': room, 'skip': skip};
  factory Channel.fromJson(Map<String, dynamic> j) =>
      Channel('${j['name'] ?? ''}', (j['server'] as num?)?.toInt() ?? 0, '${j['room'] ?? ''}', skip: j['skip'] == true);
  String get label => name.trim().isNotEmpty ? name.trim() : room;
}

/// Drehknopf (Rotary-Encoder): zwei Keycodes (rechts/links) oder Scroll-Ereignisse des Geräts.
class EncoderCfg {
  bool enabled;
  int cw, ccw;
  String mode; // room · volume
  String confirm; // instant · delay · ok
  int delayMs;
  bool wrap;
  EncoderCfg({this.enabled = false, this.cw = 0, this.ccw = 0, this.mode = 'room', this.confirm = 'delay', this.delayMs = 1200, this.wrap = true});
  Map<String, dynamic> toJson() => {'enabled': enabled, 'cw': cw, 'ccw': ccw, 'mode': mode, 'confirm': confirm, 'delayMs': delayMs, 'wrap': wrap};
  factory EncoderCfg.fromJson(Map<String, dynamic> j) => EncoderCfg(
        enabled: j['enabled'] == true,
        cw: (j['cw'] as num?)?.toInt() ?? 0,
        ccw: (j['ccw'] as num?)?.toInt() ?? 0,
        mode: j['mode'] == 'volume' ? 'volume' : 'room',
        confirm: const ['instant', 'delay', 'ok'].contains(j['confirm']) ? j['confirm'] as String : 'delay',
        delayMs: ((j['delayMs'] as num?)?.toInt() ?? 1200).clamp(300, 3000),
        wrap: j['wrap'] != false,
      );
}

/// Einstellungen, die ein Codeplug enthält (Schlüssel wie in AppSettings.toJson).
const _baseKeys = [
  'account', 'servers', 'serverIndex', 'channels', 'homeChannel', 'keyMap', 'encoder', //
  'autoConnect', 'useBackup', 'n8Hello', 'status', 'txTimeoutSec', 'rxVolume', 'grantBeep', 'rogerBeep',
  'pocMode', 'hidePttOnPoc', 'pocPttBar', 'pocKeys', 'miniView', 'fullscreen', 'infoLevel', 'screenOn', 'reduceEffects', 'deviceAlias', 'cpsWlan',
  'updateWifiOnly', 'pttFront', 'pttWake', 'bootStart',
  'ledMode', 'ledOnlyPoc', 'ledTx', 'ledRx', 'ledIdle', 'ledConnect', 'ledOffline', 'ledIntents', 'ledMap',
  'miniLayout', // 1.47.0: Seiten und Widgets der Mini-Ansicht (lib/core/mini_layout.dart)
  'carAuto', // 1.83.0: Android Auto (lib/core/car_auto.dart)
];

/// Was ein Codeplug enthält: die Geräte-Einstellungen oben plus (1.47.0) alle Einstellungen aus [settingsSchema].
final List<String> codeplugKeys = {..._baseKeys, ...schemaKeys}.toList();

/// Codeplug-Datei / Übertragung. [settings] = Teilmenge von AppSettings.toJson, [password] nur, wenn mitgegeben.
class Codeplug {
  static const format = 1;
  Map<String, dynamic> settings;
  String? password;
  bool homeApp;
  Map<String, dynamic> device; // nur lesen: model, vendor, android, client, mini, poc

  Codeplug({Map<String, dynamic>? settings, this.password, this.homeApp = false, Map<String, dynamic>? device})
      : settings = settings ?? {},
        device = device ?? {};

  /// Aus vollständigen Einstellungen (AppSettings.toJson) die Codeplug-Teilmenge bilden.
  factory Codeplug.fromSettingsJson(Map<String, dynamic> all, {String? password, bool homeApp = false, Map<String, dynamic>? device}) {
    final rt = jsonDecode(jsonEncode(all)) as Map<String, dynamic>;
    return Codeplug(
      settings: {for (final k in codeplugKeys) if (rt.containsKey(k)) k: rt[k]},
      password: password,
      homeApp: homeApp,
      device: device,
    );
  }

  Map<String, dynamic> toJson({bool withPassword = true}) => {
        'n8codeplug': format,
        'device': device,
        'homeApp': homeApp,
        'settings': settings,
        if (withPassword && password != null && password!.isNotEmpty) 'password': password,
      };

  String encode({bool withPassword = true}) => const JsonEncoder.withIndent('  ').convert(toJson(withPassword: withPassword));

  static Codeplug decode(String s) {
    final j = jsonDecode(s);
    if (j is! Map || j['n8codeplug'] == null) throw const FormatException('Keine N8-Codeplug-Datei');
    if ((j['n8codeplug'] as num).toInt() > format) throw const FormatException('Codeplug ist neuer als diese Version – bitte N8 Client aktualisieren');
    final st = (j['settings'] as Map?)?.cast<String, dynamic>() ?? {};
    return Codeplug(
      settings: {for (final k in codeplugKeys) if (st.containsKey(k)) k: st[k]},
      password: j['password'] as String?,
      homeApp: j['homeApp'] == true,
      device: (j['device'] as Map?)?.cast<String, dynamic>() ?? {},
    );
  }

  // ---- bequemer Zugriff für die Oberfläche
  List<Channel> get channels => [for (final c in (settings['channels'] as List? ?? const [])) Channel.fromJson((c as Map).cast())];
  set channels(List<Channel> v) => settings['channels'] = [for (final c in v) c.toJson()];
  List<KeySlot> get keys => [for (final c in (settings['keyMap'] as List? ?? const [])) KeySlot.fromJson((c as Map).cast())];
  set keys(List<KeySlot> v) => settings['keyMap'] = [for (final c in v) c.toJson()];
  EncoderCfg get encoder => EncoderCfg.fromJson((settings['encoder'] as Map?)?.cast() ?? {});
  set encoder(EncoderCfg v) => settings['encoder'] = v.toJson();
  Map<String, dynamic> get account => (settings['account'] as Map?)?.cast<String, dynamic>() ?? (settings['account'] = <String, dynamic>{});
  List<Map<String, dynamic>> get servers => [for (final s in (settings['servers'] as List? ?? const [])) (s as Map).cast<String, dynamic>()];
  set servers(List<Map<String, dynamic>> v) => settings['servers'] = v;

  /// Unterschiede zu einem anderen Codeplug (für „Aufs Gerät schreiben“): Abschnitt → kurze Beschreibung.
  Map<String, String> diff(Codeplug other) {
    String e(Object? o) => jsonEncode(o);
    final out = <String, String>{};
    void cmp(String label, List<String> keys) {
      final changed = keys.where((k) => e(settings[k]) != e(other.settings[k])).length;
      if (changed > 0) out[label] = changed == 1 ? '1 Wert geändert' : '$changed Werte geändert';
    }

    cmp('FRN-Konto', ['account']);
    if ((password ?? '').isNotEmpty && password != other.password) out['FRN-Konto'] = 'Kennwort neu';
    cmp('Server', ['servers', 'serverIndex', 'useBackup', 'n8Hello']);
    final a = channels, b = other.channels;
    if (e(settings['channels']) != e(other.settings['channels']) || settings['homeChannel'] != other.settings['homeChannel']) {
      out['Kanäle'] = '${a.length} Kanäle (vorher ${b.length})';
    }
    cmp('Tasten', ['keyMap', 'pocKeys']);
    cmp('Drehknopf', ['encoder']);
    cmp('Anzeige', ['miniView', 'fullscreen', 'infoLevel', 'screenOn', 'reduceEffects', 'deviceAlias']);
    cmp('System', ['autoConnect', 'status', 'txTimeoutSec', 'rxVolume', 'grantBeep', 'rogerBeep', 'pocMode', 'hidePttOnPoc', 'pocPttBar', 'pttFront', 'pttWake', 'bootStart', 'cpsWlan', 'updateWifiOnly']);
    cmp('Mini-Ansicht', ['miniLayout']);
    cmp('Android Auto', ['carAuto']);
    // 1.47.0: übrige Einstellungen nach Gruppen der Seiten „Alle Einstellungen“
    const shown = {'useBackup', 'n8Hello', 'pocKeys', 'miniView', 'fullscreen', 'infoLevel', 'screenOn', 'reduceEffects', 'deviceAlias', //
      'autoConnect', 'status', 'txTimeoutSec', 'rxVolume', 'grantBeep', 'rogerBeep', 'pocMode', 'hidePttOnPoc', 'pocPttBar', 'pttFront', 'pttWake', 'bootStart', 'cpsWlan', 'updateWifiOnly'};
    for (final g in settingsSchema) {
      cmp(g.title, [for (final s in g.sections) for (final f in s.fields) if (!shown.contains(f.key)) f.key]);
    }
    if (homeApp != other.homeApp) out['Startbildschirm'] = homeApp ? 'N8 Client als Home-App' : 'Home-App aus';
    return out;
  }
}

/// Tastenprofil für bekannte Geräte (Vorschlag, wenn die Liste leer ist). Codes sind Android-Keycodes.
List<KeySlot> defaultKeysFor(String model) {
  final m = model.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  if (m.contains('YM258')) {
    return [
      KeySlot(228, 'PTT (seitlich)', 'ptt'),
      KeySlot(230, 'Seitentaste 1', 'status', long: 'lock'),
      KeySlot(301, 'Seitentaste 2', 'lastHeard', long: 'torch'),
      KeySlot(381, 'Orange Taste', 'chHome', long: 'connect'),
    ];
  }
  if (m.startsWith('PNC') || m.startsWith('PDC') || m.startsWith('PTC') || m.contains('HYTERA')) {
    return [
      KeySlot(634, 'PTT (seitlich)', 'ptt'),
      KeySlot(636, 'Seitentaste P2', 'status', long: 'lock'),
    ];
  }
  return [];
}
