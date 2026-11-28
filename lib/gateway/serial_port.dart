// Serielle Schnittstelle (COM-Port) nur für Steuerleitungen: PTT über RTS/DTR setzen, Squelch über CTS/DSR/DCD/RI
// lesen. Direkt über das Betriebssystem (dart:ffi) – Linux/macOS mit ioctl(TIOCMGET/TIOCMBIS/TIOCMBIC), Windows mit
// EscapeCommFunction/GetCommModemStatus. Kein Datenverkehr, keine Baudrate nötig.

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Steuerleitungen.
enum SerialLine { rts, dtr, cts, dsr, dcd, ri }

String serialLineName(SerialLine l) => switch (l) {
      SerialLine.rts => 'RTS',
      SerialLine.dtr => 'DTR',
      SerialLine.cts => 'CTS',
      SerialLine.dsr => 'DSR',
      SerialLine.dcd => 'DCD',
      SerialLine.ri => 'RI',
    };

/// Verfügbare serielle Schnittstellen (Pfad bzw. COMx).
Future<List<String>> listSerialPorts() async {
  try {
    if (Platform.isWindows) {
      final r = await Process.run('reg', ['query', r'HKLM\HARDWARE\DEVICEMAP\SERIALCOMM']);
      final out = <String>{};
      for (final m in RegExp(r'(COM\d+)', caseSensitive: false).allMatches('${r.stdout}')) {
        out.add(m.group(1)!.toUpperCase());
      }
      final l = out.toList()..sort((a, b) => int.parse(a.substring(3)).compareTo(int.parse(b.substring(3))));
      return l;
    }
    if (Platform.isLinux || Platform.isMacOS) {
      final dev = Directory('/dev');
      final re = Platform.isMacOS ? RegExp(r'^cu\.') : RegExp(r'^tty(USB|ACM|S|AMA|THS|XRUSB)\d+$');
      final names = dev.listSync().map((e) => e.path.split('/').last).where(re.hasMatch).toList()
        ..sort((a, b) {
          // USB-Adapter zuerst, dann eingebaute
          int rank(String n) => n.contains('USB') || n.contains('ACM') || n.contains('usb') ? 0 : 1;
          final c = rank(a).compareTo(rank(b));
          return c != 0 ? c : a.compareTo(b);
        });
      // ttyS0…ttyS31 gibt es unter Linux fast immer – nur die ersten vier anbieten
      return [
        for (final n in names)
          if (!RegExp(r'^ttyS([4-9]|\d\d)$').hasMatch(n)) '/dev/$n',
      ];
    }
  } catch (_) {}
  return [];
}

/// Geöffneter Port. [open] wirft bei Fehlern eine [SerialException].
abstract class SerialPort {
  String get path;
  void set(SerialLine line, bool on);
  /// Zustand der Eingangsleitungen (CTS, DSR, DCD, RI) oder null bei Lesefehler.
  Map<SerialLine, bool>? inputs();
  void close();

  static SerialPort open(String path) {
    if (Platform.isWindows) return _WinSerial(path);
    if (Platform.isLinux || Platform.isMacOS) return _PosixSerial(path);
    throw const SerialException('COM-Port wird auf diesem Gerät nicht unterstützt');
  }
}

class SerialException implements Exception {
  final String message;
  const SerialException(this.message);
  @override
  String toString() => message;
}

// ------------------------------------------------------------------ Linux / macOS
typedef _OpenC = Int32 Function(Pointer<Utf8>, Int32);
typedef _OpenD = int Function(Pointer<Utf8>, int);
typedef _CloseC = Int32 Function(Int32);
typedef _CloseD = int Function(int);
typedef _IoctlC = Int32 Function(Int32, UnsignedLong, VarArgs<(Pointer<Int32>,)>);
typedef _IoctlD = int Function(int, int, Pointer<Int32>);

class _PosixSerial implements SerialPort {
  @override
  final String path;
  late final int _fd;
  static final _libc = DynamicLibrary.process();
  static final _open = _libc.lookupFunction<_OpenC, _OpenD>('open');
  static final _close = _libc.lookupFunction<_CloseC, _CloseD>('close');
  static final _ioctl = _libc.lookupFunction<_IoctlC, _IoctlD>('ioctl');

  static final bool _mac = Platform.isMacOS;
  static int get _oRdwrNoctty => 2 | (_mac ? 0x20000 : 0x100) | (_mac ? 0x4 : 0x800); // O_RDWR|O_NOCTTY|O_NONBLOCK
  static int get _tiocmget => _mac ? 0x4004746a : 0x5415;
  static int get _tiocmbis => _mac ? 0x8004746c : 0x5416;
  static int get _tiocmbic => _mac ? 0x8004746b : 0x5417;
  static const _bits = {
    SerialLine.dtr: 0x002,
    SerialLine.rts: 0x004,
    SerialLine.cts: 0x020,
    SerialLine.dcd: 0x040,
    SerialLine.ri: 0x080,
    SerialLine.dsr: 0x100,
  };

  _PosixSerial(this.path) {
    final p = path.toNativeUtf8();
    try {
      _fd = _open(p, _oRdwrNoctty);
    } finally {
      malloc.free(p);
    }
    if (_fd < 0) {
      throw SerialException(File(path).existsSync()
          ? 'Kein Zugriff auf $path – Benutzer in die Gruppe „${_mac ? 'wheel' : 'dialout'}“ aufnehmen (Berechtigungen)'
          : '$path nicht gefunden');
    }
  }

  @override
  void set(SerialLine line, bool on) {
    final v = calloc<Int32>()..value = _bits[line]!;
    try {
      _ioctl(_fd, on ? _tiocmbis : _tiocmbic, v);
    } finally {
      calloc.free(v);
    }
  }

  @override
  Map<SerialLine, bool>? inputs() {
    final v = calloc<Int32>();
    try {
      if (_ioctl(_fd, _tiocmget, v) < 0) return null;
      final s = v.value;
      return {for (final l in [SerialLine.cts, SerialLine.dsr, SerialLine.dcd, SerialLine.ri]) l: s & _bits[l]! != 0};
    } finally {
      calloc.free(v);
    }
  }

  @override
  void close() => _close(_fd);
}

// ------------------------------------------------------------------ Windows
typedef _CreateFileC = IntPtr Function(Pointer<Utf16>, Uint32, Uint32, Pointer<Void>, Uint32, Uint32, IntPtr);
typedef _CreateFileD = int Function(Pointer<Utf16>, int, int, Pointer<Void>, int, int, int);
typedef _EscapeC = Int32 Function(IntPtr, Uint32);
typedef _EscapeD = int Function(int, int);
typedef _ModemC = Int32 Function(IntPtr, Pointer<Uint32>);
typedef _ModemD = int Function(int, Pointer<Uint32>);
typedef _CloseHC = Int32 Function(IntPtr);
typedef _CloseHD = int Function(int);

class _WinSerial implements SerialPort {
  @override
  final String path;
  late final int _h;
  static final _k32 = DynamicLibrary.open('kernel32.dll');
  static final _create = _k32.lookupFunction<_CreateFileC, _CreateFileD>('CreateFileW');
  static final _escape = _k32.lookupFunction<_EscapeC, _EscapeD>('EscapeCommFunction');
  static final _modem = _k32.lookupFunction<_ModemC, _ModemD>('GetCommModemStatus');
  static final _closeH = _k32.lookupFunction<_CloseHC, _CloseHD>('CloseHandle');

  _WinSerial(this.path) {
    final p = '\\\\.\\$path'.toNativeUtf16();
    try {
      // GENERIC_READ | GENERIC_WRITE, kein Teilen, OPEN_EXISTING
      _h = _create(p, 0x80000000 | 0x40000000, 0, nullptr, 3, 0, 0);
    } finally {
      malloc.free(p);
    }
    if (_h == -1 || _h == 0) throw SerialException('$path lässt sich nicht öffnen (belegt oder nicht vorhanden)');
  }

  @override
  void set(SerialLine line, bool on) {
    final f = switch (line) {
      SerialLine.rts => on ? 3 : 4, // SETRTS / CLRRTS
      SerialLine.dtr => on ? 5 : 6, // SETDTR / CLRDTR
      _ => 0,
    };
    if (f != 0) _escape(_h, f);
  }

  @override
  Map<SerialLine, bool>? inputs() {
    final v = calloc<Uint32>();
    try {
      if (_modem(_h, v) == 0) return null;
      final s = v.value;
      return {
        SerialLine.cts: s & 0x10 != 0,
        SerialLine.dsr: s & 0x20 != 0,
        SerialLine.ri: s & 0x40 != 0,
        SerialLine.dcd: s & 0x80 != 0,
      };
    } finally {
      calloc.free(v);
    }
  }

  @override
  void close() => _closeH(_h);
}
