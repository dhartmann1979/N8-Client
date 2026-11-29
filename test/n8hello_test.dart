import 'package:flutter_test/flutter_test.dart';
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
}
