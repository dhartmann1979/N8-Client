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

class BtAudioDevice {
  final String name, address;
  final int battery; // −1 = unbekannt
  const BtAudioDevice(this.name, this.address, this.battery);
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
          if (x is Map) BtAudioDevice('${x['name'] ?? ''}', '${x['address'] ?? ''}', (x['battery'] as int?) ?? -1)
      ];
      communication = '${r['communication'] ?? ''}';
      micOverBt = r['commBt'] == true;
      onChanged?.call();
    } catch (_) {}
  }

  /// Bluetooth-Route: [on] = Headset-Modus (Mikrofon und Ton über das Freisprechprofil); sonst normale Medien-Route,
  /// bei der Android den Ton von selbst an ein verbundenes A2DP-Gerät gibt ([media]: Lautsprecher-Zwang aufheben).
  Future<bool> setBluetoothRoute(bool on, {bool media = false}) async {
    if (!nativeBridge) return false;
    try {
      final ok = await n8System.invokeMethod<bool>('setBluetoothRoute', {'on': on, 'media': media}) ?? false;
      // die Funkverbindung zum Headset (SCO) braucht einen Moment
      await Future<void>.delayed(Duration(milliseconds: on ? 900 : 300));
      await refresh();
      return ok;
    } catch (_) {
      return false;
    }
  }

  /// Nur die Sprachverbindung zum Headset (SCO) auf- bzw. abbauen – der Headset-Modus bleibt eingestellt.
  Future<void> setLink(bool on) async {
    if (!nativeBridge) return;
    try {
      await n8System.invokeMethod<bool>('btLink', {'on': on});
    } catch (_) {}
  }

  void dispose() {
    _sub?.cancel();
    _poll?.cancel();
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
