// Raumübersicht über das Dashboard eines ADN-FRN-Servers (/api/live) – zeigt Stationszahlen je Raum,
// ohne sich in jedem Raum anmelden zu müssen. Server ohne dieses Dashboard liefern einfach nichts.

import 'dart:convert';

import 'package:http/http.dart' as http;

class RoomInfo {
  final String name;
  final int clients;
  final List<String> callsigns;
  const RoomInfo(this.name, this.clients, this.callsigns);
}

/// Seit 1.25.0 nur über HTTPS (mit Zertifikatsprüfung) – kein Rückfall auf HTTP, Umleitungen nur auf HTTPS.
Future<Map<String, RoomInfo>> fetchRoomInfo(String host, {http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    var u = Uri.parse('https://$host/api/live');
    for (var i = 0; i < 4; i++) {
      final rq = http.Request('GET', u)..followRedirects = false;
      final r = await http.Response.fromStream(await c.send(rq).timeout(const Duration(seconds: 6)));
      final loc = r.headers['location'];
      if (r.statusCode >= 300 && r.statusCode < 400 && loc != null && loc.isNotEmpty) {
        u = u.resolve(loc);
        if (u.scheme != 'https') return {};
        continue;
      }
      if (r.statusCode != 200) return {};
      return parseRoomInfo(utf8.decode(r.bodyBytes));
    }
  } catch (_) {
  } finally {
    if (client == null) c.close();
  }
  return {};
}

Map<String, RoomInfo> parseRoomInfo(String body) {
  final out = <String, RoomInfo>{};
  try {
    final d = jsonDecode(body);
    final rooms = d is Map ? d['rooms'] : null;
    if (rooms is! List) return out;
    for (final x in rooms) {
      if (x is! Map || x['name'] == null || x['hidden'] == true) continue;
      final cl = (x['clients'] as List?) ?? const [];
      out[x['name'].toString()] = RoomInfo(
        x['name'].toString(),
        cl.length,
        [for (final c in cl) if (c is Map) (c['callsign'] ?? c['on'] ?? '').toString()],
      );
    }
  } catch (_) {}
  return out;
}
