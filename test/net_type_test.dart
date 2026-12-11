import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/codeplug.dart';
import 'package:n8_client/core/net_type.dart';
import 'package:n8_client/core/settings.dart';
import 'package:n8_client/core/settings_reset.dart';

void main() {
  group('Updates nur über WLAN oder LAN', () {
    test('Android: WLAN/LAN frei, Mobilfunk, Hotspot und Bluetooth-Tethering gesperrt', () {
      expect(NetInfo.fromAndroid({'type': 'wifi', 'metered': false}).freeForUpdates, isTrue);
      expect(NetInfo.fromAndroid({'type': 'ethernet', 'metered': false}).freeForUpdates, isTrue);
      expect(NetInfo.fromAndroid({'type': 'cellular', 'metered': false}).freeForUpdates, isFalse);
      expect(NetInfo.fromAndroid({'type': 'wifi', 'metered': true}).freeForUpdates, isFalse);
      expect(NetInfo.fromAndroid({'type': 'bluetooth', 'metered': true}).freeForUpdates, isFalse);
      expect(NetInfo.fromAndroid({'type': 'none', 'metered': false}).freeForUpdates, isFalse);
      // VPN: Kostenangabe des Systems entscheidet
      expect(NetInfo.fromAndroid({'type': 'vpn', 'metered': true}).freeForUpdates, isFalse);
      expect(NetInfo.fromAndroid({'type': 'vpn', 'metered': false}).freeForUpdates, isTrue);
    });

    test('Linux (NetworkManager): Typ und Metered', () {
      expect(NetInfo.fromNetworkManager('802-11-wireless', 4).kind, NetKind.wifi);
      expect(NetInfo.fromNetworkManager('802-11-wireless', 4).freeForUpdates, isTrue);
      expect(NetInfo.fromNetworkManager('802-11-wireless', 3).freeForUpdates, isFalse); // vermutlich getaktet
      expect(NetInfo.fromNetworkManager('802-3-ethernet', 0).freeForUpdates, isTrue);
      expect(NetInfo.fromNetworkManager('802-3-ethernet', 1).freeForUpdates, isFalse);
      expect(NetInfo.fromNetworkManager('gsm', 4).kind, NetKind.cellular);
      expect(NetInfo.fromNetworkManager('gsm', 4).freeForUpdates, isFalse);
      expect(NetInfo.fromNetworkManager('', 0).freeForUpdates, isTrue); // keine Angabe → nicht sperren
    });

    test('Windows: Kostenart und Profil', () {
      expect(NetInfo.fromWindows('Unrestricted|False|True').kind, NetKind.wifi);
      expect(NetInfo.fromWindows('Unrestricted|False|True').freeForUpdates, isTrue);
      expect(NetInfo.fromWindows('Unrestricted|False|False').kind, NetKind.ethernet);
      expect(NetInfo.fromWindows('Fixed|False|True').freeForUpdates, isFalse);
      expect(NetInfo.fromWindows('Variable|True|False').kind, NetKind.cellular);
      expect(NetInfo.fromWindows('||').kind, NetKind.none);
    });

    test('Anzeige-Namen', () {
      expect(const NetInfo(NetKind.cellular, metered: true).label, 'Mobilfunk');
      expect(const NetInfo(NetKind.wifi, metered: true).label, contains('Hotspot'));
      expect(NetCheck.parseDemo('mobil')!.freeForUpdates, isFalse);
      expect(NetCheck.parseDemo('lan')!.freeForUpdates, isTrue);
      expect(NetCheck.parseDemo('x'), isNull);
    });

    test('Einstellung: Standard an, im Zurücksetzen und im Codeplug', () {
      final s = AppSettings();
      expect(s.updateWifiOnly, isTrue);
      expect(s.toJson()['updateWifiOnly'], isTrue);
      expect(resetPage('update'), contains('updateWifiOnly'));
      expect(codeplugKeys, contains('updateWifiOnly'));
      s.applyCodeplug({'updateWifiOnly': false});
      expect(s.updateWifiOnly, isFalse);
    });
  });

  group('Empfang Statuszeile (1.57.0)', () {
    test('Android: SIM, Stufen, Netzart, WLAN an/aus/getrennt', () {
      expect(SignalInfo.fromAndroid({'sim': true, 'cell': 3, 'gen': '4G', 'wifiOn': true, 'wifi': 2}), const SignalInfo(cell: 3, gen: '4G', wifi: 2));
      expect(SignalInfo.fromAndroid({'sim': false, 'cell': 3, 'gen': '4G', 'wifiOn': false, 'wifi': -1}), SignalInfo.none);
      expect(SignalInfo.fromAndroid({'sim': true, 'cell': -1, 'gen': 'x', 'wifiOn': true, 'wifi': -1}), const SignalInfo(cell: 0, wifi: -1));
      expect(SignalInfo.fromAndroid({'sim': true, 'cell': 9, 'wifiOn': true, 'wifi': 7}), const SignalInfo(cell: 4, wifi: 4));
      expect(SignalInfo.fromAndroid({}), SignalInfo.none);
    });

    test('Vorführung: N8_MOBIL / N8_WLAN', () {
      expect(SignalInfo.fromDemo('3:4G', '3'), const SignalInfo(cell: 3, gen: '4G', wifi: 3));
      expect(SignalInfo.fromDemo('-', '-'), SignalInfo.none);
      expect(SignalInfo.fromDemo('2', 'x'), const SignalInfo(cell: 2, wifi: -1));
    });
  });

  test('1.73.1: Akkustand aus dem Systemkanal – Quelle, Grenzen, ältere Gegenstelle', () {
    final k = BatteryReading.fromMap({'level': 57, 'charging': true, 'source': 'kernel'});
    expect(k.level, 57);
    expect(k.charging, isTrue);
    expect(k.label, 'Kernel (live)');
    expect(BatteryReading.fromMap({'level': 101}).level, -1);
    expect(BatteryReading.fromMap({'level': -1}).level, -1);
    expect(BatteryReading.fromMap({'level': 42.0, 'source': 'intent'}).label, 'Systemnachricht');
    final old = BatteryReading.fromMap({'level': 80, 'charging': false});
    expect(old.source, '');
    expect(old.charging, isFalse);
  });
}
