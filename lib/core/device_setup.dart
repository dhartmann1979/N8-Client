// 1.46.0: PoC-Funkgerät per USB (ADB) auslesen und auf den N8 Client umstellen – „Programmieren › Gerät einrichten“
// und „Programmieren › Fernwartung“.
//
// Hintergrund: Auf vielen PoC-Geräten (z. B. ELINK YM-258) war Zello vorinstalliert. Die Firmware schickte die
// PTT-Taste an Zello, Zello war Startbildschirm bzw. startete mit dem Gerät. Ist Zello weg, geht die Taste ins Leere.
// Hier liest der Rechner das Gerät aus (Modell, Android, Display, Apps, wer Startbildschirm ist, wer PTT-Nachrichten
// empfängt, Einstellungen mit Zello-Verweisen) und stellt mit einem Klick alles auf den N8 Client um.
//
// Alle Auswertungen sind reine Funktionen (test/device_setup_test.dart). Kein echtes Gerät lag beim Bau vor –
// Befehle, die eine Firmware nicht kennt, melden einen Fehler und werden übersprungen.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'aprs.dart';
import 'cps_client.dart';
import 'device_led.dart';

const zelloPackages = ['com.loudtalks', 'com.zello', 'com.zello.work', 'net.loudtalks'];
const n8Home = '$n8Package/.HomeAlias';
const n8Main = '$n8Package/.MainActivity';
const n8PttService = '$n8Package/.PttAccessibilityService';
const n8PttServiceLong = '$n8Package/$n8Package.PttAccessibilityService';

/// Eine Systemeinstellung (settings list system|secure|global).
class SettingRef {
  final String ns, key, value;
  const SettingRef(this.ns, this.key, this.value);
  bool get zello => RegExp(r'loudtalks|zello', caseSensitive: false).hasMatch(value) || RegExp(r'zello', caseSensitive: false).hasMatch(key);

  /// Wert, der statt Zello auf den N8 Client zeigt (null = nichts zu ändern).
  String? get replacement => replaceZello(value);
  @override
  String toString() => '$ns/$key=$value';
}

/// Zello-Verweise in einem Wert durch den N8 Client ersetzen: Paketname → Paket, Komponente → MainActivity.
String? replaceZello(String v) {
  final re = RegExp(r'(com\.loudtalks|com\.zello(?:\.work)?|net\.loudtalks)(/[\w.$]+)?');
  if (!re.hasMatch(v)) return null;
  return v.replaceAllMapped(re, (m) => m[2] != null ? n8Main : n8Package);
}

/// Ergebnis „Gerät auslesen“.
class DeviceReport {
  Map<String, String> props = {};
  String physSize = '', overrideSize = '', density = '';
  String home = ''; // aktuelle Home-Komponente (leer = unbekannt, „chooser“ = Auswahl)
  List<String> packages = [], userPackages = [];
  List<SettingRef> settings = [];
  List<(String, String)> pttReceivers = []; // (Nachricht, Empfänger)
  List<String> accessibility = [];
  bool accessibilityOn = false;
  bool batteryWhitelisted = false;
  String overlay = ''; // allow / default / ignore / …
  Map<String, String> ops = {}; // appops des Clients: NAME → allow/ignore/default/…
  bool running = false; // Prozess des Clients läuft
  String n8Version = '';
  Set<String> n8Granted = {};
  bool homeAliasEnabled = false;
  String n8SystemPath = ''; // 1.55.0: Kopie in /system (z. B. /system/priv-app/N8Client), leer = normale App
  String root = ''; // 1.55.0: Root-Zugang über ADB: adbd (adb root), su0 („su 0 …“), su (-c), leer = keiner
  List<SysLed> leds = []; // 1.69.0: LEDs unter /sys/class/leds (Rechte, Trigger)
  String selinux = ''; // Enforcing / Permissive / leer
  bool ledRc = false; // /system/etc/init/n8-led.rc vorhanden (Freigabe bleibt nach Neustart)
  bool keyRc = false; // 1.71.0: /system/etc/init/n8-keylight.rc vorhanden
  bool chargeLed = false; // 1.75.0: N8-Firmware-Dienst n8-chargeled schaltet die LEDs (nichts freigeben!)

  /// 1.71.0: Tastenbeleuchtung (button-backlight) und – für das gelbe Hinweis-Blinken – Rot/Grün.
  SysLed? get buttonLed => leds.where((l) => l.name == 'button-backlight').firstOrNull;
  List<SysLed> get keyLightLeds => [?buttonLed, for (final l in leds) if (l.name == 'red' || l.name == 'green') l];
  bool get keyLightFree => keyLightLeds.isNotEmpty && keyLightLeds.every((l) => l.othersWrite) && selinux != 'Enforcing';

  /// 1.71.0: Benachrichtigungszugriff des Clients (gelbe Hinweis-LED).
  bool get notifyListenerOn => settings.any((s) => s.ns == 'secure' && s.key == 'enabled_notification_listeners' && s.value.contains(n8Package));

  /// Status-LEDs (ohne Display-Beleuchtung, Blitz, Tasten …).
  List<SysLed> get statusLeds => [for (final l in leds) if (ledChannelOf(l.name).isNotEmpty) l];

  /// Der Client darf alle Status-LEDs selbst schalten (Rechte für alle, kein Kernel-Trigger, SELinux lässt es zu).
  bool get ledsFree => statusLeds.every((l) => l.othersWrite && (l.trigger.isEmpty || l.trigger == 'none' || l.trigOthersWrite)) && selinux != 'Enforcing';
  List<String> errors = [];

  String get model => props['ro.product.model'] ?? '';
  String get manufacturer => props['ro.product.manufacturer'] ?? props['ro.product.brand'] ?? '';
  String get android => props['ro.build.version.release'] ?? '';
  int get sdk => int.tryParse(props['ro.build.version.sdk'] ?? '') ?? 0;
  String get build => props['ro.build.display.id'] ?? '';
  bool get n8Installed => packages.contains(n8Package);
  List<String> get zelloInstalled => [for (final p in packages) if (zelloPackages.contains(p) || p.contains('zello') || p.contains('loudtalks')) p];
  bool get homeIsN8 => home.startsWith('$n8Package/');
  bool get pttServiceOn => accessibilityOn && accessibility.any((a) => a == n8PttService || a == n8PttServiceLong);
  bool get overlayOk => (sdk > 0 && sdk < 29) || overlay == 'allow';
  List<SettingRef> get zelloSettings => [for (final s in settings) if (s.zello) s];
  List<SettingRef> get pttSettings => [
        for (final s in settings)
          if (!s.zello && RegExp(r'ptt|poc|side_?key|sos_?key|key_?app|intercom', caseSensitive: false).hasMatch(s.key)) s
      ];
  List<MapEntry<String, String>> get interestingProps => [
        for (final e in props.entries)
          if (RegExp(r'zello|loudtalks|ptt|poc|intercom', caseSensitive: false).hasMatch('${e.key}=${e.value}')) e
      ];

  /// Empfänger der PTT-Nachrichten, die nicht der N8 Client sind (z. B. Reste der Firmware).
  List<(String, String)> get otherPttReceivers => [for (final r in pttReceivers) if (!r.$2.startsWith('$n8Package/')) r];

  String? setting(String ns, String key) => settings.where((s) => s.ns == ns && s.key == key).firstOrNull?.value;

  /// 1.64.0: Standort an (GPS/Netz) – location_mode bzw. (alte Geräte) location_providers_allowed.
  bool get locationOn {
    final m = setting('secure', 'location_mode');
    if (m != null) return m != '0';
    final p = setting('secure', 'location_providers_allowed');
    return p == null || p.isNotEmpty;
  }

  /// WLAN- und Bluetooth-Suche für die Ortung (auch bei ausgeschaltetem WLAN/Bluetooth).
  bool get scanForLocation => setting('global', 'wifi_scan_always_enabled') != '0' && setting('global', 'ble_scan_always_enabled') != '0';

  bool get silentInstall => n8Granted.contains('android.permission.INSTALL_PACKAGES');
  bool get micGranted => n8Granted.contains('android.permission.RECORD_AUDIO');

  /// Was noch fehlt, damit PTT und Startbildschirm auf den N8 Client zeigen.
  List<String> get todo => [
        if (!n8Installed) 'N8 Client installieren',
        if (n8Installed && !homeIsN8) 'Startbildschirm auf N8 Client',
        if (n8Installed && !pttServiceOn) 'PTT-Bedienungshilfe einschalten',
        if (n8Installed && !overlayOk) 'Nach vorne kommen erlauben',
        if (n8Installed && !batteryWhitelisted) 'Akku-Optimierung aus',
        if (n8Installed && !micGranted) 'Mikrofon erlauben',
        if (zelloSettings.isNotEmpty) 'Zello-Verweise umstellen (${zelloSettings.length})',
      ];
}

// ------------------------------------------------------------------ Auswertung (rein, getestet)

/// `getprop`: „[schlüssel]: [wert]“.
Map<String, String> parseGetprop(String out) => {
      for (final m in RegExp(r'^\[([^\]]+)\]:\s*\[(.*)\]\s*$', multiLine: true).allMatches(out)) m[1]!: m[2]!,
    };

/// `pm list packages`: „package:name“.
List<String> parsePackages(String out) => [
      for (final m in RegExp(r'^package:(?:.*=)?([\w.]+)\s*$', multiLine: true).allMatches(out)) m[1]!,
    ];

/// `settings list <ns>`: „key=value“.
List<SettingRef> parseSettings(String ns, String out) => [
      for (final line in out.split('\n'))
        if (line.contains('=') && !line.startsWith(' '))
          SettingRef(ns, line.substring(0, line.indexOf('=')).trim(), line.substring(line.indexOf('=') + 1).trim()),
    ];

/// `wm size` / `wm density`.
(String, String, String) parseWm(String out) {
  String f(String re) => RegExp(re).firstMatch(out)?.group(1) ?? '';
  final dens = f(r'Override density:\s*(\d+)');
  return (f(r'Physical size:\s*(\d+x\d+)'), f(r'Override size:\s*(\d+x\d+)'), dens.isNotEmpty ? dens : f(r'Physical density:\s*(\d+)'));
}

/// `cmd package resolve-activity --brief …`: letzte Zeile „paket/klasse“; „android/…ResolverActivity“ = Auswahl.
String parseHome(String out) {
  final lines = [for (final l in out.split('\n')) if (l.trim().isNotEmpty) l.trim()];
  if (lines.isEmpty) return '';
  final last = lines.last;
  if (!RegExp(r'^[\w.]+/[\w.$]+$').hasMatch(last)) return '';
  if (last.contains('ResolverActivity') || last.startsWith('android/')) return 'chooser';
  return last;
}

/// `settings get secure enabled_accessibility_services` → Liste (Trenner „:“).
List<String> parseAccessibility(String v) =>
    [for (final p in v.trim().split(':')) if (p.trim().isNotEmpty && p.trim() != 'null') p.trim()];

/// Eintrag für die Bedienungshilfe ergänzen (vorhandene Dienste bleiben an).
String addAccessibility(List<String> current) => {...current, n8PttService}.join(':');

/// `dumpsys package r`: Empfänger von PTT-/Tasten-Nachrichten (Nachricht, Komponente).
List<(String, String)> parsePttReceivers(String dump) {
  final out = <(String, String)>[];
  final seen = <String>{};
  final hit = RegExp(r'ptt|zello|loudtalks|side_?key|sos|intercom|keyevent|poc\b|\.poc\.|f[1-3]_?key', caseSensitive: false);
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
    if (r != null && action != null && hit.hasMatch(action)) {
      if (seen.add('$action ${r[1]}')) out.add((action, r[1]!));
    }
  }
  return out;
}

/// `dumpsys package <paket>`: versionName, erteilte Rechte, HomeAlias an?
(String, Set<String>, bool) parsePackageDump(String out) {
  final ver = RegExp(r'versionName=(\S+)').firstMatch(out)?.group(1) ?? '';
  final granted = {for (final m in RegExp(r'([\w.]+): granted=true').allMatches(out)) m[1]!};
  final enabled = RegExp(r'enabledComponents:[\s\S]*?HomeAlias').hasMatch(out.split('disabledComponents:').first);
  return (ver, granted, enabled);
}

/// 1.55.0: `dumpsys package <paket>`: Ordner der System-Kopie („Hidden system packages“ bzw. codePath unter /system).
String parseSystemPath(String out) =>
    RegExp(r'codePath=(/system(?:/product|/vendor)?/(?:priv-)?app/[^\s]+)').firstMatch(out)?.group(1) ?? '';

/// 1.55.0: Root-Prüfung „A:uid B:uid C:uid“ (adb-Shell, su 0, su -c).
String parseRoot(String out) {
  String v(String k) => RegExp('^$k:\\s*(\\d*)', multiLine: true).firstMatch(out)?.group(1) ?? '';
  if (v('A') == '0') return 'adbd';
  if (v('B') == '0') return 'su0';
  if (v('C') == '0') return 'su';
  return '';
}

/// Befehl mit Root-Rechten ausführen (je nach Gerät).
String asRoot(String root, String cmd) => switch (root) {
      'adbd' => cmd,
      'su0' => 'su 0 sh -c ${shq(cmd)}',
      'su' => 'su -c ${shq(cmd)}',
      _ => cmd,
    };

/// 1.55.0: System-Kopie des Clients durch die installierte (neuere) Version ersetzen – danach bekommt der Client
/// INSTALL_PACKAGES (Android 8/9 erteilt privilegierte Rechte nur, wenn die /system-Kopie sie anfordert) und
/// installiert jedes weitere Update ohne Rückfrage. Die alte Kopie bleibt in /data/local/tmp/n8-system-vorher.
String systemCopyRefresh(String dir) => [
      'P=$n8Package; D=${shq(dir)}',
      'A=\$(pm path \$P | grep -m1 base.apk | cut -d: -f2); [ -n "\$A" ] || A=\$(pm path \$P | grep -m1 -v /system | cut -d: -f2)',
      'case "\$A" in /data/*) ;; *) echo "keine neuere Version in /data"; exit 1;; esac',
      'F=\$(ls "\$D"/*.apk 2>/dev/null | head -1); [ -n "\$F" ] || { echo "keine APK in \$D"; exit 1; }',
      '(mount -o rw,remount /system || mount -o rw,remount /) 2>/dev/null',
      '[ -d /data/local/tmp/n8-system-vorher ] || cp -a "\$D" /data/local/tmp/n8-system-vorher',
      'cp "\$A" "\$F.neu" && mv "\$F.neu" "\$F" && chmod 644 "\$F" && chown 0:0 "\$F" || { echo "Kopieren fehlgeschlagen"; exit 1; }',
      'L=\$(dirname "\$A")/lib; if [ -d "\$L" ]; then rm -rf "\$D/lib.neu"; cp -r "\$L" "\$D/lib.neu" && rm -rf "\$D/lib" && mv "\$D/lib.neu" "\$D/lib"; chmod -R a+rX "\$D/lib"; fi',
      'rm -rf /data/system/package_cache/* 2>/dev/null; restorecon -R "\$D" 2>/dev/null; sync',
      '(mount -o ro,remount /system || mount -o ro,remount /) 2>/dev/null',
      'echo "System-Kopie aktualisiert – Gerät startet neu"; sleep 1; reboot',
    ].join('; ');

/// Ausgabe eines Sammelbefehls in Abschnitte („##name“) zerlegen.
Map<String, String> splitSections(String out) {
  final m = <String, String>{};
  String? cur;
  final b = StringBuffer();
  for (final line in out.split('\n')) {
    final h = RegExp(r'^##(\w+)\s*$').firstMatch(line.trimRight());
    if (h != null) {
      if (cur != null) m[cur] = b.toString();
      cur = h[1];
      b.clear();
    } else if (cur != null) {
      b.writeln(line.replaceAll('\r', ''));
    }
  }
  if (cur != null) m[cur] = b.toString();
  return m;
}

DeviceReport buildReport(Map<String, String> sec, String receivers) {
  final r = DeviceReport();
  r.props = parseGetprop(sec['props'] ?? '');
  final wm = parseWm(sec['wm'] ?? '');
  r.physSize = wm.$1;
  r.overrideSize = wm.$2;
  r.density = wm.$3;
  r.home = parseHome(sec['home'] ?? '');
  r.packages = parsePackages(sec['pkgs'] ?? '');
  r.userPackages = parsePackages(sec['pkgs3'] ?? '');
  r.settings = [
    ...parseSettings('system', sec['sys'] ?? ''),
    ...parseSettings('secure', sec['sec'] ?? ''),
    ...parseSettings('global', sec['glob'] ?? ''),
  ];
  final acc = r.settings.where((s) => s.ns == 'secure' && s.key == 'enabled_accessibility_services');
  r.accessibility = acc.isEmpty ? [] : parseAccessibility(acc.first.value);
  r.accessibilityOn = r.settings.any((s) => s.ns == 'secure' && s.key == 'accessibility_enabled' && s.value == '1');
  r.batteryWhitelisted = (sec['idle'] ?? '').contains(n8Package);
  r.ops = parseAppops(sec['ops'] ?? '');
  r.overlay = r.ops['SYSTEM_ALERT_WINDOW'] ?? '';
  r.running = RegExp(r'^\s*\d+', multiLine: true).hasMatch(sec['pid'] ?? '');
  final pk = parsePackageDump(sec['n8'] ?? '');
  r.n8Version = pk.$1;
  r.n8Granted = pk.$2;
  r.homeAliasEnabled = pk.$3;
  r.n8SystemPath = parseSystemPath(sec['n8'] ?? '');
  r.root = parseRoot(sec['root'] ?? '');
  final leds = parseSysLeds(sec['leds'] ?? '');
  r.leds = leds.$1;
  r.selinux = leds.$2;
  r.ledRc = leds.$3;
  r.keyRc = (sec['leds'] ?? '').contains('KRC:1');
  r.chargeLed = (sec['leds'] ?? '').contains('CRC:1');
  r.pttReceivers = parsePttReceivers(receivers);
  return r;
}

/// `appops get <paket>`: „NAME: mode; time=…“ je Zeile.
Map<String, String> parseAppops(String out) => {
      for (final m in RegExp(r'^\s*([A-Z_]+):\s*(\w+)', multiLine: true).allMatches(out)) m[1]!: m[2]!,
    };

// ------------------------------------------------------------------ 1.67.0: Status-LED freigeben

/// Eine LED unter /sys/class/leds, gelesen per ADB: Rechte der brightness-/trigger-Datei (oktal) und aktiver Trigger.
class SysLed {
  final String name, mode, trigMode, trigger;
  const SysLed(this.name, this.mode, this.trigMode, this.trigger);
  static bool _w(String m) => m.isNotEmpty && const {'2', '3', '6', '7'}.contains(m[m.length - 1]);
  bool get othersWrite => _w(mode);
  bool get trigOthersWrite => _w(trigMode);
}

/// Sammelbefehl-Abschnitt „leds“: Zeilen `L:<name>:<rechte>:<trigger-rechte>:<trigger>`, `SE:<getenforce>`, `RC:1`.
(List<SysLed>, String, bool) parseSysLeds(String out) {
  final leds = <SysLed>[];
  var se = '';
  var rc = false;
  for (final line in out.split('\n')) {
    final t = line.trim();
    if (t.startsWith('L:')) {
      final p = t.substring(2).split(':');
      if (p.length >= 4 && p[0].isNotEmpty) leds.add(SysLed(p[0], p[1], p[2], p.sublist(3).join(':')));
    } else if (t.startsWith('SE:')) {
      se = t.substring(3).trim();
    } else if (t == 'RC:1') {
      rc = true;
    }
  }
  return (leds, se, rc);
}

/// Shell-Befehl für den Abschnitt „leds“.
const ledScanScript = r'echo "##leds"; for d in /sys/class/leds/*; do [ -e "$d/brightness" ] || continue; '
    r't=$(sed -n "s/.*\[\([^]]*\)\].*/\1/p" "$d/trigger" 2>/dev/null); '
    r'echo "L:${d##*/}:$(stat -c %a "$d/brightness" 2>/dev/null):$(stat -c %a "$d/trigger" 2>/dev/null):$t"; done; '
    r'echo "SE:$(getenforce 2>/dev/null)"; [ -f /system/etc/init/n8-led.rc ] && echo RC:1; [ -f /system/etc/init/n8-keylight.rc ] && echo KRC:1; [ -f /system/etc/init/n8-chargeled.rc ] && echo CRC:1; true';

/// Root-Befehl: Status-LEDs für den Client freigeben (Trigger lösen, Rechte 0666) – sofort und dauerhaft über
/// /system/etc/init/n8-led.rc (nach jedem Start). Die Lade-Anzeige der Firmware über diese LEDs entfällt damit.
String ledUnlock(List<String> names) {
  final files = [for (final n in names) for (final f in const ['brightness', 'trigger']) '/sys/class/leds/$n/$f'];
  final rc = [
    '# N8 Client: Status-LEDs für die App freigeben (Gerät & Wartung → Berechtigungs-Check)',
    'on property:sys.boot_completed=1',
    for (final n in names) '    write /sys/class/leds/$n/trigger none',
    for (final f in files) '    chmod 0666 $f',
  ];
  return [
    for (final n in names) 'echo none > /sys/class/leds/$n/trigger 2>/dev/null',
    'chmod 0666 ${files.join(' ')} 2>/dev/null',
    '(mount -o rw,remount /system || mount -o rw,remount /) 2>/dev/null',
    'printf "%s\\n" ${rc.map(shq).join(' ')} > /system/etc/init/n8-led.rc && chmod 644 /system/etc/init/n8-led.rc && '
        'chown 0:0 /system/etc/init/n8-led.rc; restorecon /system/etc/init/n8-led.rc 2>/dev/null',
    '(mount -o ro,remount /system || mount -o ro,remount /) 2>/dev/null',
    'sync; echo "Status-LED freigegeben"',
  ].join('; ');
}

/// 1.71.0: Root-Befehl: Tastenbeleuchtung (und Rot/Grün fürs Hinweis-Blinken) für den Client beschreibbar machen –
/// sofort und nach jedem Start über /system/etc/init/n8-keylight.rc. Trigger bleiben, wie sie sind: die ELINK-Firmware
/// zeigt Senden/Empfang/Laden weiter selbst an.
String keyLightUnlock(List<String> names) {
  final files = [for (final n in names) '/sys/class/leds/$n/brightness'];
  final rc = [
    '# N8 Client: Tastenbeleuchtung und Hinweis-LED für die App freigeben (Gerät & Wartung → Berechtigungs-Check)',
    'on property:sys.boot_completed=1',
    for (final f in files) '    chmod 0666 $f',
  ];
  return [
    'chmod 0666 ${files.join(' ')} 2>/dev/null',
    '(mount -o rw,remount /system || mount -o rw,remount /) 2>/dev/null',
    'printf "%s\\n" ${rc.map(shq).join(' ')} > /system/etc/init/n8-keylight.rc && chmod 644 /system/etc/init/n8-keylight.rc && '
        'chown 0:0 /system/etc/init/n8-keylight.rc; restorecon /system/etc/init/n8-keylight.rc 2>/dev/null',
    '(mount -o ro,remount /system || mount -o ro,remount /) 2>/dev/null',
    'sync; echo "Tastenlicht freigegeben"',
  ].join('; ');
}

const n8NotifyListener = '$n8Package/$n8Package.N8NotifyListener';

// ------------------------------------------------------------------ 1.52.0: Berechtigungs-Check (Fernwartung)

/// Ein geprüftes Recht des N8 Clients am Gerät: ok?, Hinweis, Befehle zum Korrigieren (leer = nur Hinweis).
class PermCheck {
  final String id, title, help;
  final bool ok;
  final bool required; // false = empfohlen
  final List<String> fix;
  const PermCheck(this.id, this.title, this.help, this.ok, this.fix, {this.required = true});
  bool get fixable => !ok && fix.isNotEmpty;
}

/// Alle Rechte, die der N8 Client auf einem PoC-Gerät braucht – aus dem Auslesebericht.
List<PermCheck> permissionChecks(DeviceReport r) {
  final g = r.n8Granted;
  bool op(String name, {bool okIfMissing = false}) {
    final v = r.ops[name];
    if (v == null) return okIfMissing;
    return v == 'allow';
  }

  final steps = {for (final s in setupSteps(r)) s.id: s.commands};
  return [
    PermCheck('mic', 'Mikrofon', 'Ohne Mikrofon kein Senden.', g.contains('android.permission.RECORD_AUDIO'),
        ['pm grant $n8Package android.permission.RECORD_AUDIO']),
    if (r.sdk >= 33)
      PermCheck('notify', 'Benachrichtigungen', 'Für den Hintergrundbetrieb (Vordergrunddienst) und die Status-LED.',
          g.contains('android.permission.POST_NOTIFICATIONS'), ['pm grant $n8Package android.permission.POST_NOTIFICATIONS']),
    if (r.sdk >= 31)
      PermCheck('bt', 'Bluetooth', 'Headsets, Lautsprechermikrofone und BT-PTT-Tasten.',
          g.contains('android.permission.BLUETOOTH_CONNECT') && g.contains('android.permission.BLUETOOTH_SCAN'), [
        'pm grant $n8Package android.permission.BLUETOOTH_CONNECT',
        'pm grant $n8Package android.permission.BLUETOOTH_SCAN',
      ]),
    PermCheck('location', 'Standort (WLAN-Suche)', 'Android liefert WLAN-Suchergebnisse nur mit Standort-Recht.',
        g.contains('android.permission.ACCESS_FINE_LOCATION') || r.sdk >= 31 && g.contains('android.permission.ACCESS_COARSE_LOCATION'),
        [
          'pm grant $n8Package android.permission.ACCESS_FINE_LOCATION',
          'pm grant $n8Package android.permission.ACCESS_COARSE_LOCATION',
          if (r.sdk >= 29) 'pm grant $n8Package android.permission.ACCESS_BACKGROUND_LOCATION',
        ],
        required: false),
    PermCheck('gps', 'Standort an (GPS, WLAN- und Bluetooth-Ortung)', 'Für die APRS-Positionsmeldung: GPS plus Ortung über WLAN und Bluetooth.',
        r.locationOn && r.scanForLocation, [aprsLocationOnCmd()],
        required: false),
    PermCheck('ptt', 'PTT-Taste systemweit (Bedienungshilfe)', 'Seitentaste sendet, auch wenn der Client nicht vorne ist.', r.pttServiceOn,
        steps['ptt'] ?? const []),
    PermCheck('overlay', 'Über anderen Apps einblenden', 'Client darf bei PTT und nach dem Einschalten nach vorne kommen.', r.overlayOk,
        steps['front'] ?? const []),
    PermCheck('battery', 'Akku-Optimierung aus', 'Android beendet den Client im Hintergrund nicht.', r.batteryWhitelisted,
        ['dumpsys deviceidle whitelist +$n8Package']),
    PermCheck('background', 'Im Hintergrund laufen', 'Keine Hintergrund-Sperre für den Client.',
        op('RUN_IN_BACKGROUND', okIfMissing: true) && op('RUN_ANY_IN_BACKGROUND', okIfMissing: true), [
      'appops set $n8Package RUN_IN_BACKGROUND allow',
      if (r.sdk >= 28) 'appops set $n8Package RUN_ANY_IN_BACKGROUND allow',
    ]),
    PermCheck('install', 'Updates installieren', 'Selbst-Update: APK an den Installer übergeben dürfen.',
        r.sdk < 26 || op('REQUEST_INSTALL_PACKAGES'), ['appops set $n8Package REQUEST_INSTALL_PACKAGES allow'],
        required: false),
    PermCheck(
        'silent',
        'Updates ohne Rückfrage',
        r.silentInstall
            ? 'Der Client installiert Updates selbst, ohne Bestätigung am Gerät.'
            : r.n8SystemPath.isEmpty
                ? 'Nur als System-App im Gerät (/system/priv-app, z. B. N8-Firmware) möglich – sonst fragt Android bei jedem Update.'
                : r.root.isEmpty
                    ? 'Die Kopie in ${r.n8SystemPath} ist älter als 1.51.0 und fordert das Recht nicht an. Zum Auffrischen wird Root über ADB gebraucht.'
                    : 'Die Kopie in ${r.n8SystemPath} ist älter als 1.51.0 und fordert das Recht nicht an. „Korrigieren“ ersetzt sie (Sicherung in /data/local/tmp/n8-system-vorher) und startet das Gerät neu.',
        r.silentInstall,
        r.silentInstall || r.n8SystemPath.isEmpty || r.root.isEmpty
            ? const []
            : [asRoot(r.root, systemCopyRefresh(r.n8SystemPath))],
        required: false),
    // 1.69.0: ELINK-Firmware schaltet die LED selbst über PTT-Nachrichten – dort nichts freigeben
    if (r.statusLeds.isNotEmpty && !r.chargeLed && ledFirmwareOf(r.manufacturer, '${r.model} ${r.props['ro.product.device'] ?? ''}').isEmpty)
      PermCheck(
          'led',
          'Status-LED freigeben',
          r.ledsFree
              ? 'Der Client darf die Status-LED (${r.statusLeds.map((l) => l.name).join(', ')}) selbst schalten${r.ledRc ? ' – auch nach jedem Neustart' : ''}.'
              : r.selinux == 'Enforcing'
                  ? 'SELinux sperrt die LED-Dateien für Apps – der Client nutzt dann die Benachrichtigungs-LED (meist nur bei dunklem Display).'
                  : r.root.isEmpty
                      ? 'Die LED-Dateien sind für Apps gesperrt oder der Kernel steuert sie selbst (z. B. Lade-Anzeige). Zum Freigeben wird Root über ADB gebraucht.'
                      : 'Die LED-Dateien sind für Apps gesperrt oder der Kernel steuert sie selbst (z. B. rote Lade-Anzeige). „Korrigieren“ gibt sie frei '
                          '– sofort und nach jedem Neustart (/system/etc/init/n8-led.rc). Die Lade-Anzeige der Firmware über diese LED entfällt dann.',
          r.ledsFree,
          r.ledsFree || r.selinux == 'Enforcing' || r.root.isEmpty ? const [] : [asRoot(r.root, ledUnlock([for (final l in r.statusLeds) l.name]))],
          required: false),
    // 1.71.0: Tastenbeleuchtung (glimmen beim Laden, an + ausfaden bei Taste) und gelbes Hinweis-Blinken
    if (r.buttonLed != null && !r.chargeLed)
      PermCheck(
          'keylight',
          'Tastenlicht & Hinweis-LED freigeben',
          r.keyLightFree
              ? 'Der Client darf die Tastenbeleuchtung${r.keyLightLeds.length > 1 ? ' und Rot/Grün' : ''} selbst schalten${r.keyRc ? ' – auch nach jedem Neustart' : ''}.'
              : r.selinux == 'Enforcing'
                  ? 'SELinux sperrt die LED-Dateien für Apps – Tastenlicht und Hinweis-LED bleiben bei der Firmware.'
                  : r.root.isEmpty
                      ? 'Die Tastenbeleuchtung ist für Apps gesperrt. Zum Freigeben wird Root über ADB gebraucht.'
                      : 'Die Tastenbeleuchtung ist für Apps gesperrt. „Korrigieren“ gibt sie (und Rot/Grün fürs gelbe Hinweis-Blinken) frei '
                          '– sofort und nach jedem Neustart (/system/etc/init/n8-keylight.rc). Senden/Empfang/Laden zeigt die Firmware weiter selbst.',
          r.keyLightFree,
          r.keyLightFree || r.selinux == 'Enforcing' || r.root.isEmpty
              ? const []
              : [asRoot(r.root, keyLightUnlock([for (final l in r.keyLightLeds) l.name]))],
          required: false),
    if ((r.buttonLed != null || r.statusLeds.isNotEmpty) && r.props['ro.config.low_ram'] != 'true')
      PermCheck('notifyled', 'Benachrichtigungszugriff (Hinweis-LED)',
          'Bei ungelesenen Benachrichtigungen blinkt die Status-LED gelb. Der Client zählt nur, er liest keine Inhalte.',
          r.notifyListenerOn, ['cmd notification allow_listener $n8NotifyListener'],
          required: false),
    if (r.buttonLed != null)
      PermCheck('brightness', 'Display-Helligkeit und Abschaltzeit', 'Helligkeit und „Display aus“ aus dem Mini-Menü gelten fürs ganze Gerät.',
        op('WRITE_SETTINGS') || r.n8SystemPath.isNotEmpty, ['appops set $n8Package WRITE_SETTINGS allow'],
        required: false),
    PermCheck('home', 'Startbildschirm (Home-App)', 'Home-Taste und Einschalten führen in den Client.', r.homeIsN8,
        steps['home'] ?? const [], required: false),
    PermCheck('running', 'Client läuft', 'Der N8 Client ist am Gerät gestartet.', r.running, ['am start -n $n8Main']),
  ];
}

/// Shell-Wert sicher in einfache Anführungszeichen setzen.
String shq(String v) => "'${v.replaceAll("'", r"'\''")}'";

// ------------------------------------------------------------------ Umstellen (Befehle, rein)

class SetupStep {
  final String id, title, help;
  final List<String> commands; // je ein „adb shell“-Befehl
  const SetupStep(this.id, this.title, this.help, this.commands);
}

/// Alle Schritte, um PTT und Startbildschirm auf den N8 Client zu legen.
List<SetupStep> setupSteps(DeviceReport r) => [
      SetupStep('home', 'Startbildschirm = N8 Client', 'Home-Taste und Einschalten führen in den N8 Client.', [
        'pm enable $n8Home',
        'cmd package set-home-activity $n8Home || pm set-home-activity $n8Home',
        if (r.sdk >= 29) 'cmd role add-role-holder android.app.role.HOME $n8Package',
      ]),
      SetupStep('ptt', 'PTT-Taste systemweit', 'Bedienungshilfe „N8 Client – PTT-Taste“ einschalten: die Seitentaste sendet, egal welche App vorne ist.', [
        'settings put secure enabled_accessibility_services ${shq(addAccessibility(r.accessibility))}',
        'settings put secure accessibility_enabled 1',
      ]),
      SetupStep('front', 'Bei PTT nach vorne kommen', '„Über anderen Apps einblenden“ erlauben – der Client darf sich bei PTT und nach dem Einschalten selbst öffnen.', [
        'appops set $n8Package SYSTEM_ALERT_WINDOW allow',
      ]),
      SetupStep('battery', 'Akku-Optimierung aus', 'Android beendet den Client im Hintergrund nicht mehr.', [
        'dumpsys deviceidle whitelist +$n8Package',
        'appops set $n8Package RUN_IN_BACKGROUND allow',
        if (r.sdk >= 28) 'appops set $n8Package RUN_ANY_IN_BACKGROUND allow',
      ]),
      SetupStep('perms', 'Rechte erteilen', 'Mikrofon, Benachrichtigungen und Bluetooth – ohne Rückfragen am Gerät.', [
        'pm grant $n8Package android.permission.RECORD_AUDIO',
        if (r.sdk >= 33) 'pm grant $n8Package android.permission.POST_NOTIFICATIONS',
        if (r.sdk >= 31) 'pm grant $n8Package android.permission.BLUETOOTH_CONNECT',
        if (r.sdk >= 31) 'pm grant $n8Package android.permission.BLUETOOTH_SCAN',
      ]),
      if (r.zelloSettings.any((s) => s.replacement != null))
        SetupStep('zello', 'Zello-Verweise umstellen', 'Einstellungen der Firmware, die noch auf Zello zeigen, zeigen danach auf den N8 Client.', [
          for (final s in r.zelloSettings)
            if (s.replacement != null) 'settings put ${s.ns} ${s.key} ${shq(s.replacement!)}',
        ]),
      SetupStep('start', 'N8 Client starten', 'Öffnet den Client am Gerät.', ['am start -n $n8Main']),
    ];

// ------------------------------------------------------------------ ADB

/// Gerät einrichten bzw. fernwarten – arbeitet direkt mit ADB, eine CPS-Sitzung ist dafür nicht nötig.
class DeviceAdb {
  final Adb adb;
  final String serial;
  DeviceAdb(String adbPath, this.serial) : adb = Adb(adbPath);

  Future<String> sh(String cmd, {Duration timeout = const Duration(seconds: 20)}) async {
    final r = await adb.run(['-s', serial, 'shell', cmd], timeout: timeout);
    return '${r.stdout}${r.stderr}';
  }

  Future<DeviceReport> scan() async {
    final script = [
      'echo "##props"; getprop',
      'echo "##wm"; wm size; wm density',
      'echo "##home"; cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME 2>&1',
      'echo "##pkgs"; pm list packages',
      'echo "##pkgs3"; pm list packages -3',
      'echo "##sys"; settings list system',
      'echo "##sec"; settings list secure',
      'echo "##glob"; settings list global',
      'echo "##idle"; dumpsys deviceidle whitelist',
      'echo "##ops"; appops get $n8Package 2>&1',
      'echo "##pid"; pidof $n8Package 2>/dev/null',
      'echo "##n8"; dumpsys package $n8Package',
      'echo "##root"; echo "A:\$(id -u)"; echo "B:\$(su 0 id -u 2>/dev/null)"; echo "C:\$(su -c "id -u" 2>/dev/null)"',
      ledScanScript,
    ].join('; ');
    final all = await sh(script, timeout: const Duration(seconds: 40));
    String recv = '';
    try {
      recv = await sh('dumpsys package r', timeout: const Duration(seconds: 40));
    } catch (_) {}
    return buildReport(splitSections(all), recv);
  }

  /// Einen Schritt ausführen – liefert (Befehl, Ausgabe) je Befehl.
  Future<List<(String, String)>> run(SetupStep s) async => [
        for (final c in s.commands) (c, (await sh(c, timeout: Duration(seconds: s.id == 'silent' ? 120 : 20))).trim()),
      ];

  Future<String> uninstallZello(String pkg) => sh('pm uninstall --user 0 $pkg || pm disable-user --user 0 $pkg');

  // ---------------------------------------------------------------- Fernwartung
  /// Bildschirmfoto als PNG (exec-out, binär).
  Future<Uint8List> screencap() async {
    final r = await Process.run(adb.path, ['-s', serial, 'exec-out', 'screencap', '-p'], stdoutEncoding: null)
        .timeout(const Duration(seconds: 8));
    final b = r.stdout is List<int> ? Uint8List.fromList(r.stdout as List<int>) : Uint8List(0);
    if (b.length < 8 || b[0] != 0x89 || b[1] != 0x50) throw CpsException('Kein Bild vom Gerät (${'${r.stderr}'.trim()})');
    return b;
  }

  Future<void> key(int code, {bool long = false}) => sh('input keyevent ${long ? '--longpress ' : ''}$code');
  Future<void> tap(int x, int y) => sh('input tap $x $y');
  Future<void> swipe(int x1, int y1, int x2, int y2, {int ms = 250}) => sh('input swipe $x1 $y1 $x2 $y2 $ms');
  Future<void> text(String t) => sh('input text ${shq(t.replaceAll(' ', '%s'))}');

  /// PTT am Gerät über die Zello-kompatible Nachricht – gezielt an den N8 Client.
  Future<void> ptt(bool down) => sh('am broadcast -a com.zello.ptt.${down ? 'down' : 'up'} -p $n8Package');

  /// ADB über WLAN: Gerät auf Port 5555 umstellen und IP-Adresse liefern (danach „adb connect ip:5555“).
  Future<String> enableTcp() async {
    final ipOut = await sh('ip -f inet addr show wlan0');
    final ip = RegExp(r'inet (\d+\.\d+\.\d+\.\d+)').firstMatch(ipOut)?.group(1) ?? '';
    await adb.run(['-s', serial, 'tcpip', '5555']);
    return ip;
  }
}

/// `adb connect host[:port]`.
Future<String> adbConnect(String adbPath, String host) async {
  final h = host.contains(':') ? host : '$host:5555';
  final r = await Adb(adbPath).run(['connect', h]);
  return '${r.stdout}${r.stderr}'.trim();
}

/// Bekannte Tasten für die Fernwartung (Android-Keycodes).
const remoteKeys = <(String, int)>[
  ('Home', 3), ('Zurück', 4), ('Menü', 82), ('Apps', 187),
  ('▲', 19), ('▼', 20), ('◀', 21), ('▶', 22), ('OK', 23),
  ('Softkey L', 1), ('Softkey R', 2), ('Anruf', 5), ('Auflegen', 6),
  ('Laut +', 24), ('Laut −', 25), ('Ein/Aus', 26), ('Wecken', 224),
];
