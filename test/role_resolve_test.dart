// 1.35.0: Abzeichen passen zum Raum – Admin-Liste des FRN-Servers ist die Wahrheit, Owner/Raum-Owner aus Anmeldung/Portal.
import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/app_controller.dart';
import 'package:n8_client/frn/models.dart';
import 'package:n8_client/frn/n8hello.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final t0 = DateTime(2026, 12, 4, 17), t1 = t0.add(const Duration(seconds: 5));

  test('Owner und Raum-Owner schlagen Admin', () {
    expect(resolveRole(own: true, ownAccess: 'OWNER', inAdminList: true), 'owner');
    expect(resolveRole(own: false, ownAccess: 'OWNER', portal: const StationExtra(role: 'netowner'), inAdminList: true), 'netowner');
    expect(resolveRole(own: true, ownAccess: 'NETOWNER', portal: const StationExtra(role: 'owner')), 'owner');
  });

  test('eigene AL ist nach DA veraltet – Liste bzw. Portal gilt', () {
    expect(resolveRole(own: true, ownAccess: 'ADMIN', inAdminList: false, adminListAt: t0), '');
    expect(resolveRole(own: true, ownAccess: 'ADMIN', portal: const StationExtra(), portalAt: t0), '');
    expect(resolveRole(own: true, ownAccess: 'ADMIN'), 'admin'); // keine andere Quelle
    expect(resolveRole(own: true, ownAccess: 'OK', portal: const StationExtra(role: 'admin'), portalAt: t0), 'admin');
  });

  test('die jüngere Quelle gewinnt', () {
    const p = StationExtra(role: 'admin');
    expect(resolveRole(own: false, ownAccess: 'ADMIN', portal: p, portalAt: t1, inAdminList: false, adminListAt: t0), 'admin');
    expect(resolveRole(own: false, ownAccess: 'ADMIN', portal: p, portalAt: t0, inAdminList: false, adminListAt: t1), '');
  });

  test('vermutete Portal-Rolle zählt nicht als Bestätigung', () {
    const p = StationExtra(role: 'admin', pending: true);
    expect(resolveRole(own: false, ownAccess: 'ADMIN', portal: p, portalAt: t0), 'admin');
    expect(resolveRole(own: false, ownAccess: 'ADMIN', portal: p, portalAt: t0, confirmedOnly: true), '');
  });

  test('Admin-Liste des Servers: Treffer über Kennung oder Rufzeichen, Listen gehören zur Anmeldung', () {
    final app = AppController();
    app.frn.access = 'ADMIN';
    final st = FrnStation.parse(2, '<ON>DL3CCC, Carla</ON><ID>~C002~</ID>');
    final other = FrnStation.parse(3, '<ON>DL4DDD, Dora</ON><ID>~d004~</ID>');
    expect(app.roleOf(st), ''); // noch keine Liste
    app.frn.lists['admins'] = [FrnListEntry(parseTags('<ON>DL3CCC, Carla</ON><ID>c002</ID>'), '')];
    app.frn.listsAt['admins'] = t0;
    expect(app.roleOf(st), 'admin');
    expect(app.roleOf(other), '');
    app.frn.lists['admins'] = [FrnListEntry(parseTags('<ON>DL4DDD, Dora</ON><ID>neu</ID>'), '')];
    expect(app.roleOf(other), 'admin'); // nach neuer Anmeldung: andere Kennung, gleiches Rufzeichen
    expect(app.roleOf(st), '');
    expect(normId(' ~BF8D~ '), 'bf8d');
  });
}
