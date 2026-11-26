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
import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart';

String hexOf(List<int> v) => v.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

class BleFound {
  final String id, name;
  final int rssi;
  const BleFound(this.id, this.name, this.rssi);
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

  Future<bool> ensureReady() async {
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
    final sub = UniversalBle.scanStream.listen((d) {
      final name = (d.name ?? d.rawName ?? '').trim();
      found[d.deviceId] = BleFound(d.deviceId, name.isEmpty ? d.deviceId : name, d.rssi ?? -100);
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
  Future<BleLearnResult?> learn(String id, {void Function(String)? progress, Duration timeout = const Duration(seconds: 25)}) async {
    await stop();
    if (!await ensureReady()) return null;
    progress?.call('Verbinde …');
    final chars = await _connectAndDiscover(id);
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
    final res = await done.future.timeout(timeout, onTimeout: () => null);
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

  Future<void> stop() async {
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
