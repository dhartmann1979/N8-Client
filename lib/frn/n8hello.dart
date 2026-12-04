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
// (und die Anfrage von derselben Adresse kommt). Seit 1.26.0 / Portal 2.72 nur verschlüsselt: der Client spricht das Portal
// ausschließlich über HTTPS mit geprüftem Zertifikat an, das Portal nimmt Meldungen über HTTP nicht mehr an (426). Die Antwort nennt für jede Station im Raum die Rolle
// (owner · netowner · admin) und ob sie den N8-Client nutzt. Server ohne Portal antworten nicht – dann bleibt alles wie bisher.

import 'dart:convert';

import 'package:http/http.dart' as http;

/// Was das Portal über eine Station im Raum weiß.
class StationExtra {
  final String role; // owner · netowner · admin · ''
  /// 1.35.0 / Portal 2.77: Rolle nach AA/DA nur vermutet – der FRN-Server hat sie noch nicht in seine Admin-Liste geschrieben.
  final bool pending;
  final String? n8Version; // null = kein N8-Client
  final String n8Os, n8Mode;
  const StationExtra({this.role = '', this.pending = false, this.n8Version, this.n8Os = '', this.n8Mode = ''});

  bool get isN8 => n8Version != null;

  factory StationExtra.fromJson(Map d) {
    final a = d['app'];
    return StationExtra(
      role: (d['role'] ?? '').toString(),
      pending: d['pending'] == true,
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
  'owner' => 'Server-Owner',
  'netowner' => 'Raum-Owner',
  'admin' => 'Admin',
  _ => '',
};

/// Rangfolge der Rollen – die höchste gewinnt.
int rolePrio(String role) => switch (role) { 'owner' => 3, 'netowner' => 2, 'admin' => 1, _ => 0 };

/// Client-Kennung ohne Tilden und Groß-/Kleinschreibung („~BF8D~“ = „bf8d“) – wie das Portal.
String normId(String s) => s.trim().replaceAll('~', '').trim().toLowerCase();

/// Rolle einer Station aus allen Quellen (1.35.0) – reine Funktion, damit sie testbar ist.
///
/// * Owner und Raum-Owner ändern sich nicht im Betrieb: eigene aus der FRN-Anmeldung (AL), andere vom Portal.
/// * Admin: die Admin-Liste des FRN-Servers ist die Wahrheit. Der Client bekommt sie selbst (nur mit Zugang
///   ADMIN/OWNER/NETOWNER, Pakettyp 6), das Portal liest sie aus AdminListNN.xml. Die jüngere der beiden Quellen gilt.
///   Die AL der eigenen Anmeldung zählt nur, wenn keine Liste bekannt ist – sie ist nach AA/DA veraltet.
/// * [confirmedOnly]: eine nur vermutete Portal-Rolle (gleich nach AA/DA) zählt nicht – für die Bestätigung im Client.
String resolveRole({
  required bool own,
  required String ownAccess,
  StationExtra? portal,
  DateTime? portalAt,
  bool? inAdminList,
  DateTime? adminListAt,
  bool confirmedOnly = false,
}) {
  final al = own ? roleOfAccess(ownAccess) : '';
  final p = portal == null || (confirmedOnly && portal.pending) ? null : portal.role;
  final high = [al, p ?? ''].where((r) => r == 'owner' || r == 'netowner').fold('', (a, b) => rolePrio(b) > rolePrio(a) ? b : a);
  if (high.isNotEmpty) return high;
  final listNewer = inAdminList != null && (p == null || portalAt == null || adminListAt == null || !adminListAt.isBefore(portalAt));
  if (listNewer) return inAdminList ? 'admin' : '';
  if (p != null) return p == 'admin' ? 'admin' : '';
  if (inAdminList != null) return inAdminList ? 'admin' : '';
  return al;
}

const Map<String, String> n8OsLabels = {'windows': 'Windows', 'macos': 'macOS', 'linux': 'Linux', 'android': 'Android', 'ios': 'iOS'};

class N8HelloResult {
  final int status; // 200 · 404 (noch nicht in der Liste des Servers) · 426 (Portal verlangt HTTPS) · 0 (kein Portal erreichbar) · …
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

/// Nur verschlüsselt (1.26.0): eine Portal-Adresse wird immer zu `https://…`. Ein eingetragenes `http://` wird hochgestuft
/// (Port 80 und 8080 – die Klartext-Ports des Portals – fallen weg, ein anderer Port bleibt). `null` = keine Adresse.
String? httpsBase(String u) {
  u = u.trim();
  if (u.isEmpty) return null;
  final m = RegExp(r'^([A-Za-z][A-Za-z0-9+.-]*)://').firstMatch(u);
  final scheme = m?.group(1)?.toLowerCase();
  if (scheme != null && scheme != 'http' && scheme != 'https') return null;
  var rest = m == null ? u : u.substring(m.end);
  while (rest.endsWith('/')) {
    rest = rest.substring(0, rest.length - 1);
  }
  if (rest.endsWith('/api/n8/hello')) rest = rest.substring(0, rest.length - '/api/n8/hello'.length);
  while (rest.endsWith('/')) {
    rest = rest.substring(0, rest.length - 1);
  }
  if (rest.isEmpty) return null;
  if (scheme == 'http') {
    final hp = RegExp(r'^(.*?)(?::(\d+))?((?:/.*)?)$').firstMatch(rest)!;
    final port = hp.group(2);
    rest = '${hp.group(1)}${port == null || port == '80' || port == '8080' ? '' : ':$port'}${hp.group(3) ?? ''}';
  }
  final b = 'https://$rest';
  final p = Uri.tryParse(b);
  return p == null || p.host.isEmpty ? null : b;
}

/// Adressen, unter denen das Portal gesucht wird – in dieser Reihenfolge: eingetragene Portal-Adresse, dann die Adressen
/// des FRN-Servers. Seit 1.26.0 nur noch HTTPS mit geprüftem Zertifikat: die Login-ID in der Meldung ist der Beweis
/// gegenüber dem Portal und darf nie im Klartext unterwegs sein (früher zuletzt auch http:// auf Port 80 und 8080).
List<String> n8PortalBases(String portal, Iterable<String> hosts) {
  final out = <String>[];
  void add(String u) {
    final b = httpsBase(u);
    if (b != null && !out.contains(b)) out.add(b);
  }

  add(portal);
  for (final h in hosts) {
    add(h);
  }
  return out;
}

/// Ergebnis einer Meldung: Antwort, Portal-Adresse, die geantwortet hat, und – wenn keins erreichbar war – warum.
class N8HelloAttempt {
  final N8HelloResult result;
  final String? base;
  final String error;
  const N8HelloAttempt(this.result, this.base, this.error);
}

const _redirects = {301, 302, 303, 307, 308};

/// Ein Ziel ohne HTTPS wird nie angesprochen – auch nicht über eine Umleitung (kein Herabstufen auf Klartext).
class InsecureTarget implements Exception {
  final Uri uri;
  const InsecureTarget(this.uri);
  @override
  String toString() => 'unverschlüsselt (${uri.scheme}://${uri.authority}) – nur HTTPS erlaubt';
}

/// POST, der Umleitungen folgt (bis zu 4) – http folgt bei POST keiner Umleitung von selbst. So klappt die Meldung auch,
/// wenn eine Domain auf eine andere zeigt. Jede Adresse muss HTTPS sein (1.26.0); das Zertifikat prüft das System wie im
/// Browser (gültig, passender Name, vertrauenswürdige Stelle) – ein ungültiges bricht die Verbindung ab.
/// Rückgabe: Antwort und die Adresse, die antwortete.
Future<(http.Response, Uri)> _post(http.Client c, Uri u, Map<String, String> headers, String body) async {
  for (var i = 0; i < 5; i++) {
    if (u.scheme != 'https') throw InsecureTarget(u);
    final rq = http.Request('POST', u)
      ..followRedirects = false
      ..headers.addAll(headers)
      ..body = body;
    final r = await http.Response.fromStream(await c.send(rq).timeout(const Duration(seconds: 6)));
    final loc = r.headers['location'];
    if (_redirects.contains(r.statusCode) && loc != null && loc.isNotEmpty && i < 4) {
      u = u.resolve(loc); // ein http-Ziel bricht oben ab (InsecureTarget) – kein Herabstufen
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
