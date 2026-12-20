// N8 CPS (1.85.0): Embo Zero (LilyGo T-Embed CC1101) am USB-Kabel.
//
// Der T-Embed ist kein Android-Gerät: ADB gibt es dort nicht. Er meldet sich am USB in zwei Rollen
// (wie im Embo Zero Studio, studio/lib/device/ports.dart):
//  * Konsole: ESP32-S3 USB-Serial/JTAG (303a:1001). Die Firmware lauscht dort auf „qflipper“.
//  * Bridge: danach schaltet die Firmware auf ein CDC mit Flipper-IDs (0483:5740) um. Dort startet
//    „start_rpc_session“ das Protobuf-RPC (Dateien lesen und schreiben).
//
// Über das RPC liest und schreibt der Client den Codeplug der FRN-App direkt auf der SD-Karte
// (/ext/apps_data/frn/codeplug.n8cp). Die FRN-App muss dafür nicht laufen; läuft sie, übernimmt sie eine
// geänderte Datei nach ein paar Sekunden selbst (ab Embo Zero 2.8.3). Am Kabel gilt wie bei ADB: keine PIN,
// das FRN-Kennwort geht mit.
//
// [EmboUsbLink] bildet die /cps-Anfragen des HTTP-Dienstes nach, damit die CPS-Seite nichts Neues lernen muss.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_libserialport/flutter_libserialport.dart';

import '../cps_client.dart';
import 'channel.dart';
import 'proto/flipper.pb.dart';
import 'proto/storage.pb.dart' as st;
import 'proto/system.pb.dart' as sys;
import 'rpc.dart';

const espressifVid = 0x303A, usjPid = 0x1001;
const bridgeVid = 0x0483, bridgePid = 0x5740;

const emboCodeplug = '/ext/apps_data/frn/codeplug.n8cp';
const emboBackup = '/ext/apps_data/frn/codeplug-vorher.n8cp';
const emboWifiDir = '/ext/wifi';

/// USB geht nur am Rechner (Windows, macOS, Linux).
bool get emboUsbSupported => Platform.isWindows || Platform.isMacOS || Platform.isLinux;

enum EmboPortRole { bridge, console }

/// Ein am USB gefundener T-Embed.
class EmboPort {
  final String path;
  final EmboPortRole role;
  final String description;
  const EmboPort(this.path, this.role, [this.description = '']);

  String get stateText => role == EmboPortRole.bridge ? 'bereit' : 'gefunden';
}

/// Rolle nach USB-Kennung (öffentlich für Tests).
EmboPortRole? emboRoleOf(int? vid, int? pid) => vid == bridgeVid && pid == bridgePid
    ? EmboPortRole.bridge
    : vid == espressifVid && pid == usjPid
    ? EmboPortRole.console
    : null;

/// Alle seriellen Ports nach dem T-Embed absuchen. Ohne libserialport (z. B. fehlende Bibliothek) leer.
List<EmboPort> findEmboPorts() {
  if (!emboUsbSupported) return const [];
  final out = <EmboPort>[];
  List<String> names;
  try {
    names = SerialPort.availablePorts;
  } catch (_) {
    return out;
  }
  for (final name in names) {
    if (Platform.isMacOS && name.startsWith('/dev/tty.')) continue; // macOS listet jeden Port doppelt (tty./cu.)
    SerialPort? p;
    try {
      p = SerialPort(name);
      final r = emboRoleOf(p.vendorId, p.productId);
      if (r != null) out.add(EmboPort(name, r, p.description ?? ''));
    } catch (_) {
    } finally {
      p?.dispose();
    }
  }
  return out;
}

/// „qflipper“ an die Konsole schicken: die Firmware schaltet auf die RPC-Bridge um. RTS bleibt aus (RTS = Reset).
Future<void> _wake(String path) async {
  final ch = await ByteChannel.open(path, dtr: true, rts: false);
  try {
    ch.write(ascii.encode('\r\nqflipper\r\n')); // ab Embo Zero 2.8.4 geht auch „qtembed“; „qflipper“ verstehen alle
    await Future<void>.delayed(const Duration(milliseconds: 300));
  } finally {
    await ch.close();
  }
}

final _prompt = ascii.encode('>: ');
final _rpcStart = ascii.encode('start_rpc_session\r');

Future<RpcClient> _openRpc(String path, {Duration timeout = const Duration(seconds: 5)}) async {
  final ch = await ByteChannel.open(path, baud: 230400, dtr: true, rts: false);
  final buf = ChannelBuffer(ch);
  try {
    try {
      await buf.readUntil(_prompt, const Duration(milliseconds: 1500));
    } on TimeoutException {
      ch.write([13]); // Prompt verpasst: neu anfordern
      try {
        await buf.readUntil(_prompt, const Duration(milliseconds: 2500));
      } on TimeoutException {
        // Kein Prompt: Die Bridge steckt evtl. noch in der RPC-Sitzung eines früheren Programms (z. B. Studio; Firmware
        // bis 2.8.3 verpasst dann das DTR-Ende). Direkt mit Protobuf versuchen (wie Studio 2.8.4).
        final rpc = RpcClient(ch, initial: buf.take());
        await buf.dispose();
        for (var i = 0; i < 2; i++) {
          try {
            await rpc.call1(
              (m) => m.systemPingRequest = sys.PingRequest(data: [1, 2, 3, 4]),
              timeout: const Duration(milliseconds: 1500),
              what: 'Ping',
            );
            return rpc;
          } catch (_) {}
        }
        await rpc.close(sendStop: false);
        throw TimeoutException('T-Embed antwortet nicht (weder Prompt noch RPC)');
      }
    }
    buf.clear();
    ch.write(_rpcStart);
    await buf.readUntil([..._rpcStart, 10], timeout);
    final rest = buf.take();
    final rpc = RpcClient(ch, initial: rest);
    await buf.dispose();
    return rpc;
  } catch (_) {
    await buf.dispose();
    await ch.close();
    rethrow;
  }
}

/// Sucht den T-Embed, weckt ihn bei Bedarf in den RPC-Modus und verbindet.
Future<RpcClient> connectEmbo({Duration wait = const Duration(seconds: 12), void Function(String)? status}) async {
  var end = DateTime.now().add(wait);
  final woke = <String>{};
  var bridgeReset = false;
  while (true) {
    final ports = findEmboPorts();
    final bridge = ports.where((p) => p.role == EmboPortRole.bridge).firstOrNull;
    if (bridge != null) {
      status?.call('Verbinde mit ${bridge.path} …');
      Object? last;
      for (var i = 0; i < 4; i++) {
        try {
          return await _openRpc(bridge.path);
        } catch (e) {
          last = e;
          await Future<void>.delayed(const Duration(milliseconds: 800)); // CDC braucht nach dem Umschalten etwas
        }
      }
      if (!bridgeReset) {
        // Bridge antwortet gar nicht: DTR fallen lassen. Ohne Host verlässt die Firmware den qT-Embed-Modus nach 3 s,
        // die Konsole erscheint wieder und wird neu geweckt.
        bridgeReset = true;
        status?.call('T-Embed antwortet nicht, setze die USB-Verbindung zurück …');
        await _dropDtr(bridge.path);
        final until = DateTime.now().add(const Duration(seconds: 10));
        while (findEmboPorts().any((p) => p.role == EmboPortRole.bridge) && DateTime.now().isBefore(until)) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
        woke.clear();
        end = DateTime.now().add(wait);
        continue;
      }
      throw CpsException(
        'T-Embed gefunden, aber keine RPC-Sitzung: $last. Am T-Embed im Schnellmenü „qT-Embed“ '
        'aus- und wieder einschalten oder das Kabel kurz ziehen.',
      );
    }
    final console = ports.where((p) => p.role == EmboPortRole.console).firstOrNull;
    if (console != null && !woke.contains(console.path)) {
      status?.call('T-Embed auf ${console.path} gefunden, schalte in den Programmier-Modus …');
      try {
        await _wake(console.path);
        woke.add(console.path);
      } catch (e) {
        throw CpsException('${console.path} ist belegt (Embo Zero Studio oder serieller Monitor offen?): $e');
      }
    }
    if (DateTime.now().isAfter(end)) {
      throw CpsException(
        console != null
            ? 'T-Embed gefunden, er wechselt aber nicht in den Programmier-Modus. Firmware zu alt (vor Embo Zero 2.5)?'
            : 'Kein T-Embed am USB gefunden. Kabel mit Datenleitungen verwenden.',
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
}

/// Bridge kurz öffnen und DTR fallen lassen (= Host weg).
Future<void> _dropDtr(String path) async {
  try {
    final ch = await ByteChannel.open(path, baud: 230400, dtr: true, rts: false);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    ch.setSignals(dtr: false);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await ch.close();
  } catch (_) {}
}

/// Codeplug beim Schreiben zusammenführen (öffentlich für Tests): Was der Client schickt, gewinnt; Schlüssel, die
/// nur das Gerät kennt (z. B. emboChannel, emboPmr…, Gateway), bleiben aus der Datei erhalten. „device“ beschreibt
/// nur das Gerät und wird nie gespeichert.
Map<String, dynamic> mergeEmboCodeplug(Map<String, dynamic> onDevice, Map<String, dynamic> fromClient) {
  final out = Map<String, dynamic>.from(onDevice)..remove('device');
  fromClient.forEach((k, v) {
    if (k == 'device') return;
    if (k == 'settings' && v is Map && out['settings'] is Map) {
      out['settings'] = {...(out['settings'] as Map).cast<String, dynamic>(), ...v.cast<String, dynamic>()};
    } else {
      out[k] = v;
    }
  });
  out['n8codeplug'] ??= 1;
  return out;
}

/// Dateiname eines gespeicherten WLANs wie in der Firmware (wlan_passwords.c): verbotene Zeichen → _, max. 33.
String emboWifiFile(String ssid) {
  final safe = ssid.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_');
  return '${safe.length > 33 ? safe.substring(0, 33) : safe}.txt';
}

/// Codeplug, wenn auf der SD noch keiner liegt (Werte wie in der FRN-App).
Map<String, dynamic> emboEmptyCodeplug() => {
  'n8codeplug': 1,
  'homeApp': false,
  'settings': <String, dynamic>{
    'account': <String, dynamic>{
      'callsign': '',
      'opName': '',
      'email': '',
      'city': '',
      'country': 'Germany',
      'band': 'PC Only',
      'description': 'Embo Zero FRN',
    },
    'servers': <dynamic>[],
    'serverIndex': 0,
    'channels': <dynamic>[],
    'homeChannel': 0,
  },
  'password': '',
};

/// CPS-Verbindung zum T-Embed über USB (Flipper-RPC statt HTTP).
class EmboUsbLink extends CpsLink {
  RpcClient? _rpc;
  final String port;

  EmboUsbLink(this.port, {super.label = 'Embo Zero (T-Embed)'}) : super('usb-rpc://$port', usb: true);

  /// Für Tests: mit fertiger RPC-Sitzung (z. B. über einen nachgebildeten Kanal).
  EmboUsbLink.withRpc(RpcClient rpc, {this.port = 'test'}) : _rpc = rpc, super('usb-rpc://test', usb: true, label: 'Embo Zero (T-Embed)');

  /// Verbinden (weckt den T-Embed bei Bedarf in den RPC-Modus).
  Future<void> connect({void Function(String)? status}) async {
    final rpc = _rpc = await connectEmbo(status: status);
    rpc.onClosed = (_) => _rpc = null;
  }

  RpcClient get _r {
    final r = _rpc;
    if (r == null || !r.isOpen) throw CpsException('T-Embed nicht mehr verbunden');
    return r;
  }

  Future<T> _guard<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on RpcError catch (e) {
      throw CpsException('$e');
    } on RpcTimeout catch (e) {
      throw CpsException('$e');
    } on RpcClosed catch (e) {
      throw CpsException('T-Embed getrennt: $e');
    }
  }

  Future<Map<String, String>> _deviceInfo() async {
    final out = <String, String>{};
    await for (final m in _r.stream([(m) => m.systemDeviceInfoRequest = sys.DeviceInfoRequest()], what: 'Geräteinfo')) {
      final r = m.systemDeviceInfoResponse;
      if (r.key.isNotEmpty) out[r.key] = r.value;
    }
    return out;
  }

  Future<bool> _exists(String path) async {
    try {
      await _r.call1((m) => m.storageStatRequest = st.StatRequest(path: path), what: 'Stat $path');
      return true;
    } on RpcError catch (e) {
      if (e.status == CommandStatus.ERROR_STORAGE_NOT_EXIST || e.status == CommandStatus.ERROR_STORAGE_INVALID_NAME) return false;
      rethrow;
    }
  }

  Future<Uint8List?> _read(String path) async {
    if (!await _exists(path)) return null;
    final out = BytesBuilder(copy: false);
    await for (final m in _r.stream(
      [(m) => m.storageReadRequest = st.ReadRequest(path: path)],
      timeout: const Duration(seconds: 30),
      what: 'Lesen $path',
    )) {
      out.add(m.storageReadResponse.file.data);
    }
    return out.takeBytes();
  }

  Future<void> _mkdirs(String path) async {
    final parts = path.split('/').where((s) => s.isNotEmpty).toList();
    var cur = '';
    for (var i = 0; i < parts.length; i++) {
      cur += '/${parts[i]}';
      if (i == 0) continue; // /ext
      try {
        await _r.call((m) => m.storageMkdirRequest = st.MkdirRequest(path: cur), what: 'Ordner $cur');
      } on RpcError catch (e) {
        if (e.status != CommandStatus.ERROR_STORAGE_EXIST) rethrow;
      }
    }
  }

  Future<void> _write(String path, List<int> data) async {
    const chunk = 4096;
    Iterable<void Function(Main)> parts() sync* {
      if (data.isEmpty) {
        yield (m) => m.storageWriteRequest = st.WriteRequest(path: path);
        return;
      }
      for (var off = 0; off < data.length; off += chunk) {
        final part = data.sublist(off, off + chunk > data.length ? data.length : off + chunk);
        yield (m) => m.storageWriteRequest = st.WriteRequest(
          path: path,
          file: st.File(data: part),
        );
      }
    }

    await _r.stream(parts(), timeout: const Duration(seconds: 60), what: 'Schreiben $path').drain<void>();
  }

  Future<Map<String, dynamic>?> _readJson(String path) async {
    final b = await _read(path);
    if (b == null) return null;
    final j = jsonDecode(utf8.decode(b, allowMalformed: true));
    if (j is! Map || j['n8codeplug'] == null) throw CpsException('$path ist kein N8-Codeplug');
    return j.cast<String, dynamic>();
  }

  Future<List<String>> _savedWifi() async {
    if (!await _exists(emboWifiDir)) return const [];
    final out = <String>[];
    await for (final m in _r.stream([(m) => m.storageListRequest = st.ListRequest(path: emboWifiDir)], what: 'WLAN-Liste')) {
      for (final f in m.storageListResponse.file) {
        if (f.type == st.File_FileType.DIR || f.name.startsWith('.') || !f.name.toLowerCase().endsWith('.txt')) continue;
        out.add(f.name.substring(0, f.name.length - 4));
      }
    }
    return out;
  }

  Map<String, dynamic> _info(Map<String, String> d) => {
    'app': 'Embo Zero FRN',
    'n8cps': 1,
    'version': d['firmware_version'] ?? d['firmware.version'] ?? '',
    'vendor': 'LilyGo',
    'model': 'T-Embed CC1101',
    'label': 'Embo Zero (T-Embed)',
    'android': '',
    'firmware': 'Embo Zero',
    'poc': true,
    'mini': true,
    'alias': d['hardware_name'] ?? d['hardware.name'] ?? '',
    'usb': true,
    'passwordOverWlan': false,
    'display': {'width': 320, 'height': 170, 'label': '320 x 170', 'class': 'mini'},
  };

  @override
  Future<Map<String, dynamic>> send(String method, String path, {Object? body, Duration timeout = const Duration(seconds: 20)}) =>
      _guard(() => _send(method, path, body));

  Future<Map<String, dynamic>> _send(String method, String path, Object? body) async {
    final uri = Uri.parse(path);
    switch ((method, uri.path)) {
      case ('GET', '/cps/info'):
        return _info(await _deviceInfo());
      case ('POST', '/cps/session'):
        return {'token': 'usb'}; // am Kabel wie bei ADB: keine PIN
      case ('GET', '/cps/codeplug'):
        final cp = await _readJson(emboCodeplug) ?? emboEmptyCodeplug();
        return {...cp, 'device': info.isEmpty ? _info(await _deviceInfo()) : info};
      case ('PUT', '/cps/codeplug'):
        if (body is! Map) throw CpsException('Kein Codeplug');
        final old = await _read(emboCodeplug);
        await _mkdirs('/ext/apps_data/frn');
        if (old != null) await _write(emboBackup, old);
        final before = old == null ? emboEmptyCodeplug() : (await _readJson(emboCodeplug))!;
        final merged = mergeEmboCodeplug(before, body.cast<String, dynamic>());
        await _write(emboCodeplug, utf8.encode(const JsonEncoder.withIndent('  ').convert(merged)));
        return {'ok': true, 'password': '${before['password'] ?? ''}' != '${merged['password'] ?? ''}'};
      case ('POST', '/cps/undo'):
        final b = await _read(emboBackup);
        if (b == null) throw CpsException('Kein gesicherter Stand');
        await _write(emboCodeplug, b);
        return {'ok': true};
      case ('GET', '/cps/wifi'):
        return {
          'state': {'supported': true, 'enabled': false, 'saved': await _savedWifi()},
          if (uri.queryParameters['scan'] == '1') 'nets': <dynamic>[],
        };
      case ('POST', '/cps/wifi'):
        final j = (body as Map).cast<String, dynamic>();
        final ssid = '${j['ssid'] ?? ''}'.trim();
        if (ssid.isEmpty) throw CpsException('Kein Netzname');
        await _mkdirs(emboWifiDir);
        await _write('$emboWifiDir/${emboWifiFile(ssid)}', utf8.encode('${j['password'] ?? ''}'));
        await _write('$emboWifiDir/.connect', utf8.encode(ssid)); // beim nächsten WLAN-Start dieses Netz
        final st = {'supported': true, 'enabled': false, 'saved': await _savedWifi()};
        return {'ok': true, 'connected': false, 'way': 'config', 'state': st};
      case ('DELETE', '/cps/wifi'):
        final ssid = uri.queryParameters['ssid'] ?? '';
        try {
          await _r.call((m) => m.storageDeleteRequest = st.DeleteRequest(path: '$emboWifiDir/${emboWifiFile(ssid)}'), what: 'WLAN löschen');
        } on RpcError catch (e) {
          if (e.status != CommandStatus.ERROR_STORAGE_NOT_EXIST) rethrow;
        }
        return {
          'state': {'supported': true, 'enabled': false, 'saved': await _savedWifi()},
        };
      case ('POST', '/cps/end'):
        return {'ok': true};
    }
    throw CpsException('Am T-Embed nicht verfügbar');
  }

  @override
  Future<void> close() async {
    final r = _rpc;
    _rpc = null;
    if (r != null) {
      try {
        await r.close();
      } catch (_) {}
    }
    token = null;
    onClose?.call();
  }
}
