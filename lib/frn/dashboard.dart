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

/// Nur über HTTPS mit geprüftem Zertifikat (1.25.0) – keine Umleitung auf Klartext.
Future<Map<String, RoomInfo>> fetchRoomInfo(String host, {http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    var u = Uri.parse('https://${host.trim()}/api/live');
    for (var i = 0; i < 4; i++) {
      if (u.scheme != 'https') return {};
      final rq = http.Request('GET', u)..followRedirects = false;
      final r = await http.Response.fromStream(await c.send(rq).timeout(const Duration(seconds: 6)));
      final loc = r.headers['location'];
      if ({301, 302, 303, 307, 308}.contains(r.statusCode) && loc != null && loc.isNotEmpty) {
        u = u.resolve(loc);
        continue;
      }
      if (r.statusCode != 200) return {};
      final d = jsonDecode(utf8.decode(r.bodyBytes));
      final rooms = d is Map ? d['rooms'] : null;
      if (rooms is! List) return {};
      final out = <String, RoomInfo>{};
      for (final x in rooms) {
        if (x is! Map || x['name'] == null || x['hidden'] == true) continue;
        final cl = (x['clients'] as List?) ?? const [];
        out[x['name'].toString()] = RoomInfo(
          x['name'].toString(),
          cl.length,
          [for (final st in cl) if (st is Map) (st['callsign'] ?? st['on'] ?? '').toString()],
        );
      }
      return out;
    }
  } catch (_) {
  } finally {
    if (client == null) c.close();
  }
  return {};
}
