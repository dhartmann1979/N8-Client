// Bluetooth-Audio im Blick: welches Headset bzw. welcher Lautsprecher verbunden ist, mit Profil und Akkustand,
// und ob Mikrofon/Ton gerade über Bluetooth laufen.
// • Android: AudioManager-Geräte + gekoppelte, verbundene Bluetooth-Geräte mit Akku (MainActivity.kt)
// • iOS: aktuelle Route der Audio-Sitzung (AppDelegate.swift), Akku liefert iOS Apps nicht
// • Windows, macOS, Linux: Gerätenamen der Audiogeräte (Bluetooth-Geräte am Namen erkannt)

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

const MethodChannel n8System = MethodChannel('de.dien8schicht.n8/system');
const EventChannel n8Events = EventChannel('de.dien8schicht.n8/events');

bool get nativeBridge => Platform.isAndroid || Platform.isIOS;

/// Verbundenes, aktives Bluetooth-Audio-Gerät (nur mit verbundenem Audio-Profil).
class BtAudioDevice {
  final String name, address;
  final int battery; // −1 = unbekannt
  final List<String> profiles; // a2dp (Medien), hfp (Freisprechen), le (LE-Audio)
  final bool media, voice; // Ton läuft gerade hierüber · Mikrofon/Sprechgerät ist dieses
  const BtAudioDevice(this.name, this.address, this.battery, {this.profiles = const [], this.media = false, this.voice = false});
  bool get canMedia => profiles.contains('a2dp') || profiles.contains('le') || profiles.isEmpty;
  bool get canVoice => profiles.contains('hfp') || profiles.contains('le') || profiles.isEmpty;
  String get profileText => [
        if (profiles.contains('a2dp')) 'Medien',
        if (profiles.contains('hfp')) 'Freisprechen',
        if (profiles.contains('le')) 'LE-Audio',
      ].join(' · ');
}

/// Bluetooth-Sprechgerät (Headset, Lautsprechermikrofon) mit Freisprechprofil bzw. LE-Audio.
class BtVoiceDevice {
  final String name, address, type;
  const BtVoiceDevice(this.name, this.address, this.type);
}

/// Gekoppeltes Bluetooth-Gerät (Android): Art classic/le/dual, verbunden, SPP-Dienst vorhanden.
class BtBonded {
  final String name, address, type;
  final bool connected, spp;
  final int major; // Geräteklasse (0x0400 = Audio/Video)
  const BtBonded(this.name, this.address, this.type, this.connected, this.spp, this.major);
  bool get audio => major == 0x0400;
}

class RoutePort {
  final String name, type;
  final bool bt;
  const RoutePort(this.name, this.type, this.bt);
  String get label => name.isEmpty || name == type ? type : '$name · $type';
}

final RegExp _btName = RegExp(r'bluetooth|hands-?free|headset|airpods|buds|jabra|plantronics|poly|bose|sony wh|wf-|jbl|beats|\bbt\b|a2dp|hfp',
    caseSensitive: false);

bool looksBluetooth(String name) => _btName.hasMatch(name);

class BtAudioMonitor {
  List<BtAudioDevice> devices = [];
  List<RoutePort> outputs = [];
  List<RoutePort> inputs = [];
  String communication = '';
  String commAddress = ''; // Adresse des aktiven Bluetooth-Sprechgeräts
  List<BtVoiceDevice> voice = []; // alle Bluetooth-Sprechgeräte, auch ohne aktive Sprachverbindung
  bool micOverBt = false;
  void Function()? onChanged;
  StreamSubscription? _sub;
  Timer? _poll;

  /// Bluetooth-Audio aktiv (verbundenes BT-Audiogerät oder BT-Route)?
  bool get active => devices.isNotEmpty || outputs.any((o) => o.bt) || micOverBt;

  String get summary {
    if (devices.isEmpty && !active) return 'kein Bluetooth-Audiogerät';
    final d = devices.map((d) => d.battery >= 0 ? '${d.name} (${d.battery} %)' : d.name).join(', ');
    return d.isEmpty ? outputs.where((o) => o.bt).map((o) => o.label).join(', ') : d;
  }

  Future<void> start({List<String> desktopNames = const []}) async {
    if (!nativeBridge) {
      // Desktop: aus den Gerätenamen ableiten
      devices = [for (final n in desktopNames.where(looksBluetooth)) BtAudioDevice(n, '', -1)];
      onChanged?.call();
      return;
    }
    _sub ??= n8Events.receiveBroadcastStream().listen((e) {
      if (e is Map && e['type'] == 'audio') refresh();
      _pttListener?.call(e);
    }, onError: (_) {});
    await refresh();
    _poll ??= Timer.periodic(const Duration(seconds: 60), (_) => refresh()); // Akkustand ändert sich ohne Ereignis
  }

  void Function(dynamic)? _pttListener;
  set onNativeEvent(void Function(dynamic e) f) => _pttListener = f;

  Future<void> refresh() async {
    if (!nativeBridge) return;
    try {
      final r = await n8System.invokeMapMethod<String, dynamic>('audioRoute');
      if (r == null) return;
      List<RoutePort> ports(dynamic l) => [
            for (final x in (l as List? ?? const []))
              if (x is Map) RoutePort('${x['name'] ?? ''}', '${x['type'] ?? ''}', x['bt'] == true)
          ];
      outputs = ports(r['outputs']);
      inputs = ports(r['inputs']);
      devices = [
        for (final x in (r['bt'] as List? ?? const []))
          if (x is Map)
            BtAudioDevice('${x['name'] ?? ''}', '${x['address'] ?? ''}'.toUpperCase(), (x['battery'] as int?) ?? -1,
                profiles: [for (final p in (x['profiles'] as List? ?? const [])) '$p'], media: x['media'] == true, voice: x['voice'] == true)
      ];
      communication = '${r['communication'] ?? ''}';
      commAddress = '${r['commAddress'] ?? ''}'.toUpperCase();
      voice = [
        for (final x in (r['voice'] as List? ?? const []))
          if (x is Map) BtVoiceDevice('${x['name'] ?? ''}', '${x['address'] ?? ''}'.toUpperCase(), '${x['type'] ?? ''}')
      ];
      micOverBt = r['commBt'] == true;
      onChanged?.call();
    } catch (_) {}
  }

  /// Bluetooth-Route: [on] = Headset-Modus (Mikrofon und Ton über das Freisprechprofil); sonst normale Medien-Route,
  /// bei der Android den Ton von selbst an ein verbundenes A2DP-Gerät gibt ([media]: Lautsprecher-Zwang aufheben).
  Future<bool> setBluetoothRoute(bool on, {bool media = false, String address = ''}) async {
    if (!nativeBridge) return false;
    try {
      final ok = await n8System.invokeMethod<bool>('setBluetoothRoute', {'on': on, 'media': media, 'address': address}) ?? false;
      // die Funkverbindung zum Headset (SCO) braucht einen Moment
      await Future<void>.delayed(Duration(milliseconds: on ? 900 : 300));
      await refresh();
      return ok;
    } catch (_) {
      return false;
    }
  }

  /// Nur die Sprachverbindung zum Headset (SCO) auf- bzw. abbauen – der Headset-Modus bleibt eingestellt.
  /// Antwortet erst, wenn das Headset-Mikrofon aktiv ist (Android, höchstens 3 s): (ok, Gerät, Wartezeit in ms).
  Future<(bool, String, int)> setLink(bool on, {String address = ''}) async {
    if (!nativeBridge) return (false, '', 0);
    try {
      final r = await n8System.invokeMethod<dynamic>('btLink', {'on': on, 'address': address});
      if (r is Map) return (r['ok'] == true, '${r['name'] ?? ''}', (r['ms'] as int?) ?? 0);
      return (r == true, '', 0);
    } catch (_) {
      return (false, '', 0);
    }
  }

  /// Medien-Ton auf ein bestimmtes Gerät (Android): (schon aktiv, geöffnetes Fenster: output · bluetooth · '').
  Future<(bool, String)> selectMedia(String address) async {
    if (!Platform.isAndroid) return (true, '');
    try {
      final r = await n8System.invokeMapMethod<String, dynamic>('selectMedia', {'address': address}) ?? {};
      return (r['active'] == true, '${r['opened'] ?? ''}');
    } catch (_) {
      return (false, '');
    }
  }

  /// Gekoppelte Bluetooth-Geräte (nur Android).
  Future<List<BtBonded>> bonded() => bondedBtDevices();

  /// SPP-Mikrofon (PTT als Text über die serielle Bluetooth-Verbindung) verbinden bzw. trennen – nur Android.
  Future<void> sppStart(String address) async {
    if (!Platform.isAndroid) return;
    try {
      await n8System.invokeMethod('sppStart', {'address': address});
    } catch (_) {}
  }

  Future<void> sppStop() async {
    if (!Platform.isAndroid) return;
    try {
      await n8System.invokeMethod('sppStop');
    } catch (_) {}
  }

  void dispose() {
    _sub?.cancel();
    _poll?.cancel();
  }
}

/// Gekoppelte Bluetooth-Geräte (nur Android): Name, Adresse, Art (classic/le/dual), verbunden, SPP.
Future<List<BtBonded>> bondedBtDevices() async {
  if (!Platform.isAndroid) return const [];
  try {
    final l = await n8System.invokeListMethod<dynamic>('bondedDevices') ?? const [];
    return [
      for (final x in l)
        if (x is Map)
          BtBonded('${x['name'] ?? ''}', '${x['address'] ?? ''}', '${x['type'] ?? ''}', x['connected'] == true, x['spp'] == true,
              (x['class'] as int?) ?? 0)
    ];
  } catch (_) {
    return const [];
  }
}


/// App in den Hintergrund schicken (Android „Zurück“), statt sie zu beenden.
Future<bool> moveAppToBack() async {
  if (!Platform.isAndroid) return false;
  try {
    return await n8System.invokeMethod<bool>('moveToBack') ?? false;
  } catch (_) {
    return false;
  }
}

/// Zusätzliche PTT-Broadcasts für PoC-Geräte (Android).
Future<void> setPocActions(List<String> down, List<String> up) async {
  if (!Platform.isAndroid) return;
  try {
    await n8System.invokeMethod('setPttActions', {'down': down, 'up': up});
  } catch (_) {}
}
