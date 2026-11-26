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

Future<Map<String, RoomInfo>> fetchRoomInfo(String host) async {
  for (final scheme in ['https', 'http']) {
    try {
      final r = await http.get(Uri.parse('$scheme://$host/api/live')).timeout(const Duration(seconds: 6));
      if (r.statusCode != 200) continue;
      final d = jsonDecode(utf8.decode(r.bodyBytes));
      final rooms = d is Map ? d['rooms'] : null;
      if (rooms is! List) continue;
      final out = <String, RoomInfo>{};
      for (final x in rooms) {
        if (x is! Map || x['name'] == null || x['hidden'] == true) continue;
        final cl = (x['clients'] as List?) ?? const [];
        out[x['name'].toString()] = RoomInfo(
          x['name'].toString(),
          cl.length,
          [for (final c in cl) if (c is Map) (c['callsign'] ?? c['on'] ?? '').toString()],
        );
      }
      return out;
    } catch (_) {}
  }
  return {};
}
