// Gateway: ein Funkgerät hängt an der Soundkarte. Empfang aus FRN → Funkgerät tasten (PTT) und über die Soundkarte
// ausgeben; Squelch des Funkgeräts öffnet (COS) → Ton von der Soundkarte nach FRN senden. PTT und Squelch über
// COM-Port (RTS/DTR bzw. CTS/DSR/DCD/RI), CM108/CM119-GPIO oder – als Notlösung – VOX (Pegel am Eingang).

import 'dart:async';

import '../core/app_controller.dart';
import 'cm108.dart';
import 'serial_port.dart';

class Gateway {
  final AppController app;
  Gateway(this.app);

  SerialPort? _serial;
  Cm108? _cm;
  Timer? _poll, _tail, _radioTimeout;

  /// Interface geöffnet (bei VOX immer true).
  bool ready = false;
  String error = '';

  /// Squelch offen (entprellt) bzw. Rohzustand der Leitung/des Pegels.
  bool cos = false, cosRaw = false;

  /// Funkgerät getastet.
  bool radioPtt = false;

  /// Pegel am Eingang (dBFS, ungeregelt) – für die VOX.
  double level = -90;

  DateTime _rawSince = DateTime(2000), _pttOffAt = DateTime(2000);

  bool get enabled => app.settings.opMode != 'client';

  /// Keine Squelch-Leitung gewählt (Interface „ohne Steuerleitung“ oder Squelch „keine“).
  bool get noCosLine {
    final s = app.settings;
    return s.gwIf == 'vox' || (s.gwIf == 'serial' && s.gwCosLine == 'none') || (s.gwIf == 'cm108' && s.gwCmCos == 'none');
  }

  /// Squelch über den Pegel (VOX) statt über eine Leitung – nur, wenn die VOX eingeschaltet ist (Standard: aus).
  bool get usesVox => app.settings.gwVox && noCosLine;

  String get ifName {
    final s = app.settings;
    return switch (s.gwIf) {
      'serial' => s.gwPort.isEmpty ? 'COM-Port' : s.gwPort,
      'cm108' => s.gwHidName.isEmpty ? 'USB-Soundkarte' : s.gwHidName,
      _ => s.gwVox ? 'VOX' : 'ohne Steuerleitung',
    };
  }

  /// Interface nach den Einstellungen (neu) öffnen.
  Future<void> start() async {
    if (app.demo) return; // Vorführung: Zustände kommen aus main.dart
    await stop();
    if (!enabled) return;
    await _openIo(log: true);
    _poll = Timer.periodic(const Duration(milliseconds: 20), (_) => _tick());
    app.notify();
  }

  int _ioFails = 0;
  DateTime _lastTry = DateTime(2000);

  Future<void> _openIo({bool log = false}) async {
    final s = app.settings;
    _lastTry = DateTime.now();
    _ioFails = 0;
    try {
      _closeIo();
      if (s.gwIf == 'serial') {
        if (s.gwPort.isEmpty) throw const SerialException('Kein COM-Port gewählt');
        _serial = SerialPort.open(s.gwPort);
      } else if (s.gwIf == 'cm108') {
        if (s.gwHid.isEmpty) throw const Cm108Exception('Keine USB-Soundkarte gewählt');
        _cm = await Cm108.open(s.gwHid);
      }
      final was = ready;
      ready = true;
      error = '';
      await _writePtt(radioPtt);
      if (log || !was) app.log.info('Gateway: $ifName bereit (PTT ${_pttDesc()}, Squelch ${_cosDesc()})');
    } catch (e) {
      final was = ready || error.isEmpty;
      ready = false;
      error = '$e';
      if (log || was) app.log.warn('Gateway: $error');
    }
    app.notify();
  }

  void _closeIo() {
    try {
      _serial?.close();
    } catch (_) {}
    final cm = _cm;
    if (cm != null) unawaited(cm.close().catchError((_) {}));
    _serial = null;
    _cm = null;
  }

  /// Interface abgezogen: Squelch zu, nach FRN nicht mehr senden, alle 5 s neu versuchen.
  void _lost(String why) {
    if (!ready) return;
    ready = false;
    error = '$why – neuer Versuch alle 5 s';
    app.log.warn('Gateway: $error');
    _closeIo();
    if (cos) {
      cos = cosRaw = false;
      app.gatewayCos(false);
    }
    app.notify();
  }

  Future<void> stop() async {
    _poll?.cancel();
    _tail?.cancel();
    _radioTimeout?.cancel();
    if (radioPtt) await _writePtt(false);
    radioPtt = false;
    if (cos) app.gatewayCos(false);
    cos = cosRaw = false;
    _closeIo();
    ready = false;
  }

  String _pttDesc() {
    final s = app.settings;
    return switch (s.gwIf) {
      'serial' => s.gwPttLine == 'none' ? 'aus' : s.gwPttLine.toUpperCase(),
      'cm108' => 'GPIO ${s.gwGpio}',
      _ => 'VOX am Funkgerät',
    };
  }

  String _cosDesc() {
    final s = app.settings;
    if (usesVox) return 'VOX ${s.gwVoxDb.round()} dBFS';
    if (noCosLine) return 'aus (keine Leitung, VOX abgeschaltet)';
    return s.gwIf == 'serial' ? s.gwCosLine.toUpperCase() : cm108Inputs.firstWhere((e) => e.$1 == s.gwCmCos).$2;
  }

  // ------------------------------------------------------------ Funkgerät tasten (Empfang aus FRN)
  /// Empfang aus FRN beginnt bzw. endet.
  void rx(bool active) {
    if (!enabled) return;
    if (active) {
      _tail?.cancel();
      // QRT: stumm – dann wird das Funkgerät auch nicht getastet
      if (!app.audio.muted) unawaited(_setPtt(true));
    } else {
      _tail?.cancel();
      _tail = Timer(Duration(milliseconds: app.settings.gwTailMs), () => unawaited(_setPtt(false)));
    }
  }

  /// PTT-Test aus den Einstellungen.
  Future<void> testPtt({Duration hold = const Duration(seconds: 2)}) async {
    await _setPtt(true);
    _tail?.cancel();
    _tail = Timer(hold, () => unawaited(_setPtt(false)));
  }

  Future<void> _setPtt(bool on) async {
    if (on == radioPtt) return;
    radioPtt = on;
    await _writePtt(on);
    _radioTimeout?.cancel();
    if (on) {
      final t = app.settings.gwRadioTimeoutSec;
      if (t > 0) {
        _radioTimeout = Timer(Duration(seconds: t), () {
          app.log.warn('Gateway: Funkgerät $t s getastet – zum Schutz abgeschaltet');
          unawaited(_setPtt(false));
        });
      }
    } else {
      _pttOffAt = DateTime.now();
    }
    app.notify();
  }

  Future<void> _writePtt(bool on) async {
    final s = app.settings;
    try {
      if (_serial != null && s.gwPttLine != 'none') {
        final line = s.gwPttLine == 'dtr' ? SerialLine.dtr : SerialLine.rts;
        _serial!.set(line, on != s.gwPttInvert);
      } else if (_cm != null) {
        await _cm!.gpio(s.gwGpio.clamp(1, 4), on != s.gwGpioInvert);
      }
    } catch (e) {
      error = 'PTT: $e';
    }
  }

  // ------------------------------------------------------------ Squelch (Funkgerät empfängt → nach FRN senden)
  bool _readRaw() {
    final s = app.settings;
    if (noCosLine) return usesVox && level > s.gwVoxDb; // VOX aus → es wird nie nach FRN gesendet
    if (_serial != null) {
      final m = _serial!.inputs();
      if (m == null) {
        // Leitungen nicht lesbar: USB-Seriell-Adapter abgezogen?
        if (++_ioFails > 50) _lost('COM-Port ${app.settings.gwPort} nicht mehr erreichbar');
        return false;
      }
      _ioFails = 0;
      final line = switch (s.gwCosLine) {
        'dsr' => SerialLine.dsr,
        'dcd' => SerialLine.dcd,
        'ri' => SerialLine.ri,
        _ => SerialLine.cts,
      };
      return (m[line] ?? false) != s.gwCosInvert;
    }
    if (_cm != null) {
      if (_cm!.lost) {
        _lost('USB-Soundkarte nicht mehr erreichbar');
        return false;
      }
      final b = _cm!.input;
      if (b < 0) return false;
      final bit = cm108Inputs.firstWhere((e) => e.$1 == s.gwCmCos, orElse: () => cm108Inputs.first).$3;
      return (b & bit != 0) != s.gwCmCosInvert;
    }
    return false;
  }

  void _tick() {
    if (!enabled) return;
    final s = app.settings;
    final now = DateTime.now();
    // Interface fehlt (abgezogen, belegt): regelmäßig neu öffnen
    if (!ready && s.gwIf != 'vox' && now.difference(_lastTry) > const Duration(seconds: 5)) {
      _lastTry = now;
      unawaited(_openIo());
    }
    final raw = _readRaw();
    if (raw != cosRaw) {
      cosRaw = raw;
      _rawSince = now;
      app.notify();
    }
    // eigenes Senden: Squelch ignorieren (das Funkgerät hört sich sonst selbst), auch kurz danach
    final locked = radioPtt || now.difference(_pttOffAt) < Duration(milliseconds: s.gwLockoutMs);
    final attack = Duration(milliseconds: usesVox ? s.gwVoxAttackMs : 30);
    final hang = Duration(milliseconds: usesVox ? s.gwVoxHangMs : s.gwSqlHangMs);
    final want = !locked && (cosRaw ? now.difference(_rawSince) >= attack : (cos && now.difference(_rawSince) < hang));
    if (want != cos) {
      cos = want;
      app.gatewayCos(cos);
      app.notify();
    }
  }
}
