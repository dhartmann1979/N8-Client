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
}
