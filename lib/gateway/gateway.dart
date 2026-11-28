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

  /// Squelch über den Pegel (VOX) statt über eine Leitung.
  bool get usesVox {
    final s = app.settings;
    return s.gwIf == 'vox' || (s.gwIf == 'serial' && s.gwCosLine == 'none') || (s.gwIf == 'cm108' && s.gwCmCos == 'none');
  }

  String get ifName {
    final s = app.settings;
    return switch (s.gwIf) {
      'serial' => s.gwPort.isEmpty ? 'COM-Port' : s.gwPort,
      'cm108' => s.gwHidName.isEmpty ? 'USB-Soundkarte' : s.gwHidName,
      _ => 'VOX',
    };
  }

  /// Interface nach den Einstellungen (neu) öffnen.
  Future<void> start() async {
    if (app.demo) return; // Vorführung: Zustände kommen aus main.dart
    await stop();
    if (!enabled) return;
    final s = app.settings;
    error = '';
    try {
      if (s.gwIf == 'serial') {
        if (s.gwPort.isEmpty) throw const SerialException('Kein COM-Port gewählt');
        _serial = SerialPort.open(s.gwPort);
      } else if (s.gwIf == 'cm108') {
        if (s.gwHid.isEmpty) throw const Cm108Exception('Keine USB-Soundkarte gewählt');
        _cm = await Cm108.open(s.gwHid);
      }
      ready = true;
      await _writePtt(false);
      app.log.info('Gateway: $ifName bereit (PTT ${_pttDesc()}, Squelch ${_cosDesc()})');
    } catch (e) {
      ready = false;
      error = '$e';
      app.log.warn('Gateway: $error');
    }
    _poll = Timer.periodic(const Duration(milliseconds: 20), (_) => _tick());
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
    try {
      _serial?.close();
    } catch (_) {}
    try {
      await _cm?.close();
    } catch (_) {}
    _serial = null;
    _cm = null;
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
    if (usesVox) return level > s.gwVoxDb;
    if (_serial != null) {
      final m = _serial!.inputs();
      if (m == null) return false;
      final line = switch (s.gwCosLine) {
        'dsr' => SerialLine.dsr,
        'dcd' => SerialLine.dcd,
        'ri' => SerialLine.ri,
        _ => SerialLine.cts,
      };
      return (m[line] ?? false) != s.gwCosInvert;
    }
    if (_cm != null) {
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
