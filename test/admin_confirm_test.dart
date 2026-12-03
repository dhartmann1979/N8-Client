// 1.34.0: Admin vergeben/entziehen gibt sofort Rückmeldung (Video von Daniel, 03.12.2026: „es passiert nichts“).
import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/app_controller.dart';
import 'package:n8_client/frn/frn_client.dart';
import 'package:n8_client/frn/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final pocsys = FrnStation.parse(1, '<ON>POCSYS, Torsten</ON><ID>~c002~</ID><BC>PC Only</BC>');

  test('ohne Verbindung: Warnung statt stiller Befehl', () {
    final app = AppController();
    app.frn.access = 'ADMIN';
    final got = <(String, bool)>[];
    app.onNotice = (t, w) => got.add((t, w));
    app.requestAdmin(pocsys, add: true);
    expect(got, hasLength(1));
    expect(got.single.$2, isTrue);
    expect(got.single.$1, contains('keine Verbindung'));
    expect(app.adminPendingOf(pocsys), isNull);
  });

  test('ohne Admin-Zugang: klare Meldung', () {
    final app = AppController();
    app.frn.access = 'OK';
    final got = <String>[];
    app.onNotice = (t, w) => got.add(t);
    app.requestAdmin(pocsys, add: true);
    expect(got.single, contains('darf das nicht'));
  });

  test('Demo: Rolle wechselt sofort und wird gemeldet', () {
    final app = AppController()..demo = true;
    app.frn.access = 'ADMIN';
    final got = <String>[];
    app.onNotice = (t, w) => got.add(t);
    // Demo-Pfad prüft keine Verbindung – Online-Zustand nachstellen
    app.frn.state = FrnState.online;
    app.requestAdmin(pocsys, add: true);
    expect(app.roleOf(pocsys), 'admin');
    expect(got.last, 'POCSYS ist jetzt Admin.');
    app.requestAdmin(pocsys, add: false);
    expect(app.roleOf(pocsys), '');
    expect(got.last, 'POCSYS ist kein Admin mehr.');
  });
}
