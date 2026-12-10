import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/aprs.dart';
import 'package:n8_client/core/device_setup.dart';
import 'package:n8_client/core/settings.dart';
import 'package:n8_client/core/settings_reset.dart';
import 'package:n8_client/core/settings_schema.dart';

void main() {
  test('Rufzeichen und Passcode', () {
    expect(aprsBaseCall('do1adn'), 'DO1ADN');
    expect(aprsBaseCall('DO1ADN-9'), 'DO1ADN');
    expect(aprsBaseCall('DO1ADN, Daniel'), 'DO1ADN');
    expect(aprsBaseCall('DO1ADN/P'), 'DO1ADN');
    expect(aprsBaseCall('13DE123'), ''); // CB-/PMR-Kennung, kein Amateurfunk
    expect(aprsBaseCall('Daniel'), '');
    expect(aprsCallWithSsid('DO1ADN', 9), 'DO1ADN-9');
    expect(aprsCallWithSsid('DO1ADN', 0), 'DO1ADN');
    expect(aprsPasscode('N0CALL'), 13023);
    expect(aprsPasscode('n0call-9'), 13023);
  });

  test('Koordinaten', () {
    expect(aprsLat(52.2896), '5217.38N');
    expect(aprsLon(8.9144), '00854.86E');
    expect(aprsLat(-33.5), '3330.00S');
    expect(aprsLon(-0.01), '00000.60W');
    expect(aprsLat(52.99999), '5300.00N'); // Rundung über 60 Minuten
    expect(aprsLat(52.2896, ambiguity: 2), '5217.  N');
    expect(aprsLon(8.9144, ambiguity: 4), '008  .  E');
  });

  test('Positions- und Statuspaket', () {
    final f = AprsFix(lat: 52.2896, lon: 8.9144, altM: 46, speedKmh: 37, course: 92, time: DateTime(2026));
    final p = aprsPositionPacket(source: 'DO1ADN-9', fix: f, symbolChoice: 'auto', comment: 'N8-Client FRN Nachtschicht');
    expect(p, 'DO1ADN-9>APZN8C,TCPIP*:!5217.38N/00854.86E>092/020/A=000151N8-Client FRN Nachtschicht');
    final still = AprsFix(lat: 52.2896, lon: 8.9144, time: DateTime(2026));
    expect(aprsPositionPacket(source: 'DO1ADN-9', fix: still, symbolChoice: 'auto'), 'DO1ADN-9>APZN8C,TCPIP*:!5217.38N/00854.86E[');
    final amb = aprsPositionPacket(source: 'X', fix: f, symbolChoice: 'house', ambiguity: 1);
    expect(amb.contains('/A='), isFalse);
    expect(amb.endsWith('-'), isTrue);
    expect(aprsStatusPacket(source: 'DO1ADN-9', text: 'FRN Übungsraum · N8-Client'), 'DO1ADN-9>APZN8C,TCPIP*:>FRN Uebungsraum - N8-Client');
    expect(aprsClean('a|b~c\n'), 'abc');
    expect(aprsLogin(call: 'DO1ADN-9', passcode: 1, version: '1.56.0'), 'user DO1ADN-9 pass 1 vers N8-Client 1.56.0');
  });

  test('SmartBeaconing', () {
    const sb = SmartBeacon();
    expect(sb.rateFor(0), 1800);
    expect(sb.rateFor(120), 60);
    expect(sb.rateFor(45), 120);
    final t0 = DateTime(2026, 1, 1, 12);
    AprsFix at(int sec, double kmh, double? crs) => AprsFix(lat: 52, lon: 8, speedKmh: kmh, course: crs, time: t0.add(Duration(seconds: sec)));
    expect(sb.due(at(0, 0, null), null, null), 'erste');
    expect(sb.due(at(600, 0, null), at(0, 0, null), t0), isNull);
    expect(sb.due(at(1800, 0, null), at(0, 0, null), t0), 'Zeit');
    expect(sb.due(at(70, 100, 90), at(0, 100, 90), t0), 'Zeit');
    // Kurve: 50 km/h → Schwelle 25 + 400/50 = 33°
    expect(sb.due(at(20, 50, 130), at(0, 50, 90), t0), 'Kurve');
    expect(sb.due(at(20, 50, 110), at(0, 50, 90), t0), isNull);
    expect(sb.due(at(10, 50, 180), at(0, 50, 90), t0), isNull); // zu kurz nach der letzten Meldung
    expect(headingDiff(350, 10), 20);
    expect(distanceM(52, 8, 52, 8.01).round(), closeTo(685, 2));
  });

  test('Einstellungen: speichern, Standard, CPS', () {
    final s = AppSettings();
    expect(s.aprsOn, isFalse);
    expect(s.aprsServer, 'aprs.die-n8schicht.de');
    s.aprsOn = true;
    s.aprsSsid = 7;
    final j = s.toJson();
    for (final k in resetSections['aprs']!) {
      expect(j.containsKey(k), isTrue, reason: k);
      expect(schemaField(k), isNotNull, reason: k);
    }
    expect(resetPage('account'), contains('aprsOn'));
  });

  test('1.64.0: Rufzeichen aus dem FRN-Konto', () {
    expect(aprsFrnCall('DO1ADN, Daniel').call, 'DO1ADN');
    expect(aprsFrnCall('DO1ADN, Daniel').ham, isTrue);
    final cb = aprsFrnCall('13DE123, Daniel');
    expect(cb.call, '13DE123');
    expect(cb.ham, isFalse);
    expect(aprsFrnCall('13-DE-123').call, '13DE123');
    expect(aprsFrnCall('Daniel').isEmpty, isTrue);
    expect(aprsFrnCall('1234').isEmpty, isTrue);
    expect(aprsFrnCall('13DE12345678').isEmpty, isTrue);
    expect(aprsCallWithSsid('13DE123', 9), '13DE123-9');
    expect(aprsCallWithSsid('13DE1234', 9), '13DE1234'); // APRS-IS: höchstens 9 Zeichen
    expect(aprsPublicServer('rotate.aprs2.net'), isTrue);
    expect(aprsPublicServer('euro.aprs2.net'), isTrue);
    expect(aprsPublicServer('aprs.die-n8schicht.de'), isFalse);
  });

  test('1.64.0: GPS hat Vorrang vor WLAN/Netz, Standort einschalten', () {
    final t = DateTime(2026, 12, 10, 12);
    AprsFix f(double acc, int sec) => AprsFix(lat: 52, lon: 8, speedKmh: 0, accuracyM: acc, time: t.add(Duration(seconds: sec)));
    expect(aprsPreferNet(null, f(40, 0)), isTrue);
    expect(aprsPreferNet(f(5, 0), f(40, 10)), isFalse);
    expect(aprsPreferNet(f(5, 0), f(40, 45)), isTrue); // GPS veraltet (drinnen)
    expect(aprsPreferNet(f(80, 0), f(30, 5)), isTrue); // Netz genauer
    final cmd = aprsLocationOnCmd();
    expect(cmd, contains('location_mode 3'));
    expect(cmd, contains('wifi_scan_always_enabled 1'));
    expect(cmd, contains('ble_scan_always_enabled 1'));
    expect(aprsLocationOnCmd(scan: false), isNot(contains('wifi_scan')));
    final r = DeviceReport()
      ..props = {'ro.build.version.sdk': '30'}
      ..settings = [const SettingRef('secure', 'location_mode', '0'), const SettingRef('global', 'wifi_scan_always_enabled', '0')];
    final gps = permissionChecks(r).firstWhere((c) => c.id == 'gps');
    expect(gps.ok, isFalse);
    expect(gps.fix.single, aprsLocationOnCmd());
    r.settings = [const SettingRef('secure', 'location_mode', '3')];
    expect(permissionChecks(r).firstWhere((c) => c.id == 'gps').ok, isTrue);
  });
}
