// N8-Client am Server erkennbar machen – ohne das FRN-Protokoll zu verändern.
//
// Die FRN-Anmeldung (CT:<VX>2014003</VX>…) bleibt genau so, wie jeder FRN-Server sie erwartet. Nach der Anmeldung
// meldet sich der Client zusätzlich beim Portal desselben Servers (adn-frn-server / N8-Portal ab 2.46):
//
//   POST https://<server>/api/n8/hello   Header X-N8: 1
//   {"callsign": "DO1ADN", "id": "<ID aus der Anmeldung>", "room": "Nachtschicht",
//    "name": "N8-Client", "version": "1.22.0", "os": "android", "mode": "client"}
//
// Das Portal glaubt das nur, wenn die Station mit diesem Rufzeichen und dieser ID gerade in diesem Raum online ist
// (und die Anfrage von derselben Adresse kommt). Die Antwort nennt für jede Station im Raum die Rolle
// (owner · netowner · admin) und ob sie den N8-Client nutzt. Server ohne Portal antworten nicht – dann bleibt alles wie bisher.

import 'dart:convert';

import 'package:http/http.dart' as http;

/// Was das Portal über eine Station im Raum weiß.
class StationExtra {
  final String role; // owner · netowner · admin · ''
  final String? n8Version; // null = kein N8-Client
  final String n8Os, n8Mode;
  const StationExtra({this.role = '', this.n8Version, this.n8Os = '', this.n8Mode = ''});

  bool get isN8 => n8Version != null;

  factory StationExtra.fromJson(Map d) {
    final a = d['app'];
    return StationExtra(
      role: (d['role'] ?? '').toString(),
      n8Version: a is Map ? (a['version'] ?? '').toString() : null,
      n8Os: a is Map ? (a['os'] ?? '').toString() : '',
      n8Mode: a is Map ? (a['mode'] ?? '').toString() : '',
    );
  }
}

/// Rolle aus dem FRN-Feld AL (eigene Anmeldung) bzw. aus der Portal-Antwort.
String roleOfAccess(String al) => switch (al.toUpperCase()) {
  'OWNER' => 'owner',
  'NETOWNER' => 'netowner',
  'ADMIN' => 'admin',
  _ => '',
};

String roleLabel(String role) => switch (role) {
  'owner' => 'Owner',
  'netowner' => 'Raum-Owner',
  'admin' => 'Admin',
  _ => '',
};

const Map<String, String> n8OsLabels = {'windows': 'Windows', 'macos': 'macOS', 'linux': 'Linux', 'android': 'Android', 'ios': 'iOS'};

class N8HelloResult {
  final int status; // 200 · 404 (noch nicht in der Liste des Servers) · 0 (kein Portal erreichbar) · …
  final String role;
  final Map<String, StationExtra> byId;
  final Map<String, StationExtra> byCallsign;
  const N8HelloResult(this.status, {this.role = '', this.byId = const {}, this.byCallsign = const {}});
  bool get ok => status == 200;
}

/// Antwort des Portals auswerten (auch für Tests).
N8HelloResult parseHello(int status, String body) {
  // ein älteres Portal (oder ein anderer Webserver) kennt /api/n8/hello nicht: 404 ohne {"error": …} des Portals
  if (status == 404 && !body.contains('"error"')) return const N8HelloResult(0);
  if (status != 200) return N8HelloResult(status);
  try {
    final d = jsonDecode(body);
    if (d is! Map || d['ok'] != true) return const N8HelloResult(0);
    final byId = <String, StationExtra>{}, byCall = <String, StationExtra>{};
    for (final s in (d['stations'] as List?) ?? const []) {
      if (s is! Map) continue;
      final x = StationExtra.fromJson(s);
      final id = (s['id'] ?? '').toString(), call = (s['callsign'] ?? '').toString().toUpperCase();
      if (id.isNotEmpty) byId[id] = x;
      if (call.isNotEmpty) byCall[call] = x;
    }
    return N8HelloResult(200, role: (d['role'] ?? '').toString(), byId: byId, byCallsign: byCall);
  } catch (_) {
    return const N8HelloResult(0);
  }
}

/// Beim Portal melden. [scheme] merkt sich, was beim letzten Mal ging (https bevorzugt).
Future<(N8HelloResult, String?)> sendN8Hello(String host, Map<String, String> payload, {String? scheme}) async {
  final schemes = scheme != null ? [scheme] : ['https', 'http'];
  for (final s in schemes) {
    try {
      final r = await http
          .post(
            Uri.parse('$s://$host/api/n8/hello'),
            headers: {'Content-Type': 'application/json', 'X-N8': '1', 'User-Agent': 'N8-Client/${payload['version'] ?? ''}'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 6));
      // 404/403/429 kommen vom Portal selbst – das Schema stimmt also
      if (r.statusCode == 200 || r.statusCode == 403 || r.statusCode == 404 || r.statusCode == 429) {
        return (parseHello(r.statusCode, utf8.decode(r.bodyBytes)), s);
      }
    } catch (_) {}
  }
  return (const N8HelloResult(0), null);
}
