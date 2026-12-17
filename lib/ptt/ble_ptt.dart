// Bluetooth-PTT-Tasten (BLE): Taste suchen, verbinden und anlernen.
//
// Viele BLE-PTT-Tasten (z. B. für Zello, Anytone, Inrico, „PTT-Z“ usw.) melden einen Tastendruck als Notification
// auf einer eigenen Charakteristik (häufig Dienst FFE0 / Charakteristik FFE1). Weil jeder Hersteller andere Werte
// schickt, wird die Taste angelernt: Beim Anlernen abonniert der Client alle meldenden Charakteristiken und merkt
// sich, auf welcher Charakteristik welcher Wert für „gedrückt“ und „losgelassen“ kommt.
//
// Klassische Bluetooth-Tasten, die sich als Tastatur bzw. Medientaste melden (Lautstärke, Play/Pause,
// Headset-Taste), braucht man nicht hier: die lernt man unter „Tastatur & Medientasten“ an.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart';

import '../audio/bt_audio.dart' show bondedBtDevices;

final String uuidBatteryService = BleUuidParser.string('180f');
final String uuidBatteryLevel = BleUuidParser.string('2a19');
final String uuidGap = BleUuidParser.string('1800');
final String uuidDeviceName = BleUuidParser.string('2a00');
final String uuidDis = BleUuidParser.string('180a');
final String uuidModel = BleUuidParser.string('2a24');

bool _isStd(String svc) => BleUuidParser.compareStrings(svc, uuidBatteryService) || BleUuidParser.compareStrings(svc, uuidGap) ||
    BleUuidParser.compareStrings(svc, uuidDis) || BleUuidParser.compareStrings(svc, BleUuidParser.string('1801'));

String hexOf(List<int> v) => v.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

class BleFound {
  final String id, name;
  final int rssi;
  final bool paired;
  const BleFound(this.id, this.name, this.rssi, {this.paired = false});
}

class BleLearnResult {
  final String service, characteristic, pressedHex, releasedHex;
  const BleLearnResult(this.service, this.characteristic, this.pressedHex, this.releasedHex);
}

class BlePtt {
  String deviceId = '';
  String service = '';
  String characteristic = '';
  String pressedHex = '';
  String releasedHex = '';
  bool connected = false;
  String status = 'aus';

  // Überwachung
  String name = '';
  int battery = -1; // %
  int rssi = 0;
  int presses = 0;
  bool pressed = false;
  DateTime? lastPress;
  DateTime? connectedSince;
  String model = '';
  StreamSubscription<Uint8List>? _batSub;
  Timer? _monitor;

  // Status-LEDs (Bluetooth-Mikrofone mit LED-Anzeige): frei einstellbares Merkmal und Befehle je Zustand
  String ledService = '', ledCharacteristic = '', ledOffHex = '', ledRxHex = '', ledTxHex = '';
  String _ledState = '';
  List<String> writable = []; // beschreibbare Merkmale der verbundenen Taste („Dienst|Merkmal“)

  bool get ledConfigured => ledCharacteristic.isNotEmpty && (ledRxHex.isNotEmpty || ledTxHex.isNotEmpty);

  /// LED-Zustand setzen: 'off' · 'rx' · 'tx'. Schreibt nur bei Änderung (wenig Funkverkehr) und ohne Antwort.
  Future<void> setLed(String state, {bool force = false}) async {
    if (!connected || !ledConfigured) return;
    if (!force && state == _ledState) return;
    final hex = switch (state) { 'rx' => ledRxHex, 'tx' => ledTxHex, _ => ledOffHex };
    if (hex.isEmpty) return;
    _ledState = state;
    try {
      await UniversalBle.write(deviceId, ledService, ledCharacteristic, bytesOf(hex), withoutResponse: true);
    } catch (_) {
      try {
        await UniversalBle.write(deviceId, ledService, ledCharacteristic, bytesOf(hex));
      } catch (_) {
        _ledState = '';
      }
    }
  }

  /// Beschreibbare Merkmale der verbundenen Taste suchen (für die LED-Einrichtung).
  Future<List<String>> findWritable() async {
    if (!connected) return writable;
    try {
      final out = <String>[];
      for (final sv in await UniversalBle.discoverServices(deviceId)) {
        for (final c in sv.characteristics) {
          if (c.properties.contains(CharacteristicProperty.write) || c.properties.contains(CharacteristicProperty.writeWithoutResponse)) {
            out.add('${sv.uuid}|${c.uuid}');
          }
        }
      }
      writable = out;
    } catch (_) {}
    onChanged?.call();
    return writable;
  }

  void Function(bool down)? onPtt;
  void Function()? onChanged;

  StreamSubscription<Uint8List>? _valueSub;
  StreamSubscription<bool>? _connSub;
  Timer? _reconnect;
  bool _wanted = false;
  String _lastHex = '';

  void _set(String s) {
    status = s;
    onChanged?.call();
  }

  /// Linux: BlueZ läuft über den System-D-Bus – fehlt er (Container, minimale Systeme), würde die BLE-Bibliothek
  /// einen unbehandelten Fehler werfen. Dann gar nicht erst anfassen.
  static bool get platformReady {
    if (!Platform.isLinux) return true;
    final bus = Platform.environment['DBUS_SYSTEM_BUS_ADDRESS'];
    if (bus != null && bus.isNotEmpty) return true;
    return File('/var/run/dbus/system_bus_socket').existsSync() || File('/run/dbus/system_bus_socket').existsSync();
  }

  Future<bool> ensureReady() async {
    if (!platformReady) {
      _set('Bluetooth nicht verfügbar (kein System-D-Bus/BlueZ)');
      return false;
    }
    try {
      final st = await UniversalBle.getBluetoothAvailabilityState();
      if (st != AvailabilityState.poweredOn) {
        _set('Bluetooth ist aus');
        return false;
      }
      if (!await UniversalBle.hasPermissions()) await UniversalBle.requestPermissions();
      return true;
    } catch (e) {
      _set('Bluetooth nicht verfügbar ($e)');
      return false;
    }
  }

  /// Sucht BLE-Geräte für [seconds] Sekunden.
  Future<List<BleFound>> scan({int seconds = 8, void Function(List<BleFound>)? onUpdate}) async {
    if (!await ensureReady()) return [];
    final found = <String, BleFound>{};
    // Schon gekoppelte bzw. verbundene Geräte (viele Tasten werben nicht mehr, sobald sie gekoppelt sind)
    try {
      for (final d in await UniversalBle.getSystemDevices()) {
        final n = (d.name ?? d.rawName ?? '').trim();
        found[d.deviceId] = BleFound(d.deviceId, n.isEmpty ? d.deviceId : n, d.rssi ?? -60, paired: true);
      }
      onUpdate?.call(_sorted(found.values));
    } catch (_) {}
    // Android: im System gekoppelte BLE- bzw. Dual-Mode-Geräte (z. B. TIDRADIO „TID-PTT…“) – sie werben gekoppelt
    // oft nicht mehr und fehlten deshalb in der Liste
    for (final b in await bondedBtDevices()) {
      // nur verbundene – gekoppelte, aber ausgeschaltete Tasten gehören nicht in die Liste
      if (b.type == 'classic' || !b.connected || found.containsKey(b.address)) continue;
      found[b.address] = BleFound(b.address, b.name.isEmpty ? b.address : b.name, b.connected ? -50 : -90, paired: true);
    }
    onUpdate?.call(_sorted(found.values));
    final sub = UniversalBle.scanStream.listen((d) {
      final name = (d.name ?? d.rawName ?? '').trim();
      final old = found[d.deviceId];
      final best = name.isNotEmpty ? name : (old != null && old.name != old.id ? old.name : d.deviceId);
      found[d.deviceId] = BleFound(d.deviceId, best, d.rssi ?? -100, paired: old?.paired ?? false);
      onUpdate?.call(_sorted(found.values));
    });
    try {
      await UniversalBle.startScan();
      await Future<void>.delayed(Duration(seconds: seconds));
    } catch (e) {
      _set('Suche fehlgeschlagen: $e');
    } finally {
      try {
        await UniversalBle.stopScan();
      } catch (_) {}
      await sub.cancel();
    }
    return _sorted(found.values);
  }

  List<BleFound> _sorted(Iterable<BleFound> l) {
    final out = l.toList()
      ..sort((a, b) {
        final an = a.name == a.id ? 1 : 0, bn = b.name == b.id ? 1 : 0;
        if (an != bn) return an - bn;
        if (a.paired != b.paired) return a.paired ? -1 : 1;
        return b.rssi.compareTo(a.rssi);
      });
    return out;
  }

  Future<List<BleCharacteristic>> _connectAndDiscover(String id) async {
    await UniversalBle.connect(id, timeout: const Duration(seconds: 20));
    final services = await UniversalBle.discoverServices(id);
    final out = <BleCharacteristic>[];
    for (final s in services) {
      for (final c in s.characteristics) {
        if (c.properties.contains(CharacteristicProperty.notify) || c.properties.contains(CharacteristicProperty.indicate)) {
          c.metaData ??= BleCharOperationMetadata(deviceId: id, serviceId: s.uuid, characteristicId: c.uuid);
          out.add(c);
        }
      }
    }
    return out;
  }

  /// Anlernen: verbindet, abonniert alle meldenden Charakteristiken, wartet auf Drücken und Loslassen.
  ///
  /// 1.81.0: [abort] beendet das Anlernen vorzeitig (ohne Ergebnis) – z. B. wenn sich die Taste stattdessen als
  /// Tastatur- oder Medientaste gemeldet hat. Bluetooth-Tasten mit HID-Profil zeigen Android-Apps ihre Merkmale nicht.
  Future<BleLearnResult?> learn(String id,
      {void Function(String)? progress, Duration timeout = const Duration(seconds: 25), Future<Object?>? abort}) async {
    await stop();
    if (!await ensureReady()) return null;
    progress?.call('Verbinde …');
    final List<BleCharacteristic> chars;
    try {
      chars = await _connectAndDiscover(id);
    } catch (e) {
      progress?.call('Verbinden fehlgeschlagen ($e)');
      return null;
    }
    if (chars.isEmpty) {
      progress?.call('Das Gerät hat keine meldende Charakteristik – ist es eine BLE-PTT-Taste?');
      try {
        await UniversalBle.disconnect(id);
      } catch (_) {}
      return null;
    }
    final last = <String, String>{};
    final done = Completer<BleLearnResult?>();
    String? pressedKey, pressedHex;
    final subs = <StreamSubscription>[];
    for (final c in chars) {
      final svc = c.metaData!.serviceId;
      if (_isStd(svc)) continue; // Akku, Gerätename usw. sind keine Tasten
      final key = '$svc|${c.uuid}';
      try {
        if (c.properties.contains(CharacteristicProperty.notify)) {
          await UniversalBle.subscribeNotifications(id, svc, c.uuid);
        } else {
          await UniversalBle.subscribeIndications(id, svc, c.uuid);
        }
      } catch (_) {
        continue;
      }
      subs.add(UniversalBle.characteristicValueStream(id, c.uuid, serviceId: svc).listen((v) {
        final h = hexOf(v);
        if (done.isCompleted) return;
        if (pressedKey == null) {
          // erste Meldung nach Aufforderung = gedrückt
          if (last[key] == h) return;
          pressedKey = key;
          pressedHex = h;
          progress?.call('Gedrückt erkannt ($h) – jetzt loslassen …');
        } else if (key == pressedKey && h != pressedHex) {
          final parts = key.split('|');
          done.complete(BleLearnResult(parts[0], parts[1], pressedHex!, h));
        }
        last[key] = h;
      }));
    }
    progress?.call('PTT-Taste jetzt drücken und gedrückt halten …');
    abort?.then((_) {
      if (!done.isCompleted) done.complete(null);
    }).catchError((Object _) {});
    final res = await done.future.timeout(timeout, onTimeout: () => null);
    if (res != null) await _readInfo(id);
    for (final s in subs) {
      await s.cancel();
    }
    try {
      await UniversalBle.disconnect(id);
    } catch (_) {}
    if (res == null) progress?.call('Kein Tastendruck erkannt.');
    return res;
  }

  /// Verbindet mit der angelernten Taste und hält die Verbindung.
  Future<void> start() async {
    if (deviceId.isEmpty || characteristic.isEmpty) {
      _set('keine Taste angelernt');
      return;
    }
    _wanted = true;
    await _connect();
  }

  Future<void> _connect() async {
    if (!_wanted) return;
    if (!await ensureReady()) {
      _scheduleReconnect();
      return;
    }
    try {
      _set('verbinde …');
      await _connSub?.cancel();
      _connSub = UniversalBle.connectionStream(deviceId).listen((c) {
        connected = c;
        if (!c) {
          _monitor?.cancel();
          connectedSince = null;
          _set('getrennt');
          onPtt?.call(false);
          _scheduleReconnect();
        }
      });
      await UniversalBle.connect(deviceId, timeout: const Duration(seconds: 20));
      await UniversalBle.discoverServices(deviceId);
      try {
        await UniversalBle.subscribeNotifications(deviceId, service, characteristic);
      } catch (_) {
        await UniversalBle.subscribeIndications(deviceId, service, characteristic);
      }
      await _valueSub?.cancel();
      _valueSub = UniversalBle.characteristicValueStream(deviceId, characteristic, serviceId: service).listen(_onValue);
      connected = true;
      connectedSince = DateTime.now();
      await _readInfo(deviceId);
      await _subscribeBattery();
      _startMonitor();
      _ledState = '';
      unawaited(setLed('off'));
      _set('verbunden');
    } catch (e) {
      connected = false;
      _set('nicht erreichbar');
      _scheduleReconnect();
    }
  }

  void _onValue(Uint8List v) {
    final h = hexOf(v);
    if (h == _lastHex && h != pressedHex) return;
    _lastHex = h;
    final down = h == pressedHex;
    if (down && !pressed) {
      presses++;
      lastPress = DateTime.now();
    }
    pressed = down;
    onChanged?.call();
    if (h == pressedHex) {
      onPtt?.call(true);
    } else if (h == releasedHex || releasedHex.isEmpty) {
      onPtt?.call(false);
    } else {
      // unbekannter Wert: alles außer „gedrückt“ gilt als losgelassen
      onPtt?.call(false);
    }
  }

  void _scheduleReconnect() {
    _reconnect?.cancel();
    if (!_wanted) return;
    _reconnect = Timer(const Duration(seconds: 10), _connect);
  }

  /// Gerätename (GAP), Modell (Geräteinformation) und Akkustand lesen – soweit das Gerät sie anbietet.
  Future<void> _readInfo(String id) async {
    try {
      final n = String.fromCharCodes(await UniversalBle.read(id, uuidGap, uuidDeviceName, timeout: const Duration(seconds: 4))).trim();
      if (n.isNotEmpty && !n.contains('\u0000')) name = n;
    } catch (_) {}
    try {
      model = String.fromCharCodes(await UniversalBle.read(id, uuidDis, uuidModel, timeout: const Duration(seconds: 4)))
          .replaceAll('\u0000', '')
          .trim();
    } catch (_) {}
    await readBattery(id);
  }

  Future<void> readBattery([String? id]) async {
    try {
      final v = await UniversalBle.read(id ?? deviceId, uuidBatteryService, uuidBatteryLevel, timeout: const Duration(seconds: 4));
      if (v.isNotEmpty) battery = v.first.clamp(0, 100);
    } catch (_) {}
    onChanged?.call();
  }

  Future<void> _subscribeBattery() async {
    try {
      await UniversalBle.subscribeNotifications(deviceId, uuidBatteryService, uuidBatteryLevel);
      await _batSub?.cancel();
      _batSub = UniversalBle.characteristicValueStream(deviceId, uuidBatteryLevel, serviceId: uuidBatteryService).listen((v) {
        if (v.isNotEmpty) {
          battery = v.first.clamp(0, 100);
          onChanged?.call();
        }
      });
    } catch (_) {}
  }

  /// Überwachung: Signalstärke alle 15 s, Akku alle 5 min (falls das Gerät keine Meldungen schickt).
  void _startMonitor() {
    _monitor?.cancel();
    var n = 0;
    _monitor = Timer.periodic(const Duration(seconds: 15), (_) async {
      if (!connected) return;
      try {
        rssi = await UniversalBle.readRssi(deviceId, timeout: const Duration(seconds: 5));
      } catch (_) {}
      if (++n % 20 == 0) await readBattery();
      onChanged?.call();
    });
    UniversalBle.readRssi(deviceId, timeout: const Duration(seconds: 5)).then((v) {
      rssi = v;
      onChanged?.call();
    }).catchError((Object _) {});
  }

  Future<void> stop() async {
    _monitor?.cancel();
    await _batSub?.cancel();
    _batSub = null;
    _wanted = false;
    _reconnect?.cancel();
    await _valueSub?.cancel();
    await _connSub?.cancel();
    _valueSub = null;
    _connSub = null;
    if (deviceId.isNotEmpty && connected) {
      try {
        await UniversalBle.disconnect(deviceId);
      } catch (_) {}
    }
    connected = false;
    _set('aus');
  }
}


/// „01 a0 ff“ bzw. „01A0FF“ → Bytes.
Uint8List bytesOf(String hex) {
  final h = hex.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
  return Uint8List.fromList([for (var i = 0; i + 1 < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)]);
}
