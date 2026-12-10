// N8 CPS (1.68.0): PoC-Geräte im lokalen Netz finden – statt die IP-Adresse abzutippen.
//
// Zwei Wege, beide ohne zusätzliche Pakete und auf allen Plattformen:
//  1. UDP-Rundruf: Der Rechner/das Handy schickt „N8CPS?1“ an Port 47800 (UDP) – als Broadcast an jedes eigene
//     Netz und an 255.255.255.255. Jedes Gerät, an dem „Programmieren über WLAN“ an ist, antwortet direkt mit einer
//     kurzen Beschreibung (Modell, Name, Version, Port). Antworten kommen in Millisekunden.
//  2. Netz absuchen: Manche WLANs (Gastnetze, „Client-Isolation“, Mesh) und iOS ohne Multicast-Berechtigung lassen
//     keinen Rundruf durch. Dann fragt der Client im eigenen /24-Netz jede Adresse per HTTP nach /cps/info (Port
//     47800, kurze Zeitgrenze, viele gleichzeitig) – dauert ein paar Sekunden.
//
// Gefunden werden nur Geräte, an denen „Programmieren über WLAN erlauben“ an ist. Verbinden geht wie bisher nur mit
// Bestätigung am Gerät und PIN; das FRN- und WLAN-Kennwort gehen nie über WLAN.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'cps_service.dart' show cpsPort;

/// Anfrage im UDP-Rundruf (ASCII). Die Zahl ist die Version des Rundrufs.
const cpsProbe = 'N8CPS?1';

/// Ein im Netz gefundenes Gerät.
class FoundDevice {
  final String ip;
  final int port;
  final String model, label, alias, vendor, version, id;
  final bool poc;

  /// 'udp' = hat auf den Rundruf geantwortet, 'scan' = beim Absuchen gefunden.
  final String via;
  const FoundDevice({
    required this.ip,
    this.port = cpsPort,
    this.model = '',
    this.label = '',
    this.alias = '',
    this.vendor = '',
    this.version = '',
    this.id = '',
    this.poc = false,
    this.via = 'udp',
  });

  /// Anzeigename: eigener Gerätename (Alias) vor Modellbezeichnung.
  String get name => alias.isNotEmpty ? alias : (label.isNotEmpty ? label : (model.isNotEmpty ? model : 'Android-Gerät'));

  /// Titelzeile: Name, bei eigenem Gerätenamen mit Modell dahinter.
  String get title => alias.isNotEmpty && (label.isNotEmpty || model.isNotEmpty) ? '$alias · ${label.isNotEmpty ? label : model}' : name;

  /// Zweite Zeile: Adresse und Version.
  String get detail => [port == cpsPort ? ip : '$ip:$port', if (version.isNotEmpty) 'v$version'].join(' · ');
  String get base => 'http://$ip:$port';

  /// Aus der Antwort des Geräts (UDP-Antwort oder /cps/info) – null, wenn es kein N8 Client ist.
  static FoundDevice? fromInfo(Map<String, dynamic> j, String ip, {String via = 'udp'}) {
    if (j['app'] != 'N8 Client' && j['n8cps'] == null) return null;
    if (j['wlan'] == false) return null; // WLAN-Programmieren am Gerät aus – Verbinden ginge ohnehin nicht
    final model = '${j['model'] ?? ''}';
    var label = '${j['label'] ?? ''}';
    final vendor = '${j['vendor'] ?? ''}';
    if (label.isEmpty && vendor.isNotEmpty && model.isNotEmpty && !model.toLowerCase().startsWith(vendor.toLowerCase())) {
      label = '$vendor $model';
    }
    return FoundDevice(
      ip: ip,
      port: (j['port'] as num?)?.toInt() ?? cpsPort,
      model: model,
      label: label,
      alias: '${j['alias'] ?? ''}'.trim(),
      vendor: vendor,
      version: '${j['version'] ?? ''}',
      id: '${j['id'] ?? ''}',
      poc: j['poc'] == true,
      via: via,
    );
  }
}

/// UDP-Antwort auswerten (öffentlich für Tests).
FoundDevice? parseCpsAnswer(List<int> data, String ip) {
  try {
    final j = jsonDecode(utf8.decode(data));
    if (j is! Map) return null;
    final m = j.cast<String, dynamic>();
    if (m['n8cps'] == null) return null;
    return FoundDevice.fromInfo(m, ip);
  } catch (_) {
    return null;
  }
}

/// Ist [a] eine private IPv4-Adresse (nur dort wird abgesucht – nie im Internet)?
bool isPrivateV4(InternetAddress a) {
  if (a.type != InternetAddressType.IPv4) return false;
  final b = a.rawAddress;
  return b[0] == 10 || (b[0] == 172 && b[1] >= 16 && b[1] <= 31) || (b[0] == 192 && b[1] == 168) || (b[0] == 100 && b[1] >= 64 && b[1] <= 127);
}

/// Broadcast-Adresse eines /24-Netzes (Dart kennt die Netzmaske nicht – /24 ist im Heimnetz die Regel).
String broadcast24(String ip) {
  final p = ip.split('.');
  return '${p[0]}.${p[1]}.${p[2]}.255';
}

/// Adressen 1…254 des /24-Netzes von [ip], ohne [ip] selbst (öffentlich für Tests).
List<String> sweep24(String ip) {
  final p = ip.split('.');
  final pre = '${p[0]}.${p[1]}.${p[2]}';
  return [for (var i = 1; i < 255; i++) if ('$pre.$i' != ip) '$pre.$i'];
}

/// Eigene private IPv4-Adressen (WLAN/LAN, ohne Loopback).
Future<List<String>> ownAddresses() async {
  try {
    final ifs = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
    return [
      for (final i in ifs)
        for (final a in i.addresses)
          if (isPrivateV4(a)) a.address,
    ];
  } catch (_) {
    return const [];
  }
}

/// Sucht Geräte im Netz. [onFound] wird für jedes neue Gerät sofort aufgerufen (Liste füllt sich nach und nach).
class CpsDiscovery {
  final void Function(FoundDevice d)? onFound;

  /// Wird nach jedem neuen Gerät gerufen (Oberfläche: [found] neu lesen).
  void Function()? onFoundList;
  final _found = <String, FoundDevice>{};
  bool _stop = false;
  RawDatagramSocket? _sock;
  CpsDiscovery({this.onFound});

  List<FoundDevice> get found => _found.values.toList();

  void _add(FoundDevice d, Set<String> own) {
    if (own.contains(d.ip)) return; // nicht sich selbst (Handy mit eigenem Programmier-Dienst)
    final key = '${d.ip}:${d.port}';
    final old = _found[key];
    if (old != null && old.via == 'udp') return;
    _found[key] = d;
    onFound?.call(d);
    onFoundList?.call();
  }

  /// Rundruf + (wenn [sweep]) Absuchen des eigenen Netzes. Fertig nach höchstens ~[udpWait] + Absuchdauer.
  /// [excludeOwn] = eigene Adressen auslassen (nur Tests schalten das ab).
  Future<List<FoundDevice>> run({bool sweep = true, Duration udpWait = const Duration(milliseconds: 1500), bool excludeOwn = true}) async {
    _stop = false;
    final mine = (await ownAddresses()).toSet();
    final own = excludeOwn ? mine : <String>{};
    await _udp(mine, own, udpWait);
    if (sweep && !_stop) await _sweep(mine, own);
    return found;
  }

  void stop() {
    _stop = true;
    _sock?.close();
    _sock = null;
  }

  Future<void> _udp(Set<String> mine, Set<String> own, Duration wait) async {
    try {
      final s = _sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      s.broadcastEnabled = true;
      s.listen((ev) {
        if (ev != RawSocketEvent.read) return;
        final dg = s.receive();
        if (dg == null) return;
        final d = parseCpsAnswer(dg.data, dg.address.address);
        if (d != null) _add(d, own);
      });
      final probe = ascii.encode(cpsProbe);
      final targets = {'255.255.255.255', for (final ip in mine) broadcast24(ip)};
      // dreimal senden – WLAN verliert gern einzelne Rundrufe, besonders bei schlafenden Geräten
      for (var i = 0; i < 3 && !_stop; i++) {
        for (final t in targets) {
          try {
            s.send(probe, InternetAddress(t), cpsPort);
          } catch (_) {} // z. B. iOS ohne Multicast-Berechtigung: dann bleibt das Absuchen
        }
        await Future<void>.delayed(Duration(milliseconds: wait.inMilliseconds ~/ 3));
      }
    } catch (_) {
    } finally {
      _sock?.close();
      _sock = null;
    }
  }

  Future<void> _sweep(Set<String> mine, Set<String> own) async {
    final hosts = <String>{for (final ip in mine) ...sweep24(ip)}.where((h) => !_found.keys.any((k) => k.startsWith('$h:'))).toList();
    final client = HttpClient()..connectionTimeout = const Duration(milliseconds: 700);
    var next = 0;
    Future<void> worker() async {
      while (!_stop && next < hosts.length) {
        final h = hosts[next++];
        try {
          final rq = await client.getUrl(Uri.parse('http://$h:$cpsPort/cps/info')).timeout(const Duration(milliseconds: 900));
          final rs = await rq.close().timeout(const Duration(milliseconds: 1500));
          if (rs.statusCode != 200) {
            await rs.drain<void>();
            continue;
          }
          final body = await utf8.decodeStream(rs).timeout(const Duration(milliseconds: 1500));
          final j = jsonDecode(body);
          if (j is Map) {
            final d = FoundDevice.fromInfo(j.cast<String, dynamic>(), h, via: 'scan');
            if (d != null) _add(d, own);
          }
        } catch (_) {}
      }
    }

    await Future.wait([for (var i = 0; i < 48; i++) worker()]);
    client.close(force: true);
  }
}
