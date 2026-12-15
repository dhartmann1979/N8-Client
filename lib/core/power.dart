// Ruhezustand verhindern, solange der Client verbunden ist – der Bildschirm darf trotzdem ausgehen.
// • Windows: SetThreadExecutionState(ES_CONTINUOUS | ES_SYSTEM_REQUIRED) – System bleibt wach, Monitor darf aus
// • macOS:   IOPMAssertion „PreventUserIdleSystemSleep“ – kein Ruhezustand bei Inaktivität, Display darf aus
// • Linux:   systemd-inhibit --what=sleep (blockiert automatisches Schlafen), Bildschirm darf aus
// • Android: Vordergrunddienst mit Wake-Lock und WLAN-Sperre (background.dart)
// • iOS:     Hintergrund-Audio hält die App aktiv, auch bei gesperrtem Bildschirm

import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

typedef _SetStateC = Uint32 Function(Uint32);
typedef _SetStateDart = int Function(int);

class SleepGuard {
  bool active = false;
  String detail = '';
  Process? _inhibit;
  int _macId = 0;

  Future<void> set(bool on) async {
    if (on == active) return;
    try {
      if (Platform.isWindows) {
        _windows(on);
      } else if (Platform.isMacOS) {
        _mac(on);
      } else if (Platform.isLinux) {
        await _linux(on);
      } else {
        detail = Platform.isAndroid ? 'Android: Vordergrunddienst mit Wake-Lock' : 'iOS: Hintergrund-Audio';
      }
      active = on;
    } catch (e) {
      detail = 'nicht möglich: $e';
      active = false;
    }
  }

  void _windows(bool on) {
    const esContinuous = 0x80000000, esSystemRequired = 0x00000001;
    final k32 = DynamicLibrary.open('kernel32.dll');
    final f = k32.lookupFunction<_SetStateC, _SetStateDart>('SetThreadExecutionState');
    f(on ? (esContinuous | esSystemRequired) : esContinuous);
    detail = on ? 'Windows: Ruhezustand blockiert, Bildschirm darf aus' : '';
  }

  void _mac(bool on) {
    final iokit = DynamicLibrary.open('/System/Library/Frameworks/IOKit.framework/IOKit');
    if (!on) {
      if (_macId != 0) {
        iokit.lookupFunction<Int32 Function(Uint32), int Function(int)>('IOPMAssertionRelease')(_macId);
        _macId = 0;
      }
      detail = '';
      return;
    }
    final cf = DynamicLibrary.open('/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation');
    final mk = cf.lookupFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Uint32),
        Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, int)>('CFStringCreateWithCString');
    final create = iokit.lookupFunction<Int32 Function(Pointer<Void>, Uint32, Pointer<Void>, Pointer<Uint32>),
        int Function(Pointer<Void>, int, Pointer<Void>, Pointer<Uint32>)>('IOPMAssertionCreateWithName');
    const utf8Enc = 0x08000100, levelOn = 255;
    final t = 'PreventUserIdleSystemSleep'.toNativeUtf8();
    final n = 'N8 Client: FRN-Verbindung aktiv'.toNativeUtf8();
    final id = calloc<Uint32>();
    try {
      final r = create(mk(nullptr, t, utf8Enc), levelOn, mk(nullptr, n, utf8Enc), id);
      if (r != 0) throw 'IOKit-Fehler $r';
      _macId = id.value;
      detail = 'macOS: Ruhezustand blockiert, Bildschirm darf aus';
    } finally {
      calloc.free(t);
      calloc.free(n);
      calloc.free(id);
    }
  }

  Future<void> _linux(bool on) async {
    if (!on) {
      _inhibit?.kill();
      _inhibit = null;
      detail = '';
      return;
    }
    if (_inhibit != null) return; // 1.78.0: läuft schon – kein zweiter Sperr-Prozess
    // 1.78.0: „tail --pid“ endet mit dem Client. Bis 1.77 lief „sleep infinity“ nach einem Absturz weiter, und der
    // Rechner konnte bis zum Neustart nicht mehr in den Ruhezustand.
    _inhibit = await Process.start('systemd-inhibit', [
      '--what=sleep',
      '--who=N8 Client',
      '--why=FRN-Verbindung aktiv',
      '--mode=block',
      'tail',
      '--pid=$pid',
      '-f',
      '/dev/null',
    ]);
    final proc = _inhibit!;
    unawaited(proc.exitCode.then((_) {
      if (identical(_inhibit, proc)) _inhibit = null;
    }));
    detail = 'Linux: Ruhezustand über systemd-inhibit blockiert, Bildschirm darf aus';
  }
}
