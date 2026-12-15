// Kuando Busylight (Plenom) – USB-HID-Statuslicht mit Lautsprecher (1.79.0).
//
// Protokoll (64-Byte-Ausgabebericht, ohne Report-ID; unter Linux/Windows mit führender 0 = 65 Byte):
//   Byte 0…55  7 Schritte zu je 8 Byte:
//              [OpCode<<4 | Operand, Wiederholung, Rot, Grün, Blau (je 0…100 = PWM in %), An-Zeit, Aus-Zeit (je 0,1 s),
//               Ton: Bit 7 = Ton übernehmen, Bit 6…3 = Klingelton (0 = aus), Bit 2…0 = Lautstärke 0…7]
//              OpCodes: 1 = Sprung zu Schritt <Operand> (Licht), 2 = Reset, 4 = Boot, 8 = Keep-alive (Operand = s)
//   Byte 56…63 Fuß: Empfindlichkeit, Zeitlimit, Auslöser, 0xFF 0xFF 0xFF, Prüfsumme (Summe Byte 0…61, 16 Bit, Big-Endian)
// Ohne Keep-alive geht das Licht nach dem Zeitlimit aus („quiesce“) – der Client schickt alle 10 s einen (Limit 15 s).
// Klingeltöne laufen in Schleife, bis ein Bericht mit gesetztem Bit 7 und Ton 0 kommt.
//
// Modelle: Busylight Alpha (27BB:3BCA/3BCB/3BCE, alt 04D8:F848) und Omega (27BB:3BCD/3BCF); beide mit Ton.
// Zugriff: Linux /dev/hidrawN (udev-Regel, System → Berechtigungen) · Windows hid.dll/setupapi über dart:ffi.
//
// Alles bis „Geräte“ ist reine Logik und ohne Gerät getestet (test/busylight_test.dart).

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'device_led.dart';

/// Bekannte Busylight-Modelle (VID, PID) → Name.
const busylightIds = <(int, int), String>{
  (0x04D8, 0xF848): 'Busylight Alpha',
  (0x27BB, 0x3BCA): 'Busylight Alpha',
  (0x27BB, 0x3BCB): 'Busylight Alpha',
  (0x27BB, 0x3BCE): 'Busylight Alpha',
  (0x27BB, 0x3BCD): 'Busylight Omega',
  (0x27BB, 0x3BCF): 'Busylight Omega',
};

String? busylightModel(int vid, int pid) => busylightIds[(vid, pid)];

/// Klingeltöne des Busylight (ID, Bezeichnung, Nummer im Gerät).
const busylightTones = <(String, String, int)>[
  ('off', 'kein Ton', 0),
  ('openoffice', 'Büro (OpenOffice)', 1),
  ('quiet', 'Leise (Quiet)', 2),
  ('funky', 'Funky', 3),
  ('fairytale', 'Märchen (FairyTale)', 4),
  ('train', 'Kuando-Zug', 5),
  ('nordic', 'Telefon nordisch', 6),
  ('original', 'Telefon klassisch', 7),
  ('pickmeup', 'Telefon Pick-me-up', 8),
  ('buzz', 'Summer (Buzz)', 11),
];

int busylightToneNo(String id) => busylightTones.firstWhere((t) => t.$1 == id, orElse: () => busylightTones.first).$3;
String busylightToneLabel(String id) => busylightTones.firstWhere((t) => t.$1 == id, orElse: () => busylightTones.first).$2;

/// Zustände, die das Licht zeigt (ID, Bezeichnung, Einstellungs-Schlüssel) – wie die Status-LED plus „Nachricht“.
const busylightStates = <(String, String, String)>[
  ('tx', 'Senden (TX)', 'blTx'),
  ('rx', 'Empfang (RX)', 'blRx'),
  ('idle', 'Bereit', 'blIdle'),
  ('unread', 'Ungelesene Nachricht', 'blUnread'),
  ('connecting', 'Verbindet …', 'blConnect'),
  ('offline', 'Getrennt', 'blOffline'),
];

/// Ereignisse mit Ton (ID, Bezeichnung, Einstellungs-Schlüssel).
const busylightEvents = <(String, String, String)>[
  ('pm', 'Private Nachricht', 'blSndPm'),
  ('chat', 'Nachricht im Raum', 'blSndChat'),
  ('rx', 'Empfang beginnt', 'blSndRx'),
  ('lost', 'Verbindung verloren', 'blSndLost'),
  ('online', 'Verbunden', 'blSndOnline'),
];

/// Werkseinstellung (Licht als „Farbe:Muster“ wie bei der Status-LED, Ton als „ton:Sekunden“).
const busylightDefaults = <String, String>{
  'blTx': 'red:on',
  'blRx': 'yellow:on',
  'blIdle': 'green:on',
  'blUnread': 'blue:blink',
  'blConnect': 'yellow:blink',
  'blOffline': 'off:on',
  'blSndPm': 'quiet:2',
  'blSndChat': 'off:1',
  'blSndRx': 'off:1',
  'blSndLost': 'buzz:1',
  'blSndOnline': 'off:1',
};

/// Ton eines Ereignisses: Klingelton + Dauer in Sekunden (1…10).
class BusylightSound {
  final String tone;
  final int seconds;
  const BusylightSound(this.tone, this.seconds);
  static const off = BusylightSound('off', 1);

  factory BusylightSound.parse(String s) {
    final p = s.split(':');
    final t = busylightTones.any((e) => e.$1 == p[0]) ? p[0] : 'off';
    final sec = p.length > 1 ? int.tryParse(p[1]) ?? 1 : 1;
    return BusylightSound(t, sec.clamp(1, 10));
  }

  bool get isOff => tone == 'off';
  int get number => busylightToneNo(tone);
  @override
  String toString() => '$tone:$seconds';
  String get label => isOff ? 'kein Ton' : '${busylightToneLabel(tone)} · $seconds s';
}

/// Zustand für das Licht. Ungelesene Nachrichten zeigen sich nur in Ruhe (bereit).
String busylightStateOf({required bool tx, required bool rx, required bool online, required bool connecting, int unread = 0}) {
  if (tx) return 'tx';
  if (rx) return 'rx';
  if (online) return unread > 0 ? 'unread' : 'idle';
  if (connecting) return 'connecting';
  return 'offline';
}

String busylightKeyOf(String state) => busylightStates.firstWhere((e) => e.$1 == state, orElse: () => busylightStates.last).$3;

/// 0…255 → 0…100 (PWM des Geräts), mit Helligkeit in Prozent.
int busylightPwm(int v, int brightness) => ((v.clamp(0, 255) * brightness.clamp(0, 100)) / 255).round().clamp(0, 100);

/// 64-Byte-Bericht: Licht [spec] mit [brightness] %, optional Ton ([tone] Nummer, [volume] 0…7, [sound] = Tonfeld
/// übernehmen – ohne bleibt ein laufender Ton unverändert).
Uint8List busylightFrame(LedSpec spec, {int brightness = 100, bool sound = false, int tone = 0, int volume = 0}) {
  final b = Uint8List(64);
  b[0] = 0x10; // Sprung zu Schritt 0 = Licht dauerhaft wiederholen
  if (!spec.isOff) {
    b[2] = busylightPwm(spec.r, brightness);
    b[3] = busylightPwm(spec.g, brightness);
    b[4] = busylightPwm(spec.b, brightness);
    if (spec.offMs > 0) {
      b[5] = (spec.onMs / 100).round().clamp(1, 255);
      b[6] = (spec.offMs / 100).round().clamp(1, 255);
    }
  }
  if (sound) b[7] = 0x80 | ((tone & 0x0F) << 3) | (volume.clamp(0, 7));
  return _footer(b);
}

/// Keep-alive: Licht und Ton laufen weiter, das Zeitlimit beginnt neu ([seconds] 1…15).
Uint8List busylightKeepAlive([int seconds = 15]) {
  final b = Uint8List(64);
  b[0] = 0x80 | (seconds.clamp(1, 15));
  return _footer(b);
}

Uint8List _footer(Uint8List b) {
  b[59] = 0xFF;
  b[60] = 0xFF;
  b[61] = 0xFF;
  var sum = 0;
  for (var i = 0; i < 62; i++) {
    sum += b[i];
  }
  b[62] = (sum >> 8) & 0xFF;
  b[63] = sum & 0xFF;
  return b;
}

/// Kurzbeschreibung eines Berichts (für Protokoll/Diagnose): „R100 G0 B0 · 5/5 · Ton 2 Vol 4“.
String busylightDescribe(Uint8List f) {
  if (f[0] & 0xF0 == 0x80) return 'Keep-alive ${f[0] & 0x0F} s';
  final parts = ['R${f[2]} G${f[3]} B${f[4]}', if (f[6] > 0) 'blinkt ${f[5]}/${f[6]}'];
  if (f[7] & 0x80 != 0) parts.add((f[7] >> 3) & 0x0F == 0 ? 'Ton aus' : 'Ton ${(f[7] >> 3) & 0x0F} Vol ${f[7] & 7}');
  return parts.join(' · ');
}

// ------------------------------------------------------------------ Geräte

bool get busylightSupported => Platform.isLinux || Platform.isWindows;

class BusylightDevice {
  final String id, name;
  const BusylightDevice(this.id, this.name);
}

class BusylightException implements Exception {
  final String message;
  const BusylightException(this.message);
  @override
  String toString() => message;
}

/// Angeschlossene Busylights. [denied] sammelt (Linux) gefundene Geräte ohne Schreibrecht.
Future<List<BusylightDevice>> listBusylights({List<String>? denied}) async {
  try {
    if (Platform.isLinux) return _linuxList(denied);
    if (Platform.isWindows) return _WinBusylight.list();
  } catch (_) {}
  return [];
}

abstract class BusylightPort {
  String get id;

  /// 64-Byte-Bericht senden; false = Gerät weg.
  bool send(Uint8List frame);
  void close();

  static BusylightPort open(String id) {
    if (Platform.isLinux) return _LinuxBusylight.open(id);
    if (Platform.isWindows) return _WinBusylight.open(id);
    throw const BusylightException('Busylight wird auf diesem Gerät nicht unterstützt');
  }
}

Uint8List _withReportId(Uint8List f) => Uint8List(65)..setRange(1, 65, f);

// ------------------------------------------------------------------ Linux
List<BusylightDevice> _linuxList(List<String>? denied) {
  final out = <BusylightDevice>[];
  final dir = Directory('/sys/class/hidraw');
  if (!dir.existsSync()) return out;
  for (final e in dir.listSync()) {
    final n = e.path.split('/').last;
    try {
      final ue = File('${e.path}/device/uevent').readAsStringSync();
      final m = RegExp(r'HID_ID=\w+:0000([0-9A-Fa-f]{4}):0000([0-9A-Fa-f]{4})').firstMatch(ue);
      if (m == null) continue;
      final model = busylightModel(int.parse(m.group(1)!, radix: 16), int.parse(m.group(2)!, radix: 16));
      if (model == null) continue;
      out.add(BusylightDevice('/dev/$n', '$model (/dev/$n)'));
    } catch (_) {}
  }
  out.sort((a, b) => a.id.compareTo(b.id));
  if (denied != null) {
    for (final d in out) {
      try {
        File(d.id).openSync(mode: FileMode.writeOnlyAppend).closeSync();
      } catch (_) {
        denied.add(d.id);
      }
    }
  }
  return out;
}

class _LinuxBusylight implements BusylightPort {
  @override
  final String id;
  final RandomAccessFile _w;
  _LinuxBusylight(this.id, this._w);

  static BusylightPort open(String id) {
    try {
      return _LinuxBusylight(id, File(id).openSync(mode: FileMode.writeOnlyAppend));
    } on FileSystemException {
      throw BusylightException(File(id).existsSync()
          ? 'Kein Zugriff auf $id – udev-Regel für das Busylight fehlt (System → Berechtigungen)'
          : '$id nicht gefunden');
    }
  }

  @override
  bool send(Uint8List frame) {
    try {
      _w.writeFromSync(_withReportId(frame));
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void close() {
    try {
      _w.closeSync();
    } catch (_) {}
  }
}

// ------------------------------------------------------------------ Windows (hid.dll, setupapi.dll, kernel32.dll)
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
typedef _WriteC = Int32 Function(IntPtr, Pointer<Uint8>, Uint32, Pointer<Uint32>, Pointer<Void>);
typedef _WriteD = int Function(int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>);

class _WinBusylight implements BusylightPort {
  @override
  final String id;
  final int _h;
  _WinBusylight(this.id, this._h);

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
  static final _write = _k32.lookupFunction<_WriteC, _WriteD>('WriteFile');
  static final _attr = _hid.lookupFunction<_AttrC, _AttrD>('HidD_GetAttributes');
  static final _setOut = _hid.lookupFunction<_BufC, _BufD>('HidD_SetOutputReport');

  static int _openPath(String path, {bool rw = true}) {
    final p = path.toNativeUtf16();
    try {
      // GENERIC_READ|GENERIC_WRITE (bzw. 0 nur zum Abfragen), FILE_SHARE_READ|WRITE, OPEN_EXISTING
      return _create(p, rw ? 0xC0000000 : 0, 3, nullptr, 3, 0, 0);
    } finally {
      malloc.free(p);
    }
  }

  static List<BusylightDevice> list() {
    final out = <BusylightDevice>[];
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
            final a = calloc<Uint8>(12);
            try {
              a.cast<Uint32>().value = 12;
              if (_attr(h, a) == 0) continue;
              final model = busylightModel((a + 4).cast<Uint16>().value, (a + 6).cast<Uint16>().value);
              if (model != null) out.add(BusylightDevice(path, model));
            } finally {
              calloc.free(a);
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
    // mehrere gleiche Modelle durchnummerieren
    final seen = <String, int>{};
    return [
      for (final d in out)
        BusylightDevice(d.id, (seen[d.name] = (seen[d.name] ?? 0) + 1) > 1 ? '${d.name} ${seen[d.name]}' : d.name),
    ];
  }

  static BusylightPort open(String id) {
    final h = _openPath(id);
    if (h == -1 || h == 0) throw const BusylightException('Busylight lässt sich nicht öffnen (von einem anderen Programm belegt?)');
    return _WinBusylight(id, h);
  }

  @override
  bool send(Uint8List frame) {
    final r = _withReportId(frame);
    final b = calloc<Uint8>(r.length);
    final n = calloc<Uint32>();
    try {
      b.asTypedList(r.length).setAll(0, r);
      // Interrupt-OUT (wie hidapi); manche Treiber wollen den Steuerkanal
      if (_write(_h, b, r.length, n, nullptr) != 0 && n.value == r.length) return true;
      return _setOut(_h, b, r.length) != 0;
    } finally {
      calloc.free(b);
      calloc.free(n);
    }
  }

  @override
  void close() => _closeH(_h);
}
