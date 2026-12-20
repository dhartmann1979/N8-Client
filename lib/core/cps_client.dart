// N8 CPS (1.40.0): Gegenstelle im Desktop-Client – findet Geräte per USB (ADB) und spricht mit dem
// Programmier-Dienst des N8-Clients auf dem Gerät (cps_service.dart), per USB-Weiterleitung oder über WLAN.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'codeplug.dart';
import 'device_led.dart';
import 'cps_service.dart' show cpsPort;
import 'wifi.dart';

const n8Package = 'de.dien8schicht.n8_client';

/// Ein per USB gefundenes Android-Gerät.
class AdbDevice {
  final String serial, state, model;
  const AdbDevice(this.serial, this.state, this.model);
  bool get ready => state == 'device';
  String get stateText => switch (state) {
        'device' => 'bereit',
        'unauthorized' => 'am Gerät USB-Debugging erlauben',
        'offline' => 'offline',
        _ => state,
      };
}

/// `adb devices -l` auswerten (öffentlich für Tests).
List<AdbDevice> parseAdbDevices(String out) {
  final list = <AdbDevice>[];
  for (final line in const LineSplitter().convert(out)) {
    final t = line.trim();
    if (t.isEmpty || t.startsWith('List of devices') || t.startsWith('*')) continue;
    final parts = t.split(RegExp(r'\s+'));
    if (parts.length < 2) continue;
    final model = parts.firstWhere((p) => p.startsWith('model:'), orElse: () => '').replaceFirst('model:', '').replaceAll('_', ' ');
    list.add(AdbDevice(parts[0], parts[1], model));
  }
  return list;
}

class CpsException implements Exception {
  final String message;
  CpsException(this.message);
  @override
  String toString() => message;
}

/// ADB auf diesem Rechner finden (Android-SDK, PATH, übliche Orte) oder [custom] verwenden.
Future<String?> findAdb({String custom = ''}) async {
  final exe = Platform.isWindows ? 'adb.exe' : 'adb';
  final env = Platform.environment;
  final home = env['HOME'] ?? env['USERPROFILE'] ?? '';
  final cands = <String>[
    if (custom.trim().isNotEmpty) custom.trim(),
    for (final v in ['ANDROID_HOME', 'ANDROID_SDK_ROOT']) if ((env[v] ?? '').isNotEmpty) '${env[v]}/platform-tools/$exe',
    if (Platform.isWindows && (env['LOCALAPPDATA'] ?? '').isNotEmpty) '${env['LOCALAPPDATA']}\\Android\\Sdk\\platform-tools\\$exe',
    if (Platform.isMacOS) '$home/Library/Android/sdk/platform-tools/$exe',
    if (Platform.isLinux) '$home/Android/Sdk/platform-tools/$exe',
    '$home/platform-tools/$exe',
    if (!Platform.isWindows) ...['/usr/bin/adb', '/usr/local/bin/adb', '/opt/homebrew/bin/adb'],
  ];
  for (final c in cands) {
    if (await File(c).exists()) return c;
  }
  try {
    final r = await Process.run(Platform.isWindows ? 'where' : 'which', [exe]);
    final p = '${r.stdout}'.trim().split(RegExp(r'[\r\n]+')).first;
    if (r.exitCode == 0 && p.isNotEmpty) return p;
  } catch (_) {}
  return null;
}

class Adb {
  final String path;
  Adb(this.path);

  Future<ProcessResult> run(List<String> args, {Duration timeout = const Duration(seconds: 15)}) =>
      Process.run(path, args).timeout(timeout);

  Future<List<AdbDevice>> devices() async {
    final r = await run(['devices', '-l']);
    return parseAdbDevices('${r.stdout}');
  }

  Future<bool> hasClient(String serial) async {
    final r = await run(['-s', serial, 'shell', 'pm', 'list', 'packages', n8Package]);
    return '${r.stdout}'.contains('package:$n8Package');
  }

  /// N8 Client auf dem Gerät starten (bzw. nach vorn holen) und das Display einschalten. 1.45.0: direkt per
  /// `am start` (geht auch, wenn der Client Startbildschirm ist), sonst über den Starter (monkey).
  Future<void> startClient(String serial) async {
    try {
      await run(['-s', serial, 'shell', 'input', 'keyevent', 'KEYCODE_WAKEUP'], timeout: const Duration(seconds: 5));
    } catch (_) {}
    final r = await run(['-s', serial, 'shell', 'am', 'start', '-n', '$n8Package/.MainActivity']);
    final out = '${r.stdout}${r.stderr}';
    if (r.exitCode != 0 || out.contains('Error')) {
      await run(['-s', serial, 'shell', 'monkey', '-p', n8Package, '-c', 'android.intent.category.LAUNCHER', '1']);
    }
  }

  /// Freien Port am Rechner auf den Programmier-Dienst des Geräts weiterleiten (ältere ADB ohne „tcp:0“ → fester Port).
  Future<int> forward(String serial) async {
    final r = await run(['-s', serial, 'forward', 'tcp:0', 'tcp:$cpsPort']);
    final p = int.tryParse('${r.stdout}'.trim());
    if (r.exitCode == 0 && p != null && p > 0) return p;
    for (var q = cpsPort + 11; q < cpsPort + 20; q++) {
      final f = await run(['-s', serial, 'forward', 'tcp:$q', 'tcp:$cpsPort']);
      if (f.exitCode == 0) return q;
    }
    throw CpsException('USB-Weiterleitung fehlgeschlagen: ${'${r.stderr}'.trim()}');
  }

  Future<void> unforward(String serial, int port) async {
    try {
      await run(['-s', serial, 'forward', '--remove', 'tcp:$port']);
    } catch (_) {}
  }
}

/// Verbindung zu einem Gerät (USB über Weiterleitung oder WLAN direkt).
class CpsLink {
  final String base; // http://127.0.0.1:<port> bzw. http://<ip>:47800
  final bool usb;
  final String label;
  final http.Client _h = http.Client();
  String? token, challenge;
  Map<String, dynamic> info = {};
  void Function()? onClose;

  CpsLink(this.base, {required this.usb, required this.label});

  /// 1.84.0: Embo Zero (T-Embed) und andere Geräte, die das FRN-Kennwort ausdrücklich auch über WLAN annehmen
  /// (`passwordOverWlan` in /cps/info, am Gerät abschaltbar). Sonst geht das Kennwort nur über USB.
  bool get passwordOverWlan => info['passwordOverWlan'] == true;

  /// Kennwort darf mitgeschickt werden.
  bool get sendsPassword => usb || passwordOverWlan;

  /// Name der Gegenstelle für die Anzeige: „N8 Client 1.83.0“ oder z. B. „Embo Zero FRN 1.0.0“.
  String get appText => '${info['app'] ?? 'N8 Client'} ${info['version'] ?? ''}'.trim();

  Map<String, String> get _hdr => {'Content-Type': 'application/json', if (token != null) 'Authorization': 'Bearer $token'};

  Future<Map<String, dynamic>> _req(String method, String path, {Object? body, Duration timeout = const Duration(seconds: 20)}) =>
      send(method, path, body: body, timeout: timeout);

  /// Eine Anfrage an den Programmier-Dienst. 1.85.0: überschreibbar – das Embo Zero (T-Embed) am USB-Kabel spricht
  /// statt HTTP das Flipper-RPC und bildet die /cps-Anfragen selbst nach (embo/embo_usb.dart).
  Future<Map<String, dynamic>> send(String method, String path, {Object? body, Duration timeout = const Duration(seconds: 20)}) async {
    final rq = http.Request(method, Uri.parse('$base$path'))..headers.addAll(_hdr);
    if (body != null) rq.body = jsonEncode(body);
    final http.Response r;
    try {
      r = await http.Response.fromStream(await _h.send(rq).timeout(timeout)).timeout(timeout);
    } on TimeoutException {
      throw CpsException('Gerät antwortet nicht');
    } on SocketException {
      throw CpsException('Gerät nicht erreichbar – läuft der N8 Client dort?');
    } on http.ClientException {
      throw CpsException('Gerät nicht erreichbar – läuft der N8 Client dort?');
    }
    Map<String, dynamic> j;
    try {
      j = (jsonDecode(utf8.decode(r.bodyBytes)) as Map).cast<String, dynamic>();
    } catch (_) {
      throw CpsException('Unerwartete Antwort (${r.statusCode})');
    }
    if (r.statusCode >= 400) throw CpsException('${j['error'] ?? 'Fehler ${r.statusCode}'}');
    return j;
  }

  Future<Map<String, dynamic>> readInfo() async => info = await _req('GET', '/cps/info', timeout: const Duration(seconds: 5));

  /// 1.45.0: Auf den Programmier-Dienst warten (z. B. während der Client am Gerät startet) – bis [max].
  Future<Map<String, dynamic>> waitInfo({Duration max = const Duration(seconds: 25), Duration every = const Duration(seconds: 1)}) async {
    final end = DateTime.now().add(max);
    while (true) {
      try {
        return await readInfo();
      } on CpsException {
        if (DateTime.now().isAfter(end)) rethrow;
        await Future<void>.delayed(every);
      }
    }
  }

  /// Sitzung anfragen – am Gerät muss jemand „Erlauben“ wählen. true = fertig, false = PIN nötig (WLAN).
  Future<bool> open(String name) async {
    final j = await _req('POST', '/cps/session', body: {'name': name}, timeout: const Duration(seconds: 75));
    if (j['token'] != null) {
      token = '${j['token']}';
      return true;
    }
    challenge = '${j['challenge']}';
    return false;
  }

  Future<void> pin(String pin) async {
    final j = await _req('POST', '/cps/pin', body: {'challenge': challenge, 'pin': pin.trim()});
    token = '${j['token']}';
  }

  Future<Codeplug> read() async => Codeplug.decode(jsonEncode(await _req('GET', '/cps/codeplug')));

  Future<Map<String, dynamic>> write(Codeplug cp) => _req('PUT', '/cps/codeplug', body: cp.toJson(withPassword: sendsPassword), timeout: const Duration(seconds: 40));

  Future<void> undo() => _req('POST', '/cps/undo', timeout: const Duration(seconds: 40));

  Future<void> learn(bool on) => _req('POST', '/cps/learn', body: {'on': on});

  /// Gelernte Tasten ab Nummer [n] (wartet bis zu 15 s auf neue).
  Future<(int, List<(int, String)>)> keys(int n) async {
    final j = await _req('GET', '/cps/keys?n=$n', timeout: const Duration(seconds: 25));
    return (
      (j['n'] as num).toInt(),
      [for (final k in (j['keys'] as List)) ((k['code'] as num).toInt(), '${k['source']}')],
    );
  }

  /// WLAN des Geräts: Zustand und auf Wunsch die Netze in Reichweite (Suche dauert bis 10 s).
  Future<(WifiState, List<WifiNet>?)> wifi({bool scan = false}) async {
    final j = await _req('GET', '/cps/wifi${scan ? '?scan=1' : ''}', timeout: const Duration(seconds: 25));
    return (
      WifiState.fromJson(j['state'] as Map? ?? const {}),
      j['nets'] is List ? [for (final n in j['nets'] as List) WifiNet.fromJson(n as Map)] : null,
    );
  }

  /// WLAN am Gerät einrichten (nur über USB); wartet am Gerät bis 25 s auf die Verbindung.
  Future<WifiResult> wifiConnect(String ssid, String password, {String security = 'wpa', bool hidden = false}) async {
    if (!usb) throw CpsException('WLAN einrichten geht nur über USB');
    return WifiResult.fromJson(await _req('POST', '/cps/wifi',
        body: {'ssid': ssid, 'password': password, 'security': security, 'hidden': hidden}, timeout: const Duration(seconds: 45)));
  }

  Future<WifiState> wifiForget(String ssid) async {
    final j = await _req('DELETE', '/cps/wifi?ssid=${Uri.encodeQueryComponent(ssid)}');
    return WifiState.fromJson(j['state'] as Map? ?? const {});
  }

  /// LED-Prüfung am Gerät (welche LEDs, welche Wege).
  Future<Map<String, dynamic>> ledProbe() => _req('GET', '/cps/led', timeout: const Duration(seconds: 15));

  /// LED am Gerät für ein paar Sekunden zeigen.
  Future<Map<String, dynamic>> ledTest(String spec, {String mode = 'auto', String? intents}) =>
      _req('POST', '/cps/led', body: {'spec': spec, 'mode': mode, 'intents': ?intents});

  /// Eine einzelne LED des Treibers am Gerät 3 s einschalten (Farben zuordnen).
  Future<Map<String, dynamic>> ledTestNode(String name) => _req('POST', '/cps/led', body: {'node': name});

  /// Nur bei USB: Rechner-ADB und Seriennummer – für „LED-Schnittstellen suchen“.
  String? adbPath, serial;

  /// Per ADB nach LED-Schnittstellen der Firmware suchen: Empfänger von LED-Nachrichten und /sys/class/leds-Rechte.
  Future<(List<(String, String)>, List<(String, String)>)> ledScan() async {
    if (adbPath == null || serial == null) throw CpsException('Suche nur über USB (ADB) möglich');
    final adb = Adb(adbPath!);
    final dump = await adb.run(['-s', serial!, 'shell', 'dumpsys', 'package', 'r'], timeout: const Duration(seconds: 40));
    final ls = await adb.run(['-s', serial!, 'shell', 'ls -lL /sys/class/leds/*/brightness 2>/dev/null']);
    return (parseLedReceivers('${dump.stdout}'), parseLedLs('${ls.stdout}'));
  }

  Future<void> close() async {
    try {
      if (token != null) await _req('POST', '/cps/end', timeout: const Duration(seconds: 3));
    } catch (_) {}
    token = null;
    _h.close();
    onClose?.call();
  }
}
