// Audio-Ein- und Ausgabe für alle Plattformen über miniaudio (flutter_recorder / flutter_soloud):
// Mikrofon mit 8 kHz mono 16 Bit (miniaudio rechnet von der Gerätefrequenz um), Wiedergabe als PCM-Strom.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_recorder/flutter_recorder.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import 'level.dart';
import 'tx_tail.dart';

class AudioDevice {
  final int id;
  final String name;
  final bool isDefault;
  const AudioDevice(this.id, this.name, this.isDefault);
}

class AudioEngine {
  static const int rate = 8000;

  bool outputReady = false;
  bool inputReady = false;
  String outputError = '';
  String inputError = '';

  AudioSource? _rxStream;
  SoundHandle? _rxHandle;
  double _volume = 1.0;

  StreamSubscription<AudioDataContainer>? _micSub;
  void Function(Int16List pcm)? _onMic;
  bool _capturing = false;
  double txGainDb = 0;
  bool agc = true;
  bool noiseGate = false;
  double noiseGateDb = -50;
  double _agcGain = 1.0;

  /// Pegel (20-ms-Takt) für die Anzeigen.
  final LevelSource mic = LevelSource();
  final LevelSource rx = LevelSource();

  /// Vorlauf der Wiedergabe: so lange liegt ein Paket im Puffer, bevor es hörbar ist.
  static const Duration playDelay = Duration(milliseconds: 250);

  /// Für Statistik: Spitzenwert des letzten Mikrofon-Blocks und Anteil übersteuerter Samples.
  double lastMicPeakDb = -90;
  double lastMicRawDb = -90;
  int micSamples = 0, micClipped = 0;

  // ------------------------------------------------------------ Geräte
  List<AudioDevice> inputDevices() {
    try {
      return Recorder.instance.listCaptureDevices().map((d) => AudioDevice(d.id, d.name, d.isDefault)).toList();
    } catch (_) {
      return [];
    }
  }

  List<AudioDevice> outputDevices() {
    try {
      return SoLoud.instance.listPlaybackDevices().map((d) => AudioDevice(d.id, d.name, d.isDefault)).toList();
    } catch (_) {
      return [];
    }
  }

  /// Android: Wiedergabe als Sprachanruf und Mikrofon mit Sprach-Preset (Bluetooth-Headset-Modus) statt als Medien.
  bool voiceRoute = false;

  /// Schaltet zwischen Medien- und Sprach-Route um und öffnet Ausgabe bzw. Mikrofon mit den passenden Attributen neu.
  Future<void> setVoiceRoute(bool on, {int inputDevice = -1}) async {
    if (!Platform.isAndroid) return;
    voiceRoute = on;
    try {
      if (SoLoud.instance.isInitialized) {
        await SoLoud.instance.setAndroidAAudioAttributes(on ? AndroidAAudioAttributes.voiceCommunication : AndroidAAudioAttributes.mediaMusic);
      }
    } catch (e) {
      outputError = '$e';
    }
    if (inputReady) await initInput(deviceId: inputDevice);
  }

  // ------------------------------------------------------------ Ausgabe
  Future<void> initOutput({int deviceId = -1}) async {
    try {
      PlaybackDevice? dev;
      if (deviceId >= 0) {
        for (final d in SoLoud.instance.listPlaybackDevices()) {
          if (d.id == deviceId) dev = d;
        }
      }
      if (SoLoud.instance.isInitialized) {
        await SoLoud.instance.changeDevice(newDevice: dev);
      } else {
        await SoLoud.instance.init(
          device: dev,
          sampleRate: 48000,
          channels: Channels.stereo,
          bufferSize: 1024,
          // Android: kein Low-Latency-Pfad – dort ignoriert Android die Audio-Attribute, und solche Streams bleiben bei
          // Bluetooth gern am Lautsprecher. 250 ms Jitterpuffer machen die paar ms ohnehin bedeutungslos.
          lowLatency: !Platform.isAndroid,
          androidAAudioAttributes: voiceRoute ? AndroidAAudioAttributes.voiceCommunication : AndroidAAudioAttributes.mediaMusic,
        );
      }
      outputReady = true;
      outputError = '';
    } catch (e) {
      outputReady = false;
      outputError = '$e';
    }
  }

  set volume(double v) {
    _volume = v.clamp(0.0, 2.0);
    final h = _rxHandle;
    if (h != null) {
      try {
        SoLoud.instance.setVolume(h, _volume);
      } catch (_) {}
    }
  }

  double get volume => _volume;

  /// QRT: Empfang stumm – Pegel und Wellenform laufen weiter, nur der Ton wird nicht ausgegeben.
  bool muted = false;

  void rxStart() {
    rx.reset();
    if (!outputReady || muted) return;
    rxStop();
    rx.reset();
    try {
      final src = SoLoud.instance.setBufferStream(
        sampleRate: rate,
        channels: Channels.mono,
        format: BufferType.s16le,
        bufferingType: BufferingType.released,
        bufferingTimeNeeds: 0.25, // 250 ms Vorrat gegen Netz-Jitter
        maxBufferSizeDuration: const Duration(minutes: 10),
      );
      _rxStream = src;
      _rxHandle = SoLoud.instance.play(src, volume: _volume);
      _rxEndHint = false;
      _rxLastData = DateTime.now();
      _rxGuard?.cancel();
      _rxGuard = Timer.periodic(const Duration(milliseconds: 100), (_) => _rxDrainCheck());
    } catch (e) {
      outputError = '$e';
    }
  }

  // 1.86.0: leer gelaufenen Wiedergabepuffer nicht bis zum erkannten Ende festhalten (siehe tx_tail.dart)
  Timer? _rxGuard;
  DateTime _rxLastData = DateTime(2000);
  bool _rxEndHint = false;

  /// Anzahl der Fälle, in denen ein angehaltener Rest vorzeitig ausgespielt wurde (Statistik/Prüfbericht).
  int rxDrains = 0;

  /// Server meldet „niemand spricht“ – was noch im Puffer liegt, sofort ausspielen statt auf Nachschub zu warten.
  void rxEnding() {
    if (_rxStream == null) return;
    _rxEndHint = true;
    _rxDrainCheck();
  }

  void _rxDrainCheck() {
    final h = _rxHandle;
    if (h == null) return;
    try {
      final paused = SoLoud.instance.getPause(h);
      if (RxDrain.shouldPlay(paused: paused, sinceData: DateTime.now().difference(_rxLastData), endHint: _rxEndHint)) {
        SoLoud.instance.setPause(h, false);
        rxDrains++;
      }
    } catch (_) {}
  }

  void rxAudio(Int16List pcm) {
    rx.pushDelayed(pcm, outputReady && !muted ? playDelay : Duration.zero);
    final s = _rxStream;
    if (s == null) return;
    _rxLastData = DateTime.now();
    try {
      SoLoud.instance.addAudioDataStream(s, Uint8List.view(pcm.buffer, pcm.offsetInBytes, pcm.lengthInBytes));
    } catch (_) {}
  }

  void rxStop() {
    final s = _rxStream;
    _rxStream = null;
    _rxHandle = null;
    _rxGuard?.cancel();
    _rxGuard = null;
    if (s == null) return;
    try {
      SoLoud.instance.setDataIsEnded(s);
    } catch (_) {}
    // Quelle nach dem Ausspielen freigeben
    Future<void>.delayed(const Duration(seconds: 3), () {
      try {
        SoLoud.instance.disposeSource(s);
      } catch (_) {}
    });
  }

  /// Kurzer Hinweiston (Freigabe, Roger-Piep, Test).
  Future<void> beep({double freq = 1000, int ms = 90, double level = 0.25, double freq2 = 0}) async {
    if (!outputReady) return;
    try {
      final n = rate * ms ~/ 1000;
      final pcm = Int16List(n);
      for (var i = 0; i < n; i++) {
        final f = (freq2 > 0 && i > n / 2) ? freq2 : freq;
        final env = math.min(1.0, math.min(i, n - i) / 40.0);
        pcm[i] = (math.sin(2 * math.pi * f * i / rate) * 32767 * level * env).round();
      }
      final src = SoLoud.instance.setBufferStream(
        sampleRate: rate,
        channels: Channels.mono,
        format: BufferType.s16le,
        bufferingTimeNeeds: 0.0,
      );
      SoLoud.instance.addAudioDataStream(src, Uint8List.view(pcm.buffer));
      SoLoud.instance.setDataIsEnded(src);
      SoLoud.instance.play(src, volume: _volume);
      Future<void>.delayed(Duration(milliseconds: ms + 1500), () {
        try {
          SoLoud.instance.disposeSource(src);
        } catch (_) {}
      });
    } catch (_) {}
  }

  // ------------------------------------------------------------ Eingabe
  int _inputDevice = -1;
  bool _restarting = false;
  DateTime _lastMic = DateTime(2000);
  Timer? _micWatch;

  /// Anzahl der Neustarts des Mikrofons (Bluetooth getrennt/verbunden, Route gewechselt …).
  int micRestarts = 0;
  void Function(String reason)? onMicRestart;

  /// Android: robuster Aufnahmeweg (OpenSL mit Sprach-Preset) statt AAudio. Manche Geräte (z. B. Google Pixel)
  /// melden beim Start über AAudio „gestartet“, liefern aber keine Daten – dann stellt der Client selbst um.
  bool androidCompat = false;
  void Function()? onCompatSwitch;
  final List<DateTime> _failures = [];
  DateTime _lastSound = DateTime(2000), _captureSince = DateTime(2000), _lastSilenceFix = DateTime(2000);

  Future<void> initInput({int deviceId = -1}) async {
    _inputDevice = deviceId;
    try {
      if (Recorder.instance.isDeviceInitialized()) {
        try {
          Recorder.instance.stopStreamingData();
          Recorder.instance.stop();
        } catch (_) {}
        Recorder.instance.deinit();
      }
      await Recorder.instance.init(
        deviceID: deviceId,
        format: PCMFormat.s16le,
        sampleRate: rate,
        channels: RecorderChannels.mono,
        // Headset-Modus: Sprach-Preset, nur damit holt Android das Mikrofon über das Bluetooth-Freisprechprofil
        // Robuster Modus (Android): Sprach-Preset – damit nimmt flutter_recorder OpenSL statt AAudio
        androidInputPreset: voiceRoute || (Platform.isAndroid && androidCompat)
            ? AndroidInputPreset.voiceCommunication
            : AndroidInputPreset.generic,
        iosInputPreset: IosInputPreset.generic,
      );
      _micSub?.cancel();
      _micSub = Recorder.instance.uint8ListStream.listen(_onMicData);
      inputReady = true;
      inputError = '';
    } catch (e) {
      inputReady = false;
      inputError = '$e';
    }
  }

  /// Mikrofon neu öffnen – nach einem Wechsel der Audio-Route (Bluetooth getrennt/verbunden, Headset-Verbindung
  /// auf- oder abgebaut). Android wirft den Aufnahme-Stream dabei ab und der Recorder baut ihn nicht selbst neu auf:
  /// es kämen keine Daten mehr, gesendet würde Stille. Läuft gerade eine Aufnahme, wird sie nahtlos fortgesetzt.
  Future<bool>? _restartOp;

  /// Neustart-Wünsche während eines laufenden Neustarts gehen nicht verloren: danach noch einmal neu öffnen
  /// (z. B. Route geändert und gleich darauf Sprachverbindung aufgebaut).
  Future<bool> restartInput(String reason) async {
    while (_restarting && _restartOp != null) {
      await _restartOp;
    }
    final op = _restart(reason);
    _restartOp = op;
    return op;
  }

  Future<bool> _restart(String reason) async {
    _restarting = true;
    final cb = _onMic;
    final wasCapturing = _capturing;
    try {
      _capturing = false;
      _micWatch?.cancel();
      _micWatch = null;
      await initInput(deviceId: _inputDevice);
      micRestarts++;
      onMicRestart?.call(reason);
      if (wasCapturing && cb != null && inputReady) {
        _capturing = false;
        return startCapture(cb);
      }
      if (wasCapturing && cb != null) {
        // Mikrofon ließ sich nicht öffnen: Wächter weiterlaufen lassen, er versucht es erneut
        _onMic = cb;
        _capturing = true;
        _lastMic = DateTime.now();
        _micWatch ??= Timer.periodic(const Duration(milliseconds: 600), (t) {
          if (!_capturing) return t.cancel();
          if (!_restarting) unawaited(_recover('Mikrofon weiterhin nicht bereit'));
        });
      }
      return inputReady;
    } finally {
      _restarting = false;
    }
  }

  /// Mikrofon öffnen; [onPcm] bekommt 8-kHz-PCM nach Verstärkung/AGC. Schlägt der Start fehl, versucht der
  /// Wächter es selbst erneut – man muss PTT nicht mehrmals drücken.
  bool startCapture(void Function(Int16List pcm) onPcm) {
    if (!inputReady) return false;
    _onMic = onPcm;
    if (_capturing) return true;
    _capturing = true;
    _lastMic = DateTime.now();
    _captureSince = DateTime.now();
    _lastSound = DateTime.now();
    var ok = true;
    try {
      Recorder.instance.start();
      Recorder.instance.startStreamingData();
    } catch (e) {
      inputError = '$e';
      ok = false;
    }
    // Wächter: kommen während der Aufnahme 600 ms lang keine Daten, ist der Stream abgerissen bzw. gar nicht erst
    // angelaufen → neu öffnen. Liefert das Mikrofon gleich nach dem Start 1,5 s lang nur exakte Nullen, hat das System
    // es stummgeschaltet
    // (anderes Programm nimmt auf, Datenschutz-Schalter, Hintergrund) → ebenfalls neu öffnen.
    _micWatch?.cancel();
    _micWatch = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!_capturing || _restarting) return;
      final now = DateTime.now();
      if (now.difference(_lastMic) > const Duration(milliseconds: 600)) {
        _lastMic = now;
        unawaited(_recover('keine Mikrofondaten'));
      } else if (now.difference(_lastSound) > const Duration(milliseconds: 1500) &&
          now.difference(_captureSince) > const Duration(milliseconds: 1500) &&
          // nur kurz nach dem Start prüfen – später kann eine Rauschunterdrückung des Systems echte Nullen liefern
          _lastSound.difference(_captureSince) < const Duration(milliseconds: 300) &&
          now.difference(_lastSilenceFix) > const Duration(seconds: 10)) {
        _lastSilenceFix = now;
        _lastSound = now;
        unawaited(_recover('Mikrofon liefert nur Stille'));
      }
    });
    if (!ok) unawaited(_recover('Start der Aufnahme fehlgeschlagen'));
    return true;
  }

  /// Mikrofon neu öffnen; scheitert es zweimal binnen 20 s, unter Android auf den robusten Aufnahmeweg umstellen.
  Future<void> _recover(String reason) async {
    final now = DateTime.now();
    _failures
      ..add(now)
      ..removeWhere((t) => now.difference(t) > const Duration(seconds: 20));
    if (Platform.isAndroid && !androidCompat && !voiceRoute && _failures.length >= 2) {
      androidCompat = true;
      _failures.clear();
      onCompatSwitch?.call();
      reason = '$reason – robuster Aufnahmemodus eingeschaltet';
    }
    await restartInput(reason);
  }

  bool get capturing => _capturing;

  void stopCapture() {
    _onMic = null;
    _micWatch?.cancel();
    if (!_capturing) return;
    _capturing = false;
    mic.reset();
    try {
      Recorder.instance.stopStreamingData();
      Recorder.instance.stop();
    } catch (_) {}
  }

  void _onMicData(AudioDataContainer d) {
    final raw = d.rawData;
    if (raw.length < 2) return;
    _lastMic = DateTime.now();
    final bytes = Uint8List.fromList(raw);
    final pcm = Int16List.view(bytes.buffer, 0, bytes.length ~/ 2);
    lastMicRawDb = levelDb(pcm); // ungeregelt (vor Verstärkung/AGC) – für die VOX des Gateways
    // echtes Mikrofon rauscht immer ein wenig – nur exakte Nullen bedeuten „vom System stummgeschaltet“
    for (final x in pcm) {
      if (x != 0) {
        _lastSound = _lastMic;
        break;
      }
    }
    _process(pcm);
    mic.pushLive(pcm);
    lastMicPeakDb = peakDb(pcm);
    micSamples += pcm.length;
    for (final x in pcm) {
      if (x >= 32000 || x <= -32000) micClipped++;
    }
    _onMic?.call(pcm);
  }

  /// Verstärkung, einfache AGC (Ziel ca. −18 dBFS), Rauschsperre und weicher Begrenzer.
  void _process(Int16List pcm) {
    var g = math.pow(10, txGainDb / 20).toDouble();
    if (agc) {
      final lvl = levelDb(pcm);
      if (lvl > -55) {
        final want = math.pow(10, (-18 - lvl) / 20).toDouble().clamp(0.25, 8.0);
        _agcGain += (want - _agcGain) * (want < _agcGain ? 0.35 : 0.04);
      }
      g *= _agcGain;
    }
    final gate = noiseGate && levelDb(pcm) < noiseGateDb;
    for (var i = 0; i < pcm.length; i++) {
      if (gate) {
        pcm[i] = 0;
        continue;
      }
      var x = pcm[i] * g / 32768.0;
      if (x.abs() > 0.8) {
        // weiche Begrenzung statt hartem Clipping
        final s = x.sign;
        x = s * (0.8 + 0.2 * _tanh((x.abs() - 0.8) / 0.2));
      }
      pcm[i] = (x * 32767).round().clamp(-32768, 32767);
    }
  }

  static double _tanh(double x) {
    final e = math.exp(2 * x);
    return (e - 1) / (e + 1);
  }

  static double levelDb(Int16List pcm) {
    if (pcm.isEmpty) return -90;
    var sum = 0.0;
    for (final s in pcm) {
      sum += s * s;
    }
    final rms = math.sqrt(sum / pcm.length) / 32768.0;
    if (rms <= 0.00003) return -90;
    return 20 * math.log(rms) / math.ln10;
  }

  Future<void> dispose() async {
    _rxGuard?.cancel();
    stopCapture();
    await _micSub?.cancel();
    try {
      Recorder.instance.deinit();
    } catch (_) {}
    try {
      SoLoud.instance.deinit();
    } catch (_) {}
  }
}
