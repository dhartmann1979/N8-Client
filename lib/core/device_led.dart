// Status-LED von PoC-Funkgeräten (1.44.0): rot beim Senden, grün beim Empfang, kurzes Blinken in Bereitschaft …
//
// Android gibt normalen Apps keinen offiziellen Zugriff auf die Geräte-LED. Der Client probiert deshalb mehrere Wege
// und nimmt automatisch den ersten, der auf dem Gerät funktioniert:
//  1. sysfs  – /sys/class/leds/<name>/brightness, wenn die Firmware die Datei für Apps beschreibbar lässt
//              (bei vielen einfachen PoC-Geräten der Fall, bei Markenhandys meist durch SELinux gesperrt).
//  2. input  – Leuchten an Eingabegeräten (Android 12+, InputDevice.getLightsManager), z. B. Tastenfeld-LEDs.
//  3. notify – Benachrichtigungs-LED über eine stille Benachrichtigung mit Lichtfarbe (Geräte mit Benachrichtigungs-LED;
//              viele Geräte zeigen sie nur bei ausgeschaltetem Display).
//  4. broadcast – Systemnachricht an die LED-Steuerung der Hersteller-Firmware. Die Namen der Nachrichten sind je
//              Hersteller verschieden und nicht öffentlich dokumentiert; „LED-Schnittstellen suchen“ in „Gerät
//              programmieren“ liest sie per USB aus dem Gerät aus, eigene Vorlagen trägt man in den Einstellungen ein.
//
// Alles hier ist reine Logik (Farben, Muster, Zustand, Vorlagen, sysfs-Zuordnung) und ohne Gerät getestet.

/// Zustände, die die LED anzeigt (Reihenfolge = Anzeige in Einstellungen und CPS).
const ledStates = <(String, String, String)>[
  // (id, Bezeichnung, Einstellungs-Schlüssel)
  ('tx', 'Senden (TX)', 'ledTx'),
  ('rx', 'Empfang (RX)', 'ledRx'),
  ('idle', 'Bereit (verbunden)', 'ledIdle'),
  ('connecting', 'Verbindet …', 'ledConnect'),
  ('offline', 'Getrennt / Fehler', 'ledOffline'),
];

/// Werkseinstellung – wie bei Handfunkgeräten üblich.
const ledDefaults = <String, String>{
  'ledTx': 'red:on',
  'ledRx': 'green:on',
  'ledIdle': 'green:flash',
  'ledConnect': 'yellow:blink',
  'ledOffline': 'red:flash',
};

/// Farben (Name → Bezeichnung, RGB).
const ledColors = <(String, String, int)>[
  ('off', 'aus', 0x000000),
  ('red', 'Rot', 0xFF0000),
  ('green', 'Grün', 0x00FF00),
  ('yellow', 'Gelb', 0xFFB000),
  ('blue', 'Blau', 0x0000FF),
  ('cyan', 'Türkis', 0x00FFFF),
  ('magenta', 'Lila', 0xFF00FF),
  ('white', 'Weiß', 0xFFFFFF),
];

/// Muster (Name → Bezeichnung, an ms, aus ms; aus = 0 → Dauerlicht).
const ledPatterns = <(String, String, int, int)>[
  ('on', 'Dauerlicht', 1000, 0),
  ('blink', 'Blinken', 500, 500),
  ('fast', 'Schnell blinken', 150, 150),
  ('flash', 'Kurz aufblitzen (alle 3 s)', 100, 2900),
];

/// Wege, die LED anzusteuern.
const ledModes = <(String, String)>[
  ('auto', 'Automatisch'),
  ('sysfs', 'LED-Treiber (sysfs)'),
  ('input', 'Tasten-/Eingabe-LED'),
  ('notify', 'Benachrichtigungs-LED'),
  ('broadcast', 'Hersteller-Nachricht'),
  ('firmware', 'Funkgerät-Firmware (ELINK)'),
  ('off', 'Aus'),
];

String ledModeLabel(String id) => ledModes.firstWhere((m) => m.$1 == id, orElse: () => (id, id)).$2;

/// Farbe + Muster, gespeichert als „rot:blink“-artiger Text („red:blink“).
class LedSpec {
  final String color, pattern;
  const LedSpec(this.color, this.pattern);

  static const off = LedSpec('off', 'on');

  factory LedSpec.parse(String s) {
    final p = s.trim().toLowerCase().split(':');
    final c = ledColors.any((e) => e.$1 == p[0]) ? p[0] : 'off';
    final m = p.length > 1 && ledPatterns.any((e) => e.$1 == p[1]) ? p[1] : 'on';
    return LedSpec(c, m);
  }

  bool get isOff => color == 'off';
  int get rgb => ledColors.firstWhere((e) => e.$1 == color, orElse: () => ledColors.first).$3;
  int get argb => isOff ? 0 : 0xFF000000 | rgb;
  int get r => (rgb >> 16) & 0xFF;
  int get g => (rgb >> 8) & 0xFF;
  int get b => rgb & 0xFF;
  (int, int) get timing {
    final p = ledPatterns.firstWhere((e) => e.$1 == pattern, orElse: () => ledPatterns.first);
    return (p.$3, p.$4);
  }

  int get onMs => timing.$1;
  int get offMs => timing.$2;

  String get colorLabel => ledColors.firstWhere((e) => e.$1 == color, orElse: () => ledColors.first).$2;
  String get patternLabel => ledPatterns.firstWhere((e) => e.$1 == pattern, orElse: () => ledPatterns.first).$2;
  String get label => isOff ? 'aus' : '$colorLabel · $patternLabel';

  @override
  String toString() => '$color:$pattern';
  @override
  bool operator ==(Object other) => other is LedSpec && other.color == color && other.pattern == pattern;
  @override
  int get hashCode => Object.hash(color, pattern);
}

/// Welcher Zustand gerade gilt. TX vor RX vor Verbindung.
String ledStateOf({required bool tx, required bool rx, required bool online, required bool connecting}) {
  if (tx) return 'tx';
  if (rx) return 'rx';
  if (online) return 'idle';
  if (connecting) return 'connecting';
  return 'offline';
}

/// Einstellungs-Schlüssel eines Zustands.
String ledKeyOf(String state) => ledStates.firstWhere((e) => e.$1 == state, orElse: () => ledStates.last).$3;

// ------------------------------------------------------------------ sysfs

/// Eine LED unter /sys/class/leds (vom Gerät gemeldet).
class LedNode {
  final String name, path;
  final int max;
  final bool writable;

  /// Helligkeit beim Prüfen (zum Wiederherstellen nach dem Einzeltest).
  final int value;

  /// Von Hand zugeordneter Farbkanal (Einstellung „ledMap“): r/g/b/w, „-“ = nicht benutzen, null = automatisch.
  final String? assigned;

  /// 1.69.0: aktiver Kernel-Trigger (z. B. „battery-charging“, „none“), leer = unbekannt, und ob der Client ihn lösen darf.
  final String trigger;
  final bool triggerWritable;
  const LedNode(this.name, this.path,
      {this.max = 255, this.writable = false, this.value = 0, this.assigned, this.trigger = '', this.triggerWritable = false});

  LedNode withAssigned(String? a) => LedNode(name, path,
      max: max, writable: writable, value: value, assigned: a, trigger: trigger, triggerWritable: triggerWritable);

  /// Der Kernel schaltet diese LED gerade selbst (Lade-Anzeige, Herzschlag …).
  bool get kernelDriven => trigger.isNotEmpty && trigger != 'none';

  /// Darf von Hand zugeordnet und einzeln getestet werden (nie Display-Beleuchtung, Blitz, Vibration, Speicherkarte).
  bool get assignable => writable && !_never.hasMatch(name);

  /// Kanal aus dem Namen (ohne Zuordnung von Hand).
  String get autoChannel => ledChannelOf(name);

  factory LedNode.fromJson(Map<String, dynamic> j) => LedNode(
        '${j['name'] ?? ''}',
        '${j['path'] ?? ''}',
        max: (j['max'] as num?)?.toInt() ?? 255,
        writable: j['write'] == true,
        value: (j['value'] as num?)?.toInt() ?? 0,
        trigger: '${j['trigger'] ?? ''}',
        triggerWritable: j['trigWrite'] == true,
      );

  /// Farbkanal: von Hand zugeordnet, sonst aus dem Namen. r/g/b/w – leer = nicht benutzen (Hintergrundbeleuchtung …).
  String get channel => assigned == null || _never.hasMatch(name) ? autoChannel : (assigned == '-' ? '' : assigned!);
}

final _never = RegExp(r'backlight|lcd|flash|torch|vibrat|mmc', caseSensitive: false);

final _notStatus = RegExp(r'backlight|lcd|flash|torch|vibrat|mmc|wifi|wlan|bt|bluetooth|kpd|keypad|button|caps|num|scroll|cpu|gpio|charg|batt', caseSensitive: false);

/// Farbkanal aus dem LED-Namen (z. B. „red“, „led_g“, „indicator-green“, „rgb:status“).
String ledChannelOf(String name) {
  final n = name.toLowerCase();
  if (_notStatus.hasMatch(n)) return '';
  if (n.contains('red') || RegExp(r'(^|[_:\-.])r$').hasMatch(n)) return 'r';
  if (n.contains('green') || RegExp(r'(^|[_:\-.])g$').hasMatch(n)) return 'g';
  if (n.contains('blue') || RegExp(r'(^|[_:\-.])b$').hasMatch(n)) return 'b';
  if (n.contains('white') || n.contains('status') || n.contains('indicator') || n.contains('notif')) return 'w';
  return '';
}

/// Zuordnung von Hand lesen: „red=g, led2=r, lcd-backlight=-“ (Name = Kanal r/g/b/w oder „-“).
Map<String, String> parseLedMap(String s) => {
      for (final part in s.split(RegExp(r'[,;\n]')))
        if (part.contains('='))
          if (const {'r', 'g', 'b', 'w', '-'}.contains(part.split('=')[1].trim().toLowerCase()))
            part.split('=')[0].trim(): part.split('=')[1].trim().toLowerCase(),
    };

String formatLedMap(Map<String, String> m) => [for (final e in m.entries) '${e.key}=${e.value}'].join(', ');

/// Kanäle zur Auswahl (Zuordnung von Hand).
const ledChannelItems = <(String, String)>[('', 'automatisch'), ('r', 'Rot'), ('g', 'Grün'), ('b', 'Blau'), ('w', 'Weiß/einfarbig'), ('-', 'nicht benutzen')];

String ledChannelLabel(String c) => switch (c) {
      'r' => 'Rot',
      'g' => 'Grün',
      'b' => 'Blau',
      'w' => 'einfarbig',
      _ => 'keine Status-LED',
    };

/// Für eine Farbe: Helligkeit je beschreibbarer LED (Pfad → Wert). Eine weiße/einfarbige LED leuchtet bei jeder Farbe.
/// Gelb ohne eigenen Kanal = Rot + Grün. Fehlt Grün, aber Rot ist da (z. B. nur rote Lade-LED), bleibt Grün dunkel.
Map<String, int> sysfsLevels(List<LedNode> nodes, LedSpec spec) {
  final out = <String, int>{};
  for (final n in nodes.where((n) => n.writable && n.channel.isNotEmpty)) {
    final v = switch (n.channel) {
      'r' => spec.r,
      'g' => spec.g,
      'b' => spec.b,
      _ => spec.isOff ? 0 : 255,
    };
    out[n.path] = spec.isOff ? 0 : (v * n.max / 255).round();
  }
  return out;
}

/// Beschreibbare Status-LEDs mit Farbkanal.
List<LedNode> usableNodes(List<LedNode> nodes) => nodes.where((n) => n.writable && n.channel.isNotEmpty).toList();

// ------------------------------------------------------------------ Hersteller-Nachrichten

/// Eine Vorlage für eine Systemnachricht an die Hersteller-Firmware.
/// Schreibweise (eine je Zeile): `AKTION schluessel=wert … [@paket]`. Platzhalter:
/// {state} tx/rx/idle/connecting/offline · {color} red/green/… · {on} 1/0 · {argb} {rgb} als Zahl · {r} {g} {b} 0–255
/// · {pattern} on/blink/fast/flash · {onMs} {offMs}. Zahlen werden als Ganzzahl, true/false als Wahrheitswert gesendet.
class LedIntent {
  final String action;
  final Map<String, String> extras;
  final String package;
  const LedIntent(this.action, this.extras, {this.package = ''});

  static List<LedIntent> parseAll(String text) => [
        for (final line in text.split(RegExp(r'[\n;]')))
          if (line.trim().isNotEmpty && !line.trim().startsWith('#')) ?LedIntent.tryParse(line),
      ];

  static LedIntent? tryParse(String line) {
    final parts = line.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || !RegExp(r'^[A-Za-z0-9_.$]+$').hasMatch(parts.first) || !parts.first.contains('.')) return null;
    final extras = <String, String>{};
    var pkg = '';
    for (final p in parts.skip(1)) {
      if (p.startsWith('@')) {
        pkg = p.substring(1);
      } else if (p.contains('=')) {
        final i = p.indexOf('=');
        if (i > 0) extras[p.substring(0, i)] = p.substring(i + 1);
      }
    }
    return LedIntent(parts.first, extras, package: pkg);
  }

  /// Fertige Nachricht für Android: Platzhalter ersetzt, Typen bestimmt.
  Map<String, dynamic> resolve(String state, LedSpec spec) {
    final vars = {
      'state': state,
      'color': spec.color,
      'on': spec.isOff ? '0' : '1',
      'argb': '${spec.argb.toSigned(32)}',
      'rgb': '${spec.rgb}',
      'r': '${spec.isOff ? 0 : spec.r}',
      'g': '${spec.isOff ? 0 : spec.g}',
      'b': '${spec.isOff ? 0 : spec.b}',
      'pattern': spec.pattern,
      'onMs': '${spec.onMs}',
      'offMs': '${spec.offMs}',
    };
    String fill(String s) => s.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => vars[m[1]] ?? m[0]!);
    Object typed(String v) {
      if (v == 'true' || v == 'false') return v == 'true';
      return int.tryParse(v) ?? v;
    }

    return {
      'action': fill(action),
      if (package.isNotEmpty) 'package': package,
      'extras': {for (final e in extras.entries) e.key: typed(fill(e.value))},
    };
  }

  @override
  String toString() => [action, for (final e in extras.entries) '${e.key}=${e.value}', if (package.isNotEmpty) '@$package'].join(' ');
}

/// Aktionsnamen, nach denen der Client auf dem Gerät sucht (Android meldet, ob eine App/Firmware darauf hört).
/// Das sind VERMUTUNGEN aus gängigen Firmware-Namensschemata – öffentlich dokumentiert ist keiner davon.
/// Findet „Suchen“ einen Empfänger, schlägt der Client eine Vorlage mit den üblichen Feldern vor.
const ledActionCandidates = <String>[
  'android.intent.action.LED',
  'android.intent.action.LED_CONTROL',
  'android.intent.action.SET_LED',
  'android.intent.action.LED_ON',
  'android.intent.action.LED_OFF',
  'com.android.action.LED',
  'com.android.led.action.SET',
  'com.android.server.LED',
  'com.mediatek.led',
  'com.sprd.led',
  'com.poc.led',
  'com.ptt.led',
  'com.hytera.led',
  'com.hytera.action.LED',
  'com.inrico.led',
  'com.elink.led',
  'com.runbo.led',
  'com.sonim.led',
];

/// Vorschlag für eine gefundene Aktion: Farbe, Ein/Aus und Muster als Felder.
String ledIntentSuggestion(String action) => '$action color={color} state={state} on={on} r={r} g={g} b={b} onMs={onMs} offMs={offMs}';

/// `adb shell dumpsys package r` (Empfänger-Tabelle) nach LED-/Licht-Aktionen durchsuchen.
/// Liefert (Aktion, Empfänger) – Empfänger = paket/klasse.
List<(String, String)> parseLedReceivers(String dump) {
  final out = <(String, String)>[];
  final seen = <String>{};
  final hit = RegExp(r'led|light|indicator|lamp|breath', caseSensitive: false);
  final noise = RegExp(r'flashlight|torch|backlight|brightness|night_?light|DELIVERED|SPLIT', caseSensitive: false);
  final actionLine = RegExp(r'^\s+([A-Za-z0-9_]+(?:\.[A-Za-z0-9_$]+)+):\s*$');
  final recvLine = RegExp(r'^\s+[0-9a-f]+\s+([A-Za-z0-9_.]+/[A-Za-z0-9_.$]+)');
  String? action;
  for (final line in dump.split('\n')) {
    final a = actionLine.firstMatch(line);
    if (a != null) {
      action = a[1];
      continue;
    }
    final r = recvLine.firstMatch(line);
    if (r != null && action != null) {
      final recv = r[1]!;
      final cls = recv.split('/').last;
      if ((hit.hasMatch(action) || RegExp(r'led', caseSensitive: false).hasMatch(cls)) &&
          !noise.hasMatch(action) && !RegExp(r'^android\.intent\.action\.(BOOT|SCREEN|USER|BATTERY|ACTION_POWER)').hasMatch(action)) {
        final key = '$action $recv';
        if (seen.add(key)) out.add((action, recv));
      }
    }
  }
  return out;
}

/// `ls -l /sys/class/leds/*/brightness` grob lesen: (Name, beschreibbar für alle/Gruppe?) – nur zur Anzeige.
List<(String, String)> parseLedLs(String ls) => [
      for (final m in RegExp(r'^([-rwxlsStT]{10})\S*\s+.*?/sys/class/leds/([^/\s]+)/brightness', multiLine: true).allMatches(ls))
        (m[2]!, m[1]!),
    ];

// ------------------------------------------------------------------ Auswahl des Wegs

/// Ergebnis der Prüfung am Gerät (`ledProbe`).
class LedProbe {
  final List<LedNode> nodes;
  final List<String> inputLights; // „Gerät: Licht“
  final bool notifyLed; // Gerät meldet eine Benachrichtigungs-LED (config_intrusiveNotificationLed)
  final bool notifyKnown; // ob die Angabe vorlag
  final List<String> actions; // gefundene Hersteller-Aktionen (mit Empfänger)
  final int sdk;

  /// 1.69.0: Gerät lädt gerade (null = unbekannt) – viele Firmwares zeigen dann die rote Lade-LED.
  final bool? charging;

  /// 1.69.0: Hersteller/Modell (Build.MANUFACTURER/MODEL/DEVICE) – für feste Firmware-Wege.
  final String maker, model;

  /// Firmware, die die LED selbst über PTT-Nachrichten schaltet („elink“), leer = keine bekannte.
  String get firmware => ledFirmwareOf(maker, model);
  const LedProbe({
    this.nodes = const [],
    this.inputLights = const [],
    this.notifyLed = false,
    this.notifyKnown = false,
    this.actions = const [],
    this.sdk = 0,
    this.charging,
    this.maker = '',
    this.model = '',
  });

  static const none = LedProbe();

  factory LedProbe.fromJson(Map<String, dynamic> j) => LedProbe(
        nodes: [for (final e in (j['sysfs'] as List? ?? const [])) if (e is Map) LedNode.fromJson(e.cast())],
        inputLights: [for (final e in (j['input'] as List? ?? const [])) '$e'],
        notifyLed: j['notifyLed'] == true,
        notifyKnown: j['notifyLed'] is bool,
        actions: [for (final e in (j['actions'] as List? ?? const [])) '$e'],
        sdk: (j['sdk'] as num?)?.toInt() ?? 0,
        charging: j['charging'] is bool ? j['charging'] as bool : null,
        maker: '${j['maker'] ?? ''}',
        model: '${j['model'] ?? ''}',
      );

  List<LedNode> get usable => usableNodes(nodes);

  /// Mit Zuordnung von Hand (Einstellung „ledMap“).
  LedProbe mapped(Map<String, String> map) => map.isEmpty
      ? this
      : LedProbe(
          nodes: [for (final n in nodes) n.withAssigned(map[n.name])],
          inputLights: inputLights,
          notifyLed: notifyLed,
          notifyKnown: notifyKnown,
          actions: actions,
          sdk: sdk,
          charging: charging,
          maker: maker,
          model: model,
        );
}

// ------------------------------------------------------------------ 1.69.0: LED über die Funkgerät-Firmware (ELINK)

/// ELINK-PoC-Firmware (YM-258 u. a.): Ein Empfänger in system_server (simplelock.BootCompletedReceiver) schaltet die LED
/// selbst – Rot beim Senden, Grün beim Empfang, Lade-Anzeige dazwischen. Er hört auf diese Nachrichten (am echten YM-258
/// aus der Firmware gelesen, 10.12.2026). Er ist dynamisch registriert, die Vorlagen-Suche findet ihn deshalb nicht.
const elinkLedActions = {
  'txStart': 'android.ptt.send.start',
  'txEnd': 'android.ptt.send.over',
  'rxStart': 'android.ptt.recv.start',
  'rxEnd': 'android.ptt.recv.over',
  'online': 'android.ptt.online',
  'offline': 'android.ptt.offline',
};

/// Firmware, die die LED selbst schaltet: „elink“ für ELINK-Geräte (YM-258, YM-N58, XW-792), sonst leer.
String ledFirmwareOf(String maker, String model) {
  final m = '$maker $model'.toLowerCase();
  if (m.contains('elink') || RegExp(r'ym[_\- ]?(258|n58)|xw[_\- ]?792').hasMatch(m)) return 'elink';
  return '';
}

/// Grober Zustand für die Firmware: tx, rx, idle (verbunden) oder offline. Tests/Aus nach Farbe.
String ledFirmwareKind(String state, LedSpec spec) => switch (state) {
      'tx' || 'rx' || 'idle' || 'offline' => state,
      'connecting' => 'offline',
      _ => spec.isOff ? 'idle' : (spec.color == 'green' ? 'rx' : (spec.color == 'red' || spec.color == 'orange' ? 'tx' : 'idle')),
    };

/// Nachrichten für den Wechsel [prev] → [next] (tx/rx/idle/offline, leer = unbekannt).
List<String> elinkTransition(String prev, String next) {
  final a = elinkLedActions;
  return [
    if (prev == 'tx' && next != 'tx') a['txEnd']!,
    if (prev == 'rx' && next != 'rx') a['rxEnd']!,
    if (next == 'tx' && prev != 'tx') a['txStart']!,
    if (next == 'rx' && prev != 'rx') a['rxStart']!,
    if (next == 'idle' && prev != 'idle') a['online']!,
    if (next == 'offline' && prev != 'offline') a['offline']!,
  ];
}

/// 1.69.0: Hinweise, warum die LED eine andere Farbe zeigen kann als eingestellt (z. B. Rot beim Empfang).
List<String> ledHints(LedProbe p, List<String> backends) => [
      if (backends.contains('firmware'))
        'Die LED schaltet die Firmware des Funkgeräts (${p.firmware == 'elink' ? 'ELINK' : p.firmware}): Rot beim Senden, Grün beim Empfang, '
            'sonst ihre eigene Anzeige. Farben und Muster unten gelten nur für die anderen Wege.',
      if (backends.contains('firmware') && p.charging == true)
        'Das Gerät lädt: Die Firmware lässt die LED dann in Ruhe und nach dem Senden rot leuchten (Lade-Anzeige) – '
            'beim Empfang wird sie trotzdem grün. Ohne Kabel ist sie in Ruhe aus.',
      if (!backends.contains('firmware'))
      for (final n in p.nodes)
        if (n.kernelDriven && !_never.hasMatch(n.name))
          n.triggerWritable
              ? '„${n.name}“ schaltet der Kernel selbst (Trigger ${n.trigger}) – der Client löst ihn beim Einschalten der Status-LED.'
              : '„${n.name}“ schaltet der Kernel selbst (Trigger ${n.trigger}) und der Client darf das nicht ändern – '
                  'am Rechner unter Gerät & Wartung → Berechtigungs-Check „Status-LED freigeben“ (Root über USB).',
      if (p.charging == true && !backends.contains('sysfs') && !backends.contains('input') && !backends.contains('firmware'))
        'Das Gerät lädt: viele Firmwares zeigen dann ihre rote Lade-LED statt der Benachrichtigungs-LED. '
            'Zum Prüfen das Ladekabel abziehen.',
      if (backends.contains('notify') && !backends.contains('sysfs'))
        'Die Benachrichtigungs-LED leuchtet bei den meisten Geräten nur bei dunklem Display.',
    ];

/// Welche Wege benutzt werden. Automatisch: sysfs, sonst Eingabe-LED, sonst Benachrichtigungs-LED.
/// Hersteller-Nachrichten gehen zusätzlich raus, wenn Vorlagen eingetragen oder gefunden sind.
List<String> ledBackends(String mode, LedProbe p, {required bool hasIntents}) {
  switch (mode) {
    case 'off':
      return const [];
    case 'sysfs' || 'input' || 'notify' || 'broadcast' || 'firmware':
      return [mode];
  }
  final out = <String>[];
  if (p.firmware.isNotEmpty) {
    out.add('firmware'); // 1.69.0: die Firmware schaltet die LED ohnehin selbst – nicht dagegen anschreiben
  } else if (p.usable.isNotEmpty) {
    out.add('sysfs');
  } else if (p.inputLights.isNotEmpty) {
    out.add('input');
  } else if (p.notifyLed || !p.notifyKnown) {
    out.add('notify');
  }
  if (hasIntents) out.add('broadcast');
  return out;
}

// ------------------------------------------------------------------ Vorführung/Tests

/// Beispiel-Ausgabe von `dumpsys package r` (Vorführung und Tests – erfundene Paketnamen „com.beispiel…“).
const demoLedDump = '''
Receiver Resolver Table:
  Non-Data Actions:
      android.intent.action.BOOT_COMPLETED:
        1a2b3c4 com.beispiel.poc/.BootReceiver filter 5d6e7f8
          Action: "android.intent.action.BOOT_COMPLETED"
      com.beispiel.poc.action.LED_CONTROL:
        2b3c4d5 com.beispiel.poc/.LedReceiver filter 6e7f809
          Action: "com.beispiel.poc.action.LED_CONTROL"
      com.beispiel.flashlight.TOGGLE:
        3c4d5e6 com.beispiel.tools/.TorchReceiver filter 7f8091a
      android.intent.action.PTT.down:
        4d5e6f7 com.beispiel.poc/.PttReceiver filter 8091a2b
      com.beispiel.indicator.SET:
        5e6f708 com.beispiel.sysui/.IndicatorReceiver filter 91a2b3c
''';

const demoLedLs = '''
-rw-rw-rw- 1 system system 4096 2026-12-09 01:00 /sys/class/leds/red/brightness
-rw-rw-rw- 1 system system 4096 2026-12-09 01:00 /sys/class/leds/green/brightness
-rw-r--r-- 1 system system 4096 2026-12-09 01:00 /sys/class/leds/lcd-backlight/brightness
''';
