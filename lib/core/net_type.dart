// Art der Internetverbindung erkennen – für „Updates nur über WLAN oder LAN“ (1.42.0).
//
// Android: ConnectivityManager/NetworkCapabilities über den Systemkanal (WLAN, LAN, Mobilfunk, getaktet).
// Linux: NetworkManager über D-Bus (PrimaryConnectionType, Metered) – UMTS-/LTE-Sticks und als „getaktet“ markierte
// Verbindungen zählen als mobil. Windows: Verbindungsprofil und Kostenart (NetworkCostType) per PowerShell.
// macOS/iOS: keine Erkennung (iOS hat kein Selbst-Update) – gilt als WLAN/LAN.

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

enum NetKind { wifi, ethernet, cellular, none, unknown }

class NetInfo {
  final NetKind kind;
  final bool metered; // getaktet: Mobilfunk, Handy-Hotspot, vom Benutzer als „getaktet“ markiert
  const NetInfo(this.kind, {this.metered = false});

  static const unknown = NetInfo(NetKind.unknown);

  /// Verbindung, über die „nur WLAN/LAN“ Updates lädt: WLAN oder LAN und nicht getaktet. Unbekannt zählt als erlaubt,
  /// damit ein Rechner ohne Erkennung (macOS, kein NetworkManager) nie dauerhaft ohne Updates bleibt.
  bool get freeForUpdates => switch (kind) {
        NetKind.wifi || NetKind.ethernet => !metered,
        NetKind.unknown => !metered,
        NetKind.cellular || NetKind.none => false,
      };

  String get label {
    final base = switch (kind) {
      NetKind.wifi => 'WLAN',
      NetKind.ethernet => 'LAN',
      NetKind.cellular => 'Mobilfunk',
      NetKind.none => 'keine Verbindung',
      NetKind.unknown => 'unbekannt',
    };
    if (!metered || kind == NetKind.cellular) return base;
    return kind == NetKind.wifi ? 'WLAN, getaktet (z. B. Handy-Hotspot)' : '$base, getaktet';
  }

  @override
  bool operator ==(Object other) => other is NetInfo && other.kind == kind && other.metered == metered;
  @override
  int get hashCode => Object.hash(kind, metered);
  @override
  String toString() => label;

  // ---- Auswertung der Plattform-Antworten (getrennt, damit sie testbar sind)

  /// Android: Antwort von `netInfo` (type: wifi/ethernet/cellular/vpn/bluetooth/none, metered).
  static NetInfo fromAndroid(Map<String, dynamic> m) {
    final metered = m['metered'] == true;
    return switch ('${m['type'] ?? ''}') {
      'wifi' => NetInfo(NetKind.wifi, metered: metered),
      'ethernet' => NetInfo(NetKind.ethernet, metered: metered),
      'cellular' => const NetInfo(NetKind.cellular, metered: true),
      'bluetooth' => const NetInfo(NetKind.cellular, metered: true), // Bluetooth-Tethering = Handy-Daten
      'none' => const NetInfo(NetKind.none),
      _ => NetInfo(NetKind.unknown, metered: metered),
    };
  }

  /// Linux: NetworkManager `PrimaryConnectionType` (z. B. `802-11-wireless`, `802-3-ethernet`, `gsm`) und `Metered`
  /// (0 unbekannt, 1 ja, 2 nein, 3 vermutlich ja, 4 vermutlich nein).
  static NetInfo fromNetworkManager(String type, int metered) {
    final m = metered == 1 || metered == 3;
    final t = type.toLowerCase();
    if (t.contains('wireless') || t == 'wifi') return NetInfo(NetKind.wifi, metered: m);
    if (t.contains('ethernet') || t == 'bridge' || t == 'bond' || t == 'vlan') return NetInfo(NetKind.ethernet, metered: m);
    if (t == 'gsm' || t == 'cdma' || t.contains('bluetooth') || t == 'wwan') return const NetInfo(NetKind.cellular, metered: true);
    if (t.isEmpty) return NetInfo(NetKind.unknown, metered: m);
    return NetInfo(NetKind.unknown, metered: m); // VPN, WireGuard, Tun …: Kostenangabe von NetworkManager entscheidet
  }

  /// Windows: `Kostenart|WWAN|WLAN` aus dem Verbindungsprofil (Kostenart Unrestricted, Fixed, Variable, Unknown).
  static NetInfo fromWindows(String line) {
    final p = line.trim().split('|');
    if (p.length < 3 || p[0].isEmpty) return const NetInfo(NetKind.none);
    final cost = p[0].toLowerCase();
    final metered = cost == 'fixed' || cost == 'variable';
    if (p[1].toLowerCase() == 'true') return const NetInfo(NetKind.cellular, metered: true);
    if (p[2].toLowerCase() == 'true') return NetInfo(NetKind.wifi, metered: metered);
    return NetInfo(NetKind.ethernet, metered: metered);
  }
}

class NetCheck {
  static const _ch = MethodChannel('de.dien8schicht.n8/system');

  /// Nur für Tests/Vorführung: feste Antwort statt Abfrage (N8_NET=mobil, wlan, lan, hotspot).
  static NetInfo? debug;

  static NetInfo? parseDemo(String? v) => switch ((v ?? '').toLowerCase()) {
        'mobil' || 'mobile' || 'lte' => const NetInfo(NetKind.cellular, metered: true),
        'hotspot' => const NetInfo(NetKind.wifi, metered: true),
        'wlan' || 'wifi' => const NetInfo(NetKind.wifi),
        'lan' || 'ethernet' => const NetInfo(NetKind.ethernet),
        _ => null,
      };

  /// Aktuelle Internetverbindung. Fehler bei der Abfrage → [NetInfo.unknown].
  static Future<NetInfo> current() async {
    if (debug != null) return debug!;
    try {
      if (Platform.isAndroid) {
        final m = await _ch.invokeMapMethod<String, dynamic>('netInfo');
        return m == null ? NetInfo.unknown : NetInfo.fromAndroid(m);
      }
      if (Platform.isLinux) return await _linux();
      if (Platform.isWindows) return await _windows();
    } catch (_) {}
    return NetInfo.unknown;
  }

  static Future<NetInfo> _linux() async {
    Future<String?> prop(String name) async {
      final r = await Process.run('busctl', [
        '--system',
        'get-property',
        'org.freedesktop.NetworkManager',
        '/org/freedesktop/NetworkManager',
        'org.freedesktop.NetworkManager',
        name,
      ]).timeout(const Duration(seconds: 4));
      return r.exitCode == 0 ? '${r.stdout}'.trim() : null;
    }

    final t = await prop('PrimaryConnectionType'); // s "802-11-wireless"
    if (t == null) return NetInfo.unknown; // kein NetworkManager/busctl
    final m = await prop('Metered'); // u 4
    final type = RegExp(r'"([^"]*)"').firstMatch(t)?.group(1) ?? '';
    final metered = int.tryParse((m ?? '').split(' ').last) ?? 0;
    return NetInfo.fromNetworkManager(type, metered);
  }

  static Future<NetInfo> _windows() async {
    final r = await Process.run('powershell.exe', [
      '-NoProfile',
      '-ExecutionPolicy',
      'Bypass',
      '-Command',
      r'''[void][Windows.Networking.Connectivity.NetworkInformation,Windows.Networking.Connectivity,ContentType=WindowsRuntime]
$p = [Windows.Networking.Connectivity.NetworkInformation]::GetInternetConnectionProfile()
if ($p) { "$($p.GetConnectionCost().NetworkCostType)|$($p.IsWwanConnectionProfile)|$($p.IsWlanConnectionProfile)" } else { '||' }''',
    ]).timeout(const Duration(seconds: 10));
    if (r.exitCode != 0) return NetInfo.unknown;
    return NetInfo.fromWindows('${r.stdout}');
  }
}

/// 1.57.0: Empfangsstärke für die Statuszeile der Mini-Ansicht.
/// [cell]: 0–4, −1 = keine SIM/unbekannt (ausgeblendet). [gen]: 2G–5G oder leer.
/// [wifi]: 0–4, −1 = WLAN an, aber nicht verbunden, −2 = WLAN aus/nicht vorhanden (ausgeblendet).
class SignalInfo {
  final int cell;
  final String gen;
  final int wifi;
  const SignalInfo({this.cell = -1, this.gen = '', this.wifi = -2});

  static const none = SignalInfo();

  /// Android: Antwort von `signal` (sim, cell, gen, wifiOn, wifi).
  static SignalInfo fromAndroid(Map<String, dynamic> m) {
    final sim = m['sim'] == true;
    final c = m['cell'] is int ? m['cell'] as int : -1;
    final w = m['wifi'] is int ? m['wifi'] as int : -1;
    final g = '${m['gen'] ?? ''}';
    return SignalInfo(
      cell: sim ? (c < 0 ? 0 : c.clamp(0, 4)) : -1,
      gen: sim && const ['2G', '3G', '4G', '5G'].contains(g) ? g : '',
      wifi: m['wifiOn'] == true ? (w < 0 ? -1 : w.clamp(0, 4)) : -2,
    );
  }

  /// Vorführung: `N8_MOBIL=3:4G` (Stufe[:Netzart], „-“ = keine SIM), `N8_WLAN=3` („-“ = aus, „x“ = nicht verbunden).
  static SignalInfo fromDemo(String mobil, String wlan) {
    final mp = mobil.split(':');
    final c = int.tryParse(mp[0]);
    final w = wlan.trim() == 'x' ? -1 : int.tryParse(wlan.trim());
    return SignalInfo(
      cell: c == null ? -1 : c.clamp(0, 4),
      gen: c == null || mp.length < 2 ? '' : mp[1],
      wifi: w == null ? -2 : w.clamp(-1, 4),
    );
  }

  @override
  bool operator ==(Object other) => other is SignalInfo && other.cell == cell && other.gen == gen && other.wifi == wifi;
  @override
  int get hashCode => Object.hash(cell, gen, wifi);
}

/// 1.73.1: Akkustand aus dem Systemkanal (`battery`-Aufruf bzw. -Ereignis) für die Mini-Statuszeile.
class BatteryReading {
  final int level; // 0–100, −1 = unbekannt
  final bool charging;
  final String source; // kernel | healthd | intent | '' (ältere Gegenstelle)

  const BatteryReading(this.level, this.charging, this.source);

  factory BatteryReading.fromMap(Map<dynamic, dynamic> m) {
    final raw = m['level'];
    final lv = raw is num ? raw.round() : -1;
    return BatteryReading(lv >= 0 && lv <= 100 ? lv : -1, m['charging'] == true, '${m['source'] ?? ''}');
  }

  /// Klartext der Quelle fürs Systemmenü und Protokoll.
  String get label => switch (source) {
    'kernel' => 'Kernel (live)',
    'healthd' => 'Android-Dienst',
    'intent' => 'Systemnachricht',
    _ => source,
  };
}
