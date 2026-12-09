import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/wifi.dart';

void main() {
  test('WLAN: Band und Kanal aus der Frequenz', () {
    expect(wifiBand(2412), '2.4');
    expect(wifiChannel(2412), 1);
    expect(wifiChannel(2472), 13);
    expect(wifiChannel(2484), 14);
    expect(wifiBand(5180), '5');
    expect(wifiChannel(5180), 36);
    expect(wifiBand(5955), '6');
    expect(wifiBand(0), '');
    // Gerät nur 2,4 GHz (YM-258): 5-GHz-Netz nicht nutzbar, unbekanntes Band schon
    expect(const WifiNet(ssid: 'a', freq: 5180).usableWith(band5: false), isFalse);
    expect(const WifiNet(ssid: 'a', freq: 5180).usableWith(band5: true), isTrue);
    expect(const WifiNet(ssid: 'a', freq: 2437).usableWith(band5: false), isTrue);
    expect(const WifiNet(ssid: 'a').usableWith(band5: false), isTrue);
  });

  test('WLAN: Eingaben prüfen', () {
    expect(wifiCheck('', 'geheim123', 'wpa'), isNotNull);
    expect(wifiCheck('x' * 33, 'geheim123', 'wpa'), contains('32'));
    expect(wifiCheck('Shack', 'kurz', 'wpa'), contains('8 bis 63'));
    expect(wifiCheck('Shack', 'geheim123', 'wpa'), isNull);
    expect(wifiCheck('Shack', 'a' * 64, 'wpa'), isNull); // 64 Hex-Zeichen = fertiger Schlüssel
    expect(wifiCheck('Shack', 'g' * 64, 'wpa'), isNotNull);
    expect(wifiCheck('Gast', '', 'open'), isNull);
    expect(wifiCheck('Alt', '12345', 'wep'), isNull);
    expect(wifiCheck('Alt', '1234', 'wep'), isNotNull);
    expect(wifiCheck('Firma', 'x', 'eap'), contains('nicht unterstützt'));
  });

  test('WLAN: Zustand lesen und als JSON hin und zurück', () {
    final st = WifiState.fromJson({
      'enabled': true,
      'band5': false,
      'ssid': 'Shack',
      'ip': '192.168.178.57',
      'freq': 2437,
      'rssi': -58,
      'level': 3,
      'saved': [
        {'ssid': 'Shack', 'id': 1},
        {'ssid': 'Shack', 'id': 2},
        {'ssid': '', 'id': 3},
      ],
    });
    expect(st.connected, isTrue);
    expect(st.saved, ['Shack']);
    expect(st.summary, 'Shack · 192.168.178.57 · 2,4 GHz');
    final back = WifiState.fromJson(st.toJson());
    expect(back.toJson(), st.toJson());
    expect(const WifiState(enabled: true, ssid: 'Shack').summary, contains('verbindet'));
    expect(const WifiState().summary, 'WLAN aus');
    expect(WifiState.unsupported.summary, 'nicht verfügbar');
  });

  test('WLAN verbinden: wartet auf IP im neuen Netz, Kennwort nur bei Bedarf', () async {
    final calls = <(String, Map<String, Object?>)>[];
    var polls = 0;
    final w = Wifi()
      ..call = (m, a) async {
        calls.add((m, a));
        switch (m) {
          case 'wifiConnect':
            return {'ok': true, 'way': 'config', 'networkId': 4};
          case 'wifiState':
            polls++;
            return polls < 3
                ? {'enabled': true, 'ssid': 'Shack', 'ip': ''}
                : {'enabled': true, 'ssid': 'Shack', 'ip': '10.0.0.7', 'freq': 2412};
        }
        return null;
      };
    final r = await w.connect('Shack', 'geheim123', poll: Duration.zero);
    expect(r.ok, isTrue);
    expect(r.connected, isTrue);
    expect(r.state.ip, '10.0.0.7');
    expect(r.message, startsWith('Verbunden'));
    expect(calls.first.$2, {'ssid': 'Shack', 'password': 'geheim123', 'security': 'wpa', 'hidden': false});

    // offenes Netz: kein Kennwort an Android
    calls.clear();
    polls = 0;
    await w.connect('Gast', 'egal', security: 'open', wait: Duration.zero);
    expect(calls.first.$2['password'], '');

    // ungültige Eingabe erreicht Android gar nicht
    calls.clear();
    final bad = await w.connect('Shack', 'kurz');
    expect(bad.ok, isFalse);
    expect(calls, isEmpty);
  });

  test('WLAN verbinden: keine Verbindung bzw. abgelehnt wird gemeldet', () async {
    final w = Wifi()
      ..call = (m, a) async => switch (m) {
            'wifiConnect' => a['ssid'] == 'Nein' ? {'ok': false, 'error': 'Android hat das Netz nicht angenommen'} : {'ok': true, 'way': 'config'},
            'wifiState' => {'enabled': true, 'ssid': '', 'ip': ''},
            _ => null,
          };
    final r = await w.connect('Shack', 'geheim123', wait: Duration.zero);
    expect(r.ok, isTrue);
    expect(r.connected, isFalse);
    expect(r.message, contains('noch keine Verbindung'));
    final n = await w.connect('Nein', 'geheim123', wait: Duration.zero);
    expect(n.ok, isFalse);
    expect(n.message, contains('nicht angenommen'));
    // JSON hin und zurück (Programmier-Dienst → Rechner)
    expect(WifiResult.fromJson(n.toJson()).message, n.message);
  });

  test('WLAN suchen: Liste aus Android übernehmen', () async {
    final w = Wifi()
      ..call = (m, a) async => {
            'nets': [
              {'ssid': 'Shack', 'freq': 2437, 'rssi': -50, 'level': 4, 'security': 'wpa', 'saved': true},
              {'ssid': 'Gast', 'freq': 2412, 'rssi': -70, 'level': 2, 'security': 'open'},
            ],
          };
    final nets = await w.scan();
    expect(nets.map((e) => e.ssid), ['Shack', 'Gast']);
    expect(nets[0].noPassword, isTrue); // gespeichert
    expect(nets[1].noPassword, isTrue); // offen
    expect(WifiNet.fromJson(nets[0].toJson()).toJson(), nets[0].toJson());
  });
}
