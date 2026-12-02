import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:n8_client/frn/dashboard.dart';
import 'package:n8_client/frn/n8hello.dart';

void main() {
  test('Portal-Antwort: Rollen und N8-Kennung je Station', () {
    final r = parseHello(
      200,
      '{"ok": true, "room": "Test", "role": "owner", "stations": ['
      '{"id": "~bf8d~", "callsign": "DL1AAA", "role": "owner", "app": {"name": "N8-Client", "version": "1.22.0", "os": "android", "mode": "client"}},'
      '{"id": "~c001~", "callsign": "dl2bbb", "role": "admin", "app": null}]}',
    );
    expect(r.ok, isTrue);
    expect(r.role, 'owner');
    expect(r.byId['~bf8d~']!.isN8, isTrue);
    expect(r.byId['~bf8d~']!.n8Version, '1.22.0');
    expect(r.byId['~bf8d~']!.n8Os, 'android');
    expect(r.byCallsign['DL2BBB']!.role, 'admin');
    expect(r.byCallsign['DL2BBB']!.isN8, isFalse);
  });

  test('Portal ohne /api/n8/hello oder Station noch nicht bekannt', () {
    expect(parseHello(404, '{"detail":"Not Found"}').status, 0); // älteres Portal
    expect(parseHello(404, '{"error":"This station is not online in this room (yet)."}').status, 404);
    expect(parseHello(200, 'kein json').status, 0);
    expect(parseHello(403, '{"error":"x"}').ok, isFalse);
  });

  test('Rollen aus dem FRN-Feld AL', () {
    expect(roleOfAccess('OWNER'), 'owner');
    expect(roleOfAccess('NETOWNER'), 'netowner');
    expect(roleOfAccess('ADMIN'), 'admin');
    expect(roleOfAccess('OK'), '');
    expect(roleLabel('netowner'), 'Raum-Owner');
  });

  test('Portal-Adressen: nur HTTPS – eingetragene zuerst, http:// wird hochgestuft', () {
    expect(n8PortalBases('', ['frn.example.org', 'frn.example.org', ' ']), ['https://frn.example.org']);
    expect(n8PortalBases('www.example.org/', ['frn.example.org']), ['https://www.example.org', 'https://frn.example.org']);
    expect(n8PortalBases('http://10.0.0.5:8080/api/n8/hello', []), ['https://10.0.0.5']);
    expect(n8PortalBases('http://portal.example.org:8443/', []), ['https://portal.example.org:8443']);
    expect(n8PortalBases('HTTPS://Portal.example.org/api/n8/hello/', []), ['https://Portal.example.org']);
    expect(n8PortalBases('ftp://x.example.org', ['frn.example.org']), ['https://frn.example.org']);
    for (final b in n8PortalBases('http://a.example.org', ['b.example.org', 'c.example.org:8080'])) {
      expect(b, startsWith('https://'));
    }
  });

  test('Meldung folgt Umleitungen nur über HTTPS (kein Herabstufen) und weicht auf die nächste Adresse aus', () async {
    final seen = <String>[];
    final c = MockClient((rq) async {
      seen.add('${rq.method} ${rq.url}');
      expect(rq.url.scheme, 'https'); // nie Klartext
      if (rq.url.host == 'dead.example.org') throw Exception('Verbindung abgelehnt');
      if (rq.url.host == 'downgrade.example.org') {
        return http.Response('', 308, headers: {'location': 'http://portal.example.org${rq.url.path}'});
      }
      if (rq.url.host == 'frn.example.org') {
        return http.Response('', 308, headers: {'location': 'https://portal.example.org${rq.url.path}'});
      }
      expect(rq.headers['X-N8'], '1');
      return http.Response('{"ok":true,"room":"Test","role":"","stations":[{"id":"~a1~","callsign":"DL1AAA","role":"owner","app":null}]}', 200);
    });
    final a = await sendN8Hello(['https://dead.example.org', 'https://downgrade.example.org', 'https://frn.example.org'], {'callsign': 'DL1AAA'}, client: c);
    expect(a.result.ok, isTrue);
    expect(a.base, 'https://portal.example.org');
    expect(a.result.byCallsign['DL1AAA']!.role, 'owner');
    expect(seen, ['POST https://dead.example.org/api/n8/hello', 'POST https://downgrade.example.org/api/n8/hello',
      'POST https://frn.example.org/api/n8/hello', 'POST https://portal.example.org/api/n8/hello']);
    final none = await sendN8Hello(['https://dead.example.org', 'https://downgrade.example.org'], {}, client: c);
    expect(none.result.status, 0);
    expect(none.error, contains('dead.example.org'));
    expect(none.error, contains('nur HTTPS'));
  });

  test('Portal verlangt HTTPS: 426 wird als Antwort des Portals erkannt', () {
    expect(parseHello(426, '{"error": "HTTPS required"}').status, 426);
  });

  test('Raumübersicht nur über HTTPS, keine Umleitung auf Klartext', () async {
    final seen = <String>[];
    final c = MockClient((rq) async {
      seen.add('${rq.url}');
      if (rq.url.host == 'down.example.org') return http.Response('', 301, headers: {'location': 'http://down.example.org/api/live'});
      return http.Response('{"rooms":[{"name":"Test","clients":[{"callsign":"DL1AAA"}]}]}', 200);
    });
    final ok = await fetchRoomInfo('frn.example.org', client: c);
    expect(ok['Test']!.clients, 1);
    expect(await fetchRoomInfo('down.example.org', client: c), isEmpty);
    expect(seen, ['https://frn.example.org/api/live', 'https://down.example.org/api/live']);
  });

  test('Umleitung von https auf http wird nicht befolgt', () async {
    final seen = <String>[];
    final c = MockClient((rq) async {
      seen.add('${rq.method} ${rq.url}');
      if (rq.url.scheme == 'https') {
        return http.Response('', 302, headers: {'location': 'http://evil.example.org/api/n8/hello'});
      }
      return http.Response('{"ok":true,"stations":[]}', 200);
    });
    final a = await sendN8Hello(['https://frn.example.org'], {'callsign': 'DL1AAA'}, client: c);
    expect(a.result.ok, isFalse);
    expect(seen, ['POST https://frn.example.org/api/n8/hello']);
    expect(a.error, contains('unverschlüsselt'));
  });
}
