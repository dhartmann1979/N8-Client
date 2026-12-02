// N8-Client am Server erkennbar machen – ohne das FRN-Protokoll zu verändern.
//
// Die FRN-Anmeldung (CT:<VX>2014003</VX>…) bleibt genau so, wie jeder FRN-Server sie erwartet. Nach der Anmeldung
// meldet sich der Client zusätzlich beim Portal desselben Servers (adn-frn-server / N8-Portal ab 2.46):
//
//   POST https://<server>/api/n8/hello   Header X-N8: 1   (seit 1.25.0 nur HTTPS mit Zertifikatsprüfung)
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

/// Adressen, unter denen das Portal gesucht wird – in dieser Reihenfolge.
/// Eingetragene Portal-Adresse, dann die Adressen des FRN-Servers. Seit 1.25.0 nur noch HTTPS (mit Zertifikatsprüfung):
/// Rufzeichen und ID gehen nie mehr unverschlüsselt übers Netz. Eine eingetragene http://-Adresse wird auf https://
/// umgestellt (Port 80 und 8080 fallen dabei weg, die gehören zu HTTP).
List<String> n8PortalBases(String portal, Iterable<String> hosts) {
  final out = <String>[];
  void add(String u) {
    u = u.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    if (u.endsWith('/api/n8/hello')) u = u.substring(0, u.length - '/api/n8/hello'.length);
    u = httpsOnly(u);
    if (u.isNotEmpty && !out.contains(u)) out.add(u);
  }

  if (portal.trim().isNotEmpty) add(portal.contains('://') ? portal : 'https://${portal.trim()}');
  for (final h in hosts) {
    if (h.trim().isNotEmpty) add('https://${h.trim()}');
  }
  return out;
}

/// http://… → https://… (ohne Port 80/8080); andere Schemata bleiben leer, https bleibt, wie es ist.
String httpsOnly(String u) {
  final x = Uri.tryParse(u.trim());
  if (x == null || x.host.isEmpty) return '';
  if (x.scheme == 'https') return u.trim();
  if (x.scheme != 'http') return '';
  final keepPort = x.hasPort && x.port != 80 && x.port != 8080;
  return Uri(scheme: 'https', host: x.host, port: keepPort ? x.port : null, path: x.path).toString();
}

/// Ergebnis einer Meldung: Antwort, Portal-Adresse, die geantwortet hat, und – wenn keins erreichbar war – warum.
class N8HelloAttempt {
  final N8HelloResult result;
  final String? base;
  final String error;
  const N8HelloAttempt(this.result, this.base, this.error);
}

const _redirects = {301, 302, 303, 307, 308};

/// POST, der Umleitungen folgt (bis zu 4, nur auf HTTPS) – http folgt bei POST keiner Umleitung von selbst. So klappt die
/// Meldung auch, wenn eine Domain auf eine andere zeigt. Rückgabe: Antwort und die Adresse, die antwortete.
Future<(http.Response, Uri)> _post(http.Client c, Uri u, Map<String, String> headers, String body) async {
  for (var i = 0; i < 5; i++) {
    final rq = http.Request('POST', u)
      ..followRedirects = false
      ..headers.addAll(headers)
      ..body = body;
    final r = await http.Response.fromStream(await c.send(rq).timeout(const Duration(seconds: 6)));
    final loc = r.headers['location'];
    if (_redirects.contains(r.statusCode) && loc != null && loc.isNotEmpty && i < 4) {
      u = u.resolve(loc);
      // nie von HTTPS auf HTTP zurück – sonst ginge die Meldung doch im Klartext übers Netz
      if (u.scheme != 'https') throw StateError('Umleitung auf unverschlüsseltes HTTP abgelehnt');
      continue;
    }
    return (r, u);
  }
  throw StateError('zu viele Umleitungen');
}

String _short(Object e) {
  final t = e.toString().split('\n').first;
  return t.length > 90 ? '${t.substring(0, 90)}…' : t;
}

/// Beim Portal melden. [bases] aus [n8PortalBases]; [last] = Adresse, die beim letzten Mal antwortete (zuerst versucht).
Future<N8HelloAttempt> sendN8Hello(List<String> bases, Map<String, String> payload, {String? last, http.Client? client}) async {
  final order = [?last, ...bases.where((b) => b != last)];
  final c = client ?? http.Client();
  final errors = <String>[];
  try {
    for (final b in order) {
      try {
        if (!b.startsWith('https://')) throw StateError('nur HTTPS');
        final (r, at) = await _post(c, Uri.parse('$b/api/n8/hello'), {
          'Content-Type': 'application/json',
          'X-N8': '1',
          'User-Agent': 'N8-Client/${payload['version'] ?? ''}',
        }, jsonEncode(payload));
        // 404/403/429 kommen vom Portal selbst – die Adresse stimmt also
        final res = parseHello(r.statusCode, utf8.decode(r.bodyBytes, allowMalformed: true));
        if (res.status != 0) return N8HelloAttempt(res, '${at.scheme}://${at.authority}', '');
        errors.add('$b: HTTP ${r.statusCode}');
      } catch (e) {
        errors.add('$b: ${_short(e)}');
      }
    }
  } finally {
    if (client == null) c.close();
  }
  return N8HelloAttempt(const N8HelloResult(0), null, errors.join(' · '));
}
