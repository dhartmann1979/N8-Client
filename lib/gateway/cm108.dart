// USB-Soundkarten mit C-Media CM108/CM119 (und Nachbauten wie AIOC, Digirig Lite, URI): PTT über einen GPIO-Ausgang,
// Squelch über einen Eingang (meist „Lautstärke leiser“). Ausgabe-Bericht wie im Linux-Treiber cm109.c:
// [Report-ID 0, OR0 = 0, OR1 = GPO-Daten, OR2 = Richtung (1 = Ausgang), OR3 = 0]; Eingang IR0: Bit 0 lauter,
// Bit 1 leiser, Bit 2 Wiedergabe stumm, Bit 3 Aufnahme stumm.
//
// Linux: /dev/hidrawN direkt (Gruppenrecht bzw. udev-Regel nötig) · Windows: hid.dll/setupapi über dart:ffi ·
// Android: USB-Host über den eigenen Kanal (MainActivity) · macOS/iOS: nicht unterstützt.

import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../audio/bt_audio.dart' show n8System;

class Cm108Device {
  final String id, name;
  const Cm108Device(this.id, this.name);
}

/// Eingänge des CM108 (Bit im ersten Byte des Eingangsberichts).
const cm108Inputs = <(String, String, int)>[
  ('voldn', 'Lautstärke leiser (übliche COS-Belegung)', 0x02),
  ('volup', 'Lautstärke lauter', 0x01),
  ('play', 'Wiedergabe stumm', 0x04),
  ('rec', 'Aufnahme stumm', 0x08),
];

bool get cm108Supported => Platform.isLinux || Platform.isWindows || Platform.isAndroid;

bool _isCm(int vid, int pid) => vid == 0x0D8C || (vid == 0x1209 && pid == 0x7388);

Future<List<Cm108Device>> listCm108() async {
  try {
    if (Platform.isLinux) return _linuxList();
    if (Platform.isWindows) return _WinHid.list();
    if (Platform.isAndroid) {
      final l = await n8System.invokeMethod<List<dynamic>>('cm108List') ?? [];
      return [for (final m in l.cast<Map<dynamic, dynamic>>()) Cm108Device('${m['id']}', '${m['name']}')];
    }
  } catch (_) {}
  return [];
}

abstract class Cm108 {
  String get id;
  /// GPIO 1…4 setzen.
  Future<void> gpio(int pin, bool on);
  /// Erstes Byte des letzten Eingangsberichts (-1 = noch nichts).
  int get input;
  /// Soundkarte abgezogen bzw. nicht mehr erreichbar.
  bool get lost;
  Future<void> close();

  static Future<Cm108> open(String id) async {
    if (Platform.isLinux) return _LinuxCm108.open(id);
    if (Platform.isWindows) return _WinHid.open(id);
    if (Platform.isAndroid) return _AndroidCm108.open(id);
    throw const Cm108Exception('USB-Soundkarten-GPIO wird auf diesem Gerät nicht unterstützt');
  }
}

class Cm108Exception implements Exception {
  final String message;
  const Cm108Exception(this.message);
  @override
  String toString() => message;
}

Uint8List _report(int pin, bool on) {
  final m = 1 << (pin - 1);
  return Uint8List.fromList([0, 0, on ? m : 0, m, 0]);
}

// ------------------------------------------------------------------ Linux
List<Cm108Device> _linuxList() {
  final out = <Cm108Device>[];
  final dir = Directory('/sys/class/hidraw');
  if (!dir.existsSync()) return out;
  for (final e in dir.listSync()) {
    final n = e.path.split('/').last;
    try {
      final ue = File('${e.path}/device/uevent').readAsStringSync();
      final m = RegExp(r'HID_ID=\w+:0000([0-9A-Fa-f]{4}):0000([0-9A-Fa-f]{4})').firstMatch(ue);
      if (m == null) continue;
      final vid = int.parse(m.group(1)!, radix: 16), pid = int.parse(m.group(2)!, radix: 16);
      if (!_isCm(vid, pid)) continue;
      final name = RegExp(r'HID_NAME=(.*)').firstMatch(ue)?.group(1)?.trim() ?? 'USB-Soundkarte';
      out.add(Cm108Device('/dev/$n', '$name (/dev/$n)'));
    } catch (_) {}
  }
  out.sort((a, b) => a.id.compareTo(b.id));
  return out;
}

class _LinuxCm108 implements Cm108 {
  @override
  final String id;
  final RandomAccessFile _w;
  StreamSubscription<List<int>>? _sub;
  @override
  int input = -1;
  @override
  bool lost = false;
  _LinuxCm108(this.id, this._w);

  static Future<Cm108> open(String id) async {
    try {
      final w = await File(id).open(mode: FileMode.writeOnlyAppend);
      final c = _LinuxCm108(id, w);
      // Eingangsberichte (4 Byte) laufend lesen
      c._sub = File(id).openRead().listen((d) {
        if (d.isNotEmpty) c.input = d[d.length >= 4 ? d.length - 4 : 0];
      }, onError: (_) => c.lost = true, onDone: () => c.lost = true);
      return c;
    } on FileSystemException {
      throw Cm108Exception(File(id).existsSync()
          ? 'Kein Zugriff auf $id – udev-Regel für die Soundkarte fehlt (System → Berechtigungen)'
          : '$id nicht gefunden');
    }
  }

  @override
  Future<void> gpio(int pin, bool on) async {
    await _w.writeFrom(_report(pin, on));
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    await _w.close();
  }
}

// ------------------------------------------------------------------ Android (USB-Host, MainActivity)
class _AndroidCm108 implements Cm108 {
  @override
  final String id;
  Timer? _poll;
  @override
  int input = -1;
  @override
  bool lost = false;
  int _fails = 0;
  _AndroidCm108(this.id);

  static Future<Cm108> open(String id) async {
    final ok = await n8System.invokeMethod<bool>('cm108Open', {'id': id}) ?? false;
    if (!ok) throw const Cm108Exception('USB-Soundkarte nicht freigegeben – beim Hinweis von Android „Zulassen“ wählen');
    final c = _AndroidCm108(id);
    c._poll = Timer.periodic(const Duration(milliseconds: 40), (_) async {
      try {
        c.input = await n8System.invokeMethod<int>('cm108Input') ?? -1;
        c._fails = 0;
      } catch (_) {
        if (++c._fails > 25) c.lost = true;
      }
    });
    return c;
  }

  @override
  Future<void> gpio(int pin, bool on) async {
    final m = 1 << (pin - 1);
    await n8System.invokeMethod<bool>('cm108Gpio', {'data': on ? m : 0, 'dir': m});
  }

  @override
  Future<void> close() async {
    _poll?.cancel();
    await n8System.invokeMethod<void>('cm108Close');
  }
}

// ------------------------------------------------------------------ Windows (hid.dll, setupapi.dll)
typedef _GuidC = Void Function(Pointer<Uint8>);
typedef _GuidD = void Function(Pointer<Uint8>);
typedef _ClassDevsC = IntPtr Function(Pointer<Uint8>, Pointer<Utf16>, IntPtr, Uint32);
typedef _ClassDevsD = int Function(Pointer<Uint8>, Pointer<Utf16>, int, int);
typedef _EnumIfC = Int32 Function(IntPtr, Pointer<Void>, Pointer<Uint8>, Uint32, Pointer<Uint8>);
typedef _EnumIfD = int Function(int, Pointer<Void>, Pointer<Uint8>, int, Pointer<Uint8>);
typedef _DetailC = Int32 Function(IntPtr, Pointer<Uint8>, Pointer<Uint8>, Uint32, Pointer<Uint32>, Pointer<Void>);
typedef _DetailD = int Function(int, Pointer<Uint8>, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>);
typedef _DestroyC = Int32 Function(IntPtr);
typedef _DestroyD = int Function(int);
typedef _CreateC = IntPtr Function(Pointer<Utf16>, Uint32, Uint32, Pointer<Void>, Uint32, Uint32, IntPtr);
typedef _CreateD = int Function(Pointer<Utf16>, int, int, Pointer<Void>, int, int, int);
typedef _HandleC = Int32 Function(IntPtr);
typedef _HandleD = int Function(int);
typedef _AttrC = Uint8 Function(IntPtr, Pointer<Uint8>);
typedef _AttrD = int Function(int, Pointer<Uint8>);
typedef _BufC = Uint8 Function(IntPtr, Pointer<Uint8>, Uint32);
typedef _BufD = int Function(int, Pointer<Uint8>, int);

class _WinHid implements Cm108 {
  @override
  final String id;
  final int _h;
  Timer? _poll;
  @override
  int input = -1;
  @override
  bool lost = false;
  int _fails = 0;
  _WinHid(this.id, this._h);

  static final _hid = DynamicLibrary.open('hid.dll');
  static final _setup = DynamicLibrary.open('setupapi.dll');
  static final _k32 = DynamicLibrary.open('kernel32.dll');
  static final _getGuid = _hid.lookupFunction<_GuidC, _GuidD>('HidD_GetHidGuid');
  static final _classDevs = _setup.lookupFunction<_ClassDevsC, _ClassDevsD>('SetupDiGetClassDevsW');
  static final _enumIf = _setup.lookupFunction<_EnumIfC, _EnumIfD>('SetupDiEnumDeviceInterfaces');
  static final _detail = _setup.lookupFunction<_DetailC, _DetailD>('SetupDiGetDeviceInterfaceDetailW');
  static final _destroy = _setup.lookupFunction<_DestroyC, _DestroyD>('SetupDiDestroyDeviceInfoList');
  static final _create = _k32.lookupFunction<_CreateC, _CreateD>('CreateFileW');
  static final _closeH = _k32.lookupFunction<_HandleC, _HandleD>('CloseHandle');
  static final _attr = _hid.lookupFunction<_AttrC, _AttrD>('HidD_GetAttributes');
  static final _product = _hid.lookupFunction<_BufC, _BufD>('HidD_GetProductString');
  static final _setOut = _hid.lookupFunction<_BufC, _BufD>('HidD_SetOutputReport');
  static final _getIn = _hid.lookupFunction<_BufC, _BufD>('HidD_GetInputReport');

  static int _openPath(String path, {bool rw = true}) {
    final p = path.toNativeUtf16();
    try {
      // GENERIC_READ|GENERIC_WRITE (bzw. 0 nur zum Abfragen), FILE_SHARE_READ|WRITE, OPEN_EXISTING
      return _create(p, rw ? 0xC0000000 : 0, 3, nullptr, 3, 0, 0);
    } finally {
      malloc.free(p);
    }
  }

  static List<Cm108Device> list() {
    final out = <Cm108Device>[];
    final guid = calloc<Uint8>(16);
    final ifd = calloc<Uint8>(32); // SP_DEVICE_INTERFACE_DATA (x64: 32 Byte)
    final req = calloc<Uint32>();
    try {
      _getGuid(guid);
      final set = _classDevs(guid, nullptr, 0, 0x02 | 0x10); // DIGCF_PRESENT | DIGCF_DEVICEINTERFACE
      if (set == -1) return out;
      try {
        for (var i = 0; i < 256; i++) {
          ifd.cast<Uint32>().value = 32;
          if (_enumIf(set, nullptr, guid, i, ifd) == 0) break;
          _detail(set, ifd, nullptr, 0, req, nullptr);
          final size = req.value;
          if (size < 8) continue;
          final det = calloc<Uint8>(size);
          try {
            det.cast<Uint32>().value = 8; // cbSize von SP_DEVICE_INTERFACE_DETAIL_DATA_W (x64)
            if (_detail(set, ifd, det, size, req, nullptr) == 0) continue;
            final path = (det + 4).cast<Utf16>().toDartString();
            final h = _openPath(path, rw: false);
            if (h == -1 || h == 0) continue;
            try {
              final a = calloc<Uint8>(12);
              try {
                a.cast<Uint32>().value = 12;
                if (_attr(h, a) == 0) continue;
                final vid = (a + 4).cast<Uint16>().value, pid = (a + 6).cast<Uint16>().value;
                if (!_isCm(vid, pid)) continue;
                final nb = calloc<Uint8>(256);
                try {
                  final name = _product(h, nb, 256) != 0 ? nb.cast<Utf16>().toDartString() : 'USB-Soundkarte';
                  // eine Soundkarte meldet oft mehrere HID-Schnittstellen – nur die mit Ein-/Ausgabeberichten zählt;
                  // gleiche Namen bekommen eine Nummer
                  out.add(Cm108Device(path, '${name.trim().isEmpty ? 'USB-Soundkarte' : name.trim()} (${vid.toRadixString(16).padLeft(4, '0')}:${pid.toRadixString(16).padLeft(4, '0')})'));
                } finally {
                  calloc.free(nb);
                }
              } finally {
                calloc.free(a);
              }
            } finally {
              _closeH(h);
            }
          } finally {
            calloc.free(det);
          }
        }
      } finally {
        _destroy(set);
      }
    } finally {
      calloc.free(guid);
      calloc.free(ifd);
      calloc.free(req);
    }
    return out;
  }

  static Future<Cm108> open(String id) async {
    final h = _openPath(id);
    if (h == -1 || h == 0) throw const Cm108Exception('USB-Soundkarte lässt sich nicht öffnen');
    final c = _WinHid(id, h);
    c._poll = Timer.periodic(const Duration(milliseconds: 40), (_) {
      final b = calloc<Uint8>(5);
      try {
        if (_getIn(h, b, 5) != 0) {
          c.input = b[1];
          c._fails = 0;
        } else if (++c._fails > 50) {
          c.lost = true; // Soundkarte abgezogen
        }
      } finally {
        calloc.free(b);
      }
    });
    return c;
  }

  @override
  Future<void> gpio(int pin, bool on) async {
    final r = _report(pin, on);
    final b = calloc<Uint8>(r.length);
    try {
      b.asTypedList(r.length).setAll(0, r);
      _setOut(_h, b, r.length);
    } finally {
      calloc.free(b);
    }
  }

  @override
  Future<void> close() async {
    _poll?.cancel();
    _closeH(_h);
  }
}
