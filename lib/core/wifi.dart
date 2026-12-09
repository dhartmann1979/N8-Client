// WLAN einrichten (1.43.0) – Provisioning für PoC-Funkgeräte ohne Touch (z. B. ELINK YM-258, nur 2,4 GHz).
//
// • Am Gerät (Android): WLAN-Zustand, Netze suchen, Netz mit SSID/Kennwort anlegen und verbinden, Netz vergessen –
//   nativ in WifiSetup.kt (Kanal de.dien8schicht.n8/system).
// • Vom Rechner aus: „Gerät programmieren“ → Seite „WLAN“ (cps_page.dart) über den Programmier-Dienst
//   (GET/POST/DELETE /cps/wifi in cps_service.dart). Das WLAN-Kennwort geht wie das FRN-Kennwort nur über USB.
// • In der Mini-Ansicht: Seite „WLAN“ zeigt den Zustand und wählt gespeicherte oder offene Netze.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../audio/bt_audio.dart' show n8System;

/// Frequenzband aus der Frequenz in MHz: '2.4', '5', '6' oder '' (unbekannt).
String wifiBand(int mhz) {
  if (mhz >= 2400 && mhz < 2500) return '2.4';
  if (mhz >= 4900 && mhz < 5900) return '5';
  if (mhz >= 5925 && mhz < 7200) return '6';
  return '';
}

String wifiBandLabel(String band) => switch (band) {
      '2.4' => '2,4 GHz',
      '5' => '5 GHz',
      '6' => '6 GHz',
      _ => '',
    };

/// Kanalnummer aus der Frequenz (2,4 GHz: 1–14, 5 GHz: 36–177), 0 = unbekannt.
int wifiChannel(int mhz) {
  if (mhz == 2484) return 14;
  if (mhz >= 2412 && mhz <= 2472) return (mhz - 2407) ~/ 5;
  if (mhz >= 5000 && mhz < 5900) return (mhz - 5000) ~/ 5;
  if (mhz >= 5955 && mhz < 7200) return (mhz - 5950) ~/ 5;
  return 0;
}

String wifiSecurityLabel(String s) => switch (s) {
      'open' => 'offen',
      'wep' => 'WEP',
      'wpa' => 'WPA/WPA2',
      'sae' => 'WPA3',
      'eap' => 'Enterprise (802.1X)',
      _ => s,
    };

/// Ein Netz in Reichweite.
class WifiNet {
  final String ssid, bssid, security;
  final int rssi, level, freq;
  final bool saved;
  const WifiNet({required this.ssid, this.bssid = '', this.security = 'wpa', this.rssi = -100, this.level = 0, this.freq = 0, this.saved = false});

  factory WifiNet.fromJson(Map m) => WifiNet(
        ssid: '${m['ssid'] ?? ''}',
        bssid: '${m['bssid'] ?? ''}',
        security: '${m['security'] ?? 'wpa'}',
        rssi: (m['rssi'] as num?)?.toInt() ?? -100,
        level: (m['level'] as num?)?.toInt() ?? 0,
        freq: (m['freq'] as num?)?.toInt() ?? 0,
        saved: m['saved'] == true,
      );

  Map<String, dynamic> toJson() => {'ssid': ssid, 'bssid': bssid, 'security': security, 'rssi': rssi, 'level': level, 'freq': freq, 'saved': saved};

  String get band => wifiBand(freq);

  /// Kann ein Gerät mit nur 2,4 GHz dieses Netz nutzen? (unbekanntes Band zählt als ja)
  bool usableWith({required bool band5}) => band5 || band.isEmpty || band == '2.4';

  /// Ohne Kennwort am Gerät wählbar (offen oder schon gespeichert).
  bool get noPassword => security == 'open' || saved;
}

/// WLAN-Zustand des Geräts.
class WifiState {
  final bool supported, enabled, band5;
  final String ssid, bssid, ip, supplicant;
  final int rssi, level, freq, linkMbps, sdk;
  final List<String> saved;

  const WifiState({
    this.supported = true,
    this.enabled = false,
    this.band5 = false,
    this.ssid = '',
    this.bssid = '',
    this.ip = '',
    this.supplicant = '',
    this.rssi = -100,
    this.level = 0,
    this.freq = 0,
    this.linkMbps = 0,
    this.sdk = 0,
    this.saved = const [],
  });

  static const unsupported = WifiState(supported: false);

  factory WifiState.fromJson(Map m) => WifiState(
        supported: m['supported'] != false,
        enabled: m['enabled'] == true,
        band5: m['band5'] == true,
        ssid: '${m['ssid'] ?? ''}',
        bssid: '${m['bssid'] ?? ''}',
        ip: '${m['ip'] ?? ''}',
        supplicant: '${m['supplicant'] ?? ''}',
        rssi: (m['rssi'] as num?)?.toInt() ?? -100,
        level: (m['level'] as num?)?.toInt() ?? 0,
        freq: (m['freq'] as num?)?.toInt() ?? 0,
        linkMbps: (m['linkMbps'] as num?)?.toInt() ?? 0,
        sdk: (m['sdk'] as num?)?.toInt() ?? 0,
        saved: [
          for (final s in (m['saved'] as List? ?? const []))
            if (s is Map) '${s['ssid'] ?? ''}' else '$s',
        ].where((e) => e.isNotEmpty).toSet().toList(),
      );

  Map<String, dynamic> toJson() => {
        'supported': supported,
        'enabled': enabled,
        'band5': band5,
        'ssid': ssid,
        'bssid': bssid,
        'ip': ip,
        'supplicant': supplicant,
        'rssi': rssi,
        'level': level,
        'freq': freq,
        'linkMbps': linkMbps,
        'sdk': sdk,
        'saved': saved,
      };

  /// Verbunden = SSID bekannt und IP-Adresse vergeben.
  bool get connected => ssid.isNotEmpty && ip.isNotEmpty;

  /// Kurzbeschreibung für Statuszeilen.
  String get summary {
    if (!supported) return 'nicht verfügbar';
    if (!enabled) return 'WLAN aus';
    if (ssid.isEmpty) return 'nicht verbunden';
    if (ip.isEmpty) return 'verbindet mit $ssid …';
    final b = wifiBandLabel(wifiBand(freq));
    return '$ssid · $ip${b.isEmpty ? '' : ' · $b'}';
  }
}

/// Prüft SSID/Kennwort vor dem Senden. null = in Ordnung, sonst Fehlertext.
String? wifiCheck(String ssid, String password, String security) {
  if (ssid.trim().isEmpty) return 'SSID fehlt';
  if (utf8.encode(ssid).length > 32) return 'SSID ist länger als 32 Byte';
  switch (security) {
    case 'open':
      return null;
    case 'wpa':
    case 'sae':
      final hex = RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(password);
      if (!hex && (password.length < 8 || password.length > 63)) return 'WPA-Kennwort: 8 bis 63 Zeichen';
      return null;
    case 'wep':
      if (![5, 13, 10, 26].contains(password.length)) return 'WEP-Schlüssel: 5 oder 13 Zeichen (bzw. 10 oder 26 Hex-Ziffern)';
      return null;
    case 'eap':
      return 'Enterprise-WLAN (802.1X) wird nicht unterstützt';
  }
  return 'Unbekannte Sicherheit „$security“';
}

/// Ergebnis eines Verbindungsversuchs.
class WifiResult {
  final bool ok;
  final bool connected;
  final String way; // config | suggestion
  final String? error;
  final WifiState state;
  const WifiResult({required this.ok, this.connected = false, this.way = '', this.error, this.state = const WifiState()});

  factory WifiResult.fromJson(Map m) => WifiResult(
        ok: m['ok'] == true,
        connected: m['connected'] == true,
        way: '${m['way'] ?? ''}',
        error: m['error'] == null ? null : '${m['error']}',
        state: m['state'] is Map ? WifiState.fromJson(m['state'] as Map) : const WifiState(),
      );

  Map<String, dynamic> toJson() => {'ok': ok, 'connected': connected, 'way': way, 'error': ?error, 'state': state.toJson()};

  String get message {
    if (!ok) return error ?? 'Verbinden fehlgeschlagen';
    if (connected) return 'Verbunden: ${state.summary}';
    if (way == 'suggestion') return 'Als WLAN-Vorschlag hinterlegt – Android verbindet, sobald das Netz in Reichweite ist (ggf. Mitteilung bestätigen)';
    return 'Gespeichert, aber noch keine Verbindung (${state.summary}) – Kennwort und Reichweite prüfen';
  }
}

/// Zugriff auf das WLAN des Geräts (nur Android; sonst „nicht verfügbar“). In Tests ersetzbar.
class Wifi {
  /// Zum Ersetzen in Tests: (Methode, Argumente) → Antwort.
  Future<Object?> Function(String method, Map<String, Object?> args)? call;

  bool get available => call != null || Platform.isAndroid;

  Future<Object?> _invoke(String m, [Map<String, Object?> a = const {}]) {
    final f = call;
    if (f != null) return f(m, a);
    return n8System.invokeMethod<Object?>(m, a);
  }

  Future<WifiState> state() async {
    if (!available) return WifiState.unsupported;
    try {
      final r = await _invoke('wifiState');
      return r is Map ? WifiState.fromJson(r) : WifiState.unsupported;
    } catch (_) {
      return WifiState.unsupported;
    }
  }

  /// Netze in Reichweite, stärkstes zuerst.
  Future<List<WifiNet>> scan() async {
    if (!available) return const [];
    try {
      final r = await _invoke('wifiScan').timeout(const Duration(seconds: 15));
      if (r is! Map) return const [];
      return [for (final n in (r['nets'] as List? ?? const [])) if (n is Map) WifiNet.fromJson(n)];
    } catch (_) {
      return const [];
    }
  }

  /// Netz anlegen und verbinden; wartet bis [wait] auf eine IP-Adresse im neuen Netz.
  Future<WifiResult> connect(String ssid, String password, {String security = 'wpa', bool hidden = false, Duration wait = const Duration(seconds: 25), Duration poll = const Duration(seconds: 1)}) async {
    final bad = wifiCheck(ssid, password, security);
    if (bad != null) return WifiResult(ok: false, error: bad);
    if (!available) return const WifiResult(ok: false, error: 'WLAN einrichten geht nur auf Android-Geräten');
    Map r;
    try {
      r = (await _invoke('wifiConnect', {'ssid': ssid, 'password': security == 'open' ? '' : password, 'security': security, 'hidden': hidden}) as Map?) ?? const {};
    } catch (e) {
      return WifiResult(ok: false, error: '$e');
    }
    final ok = r['ok'] == true;
    final way = '${r['way'] ?? ''}';
    if (!ok) return WifiResult(ok: false, way: way, error: '${r['error'] ?? 'Verbinden fehlgeschlagen'}', state: await state());
    return _await(ssid, way, wait, poll);
  }

  Future<WifiResult> _await(String ssid, String way, Duration wait, Duration poll) async {
    // gezählte Abfragen statt Uhrzeit – so laufen auch Tests mit simulierter Zeit
    final tries = poll == Duration.zero ? (wait == Duration.zero ? 0 : 50) : wait.inMicroseconds ~/ poll.inMicroseconds;
    var st = await state();
    for (var i = 0; i < tries && !(st.connected && st.ssid == ssid); i++) {
      await Future<void>.delayed(poll);
      st = await state();
    }
    return WifiResult(ok: true, connected: st.connected && st.ssid == ssid, way: way, state: st);
  }

  /// Gespeichertes Netz wählen (ohne Kennwort).
  Future<WifiResult> select(String ssid, {Duration wait = const Duration(seconds: 20), Duration poll = const Duration(seconds: 1)}) async {
    if (!available) return const WifiResult(ok: false, error: 'nicht verfügbar');
    try {
      if (await _invoke('wifiSelect', {'ssid': ssid}) != true) return WifiResult(ok: false, error: '„$ssid“ ist nicht gespeichert', state: await state());
    } catch (e) {
      return WifiResult(ok: false, error: '$e');
    }
    return _await(ssid, 'config', wait, poll);
  }

  Future<bool> forget(String ssid) async {
    if (!available) return false;
    try {
      return await _invoke('wifiForget', {'ssid': ssid}) == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> enable(bool on) async {
    if (!available) return false;
    try {
      return await _invoke('wifiEnable', {'on': on}) == true;
    } catch (_) {
      return false;
    }
  }
}
