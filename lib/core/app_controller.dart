// Zentrale Steuerung des N8 Client: Einstellungen, FRN-Verbindung, Audio, PTT, Chat, Moderation, System.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../audio/audio_engine.dart';
import '../audio/bt_audio.dart';
import '../audio/tx_tail.dart';
import '../frn/dashboard.dart';
import '../frn/frn_client.dart';
import '../frn/models.dart';
import '../frn/n8hello.dart';
import '../frn/sysman.dart';
import '../ptt/ble_ptt.dart';
import '../ptt/media_ptt.dart';
import '../theme/n8_theme.dart';
import 'aprs_service.dart';
import 'background.dart';
import 'log.dart';
import 'power.dart';
import '../theme/radio_skins.dart';
import 'cache_db.dart';
import 'cache_key.dart';
import 'install_source.dart';
import 'key_actions.dart';
import 'busylight_controller.dart';
import 'car_auto.dart';
import 'car_bridge.dart';
import 'device_led.dart';
import 'led_controller.dart';
import 'codeplug.dart';
import 'display_info.dart';
import 'cps_service.dart';
import 'wifi.dart';
import 'mac_permissions.dart';
import 'menu_shortcut.dart';
import 'permissions.dart';
import 'poc_device.dart';
import 'self_update.dart';
import '../gateway/gateway.dart';
import 'layout.dart';
import 'mini_layout.dart';
import 'settings.dart';
import 'stats.dart';
import 'updater.dart';
import 'net_type.dart';

class PermissionInfo {
  final String key, label, detail;
  final bool ok;
  final bool fixable;
  /// nötig (ohne geht etwas Wichtiges nicht) oder nur für eine Zusatzfunktion
  final bool need;
  /// Beschriftung des Knopfs zum Beheben (sonst „Beheben“)
  final String? action;
  /// Hinweis ohne Fehler (gelb statt rot, z. B. Stromsparmodus)
  final bool info;
  const PermissionInfo(this.key, this.label, this.detail, this.ok, {this.fixable = true, this.need = true, this.action, this.info = false});
}

class AppController extends ChangeNotifier implements KeyHost, AprsHost {
  @override
  final AppSettings settings = AppSettings();
  final FrnClient frn = FrnClient();

  /// Gateway/Crosslink: Funkgerät an der Soundkarte (PTT, Squelch, VOX).
  late final Gateway gateway = Gateway(this);
  final AudioEngine audio = AudioEngine();
  final CacheDb db = CacheDb();
  final BlePtt ble = BlePtt();
  final AppLog log = AppLog.instance;
  final BackgroundService background = BackgroundService();
  final BtAudioMonitor btAudio = BtAudioMonitor();
  final SleepGuard sleepGuard = SleepGuard();
  final SelfUpdater updater = SelfUpdater();
  UpdateProgress? updateProgress;
  /// Vorführung/Screenshots: Update-Anzeige zeigen (N8_DEMO_UPDATE)
  bool demoUpdate = false;
  bool _foreground = true;
  DateTime _lastActivity = DateTime.now();
  Timer? _installWait;
  AppLifecycleListener? _life;
  String lastPocAction = '';
  /// 1.81.0: Medientasten von Bluetooth-Headsets (Umschalten bzw. Halten) und zuletzt gesehene Fremd-Taste.
  final mediaPtt = MediaPttLogic();
  int _extKeyLast = -1;
  DateTime _extKeyAt = DateTime(2000);
  final _pocLearned = StreamController<int>.broadcast();
  /// Jede angelernte PoC-/Bluetooth-Taste (für das Anlernen einer Bluetooth-PTT, die sich als Tastatur meldet).
  Stream<int> get pocLearned => _pocLearned.stream;

  /// PoC-Funkgerät (Android-Handfunkgerät mit eigener PTT-Taste): Ergebnis der Erkennung beim Start.
  PocDetection poc = PocDetection.none;
  bool pocLearning = false;

  @override
  String version = '1.0.0';
  String build = '';
  bool ready = false;
  bool demo = false;

  // Live-Zustand
  List<FrnStation> get stations => frn.stations;
  @override
  List<String> rooms = [];
  Map<String, RoomInfo> roomInfo = {};
  @override
  String currentRoom = '';
  Talker? talker;
  Talker? lastTalker;
  final List<HeardEntry> heard = [];
  final DayStats today = DayStats();
  LiveCall? rxCall;
  LiveCall? txCall;
  CallRecord? lastCall;
  final List<int> _txLevelBuf = [];

  /// Laufender oder zuletzt beendeter Durchgang (für die Funkgerät-Anzeige).
  CallRecord? get currentCall => txCall?.rec ?? rxCall?.rec ?? lastCall;
  final Map<String, List<ChatMessage>> chat = {}; // Schlüssel: Raum bzw. „@Rufzeichen“ für privat
  final Map<String, int> unread = {};
  String chatTarget = ''; // '' = Raum, sonst Client-ID für private Nachricht
  bool pttActive = false;
  String pttSource = '';
  DateTime? txStart;
  bool learningKey = false;
  String? crashReport;
  ReleaseInfo? latest;
  String updateStatus = '';

  /// Android: geladene Version ist mit einem anderen Schlüssel signiert – Update nur per Neuinstallation möglich.
  ApkCheck? keyMismatch;
  String keyMismatchSaved = '';

  /// Android: Signatur der installierten App (für die Anzeige unter System → Update).
  ApkCheck? ownSigning;
  List<PermissionInfo> permissions = [];

  /// Startmenü-Verknüpfung mit Icon (Linux, Windows, macOS) – letzte Prüfung, null = noch nicht geprüft.
  ShortcutStatus? shortcut;

  /// Was die automatische Reparatur zuletzt getan hat (leer = nichts nötig).
  String shortcutRepaired = '';

  StreamSubscription<FrnEvent>? _frnSub;
  Timer? _roomInfoTimer;
  // N8-Client am Server erkennbar machen (POST /api/n8/hello) und Rollen der Stationen im Raum holen
  Timer? _helloTimer;
  String? _helloBase; // Portal-Adresse, die zuletzt antwortete
  int _helloTries = 0;
  bool _helloRunning = false;

  /// 1.34.0: kurze Rückmeldung an die Oberfläche (Snackbar), z. B. „Admin-Rechte angefragt …“. [warn] = Warnung.
  void Function(String text, bool warn)? onNotice;
  @override
  void notice(String text, {bool warn = false}) => onNotice?.call(text, warn);

  /// Oberfläche neu zeichnen (z. B. wenn der Programmier-Dienst eine PIN zeigt).
  void refresh() => notifyListeners();

  /// 1.34.0: Admin-Vergabe/-Entzug, auf deren Bestätigung gewartet wird – Schlüssel = Stationskennung.
  final Map<String, AdminPending> adminPending = {};
  static const adminConfirmWindow = Duration(seconds: 15);

  /// Stand der N8-Kennung für die Einstellungen (1.23.1): erkannt ja/nein, Text, Zeitpunkt.
  bool helloOk = false;
  String helloInfo = '';
  DateTime? helloAt;
  Map<String, StationExtra> extrasById = {}, extrasByCall = {};
  Timer? _txTimeout;
  Timer? _updateTimer;
  /// Zuletzt erkannte Internetverbindung (WLAN, LAN, Mobilfunk …) – für „Updates nur über WLAN oder LAN“.
  NetInfo net = NetInfo.unknown;
  /// Neue Version gefunden, aber gerade nur Mobilfunk/getaktete Verbindung: Laden wartet auf WLAN oder LAN.
  bool updateWaitsForWlan = false;
  Timer? _netWait;
  Timer? _cacheTimer;
  Timer? _tick;

  N8Look get look => N8Look(
        presetByKey(settings.preset),
        n8Fonts.firstWhere((f) => f.key == settings.font, orElse: () => n8Fonts.first),
        scale: settings.uiScale,
        effects: !settings.reduceEffects && !pocActive, // PoC-Geräte: schwache Grafik, Akku schonen
      );

  // ------------------------------------------------------------ Start
  Future<void> init() async {
    addListener(_syncHints); // 1.75.0: eigene Hinweise → gelbe Hinweis-LED
    await log.init();
    await _protectFiles();
    await settings.load();
    radioSkin = RadioSkin.byId(settings.radioSkin);
    audio.muted = settings.status == 2;
    await _openCache();
    crashReport = await log.takeCrashReport();
    try {
      final p = await PackageInfo.fromPlatform();
      version = p.version;
      build = p.buildNumber;
    } catch (_) {}
    currentRoom = settings.server.room;
    _frnSub = frn.events.listen(_onFrn);
    HardwareKeyboard.instance.addHandler(_onKey);
    ble.onPtt = (down) => down ? pttDown('ble') : pttUp('ble');
    ble.onChanged = () {
      if (ble.name.isNotEmpty && ble.name != settings.bleDeviceName && settings.bleDeviceId == ble.deviceId) {
        settings.bleDeviceName = ble.name;
        unawaited(settings.save());
      }
      notifyListeners();
    };
    audio.onMicRestart = (r) => log.info('Mikrofon neu geöffnet ($r)');
    audio.onCompatSwitch = () {
      settings.micCompat = true;
      unawaited(settings.save());
      log.warn('Mikrofon startete mehrfach nicht – robuster Aufnahmemodus eingeschaltet (Audio → Mikrofon)');
      notifyListeners();
    };
    btAudio.onChanged = () {
      _checkBtRoute();
      _onAudioRouteChanged();
      notifyListeners();
    };
    btAudio.onNativeEvent = (e) {
      if (e is Map && e['type'] == 'ptt') {
        final spp = '${e['action']}'.startsWith('SPP');
        if (spp) {
          sppLast = '${e['action']}'.substring(4);
        } else {
          lastPocAction = '${e['action']}';
        }
        e['down'] == true ? pttDown(spp ? 'spp' : 'poc') : pttUp(spp ? 'spp' : 'poc');
        if (!spp) notifyListeners();
      }
      if (e is Map && e['type'] == 'mediakey') onMediaKey(e['down'] == true, '${e['action'] ?? 'Medientaste'}');
      if (e is Map && e['type'] == 'extkey') onExternalKey(e['code'] as int? ?? -1, '${e['device'] ?? ''}');
      if (e is Map && e['type'] == 'pockey') _onPocKeyLearned(e['code'] as int? ?? -1, '${e['action'] ?? ''}');
      if (e is Map && e['type'] == 'pocraw') {
        lastPocAction = '${e['action']}';
        log.info('PoC-Nachricht ohne erkennbare Richtung: $lastPocAction');
        notifyListeners();
      }
      if (e is Map && e['type'] == 'spp') {
        if (e['status'] != null) {
          final st = '${e['status']}';
          if (st != sppStatus) log.info('Bluetooth-Mikrofon (SPP): $st');
          sppStatus = st;
        }
        if (e['raw'] != null) sppLast = '${e['raw']}';
        notifyListeners();
      }
      if (e is Map && e['type'] == 'navkey') {
        final fn = e['fn'];
        // 1.50.0: Sperrbildschirm – solange gesperrt, gehen alle Tasten (auch belegte und Drehknopf) an die Sperre
        if (onLockedKey?.call('${e['key']}', fn is String ? fn : '', e['repeat'] as int? ?? 0) == true) {
          // verbraucht
        } else if (fn is String && fn.isNotEmpty) {
          keys.run(fn); // 1.40.0: belegte Taste / Drehknopf
        } else if (!keys.blocksNav()) {
          onNavKey?.call('${e['key']}', e['repeat'] as int? ?? 0);
        }
      }
      if (e is Map && e['type'] == 'rawkey') cps.onRawKey(e['code'] as int? ?? -1, '${e['source'] ?? 'key'}');
      if (e is Map && e['type'] == 'screen') onScreen?.call(e['on'] == true); // 1.50.0: Display aus → sperren
      if (e is Map && e['type'] == 'battery') _applyBattery(e); // 1.70.0: Android meldet jede Änderung sofort
      if (e is Map && e['type'] == 'home') {
        onHomeKey?.call();
        unawaited(refreshHome());
      }
      if (e is Map && e['type'] == 'install') _onInstallStatus('${e['status']}', '${e['message'] ?? ''}');
      if (e is Map && e['type'] == 'pttService') unawaited(refreshPttState());
      if (e is Map && (e['type'] == 'car' || e['type'] == 'carConn')) car.onEvent(e); // 1.83.0: Android Auto
    };
    if (Platform.isAndroid && !demo) unawaited(applyPttBehaviour().then((_) => _takePendingPtt()));
    if (Platform.isAndroid && !demo) background.listenQuit(() => unawaited(quit())); // 1.66.0: „Beenden“ in der Benachrichtigung
    if (demo) unawaited(refreshPttState());
    if (Platform.isAndroid) {
      unawaited(updater.apkCheck('').then((c) {
        ownSigning = c;
        notifyListeners();
      }));
    }
    _applyAudioSettings();
    ready = true;
    notifyListeners();
    unawaited(_initAudio());
    if (settings.blePtt) unawaited(_startBle());
    busylight.start();
    unawaited(car.start()); // 1.83.0: Android Auto
    _life = AppLifecycleListener(onDetach: () {
      // App wird beendet: Funkgerät auf keinen Fall getastet lassen (CM108-GPIO bliebe sonst gesetzt)
      unawaited(gateway.stop());
      busylight.shutdown();
    }, onStateChange: (st) {
      final back = !_foreground && st == AppLifecycleState.resumed;
      _foreground = st == AppLifecycleState.resumed;
      if (_foreground) _maybeInstall();
      if (back) unawaited(refreshHome()); // z. B. nach der Auswahl der Home-App in den Android-Einstellungen
      if (back) _reFullscreen(); // 1.46.0: nach Home/anderen Apps Leisten wieder ausblenden
      if (back && Platform.isAndroid && !demo) unawaited(refreshPttState()); // z. B. nach den Bedienungshilfen
      // zurück aus den Systemeinstellungen: Freigaben neu prüfen, ggf. Mikrofon neu öffnen
      if (back && !demo && BackgroundService.supported) {
        // zurück im Vordergrund: Vordergrunddienst prüfen – nur jetzt darf Android ihn mit Mikrofon neu starten
        unawaited(background.isRunning.then((ok) async {
          if (ok || frn.state == FrnState.offline) return;
          background.running = false;
          await _updateBackground();
        }));
      }
      if (back && !demo) {
        unawaited(checkPermissions().then((_) async {
          if (!audio.inputReady && permissions.any((p) => p.key == 'mic' && p.ok)) await _initInput();
        }));
      }
    });
    final resume = settings.resumeAfterUpdate;
    if (resume) {
      settings.resumeAfterUpdate = false;
      unawaited(settings.save());
      log.info('Update auf Version $version installiert');
    }
    if ((settings.autoConnect || resume) && settings.account.complete) unawaited(connect());
    // Paketquelle erkennen (apt, dnf, pacman, Flatpak, Snap, Homebrew, winget, Store …) – dann kein Selbst-Update
    unawaited(SelfUpdater.detectSource().then((s) {
      if (s != null) log.info('Installiert über ${s.label} – Selbst-Update aus, Updates über ${s.hint.name}');
      notifyListeners();
      // Startmenü-Verknüpfung mit Icon prüfen und – außer bei Paketinstallationen – selbst reparieren
      if (s == null && !kDebugMode && Platform.environment['N8_DEMO'] != '1') {
        Future<void>.delayed(const Duration(seconds: 4), () => checkShortcut(repair: settings.autoShortcut));
      }
    }));
    _scheduleUpdateCheck();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      _freezeCheck();
      _rxWatchdog();
      if (talker != null || pttActive) notifyListeners();
    });
    unawaited(checkPermissions());
    _applyWakelock();
    if (!demo) unawaited(applyGateway());
    log.info('N8 Client $version gestartet');
  }

  Future<void> _initAudio() async {
    await audio.initOutput(deviceId: settings.outputDevice);
    if (!audio.outputReady) log.warn('Audioausgabe: ${audio.outputError}');
    await _initInput();
    if (Platform.isIOS) {
      try {
        await n8System.invokeMethod('configureSession'); // Recorder setzt die Sitzung neu – BT/Hintergrund wieder erlauben
      } catch (_) {}
    }
    await btAudio.start(desktopNames: [
      ...audio.outputDevices().map((d) => d.name),
      ...audio.inputDevices().map((d) => d.name),
    ]);
    if (settings.btAudioRoute || settings.btMedia) await _applyBtRoute();
    if (settings.sppAddress.isNotEmpty) await btAudio.sppStart(settings.sppAddress);
    await detectPocDevice();
    await refreshHome();
    _gatewayMonitor(); // VOX des Gateways: Mikrofon ist jetzt bereit
    notifyListeners();
  }

  static List<String> _split(String s) => s.split(RegExp(r'[,;\s]+')).where((e) => e.isNotEmpty).toList();

  /// PTT-Nachrichten: eigene Einträge plus die des erkannten Herstellers (z. B. Hytera).
  Future<void> applyPocActions() {
    final p = pocActive ? poc.profile : null;
    return setPocActions([..._split(settings.pocDown), ...?p?.down], [..._split(settings.pocUp), ...?p?.up]);
  }

  /// Eingetragene PTT-Tastencodes (Einstellung „Zusätzliche Tastencodes“).
  List<int> get pocExtraKeys => _split(settings.pocKeys).map(parseKeyCode).whereType<int>().toList(); // 1.77.0: auch „s744“

  /// PoC-Modus: automatisch erkannt oder in den Einstellungen fest ein-/ausgeschaltet.
  /// 1.80.0: PoC-Ansicht mit flacher PTT-Leiste (Gerät mit Touchscreen, große Schaltfläche ausgeblendet)
  bool get pocPttBar =>
      pocActive && settings.hidePttOnPoc && settings.pocPttBar && poc.touch && !blePttReady && !(demo && Platform.environment['N8_POC_BAR'] == '0');
  bool get pocActive => settings.pocMode == 'on' || (settings.pocMode == 'auto' && poc.isPoc);

  /// Tastencodes, die als PTT gelten (im Vordergrund): bei PoC-Geräten Hersteller- und allgemeine Codes,
  /// sonst nur selbst eingetragene.
  List<int> get activePocKeys => pocActive ? poc.keys(pocExtraKeys) : pocExtraKeys;

  /// 1.45.0: Echte Displaygröße (Android: Pixel, Dichte, dpi) – entscheidet über Mini-/PoC-/Handy-/Tablet-Ansicht.
  /// null = unbekannt (Desktop, iOS) → Entscheidung nach logischer Fenstergröße wie bisher.
  DisplayInfo? display;

  Future<void> readDisplay() async {
    if (demo) {
      // N8_DISPLAY=160x128@120 (Pixel, dpi; Dichte = dpi/160)
      final m = RegExp(r'^(\d+)x(\d+)(?:@(\d+))?$').firstMatch(Platform.environment['N8_DISPLAY'] ?? '');
      if (m != null) {
        final dpi = int.tryParse(m[3] ?? '') ?? 160;
        display = DisplayInfo(
            widthPx: int.parse(m[1]!), heightPx: int.parse(m[2]!), density: dpi / 160, densityDpi: dpi, xdpi: dpi.toDouble(), ydpi: dpi.toDouble());
      }
      return;
    }
    if (!Platform.isAndroid) return;
    try {
      final d = DisplayInfo.fromMap(await n8System.invokeMethod<Map>('displayInfo') ?? {});
      if (d.valid) {
        display = d;
        log.info('Display: ${d.label} → ${d.classLabel}');
      }
    } catch (e) {
      log.warn('Displayauflösung: $e');
    }
  }

  /// Gerät erkennen (Android) und Tasten/Nachrichten des Herstellers einrichten.
  Future<void> detectPocDevice() async {
    await readDisplay();
    if (demo) {
      final d = Platform.environment['N8_POC'] ?? '';
      if (d.isNotEmpty) {
        final elink = d.toLowerCase().contains('ym'); // N8_POC=YM-258 → ELINK mit 160×128
        poc = detectPoc({
          'manufacturer': elink ? 'ELINK' : 'Hytera',
          'brand': elink ? 'ELINK' : 'Hytera',
          'model': d == '1' ? 'PNC380' : d,
          'pttKeys': [elink ? 228 : 634],
        });
      }
      unawaited(cps.start()); // nur mit N8_CPS_SERVE=1 (Prüfung am Rechner)
      unawaited(applyKeyLight());
      unawaited(applyScreenOff());
      notifyListeners();
      return;
    }
    if (Platform.isAndroid) {
      try {
        final m = Map<String, dynamic>.from(await n8System.invokeMethod<Map>('pocInfo') ?? {});
        deviceInfo = m;
        poc = detectPoc(m);
        log.info(poc.isPoc
            ? 'PoC-Funkgerät erkannt: ${poc.label.isEmpty ? 'unbekannt' : poc.label} (${poc.reasons.join(', ')})'
            : 'Kein PoC-Funkgerät erkannt (${m['manufacturer']} ${m['model']})');
      } catch (e) {
        log.warn('PoC-Erkennung: $e');
      }
    }
    await applyPocKeys();
    await applyPocActions();
    await applyKeyMap();
    unawaited(applyKeyLight());
    unawaited(applyBrightness());
    unawaited(applyScreenOff());
    unawaited(cps.start());
    notifyListeners();
  }

  // ------------------------------------------------------------ Mini-Ansicht & Startbildschirm (1.39.0)
  /// Taste aus der Mini-Ansicht (Android, Ereignis „navkey“): up, down, left, right, ok, back, menu, softLeft,
  /// softRight, call, end, d0–d9, star, pound. [repeat] > 0 = gehalten.
  void Function(String key, int repeat)? onNavKey;

  /// Home-Taste gedrückt, während der Client Startbildschirm ist.
  void Function()? onHomeKey;

  /// 1.50.0: Sperrbildschirm der Mini-Ansicht – bekommt jede Taste zuerst (Name, Funktion, Wiederholung);
  /// true = verbraucht (gesperrt). PTT läuft nativ und ist nie gesperrt.
  bool Function(String key, String fn, int repeat)? onLockedKey;

  /// 1.50.0: Display aus (false) / an (true).
  void Function(bool on)? onScreen;

  /// In dieser Sitzung die volle Ansicht statt der Mini-Ansicht zeigen (Menü „Volle Ansicht“).
  bool miniOff = false;

  // 1.46.0: Vollbild auf PoC-Geräten ohne Touch – Android-Status- und Navigationsleiste ausgeblendet
  bool fullscreenOn = false;
  Timer? _fsTimer;

  /// Soll Vollbild an sein? [small] = kleines Display bzw. Mini-Ansicht.
  bool wantFullscreen(bool small) => switch (settings.fullscreen) {
    'on' => true,
    'off' => false,
    _ => pocActive && small,
  };

  /// Vollbild ein/aus (nur Android). Kommen die Leisten wieder (Dialog, Wischgeste, Home), blendet der Client sie
  /// nach 2 s erneut aus; beim Zurückkehren in den Vordergrund ebenso.
  Future<void> applyFullscreen(bool on) async {
    if (!Platform.isAndroid || on == fullscreenOn) return;
    fullscreenOn = on;
    _fsTimer?.cancel();
    try {
      if (on) {
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
        await SystemChrome.setSystemUIChangeCallback((visible) async {
          if (!visible || !fullscreenOn) return;
          _fsTimer?.cancel();
          _fsTimer = Timer(const Duration(seconds: 2), _reFullscreen);
        });
      } else {
        await SystemChrome.setSystemUIChangeCallback(null);
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: SystemUiOverlay.values);
      }
      log.info(on ? 'Vollbild an (Status- und Navigationsleiste ausgeblendet)' : 'Vollbild aus');
    } catch (e) {
      log.warn('Vollbild: $e');
    }
  }

  void _reFullscreen() {
    if (fullscreenOn) unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky).catchError((_) {}));
  }

  /// Startbildschirm: als Home-App angeboten (Alias an) bzw. tatsächlich als Standard gewählt.
  bool homeOffered = false, homeDefault = false;

  // ------------------------------------------------------------ 1.46.0: PTT im Hintergrund (PoC ohne Zello)
  /// Zustand der Android-Seite: service (Bedienungshilfe an), overlay, canFront, keys …
  Map<String, dynamic> pttNative = {};
  String? _pttWait; // PTT gedrückt, bevor die Verbindung stand – senden, sobald verbunden (wenn noch gedrückt)
  DateTime? _pttWaitSince;
  bool get pttWaiting => _pttWait != null;

  Future<void> applyPttBehaviour() async {
    try {
      pttNative = await n8System.invokeMapMethod<String, dynamic>('pttBehaviour', {
            'front': settings.pttFront,
            'wake': settings.pttWake,
            'boot': settings.bootStart,
          }) ??
          {};
      notifyListeners();
    } catch (_) {}
  }

  Future<void> refreshPttState() async {
    if (demo) {
      pttNative = {'service': true, 'serviceRunning': true, 'overlay': true, 'canFront': true, 'keys': activePocKeys};
      notifyListeners();
      return;
    }
    if (!Platform.isAndroid) return;
    try {
      pttNative = await n8System.invokeMapMethod<String, dynamic>('pttState') ?? {};
      notifyListeners();
    } catch (_) {}
  }

  Future<void> openPttSetting(String which) async {
    if (!Platform.isAndroid || demo) return;
    try {
      await n8System.invokeMethod(which == 'overlay' ? 'openOverlay' : 'openAccessibility');
    } catch (_) {}
  }

  /// Der Client wurde durch die PTT-Taste gestartet: ist sie noch gedrückt, senden, sobald verbunden.
  Future<void> _takePendingPtt() async {
    try {
      final m = await n8System.invokeMapMethod<String, dynamic>('takePendingPtt') ?? {};
      if (m['down'] == true) {
        lastPocAction = '${m['action']}';
        log.info('Client durch PTT-Taste gestartet ($lastPocAction)');
        pttDown('poc');
      }
    } catch (_) {}
  }

  /// PTT gedrückt, aber (noch) nicht verbunden: merken, statt die Taste zu verlieren. true = gemerkt.
  bool _rememberPtt(String source) {
    if (source == 'screen' || source == 'vox' || source == 'gateway') return false;
    final willConnect = frn.state != FrnState.offline || (settings.autoConnect && settings.account.complete);
    if (!willConnect) return false;
    _pttWait = source;
    _pttWaitSince = DateTime.now();
    log.info('PTT gedrückt – noch nicht verbunden, sendet sobald die Verbindung steht (Taste gedrückt halten)');
    if (frn.state == FrnState.offline) unawaited(connect());
    notifyListeners();
    return true;
  }

  void _pttWaitOnline() {
    final src = _pttWait;
    final since = _pttWaitSince;
    _pttWait = null;
    if (src == null || since == null || pttActive) return;
    if (DateTime.now().difference(since) > const Duration(seconds: 30)) return;
    _startTx(src);
  }
  bool _miniKeys = false;

  /// Akku (Statusleiste der Mini-Ansicht): Prozent, -1 = unbekannt.
  int battery = -1;
  bool charging = false;

  /// 1.73.1: woher der Akkustand kommt – „kernel“ (direkt vom Treiber, live), „healthd“ (Android liest den Treiber
  /// auf Anfrage) oder „intent“ (Systemnachricht; auf manchen PoCs nur alle paar Minuten frisch).
  String batterySource = '';

  /// Akku für die Mini-Statuszeile. Die Mini-Ansicht fragt alle 5 s nach, weil manche Kernel-Treiber (ELINK YM-258)
  /// Änderungen nicht melden und Android sie dann erst nach Minuten weitergibt.
  Future<void> readBattery() async {
    if (demo) {
      battery = int.tryParse(Platform.environment['N8_AKKU'] ?? '') ?? 78;
      return;
    }
    if (!Platform.isAndroid) return;
    try {
      _applyBattery(await n8System.invokeMapMethod<String, dynamic>('battery') ?? const {});
    } catch (_) {}
  }

  void _applyBattery(Map<dynamic, dynamic> m) {
    final b = BatteryReading.fromMap(m);
    if (b.source != batterySource && b.source.isNotEmpty) log.info('Akku: Quelle ${b.label} (${b.level} %)');
    final changed = b.level != battery || b.charging != charging || b.source != batterySource;
    battery = b.level;
    charging = b.charging;
    batterySource = b.source;
    if (changed) notifyListeners();
  }

  /// 1.57.0: Empfang Mobilfunk/WLAN für die Statuszeile der Mini-Ansicht (Android; Demo: N8_MOBIL=3:4G, N8_WLAN=3).
  SignalInfo signal = SignalInfo.none;

  Future<void> readSignal() async {
    if (demo) {
      signal = SignalInfo.fromDemo(Platform.environment['N8_MOBIL'] ?? '3:4G', Platform.environment['N8_WLAN'] ?? '3');
      return;
    }
    if (!Platform.isAndroid) return;
    try {
      signal = SignalInfo.fromAndroid(await n8System.invokeMapMethod<String, dynamic>('signal') ?? {});
    } catch (_) {}
  }

  /// 1.72.0: Mini-Ansicht ist gerade offen (PIN fürs Programmieren zeigt sie selbst statt des Android-Dialogs).
  bool miniShellOpen = false;

  /// Mini-Ansicht meldet sich an/ab: Tasten des Geräts (Steuerkreuz, OK, Softkeys) an die Oberfläche geben.
  Future<void> setMiniKeys(bool on) async {
    if (_miniKeys == on || !Platform.isAndroid || demo) return;
    _miniKeys = on;
    try {
      await n8System.invokeMethod('setMiniKeys', {'on': on});
    } catch (_) {}
  }

  Future<void> refreshHome() async {
    if (!Platform.isAndroid || demo) return;
    try {
      final m = await n8System.invokeMapMethod<String, dynamic>('homeState') ?? {};
      homeOffered = m['offered'] == true;
      homeDefault = m['isDefault'] == true;
      notifyListeners();
    } catch (_) {}
  }

  /// Client als Startbildschirm anbieten (öffnet danach die Auswahl der Home-App) bzw. zurückziehen.
  Future<void> setHomeApp(bool on) async {
    if (demo) {
      homeOffered = on;
      homeDefault = on;
      notifyListeners();
      return;
    }
    if (!Platform.isAndroid) return;
    try {
      final m = await n8System.invokeMapMethod<String, dynamic>('setHomeApp', {'on': on}) ?? {};
      homeOffered = m['offered'] == true;
      homeDefault = m['isDefault'] == true;
      log.info(on ? 'Startbildschirm: N8 Client angeboten – Auswahl geöffnet' : 'Startbildschirm: N8 Client zurückgezogen');
    } catch (e) {
      log.warn('Startbildschirm: $e');
    }
    notifyListeners();
  }

  /// 1.71.0: Benachrichtigungszugriff (für die gelb blinkende Hinweis-LED).
  Future<void> openNotifyAccess() async {
    if (!Platform.isAndroid || demo) return;
    try {
      await n8System.invokeMethod('openSettings', {'kind': 'notifyAccess'});
    } catch (_) {}
  }

  Future<void> openHomeSettings() async {
    if (!Platform.isAndroid || demo) return;
    try {
      await n8System.invokeMethod('openHomeSettings');
    } catch (_) {}
  }

  /// Startbare Apps (Name, Paket) – für das App-Menü der Mini-Ansicht, wenn der Client Startbildschirm ist.
  Future<List<(String, String)>> launcherApps() async {
    if (demo) return const [('Einstellungen', 'settings'), ('Kamera', 'cam'), ('Rechner', 'calc'), ('Zello', 'zello')];
    if (!Platform.isAndroid) return const [];
    try {
      final l = await n8System.invokeListMethod<dynamic>('launcherApps') ?? const [];
      return [
        ('Android-Einstellungen', 'settings'),
        for (final e in l.whereType<Map>()) ('${e['label']}', '${e['package']}'),
      ];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<bool> launchApp(String pkg) async {
    if (!Platform.isAndroid || demo) return false;
    try {
      return await n8System.invokeMethod<bool>('launchApp', {'package': pkg}) ?? false;
    } catch (_) {
      return false;
    }
  }

  // ------------------------------------------------------------ Tastenbelegung & Gerät programmieren (1.40.0)
  /// Tastenfunktionen (kurz/lang, Drehknopf, Kanalliste, Tastensperre).
  late final KeyActions keys = KeyActions(this)..addListener(notifyListeners);

  /// Programmier-Dienst für den Desktop-Client („Gerät programmieren“), nur Android.
  late final CpsService cps = CpsService(this);
  /// 1.43.0: WLAN einrichten (Provisioning) – am Gerät, über „Programmieren“ und in der Mini-Ansicht
  final Wifi wifi = Wifi();

  /// Status-LED des Geräts (PoC, 1.44.0).
  late final LedController led = LedController(() => settings, demo: () => demo, onLog: log.info);

  /// 1.79.0: Kuando Busylight (USB, Linux/Windows) – Licht nach Zustand, Töne bei Ereignissen.
  /// 1.83.0: Android Auto (Bild, Knöpfe und Listen im Auto-Display, Lenkradtasten).
  late final CarBridge car = CarBridge(this);
  late final BusylightController busylight = BusylightController(() => settings, demo: () => demo, onLog: log.info);
  bool _keyMute = false;

  /// Geräteangaben von Android (Hersteller, Modell, Android-Version) – für „Gerät programmieren“.
  Map<String, dynamic> deviceInfo = {};

  /// Codeplug aus der CPS übernehmen und sofort anwenden. Das Kennwort nur, wenn [password] gesetzt ist.
  Future<void> applyCodeplug(Codeplug cp, {String? password}) async {
    final before = jsonEncode({'a': settings.toJson()['account'], 's': settings.toJson()['servers'], 'i': settings.serverIndex});
    final pwBefore = settings.account.password;
    settings.applyCodeplug(cp.settings, password: password);
    await saveSettings();
    audio.muted = qrt || _keyMute;
    await applyPocKeys();
    await applyPocActions();
    await applyKeyMap();
    _applyWakelock();
    // 1.76.0: Display-Menü aus der CPS sofort anwenden (Helligkeit, Display aus, Tastenlicht)
    unawaited(applyBrightness());
    unawaited(applyScreenOff());
    unawaited(applyKeyLight());
    if (cp.homeApp != homeDefault && Platform.isAndroid && !demo) await setHomeApp(cp.homeApp);
    cps.restartSoon(); // erst nach der Antwort an den Rechner (z. B. WLAN-Freigabe geändert)
    final after = jsonEncode({'a': settings.toJson()['account'], 's': settings.toJson()['servers'], 'i': settings.serverIndex});
    log.info('Gerät programmieren: Codeplug übernommen');
    // Neu anmelden im Hintergrund – die Antwort an den Rechner wartet nicht auf den FRN-Server
    if ((before != after || pwBefore != settings.account.password) && frn.state != FrnState.offline) {
      unawaited(disconnect().then((_) => connect())); // Konto/Server geändert → neu anmelden
    } else if (settings.autoConnect && frn.state == FrnState.offline && settings.account.complete && !demo) {
      unawaited(connect());
    }
    notifyListeners();
  }
  bool torchOn = false;

  /// Tastenbelegung und Drehknopf an Android übergeben (nur Codes mit Funktion; PTT-Tasten zusätzlich als PoC-PTT).
  Future<void> applyKeyMap() async {
    if (!Platform.isAndroid || demo) return;
    try {
      await n8System.invokeMethod('setKeyMap', {
        'keys': [
          for (final k in settings.keyMap)
            if (k.code > 0 && (k.short != 'none' || k.long != 'none')) {'code': k.code, 'short': k.short, 'long': k.long},
        ],
        'cw': settings.encoder.enabled ? settings.encoder.cw : 0,
        'ccw': settings.encoder.enabled ? settings.encoder.ccw : 0,
        'scroll': settings.encoder.enabled,
      });
    } catch (e) {
      log.warn('Tastenbelegung: $e');
    }
  }

  @override
  bool get transmitting => pttActive;

  @override
  Future<void> tuneChannel(int server, String room) async {
    final si = server.clamp(0, settings.servers.length - 1);
    if (si != settings.serverIndex) {
      final wasOnline = frn.state != FrnState.offline;
      if (wasOnline) await disconnect();
      settings.serverIndex = si;
      currentRoom = room;
      settings.server.room = room;
      await settings.save();
      log.info('Kanal: ${settings.server.label} / $room');
      if (wasOnline) await connect(room: room);
      notifyListeners();
      return;
    }
    log.info('Kanal: $room');
    await switchRoom(room);
  }

  @override
  void navKey(String key) => onNavKey?.call(key, 0);

  @override
  void changeVolume(double delta) {
    settings.rxVolume = ((settings.rxVolume + delta) * 10).round().clamp(0, 20) / 10;
    audio.volume = settings.rxVolume;
    unawaited(settings.save());
    notice('Lautstärke ${(settings.rxVolume * 100).round()} %');
    notifyListeners();
  }

  @override
  void toggleMute() {
    _keyMute = !_keyMute;
    audio.muted = qrt || _keyMute;
    notice(_keyMute ? 'Ton aus' : 'Ton an');
    notifyListeners();
  }

  /// Ton per Taste stumm (unabhängig von QRT).
  bool get keyMuted => _keyMute;

  @override
  void cycleStatus() => setStatus((settings.status + 1) % 3);

  @override
  void toggleConnect() => frn.state == FrnState.offline ? unawaited(connect()) : unawaited(disconnect());

  /// 1.67.0: Bluetooth in Benutzung (Audio-Gerät aktiv, BLE-PTT-Taste verbunden) – Zeichen in der Mini-Statuszeile.
  /// Vorführung: N8_BT=1.
  bool get miniBtActive => demo ? Platform.environment['N8_BT'] == '1' : (btAudio.active || (settings.blePtt && ble.connected));

  /// 1.67.0: Standort für die Mini-Statuszeile: 0 = nicht in Benutzung, 1 = sucht, 2 = Position da. Vorführung: N8_GPS=1|2.
  int get miniGps {
    final env = demo ? int.tryParse(Platform.environment['N8_GPS'] ?? '') : null;
    if (env != null) return env.clamp(0, 2);
    return aprs.locating ? (aprs.gpsOk ? 2 : 1) : 0;
  }

  // ------------------------------------------------------------ 1.71.0: Display-Helligkeit, Tastenlicht, Benachrichtigungs-LED

  /// Zustand der Tastenbeleuchtung vom Gerät (available, notifyLeds, charging, full, level, notifyCount, listener).
  Map<String, dynamic> keyLight = const {};

  /// Einstellungen der Tastenbeleuchtung ans Gerät geben (beim Start und nach jeder Änderung im Display-Menü).
  Future<void> applyKeyLight({String? radio, bool? dim, String? test, int? testMs, int? hints}) async {
    if (demo) {
      // Vorführung: N8_CHARGE=1 (lädt) | full (voll)
      final c = Platform.environment['N8_CHARGE'] ?? '';
      keyLight = {'available': true, 'notifyLeds': true, 'listener': true, 'charging': c.isNotEmpty, 'full': c == 'full'};
      return;
    }
    if (!Platform.isAndroid) return;
    final o = settings.miniLayout.options;
    try {
      keyLight = Map<String, dynamic>.from(await n8System.invokeMethod<Map>('keyLight', {
            'enabled': o['keyLight'] != false,
            'style': '${o['keyStyle'] ?? 'glow'}',
            'afterMs': ((o['keyAfter'] as int?) ?? 5) * 1000,
            'notify': o['ledNotify'] != false,
            'radio': ?radio,
            'dim': ?dim,
            'test': ?test,
            'testMs': ?testMs,
            'hints': ?hints,
          }) ??
          {});
    } catch (_) {}
  }

  /// 1.75.0: Eigene Hinweise des Clients für die gelbe Hinweis-LED: ungelesene Chat-Nachrichten und ein Update.
  /// (Auf Geräten mit wenig Speicher – z. B. YM-258, ro.config.low_ram – gibt Android keinen Benachrichtigungszugriff.)
  int get ownHints => unreadTotal + (updateAvailable ? 1 : 0);
  int _klHints = -1;
  void _syncHints() {
    final h = ownHints;
    if (h == _klHints) return;
    _klHints = h;
    unawaited(applyKeyLight(hints: h));
  }

  String _klRadio = '';
  void _keyLightRadio(String r) {
    if (r == _klRadio) return;
    _klRadio = r;
    unawaited(applyKeyLight(radio: r));
  }

  /// 1.75.0: LED-Test aus dem Display-Menü: tx (rot), rx (grün), notify (gelb blinkend), key (Tastenlicht).
  /// Geht über alle Wege zugleich: Firmware-Dienst (Zustandsdatei), eigene LED-Dateien, ELINK-Nachrichten.
  Future<void> ledTest(String kind, {int seconds = 4}) async {
    await applyKeyLight(test: kind, testMs: seconds * 1000);
    if (kind == 'tx' || kind == 'rx') {
      unawaited(led.test(LedSpec.parse(kind == 'tx' ? 'red:on' : 'green:on'), seconds: seconds, label: kind == 'tx' ? 'Senden' : 'Empfang'));
    }
  }

  /// Display-Helligkeit in % (0 = wie im System). Setzt die Systemhelligkeit (gilt dann auch außerhalb des Clients);
  /// darf der Client das nicht, gilt sie nur im Client-Fenster.
  Future<void> applyBrightness() async {
    final v = (settings.miniLayout.options['bright'] as int?) ?? 0;
    if (!Platform.isAndroid || demo || v <= 0) return;
    try {
      final r = Map<String, dynamic>.from(await n8System.invokeMethod<Map>('sysBrightness', {'value': (v * 255 / 100).round()}) ?? {});
      if (r['ok'] != true && screenDim < 0) await n8System.invokeMethod<bool>('brightness', {'level': v / 100});
    } catch (_) {}
  }

  /// 1.76.0: Zustand „Display aus“ vom Gerät: value (ms, wie im System gerade eingestellt), canWrite, ok.
  Map<String, dynamic> screenOffState = const {};

  /// 1.76.0 (Daniel): Zeit bis das Display ausgeht – setzt die Android-Systemeinstellung (WRITE_SETTINGS).
  /// 0 = wie im System: der Wert vor der ersten Änderung durch den Client wird wiederhergestellt. -1 = nie.
  bool _screenOffDemo = true;
  Future<void> applyScreenOff() async {
    if (demo && _screenOffDemo) {
      // Vorführung: N8_SCREEN_OFF=<Sekunden> (-1 = nie) setzt die Einstellung einmalig beim Start
      _screenOffDemo = false;
      final e = int.tryParse(Platform.environment['N8_SCREEN_OFF'] ?? '');
      if (e != null && miniScreenOffSteps.contains(e)) settings.miniLayout.options['screenOff'] = e;
    }
    final v = (settings.miniLayout.options['screenOff'] as int?) ?? 0;
    if (demo) {
      // Vorführung: N8_SCREEN_LOCKED=1 = Client darf die Systemeinstellung nicht ändern
      final locked = Platform.environment['N8_SCREEN_LOCKED'] == '1';
      screenOffState = {'value': v > 0 && !locked ? v * 1000 : (v < 0 && !locked ? 2147483647 : 30000), 'canWrite': !locked, 'ok': !locked};
      return;
    }
    if (!Platform.isAndroid) return;
    try {
      screenOffState = Map<String, dynamic>.from(await n8System.invokeMethod<Map>('screenOff', {'ms': v < 0 ? -1 : v * 1000}) ?? {});
      if (v != 0 && screenOffState['ok'] != true) log.warn('Display aus: Systemeinstellung nicht änderbar (WRITE_SETTINGS fehlt)');
    } catch (_) {}
    notifyListeners();
  }

  /// 1.67.0: Fensterhelligkeit (Android) – 0…1, < 0 = wie im System. Für den Bildschirmschoner der Mini-Ansicht.
  double screenDim = -1;
  Future<void> setScreenBrightness(double level) async {
    if (screenDim == level) return;
    screenDim = level;
    if (!Platform.isAndroid || demo) return;
    try {
      await n8System.invokeMethod<bool>('brightness', {'level': level});
      // 1.71.0: Display dunkel → Tastenlicht ausfaden; zurück → eigene Helligkeit wieder anwenden
      if (level >= 0) {
        unawaited(applyKeyLight(dim: true));
      } else {
        unawaited(applyBrightness());
      }
    } catch (_) {}
  }

  @override
  Future<void> toggleTorch() async {
    if (!Platform.isAndroid || demo) return;
    try {
      torchOn = await n8System.invokeMethod<bool>('torch', {'on': !torchOn}) ?? false;
      notifyListeners();
    } catch (_) {
      notice('Keine Taschenlampe', warn: true);
    }
  }

  Future<void> applyPocKeys() async {
    if (!Platform.isAndroid || demo) return;
    try {
      await n8System.invokeMethod('setPocKeys', {'keys': activePocKeys});
    } catch (_) {}
  }

  /// PTT-Taste des PoC-Geräts anlernen: nächster Tastendruck bzw. nächste Nachricht mit Tastencode.
  Future<void> startPocLearn({Duration timeout = const Duration(seconds: 15)}) async {
    pocLearning = true;
    final gen = ++_pocLearnGen;
    notifyListeners();
    unawaited(refreshPttState()); // 1.77.0: für den Hinweis auf die Bedienungshilfe
    if (Platform.isAndroid && !demo) {
      try {
        await n8System.invokeMethod('pocLearn', {'on': true});
      } catch (_) {}
    }
    Future<void>.delayed(timeout, () {
      if (!pocLearning || gen != _pocLearnGen) return;
      _stopPocLearn();
      // 1.77.0: Nichts angekommen – auf manchen Geräten (Motorola LEX L11) fängt die Firmware die Taste ab, bevor die
      // App sie sieht. Die Bedienungshilfe bekommt sie vorher.
      if (Platform.isAndroid && pttNative['service'] != true) {
        lastPocAction = 'Keine Taste angekommen – Bedienungshilfe „N8 Client – PTT-Taste“ einschalten und erneut anlernen';
        notice('PTT-Taste nicht erkannt: Bitte die Bedienungshilfe „N8 Client – PTT-Taste“ einschalten.', warn: true);
      } else {
        lastPocAction = 'Keine Taste angekommen (15 s)';
      }
      notifyListeners();
    });
  }

  int _pocLearnGen = 0;

  /// 1.81.0: Während eine Bluetooth-Taste angelernt wird, auch auf Tastendrücke achten – Bluetooth-PTTs mit
  /// Tastatur-/HID-Profil oder als Headset-Medientaste melden sich nicht über BLE-Merkmale, sondern als Taste.
  /// Liefert den angelernten Code oder null (nichts gekommen bzw. kein Android).
  Future<int?> learnBluetoothKey({Duration timeout = const Duration(seconds: 30)}) async {
    if (!Platform.isAndroid || demo) return null;
    final got = pocLearned.first.then<int?>((c) => c).timeout(timeout, onTimeout: () => null);
    await startPocLearn(timeout: timeout);
    return got;
  }

  /// Anlernen beenden (z. B. wenn die BLE-Taste angelernt wurde).
  void stopPocLearn() {
    if (pocLearning) _stopPocLearn();
  }

  void _stopPocLearn() {
    pocLearning = false;
    if (Platform.isAndroid && !demo) unawaited(n8System.invokeMethod('pocLearn', {'on': false}).catchError((_) => null));
    notifyListeners();
  }

  void _onPocKeyLearned(int code, [String detail = '']) {
    if (!pocLearning || code <= 0) return;
    final keys = {...pocExtraKeys, code}.toList();
    settings.pocKeys = keys.map(keyCodeLabel).join(', ');
    final media = mediaKeyName(code);
    lastPocAction = 'Taste ${keyCodeLabel(code)}${media == null ? '' : ' ($media)'} angelernt';
    log.info('PoC-PTT-Taste angelernt: ${keyCodeLabel(code)}${detail.isEmpty ? '' : ' – $detail'}');
    _stopPocLearn();
    _pocLearned.add(code);
    unawaited(saveSettings().then((_) => applyPocKeys()));
  }

  /// 1.81.0: Medientaste eines Bluetooth-Headsets (über die Mediensitzung, auch im Hintergrund). Kurzer Druck schaltet
  /// Senden ein/aus, langes Halten sendet, solange gehalten (siehe [MediaPttLogic]).
  void onMediaKey(bool down, String action) {
    if (down) lastPocAction = action;
    switch (mediaPtt.onKey(down, pttActive, DateTime.now())) {
      case MediaPttAction.start:
        log.info('$action – Senden ein');
        pttDown('media');
      case MediaPttAction.stop:
        log.info('$action – Senden aus');
        pttUp(pttSource.isEmpty ? 'media' : pttSource, force: true);
      case MediaPttAction.none:
        break;
    }
    notifyListeners();
  }

  /// 1.81.0: Taste eines Bluetooth-/USB-Geräts, die nicht als PTT belegt ist – im „Zuletzt empfangen“ zeigen, damit
  /// man sieht, was eine Bluetooth-PTT überhaupt meldet (Praxisbug Hytera P50).
  void onExternalKey(int code, String device) {
    if (code <= 0) return;
    final now = DateTime.now();
    if (code == _extKeyLast && now.difference(_extKeyAt) < const Duration(seconds: 2)) return;
    _extKeyLast = code;
    _extKeyAt = now;
    final media = mediaKeyName(code);
    lastPocAction = 'Taste ${keyCodeLabel(code)}${media == null ? '' : ' ($media)'}${device.isEmpty ? '' : ' von „$device“'}'
        ' – nicht als PTT belegt, „Taste anlernen“';
    log.info('Externe Taste ${keyCodeLabel(code)}${device.isEmpty ? '' : ' ($device)'} – nicht belegt');
    notifyListeners();
  }

  /// Bluetooth-Audio: [mode] 'headset' (Ton und Mikrofon über das Freisprechprofil), 'media' (Ton in voller Qualität
  /// über A2DP, Mikrofon am Gerät) oder 'off'.
  Future<void> setBtMode(String mode) async {
    btHint = '';
    settings.btAudioRoute = mode == 'headset';
    settings.btMedia = mode == 'media';
    await saveSettings();
    await _applyBtRoute();
    notifyListeners();
  }

  /// Kompatibel zum Schalter „Mikrofon und Ton über das Bluetooth-Headset“.
  Future<void> setBtAudioRoute(bool on) => setBtMode(on ? 'headset' : 'off');

  DateTime _btApplied = DateTime(2000);

  Future<void> _applyBtRoute() async {
    _btApplied = DateTime.now();
    final headset = settings.btAudioRoute;
    // Reihenfolge: erst die Route im System (SCO aufbauen), dann Ausgabe/Mikrofon mit passenden Attributen neu öffnen
    final ok = await btAudio.setBluetoothRoute(headset, media: settings.btMedia, address: settings.btVoiceAddress);
    _btLinkOn = headset && ok;
    await audio.setVoiceRoute(headset && ok, inputDevice: settings.inputDevice);
    // nach Bedarf: Sprachverbindung gleich wieder trennen, sie wird bei RX/TX aufgebaut
    if (headset && ok && btOnDemandActive && talker == null && !pttActive) await _btLink(false);
    if (headset && !ok) log.warn('Kein Bluetooth-Headset mit Freisprechprofil gefunden – Mikrofon bleibt am Gerät');
    if (headset && ok) log.info('Bluetooth-Headset-Modus: ${btAudio.communication} (Mikrofon über BT: ${btAudio.micOverBt})');
    if (settings.btMedia) log.info('Bluetooth-Ton als Medien (A2DP)');
  }

  String _routeSig = '';
  Timer? _routeDebounce;

  /// Audio-Route geändert (Bluetooth-Gerät getrennt/verbunden, Ein- oder Ausgang gewechselt): Mikrofon kurz darauf
  /// neu öffnen, damit der Aufnahme-Stream an der neuen Route hängt – sonst käme nach einem Reconnect keine Modulation.
  void _onAudioRouteChanged() {
    final sig = [
      ...btAudio.devices.map((d) => d.name),
      '|',
      ...btAudio.inputs.map((p) => '${p.name}/${p.type}'),
      '|',
      btAudio.communication,
    ].join(',');
    if (sig == _routeSig) return;
    final first = _routeSig.isEmpty;
    _routeSig = sig;
    if (first || !audio.inputReady && audio.inputError.contains('Mikrofon')) return;
    _routeDebounce?.cancel();
    _routeDebounce = Timer(const Duration(milliseconds: 700), () => unawaited(audio.restartInput('Audio-Route geändert')));
  }

  /// Headset neu verbunden oder Route verloren: Headset-Modus erneut herstellen (höchstens alle 5 s).
  void _checkBtRoute() {
    if (!settings.btAudioRoute || !nativeBridge) return;
    if (btAudio.micOverBt || btAudio.devices.isEmpty) return;
    if (btOnDemandActive && !_btLinkOn) return; // absichtlich getrennt (Ruhe)
    if (DateTime.now().difference(_btApplied) < const Duration(seconds: 5)) return;
    unawaited(_applyBtRoute());
  }

  Future<void> _initInput() async {
    if (Platform.isMacOS || Platform.isIOS) {
      // macOS/iOS: eigene Abfrage (AVFoundation) – löst beim ersten Mal den System-Dialog aus. permission_handler
      // kann das auf macOS gar nicht und meldet auf iOS ohne Podfile-Schalter immer „abgelehnt“.
      var st = await MacMic.status();
      if (st == 'unknown') st = 'granted'; // Kanal nicht erreichbar: Aufnahme versuchen, iOS/macOS fragt dann selbst
      if (st == 'notDetermined') st = await MacMic.request() ? 'granted' : 'denied';
      if (st != 'granted') {
        audio.inputError = 'Kein Zugriff auf das Mikrofon – ${MacMic.describe(st)}';
        log.warn(audio.inputError);
        return;
      }
    } else if (Platform.isAndroid) {
      final st = await Permission.microphone.status;
      if (!st.isGranted) {
        final r = await Permission.microphone.request();
        if (!r.isGranted) {
          audio.inputError = 'Kein Zugriff auf das Mikrofon – unter Einstellungen → System → Berechtigungen freigeben';
          log.warn(audio.inputError);
          return;
        }
      }
    }
    await audio.initInput(deviceId: settings.inputDevice);
    if (!audio.inputReady) log.warn('Mikrofon: ${audio.inputError}');
  }

  void _applyAudioSettings() {
    audio.txGainDb = settings.txGainDb;
    audio.agc = settings.agc;
    audio.noiseGate = settings.noiseGate;
    audio.androidCompat = settings.micCompat;
    audio.noiseGateDb = settings.noiseGateDb;
    audio.volume = settings.rxVolume;
  }

  void _applyWakelock() {
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        WakelockPlus.toggle(enable: settings.keepScreenOn && frn.online);
      } catch (_) {}
    }
  }

  Future<void> saveSettings() async {
    await settings.save();
    radioSkin = RadioSkin.byId(settings.radioSkin);
    _applyAudioSettings();
    if (Platform.isAndroid && !demo) unawaited(applyPttBehaviour());
    notifyListeners();
  }

  // ------------------------------------------------------------ Verbindung
  Future<void> connect({String? room}) async {
    if (demo) return;
    final a = settings.account;
    if (!a.complete) {
      log.warn('FRN-Konto unvollständig – Rufzeichen, Name, E-Mail und Passwort unter Einstellungen → Konto & Server eintragen');
      notifyListeners();
      return;
    }
    final s = settings.server;
    final r = (room ?? (currentRoom.isNotEmpty ? currentRoom : s.room)).trim();
    currentRoom = r.isEmpty ? 'Test' : r;
    frn.backupHost = '';
    frn.backupPort = 0;
    unawaited(frn.connect(
      FrnLogin(
        host: s.host.trim(),
        port: s.port,
        email: a.email.trim(),
        password: a.password,
        on: a.onField,
        band: switch (settings.opMode) {
          'gateway' => settings.gatewayBand,
          'crosslink' => 'Crosslink',
          _ => a.band.trim().isEmpty ? 'PC Only' : a.band.trim(),
        },
        clientType: switch (settings.opMode) {
          'gateway' => 1,
          'crosslink' => 0,
          _ => 2,
        },
        description: a.description.trim(),
        country: a.country.trim(),
        city: a.city.trim(),
        room: currentRoom,
      ),
      fallbackHost: settings.useBackup ? s.backupHost.trim() : '',
      fallbackPort: s.backupPort,
    ));
    _startRoomInfo();
    unawaited(_keepAwake(true));
    unawaited(_updateBackground()); // Dienst jetzt starten (App im Vordergrund) – Android erlaubt Mikrofon-Dienste nur so
    notifyListeners();
  }

  Future<void> disconnect() async {
    if (pttActive) pttUp(pttSource, force: true);
    await frn.disconnect();
    await background.stop();
    await _keepAwake(false);
    _roomInfoTimer?.cancel();
    _stopHello();
    // laufenden Empfang ordentlich beenden (Wiedergabe stoppen, Funkgerät im Gateway-Betrieb abtasten)
    if (talker != null) _endRx();
    _applyWakelock();
    notifyListeners();
  }

  /// Raum wechseln: FRN kennt pro Verbindung genau einen Raum – also ab- und neu anmelden.
  Future<void> switchRoom(String room) async {
    if (room == currentRoom && frn.online) return;
    currentRoom = room;
    settings.server.room = room;
    unawaited(settings.save());
    chatTarget = '';
    unread.remove(room);
    if (frn.state != FrnState.offline) {
      await frn.disconnect(silent: true);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      await connect(room: room);
    }
    notifyListeners();
  }

  void _startRoomInfo() {
    _roomInfoTimer?.cancel();
    if (!settings.roomCountsFromDashboard) return;
    Future<void> load() async {
      final info = await fetchRoomInfo(settings.server.host.trim());
      if (info.isNotEmpty) {
        roomInfo = info;
        notifyListeners();
      }
    }

    unawaited(load());
    _roomInfoTimer = Timer.periodic(const Duration(seconds: 30), (_) => load());
  }

  // ------------------------------------------------------------ N8-Kennung und Rollen (Portal ab 2.46)
  /// Rolle einer Station (1.35.0): Owner/Raum-Owner aus Anmeldung bzw. Portal, Admin aus der Admin-Liste des FRN-Servers
  /// (selbst empfangen oder vom Portal gelesen – die jüngere zählt). Bis 1.34.0 galt für die eigene Station nur die AL der
  /// Anmeldung und für andere nur das Portal, das seinerseits nur die AL der Anmeldung kannte – nach AA/DA, nach einem
  /// Neustart des Portals oder bei einem abgelehnten Befehl passten die Abzeichen nicht mehr zum Raum.
  String roleOf(FrnStation s, {bool confirmedOnly = false}) => resolveRole(
        own: isOwn(s),
        ownAccess: frn.access,
        portal: extraOf(s),
        portalAt: helloAt,
        inAdminList: inAdminList(s),
        adminListAt: frn.listsAt['admins'],
        confirmedOnly: confirmedOnly,
      );

  /// Wartet die Rolle der Station noch auf Bestätigung (eigene Vergabe oder Vermutung des Portals nach AA/DA)?
  bool rolePending(FrnStation s) => adminPendingOf(s) != null || (extraOf(s)?.pending ?? false);

  /// Steht die Station in der Admin-Liste, die der FRN-Server geschickt hat? null = keine Liste (nur für Admins/Owner).
  bool? inAdminList(FrnStation s) {
    final l = frn.lists['admins'];
    if (l == null) return null;
    final id = normId(s.modId), call = s.callsign.toUpperCase();
    return l.any((e) => (e.id.isNotEmpty && normId(e.id) == id) || (e.callsign.isNotEmpty && e.callsign == call));
  }

  /// Eigene Rolle (für Kopfzeile und Verwalten).
  String get ownRole {
    for (final s in stations) {
      if (isOwn(s)) return roleOf(s);
    }
    return roleOfAccess(frn.access);
  }

  /// N8-Client-Version einer Station (null = anderer Client oder unbekannt). Die eigene Station kennt sich selbst.
  String? n8VersionOf(FrnStation s) {
    final x = extraOf(s);
    if (x != null && x.isN8) return x.n8Version;
    if (isOwn(s) && (settings.n8Hello || demo)) return version;
    return null;
  }

  StationExtra? extraOf(FrnStation s) => extrasById[s.id] ?? extrasByCall[s.callsign.toUpperCase()];

  // ------------------------------------------------------------ APRS (1.56.0)
  /// GPS-Position smart an APRS-IS melden (Einstellungen → Konto & Server → APRS).
  late final AprsService aprs = AprsService(this);

  @override
  bool get frnOnline => frn.state != FrnState.offline;
  @override
  String get frnRoom => frn.online ? currentRoom : '';
  @override
  String get frnServer => frn.online ? frn.connectedHost : '';
  @override
  bool get mobileDevice => Platform.isAndroid || Platform.isIOS;
  @override
  bool get pocDevice => poc.isPoc;
  @override
  String get deviceLabel {
    final os = switch (platformKey) {
      'android' => 'Android',
      'ios' => 'iOS',
      'macos' => 'macOS',
      'windows' => 'Windows',
      'linux' => 'Linux',
      _ => '',
    };
    final dev = poc.isPoc ? ' PoC ${[poc.vendor, poc.model].where((e) => e.isNotEmpty).join(' ')}'.trimRight() : '';
    return '$os$dev';
  }

  @override
  void aprsChanged() => notifyListeners();

  /// Einstellung im APRS-Block geändert.
  void aprsSettingsChanged() {
    unawaited(settings.save());
    if (demo) return notifyListeners(); // Vorführung: kein GPS, kein Netz
    aprs.update();
    if (settings.aprsOn) unawaited(_updateBackground());
    notifyListeners();
  }

  static String get platformKey => Platform.isAndroid
      ? 'android'
      : Platform.isIOS
          ? 'ios'
          : Platform.isMacOS
              ? 'macos'
              : Platform.isWindows
                  ? 'windows'
                  : Platform.isLinux
                      ? 'linux'
                      : 'other';

  /// Einstellung „Am Server als N8-Client erkennbar sein“ umgeschaltet.
  void n8HelloChanged() {
    if (settings.n8Hello && frn.online) {
      _startHello();
    } else {
      _stopHello();
    }
    notifyListeners();
  }

  void _startHello() {
    _stopHello();
    if (demo || !settings.n8Hello) return;
    _helloTries = 0;
    _helloState(false, 'Melde mich beim N8-Portal …');
    _helloTimer = Timer(const Duration(seconds: 3), _hello);
  }

  void _stopHello() {
    _helloTimer?.cancel();
    _helloTimer = null;
    if (demo) return;
    helloOk = false;
    helloInfo = '';
    extrasById = {};
    extrasByCall = {};
  }

  void _helloState(bool ok, String info) {
    helloOk = ok;
    helloInfo = info;
    helloAt = DateTime.now();
    notifyListeners();
  }

  Future<void> _hello() async {
    if (_helloRunning) return;
    _helloRunning = true;
    try {
      await _helloOnce();
    } finally {
      _helloRunning = false;
    }
  }

  Future<void> _helloOnce() async {
    if (!frn.online || frn.ownId.isEmpty || !settings.n8Hello) return;
    final bases = n8PortalBases(settings.n8Portal, {frn.connectedHost, settings.server.host});
    final a = await sendN8Hello(bases, {
      'callsign': settings.account.callsign.trim().toUpperCase(),
      'id': frn.ownId,
      'room': currentRoom,
      'name': 'N8-Client',
      'version': version,
      'os': platformKey,
      'mode': settings.opMode,
    }, last: _helloBase);
    if (!frn.online) return;
    final r = a.result;
    _helloBase = a.base ?? _helloBase;
    Duration next;
    switch (r.status) {
      case 200:
        if (_helloTries >= 0) log.info('Am Server als N8-Client gemeldet: ${a.base} (${r.byId.length} Stationen im Raum)');
        _helloTries = -1; // ab jetzt nur noch auffrischen
        extrasById = r.byId;
        extrasByCall = r.byCallsign;
        _helloState(true, '🔒 Erkannt über ${a.base} (verschlüsselt) · ${r.byId.length} Stationen im Raum');
        _checkAdminPending();
        next = adminPending.isNotEmpty ? const Duration(seconds: 3) : const Duration(seconds: 60);
      case 404: // der Server hat die Anmeldung noch nicht im Protokoll – kurz warten, dann jede Minute
        if (_helloTries < 0) {
          next = const Duration(seconds: 30);
        } else if (++_helloTries <= 6) {
          next = const Duration(seconds: 5);
          _helloState(false, 'Warte, bis das Portal (${a.base}) die Anmeldung sieht …');
        } else {
          next = const Duration(seconds: 60);
          if (_helloTries == 7) log.warn('N8-Kennung: ${a.base} findet ${settings.account.callsign} (ID ${frn.ownId}) nicht im Raum $currentRoom');
          _helloState(false, 'Das Portal ${a.base} findet diese Station nicht (Rufzeichen ${settings.account.callsign}, ID ${frn.ownId}, Raum $currentRoom) – neuer Versuch jede Minute');
        }
      case 429:
        next = const Duration(seconds: 90);
        _helloState(false, 'Zu viele Anfragen an ${a.base} – neuer Versuch in 90 s');
      case 426: // das Portal hat die Anfrage nicht als HTTPS erkannt (z. B. falsch eingerichteter Proxy davor)
        log.warn('N8-Kennung: ${a.base} verlangt HTTPS und hat die Anfrage nicht als verschlüsselt erkannt');
        _helloState(false, 'Das Portal ${a.base} nimmt die Meldung nur verschlüsselt an – Proxy/HTTPS des Portals prüfen. Neuer Versuch in 5 min');
        next = const Duration(minutes: 5);
      case 403:
        log.warn('N8-Kennung: ${a.base} ordnet die Anfrage keiner Verbindung zu (andere Adresse)');
        _helloState(false, 'Das Portal ${a.base} ordnet die Anfrage keiner Verbindung zu (andere Adresse) – neuer Versuch in 5 min');
        next = const Duration(minutes: 5);
      default: // kein Portal erreichbar – seltener erneut versuchen (Portal kann später dazukommen)
        log.warn('N8-Kennung: kein N8-Portal erreichbar – ${a.error}');
        _helloState(false, 'Kein N8-Portal über HTTPS erreichbar (${bases.join(', ')}). Portal-Adresse unten eintragen, z. B. https://www.example.org');
        next = const Duration(minutes: 5);
    }
    _helloTimer = Timer(next, _hello);
  }

  // ------------------------------------------------------------ Admin vergeben/entziehen mit Bestätigung (1.34.0)
  // Der FRN-Server teilt einer Station ihre neue Rolle erst bei der nächsten Anmeldung mit; die Stationsliste ändert sich
  // nach AA/DA nicht. Sichtbar wird die Vergabe nur über das N8-Portal (liest den Befehl aus dem Server-Log) oder – für
  // den Server-Owner – über die Admin-Liste des Servers. Bis 1.33.0 kam die Rolle erst mit der nächsten minütlichen
  // Abfrage, ohne jede Rückmeldung dazwischen: Es sah aus, als wäre nichts passiert (Video von Daniel, 03.12.2026).
  // Jetzt: sofortiger Hinweis, „wartet …“ an der Station, Rollen alle 3 s neu abfragen, nach 15 s klare Meldung.

  String _pendingKey(FrnStation s) => s.modId.isNotEmpty ? s.modId : s.callsign.toUpperCase();

  AdminPending? adminPendingOf(FrnStation s) => adminPending[_pendingKey(s)];

  /// Admin-Rechte vergeben ([add]) oder entziehen und auf die Bestätigung warten.
  void requestAdmin(FrnStation s, {required bool add}) {
    final what = add ? 'Admin-Rechte für ${s.callsign}' : 'Entzug der Admin-Rechte von ${s.callsign}';
    if (!frn.canGrantAdmin) {
      notice('$what: dein Zugang (${frn.access.isEmpty ? 'OK' : frn.access}) darf das nicht.', warn: true);
      return;
    }
    if (!frn.online) {
      notice('$what nicht gesendet – keine Verbindung zum FRN-Server.', warn: true);
      return;
    }
    if (s.modId.isEmpty) {
      notice('$what nicht gesendet – die Station hat keine Kennung.', warn: true);
      return;
    }
    add ? frn.addAdmin(s.modId) : frn.removeAdmin(s.modId);
    log.info('$what gesendet (${add ? 'AA' : 'DA'}, ID ${s.modId}) – warte auf Bestätigung');
    if (demo) {
      // Demo/Screenshots: Portal-Antwort nachstellen
      final key = s.id.isNotEmpty ? s.id : s.callsign.toUpperCase();
      final old = extraOf(s) ?? const StationExtra();
      extrasById = {...extrasById, key: StationExtra(role: add ? 'admin' : '', n8Version: old.n8Version, n8Os: old.n8Os, n8Mode: old.n8Mode)};
      final list = [...?frn.lists['admins']]..removeWhere((e) => normId(e.id) == normId(s.modId) || e.callsign == s.callsign.toUpperCase());
      if (add) list.add(FrnListEntry(parseTags('<ON>${s.callsign}, ${s.name}</ON><ID>${s.modId}</ID>'), ''));
      frn.lists['admins'] = list;
      frn.listsAt['admins'] = DateTime.now();
      notice(add ? '${s.callsign} ist jetzt Admin.' : '${s.callsign} ist kein Admin mehr.');
      notifyListeners();
      return;
    }
    final key = _pendingKey(s);
    adminPending[key]?.timer.cancel();
    adminPending[key] = AdminPending(add, s.callsign, s.modId, DateTime.now(), Timer(adminConfirmWindow, () => _adminTimeout(key)));
    if (settings.n8Hello) {
      notice('$what gesendet – warte auf Bestätigung …');
      _helloTimer?.cancel();
      _helloTimer = Timer(const Duration(seconds: 2), _hello);
    } else {
      notice('$what gesendet. Ohne „Am Server als N8-Client erkennbar sein“ kann der Client die Vergabe nicht bestätigen – '
          'sichtbar wird sie bei der nächsten Anmeldung von ${s.callsign}.');
    }
    notifyListeners();
  }

  /// 1.35.0: Eintrag der Admin-Liste entfernen – ist die Station im Raum, mit Bestätigung wie an der Station.
  void removeAdminEntry(FrnListEntry e) {
    final st = stations.where((s) => (e.id.isNotEmpty && normId(s.modId) == normId(e.id)) || (e.callsign.isNotEmpty && s.callsign.toUpperCase() == e.callsign)).firstOrNull;
    if (st != null) return requestAdmin(st, add: false);
    if (!frn.canGrantAdmin || !frn.online || e.id.isEmpty) {
      notice('Admin ${e.title} nicht entfernt – ${!frn.online ? 'keine Verbindung' : e.id.isEmpty ? 'keine Kennung' : 'dein Zugang darf das nicht'}.', warn: true);
      return;
    }
    frn.removeAdmin(e.id);
    log.info('Admin entfernen: ${e.title} (DA, ID ${e.id}) gesendet');
    notice('Entzug der Admin-Rechte von ${e.title} gesendet – die Admin-Liste des Servers zeigt das Ergebnis.');
  }

  /// 1.35.0: Stumm schalten, aufheben, sperren, entsperren mit Rückmeldung. [id] = Kennung aus Stations- oder Serverliste.
  /// Ob es gewirkt hat, zeigt die Liste des Servers (Stumm-Symbol an der Station, Einträge unter „Verwalten“).
  void moderate(String cmd, String id, String who) {
    final (what, send) = switch (cmd) {
      'mute' => ('Stumm schalten', frn.mute),
      'unmute' => ('Stummschaltung aufheben', frn.unmute),
      'block' => ('Sperre', frn.block),
      'unblock' => ('Sperre aufheben', frn.unblock),
      _ => throw ArgumentError(cmd),
    };
    if (!frn.online) {
      notice('$what für $who nicht gesendet – keine Verbindung zum FRN-Server.', warn: true);
      return;
    }
    if (id.isEmpty) {
      notice('$what für $who nicht gesendet – keine Kennung.', warn: true);
      return;
    }
    send(id);
    log.info('$what: $who (ID $id) gesendet');
    notice('$what für $who gesendet.');
  }

  bool _adminConfirmed(AdminPending p) {
    final st = stationById(p.id);
    if (st == null) {
      final x = extrasById[p.id] ?? extrasByCall[p.callsign.toUpperCase()];
      if (x == null || x.pending) return false;
      return p.add ? x.role.isNotEmpty : x.role.isEmpty;
    }
    // 1.35.0: nur bestätigte Quellen – die Vermutung des Portals gleich nach AA/DA ist noch keine Bestätigung
    final role = roleOf(st, confirmedOnly: true);
    return p.add ? role.isNotEmpty : role != 'admin';
  }

  void _checkAdminPending() {
    for (final k in adminPending.keys.toList()) {
      final p = adminPending[k]!;
      if (!_adminConfirmed(p)) continue;
      p.timer.cancel();
      adminPending.remove(k);
      final t = p.add ? '${p.callsign} ist jetzt Admin.' : '${p.callsign} ist kein Admin mehr.';
      log.info('$t (bestätigt nach ${DateTime.now().difference(p.at).inSeconds} s)');
      notice(t);
    }
    notifyListeners();
  }

  void _adminTimeout(String key) {
    final p = adminPending.remove(key);
    if (p == null) return;
    if (_adminConfirmed(p)) {
      notice(p.add ? '${p.callsign} ist jetzt Admin.' : '${p.callsign} ist kein Admin mehr.');
      notifyListeners();
      return;
    }
    final what = p.add ? 'Vergabe der Admin-Rechte an ${p.callsign}' : 'Entzug der Admin-Rechte von ${p.callsign}';
    final why = !helloOk
        ? 'Das N8-Portal ist nicht erreichbar, deshalb kann der Client sie nicht prüfen – sichtbar wird sie bei der nächsten Anmeldung von ${p.callsign}.'
        : 'Der FRN-Server hat den Befehl offenbar nicht angenommen (Zugang ${frn.access}). Je nach Server darf nur der '
            'Server-Owner Admins ernennen. Details: Ereignisprotokoll und im N8-Portal /api/admin/moderation.';
    log.warn('$what nach ${adminConfirmWindow.inSeconds} s nicht bestätigt. $why');
    notice('$what nicht bestätigt. $why', warn: true);
    notifyListeners();
  }

  FrnStation? stationByIndex(int i) => (i > 0 && i <= stations.length) ? stations[i - 1] : null;
  FrnStation? stationById(String id) {
    for (final s in stations) {
      if (s.id == id || (s.ip.isNotEmpty && s.ip == id)) return s;
    }
    return null;
  }

  bool isOwn(FrnStation s) =>
      (frn.ownId.isNotEmpty && s.id == frn.ownId) || s.callsign.toUpperCase() == settings.account.callsign.trim().toUpperCase();

  void _onFrn(FrnEvent e) {
    switch (e) {
      case FrnStateEvent():
        _gatewayMonitor(); // Client-VOX nur, solange verbunden
        aprs.update(); // APRS: starten/stoppen, Raumwechsel melden
        if (e.state == FrnState.online) {
          _applyWakelock();
          _startHello();
          if (_pttWait != null) Future<void>.delayed(const Duration(milliseconds: 600), _pttWaitOnline);
          unawaited(_updateBackground());
          try {
            frn.setStatus(settings.status);
          } catch (_) {}
        }
        if (e.state != FrnState.online) _stopHello();
        if (e.state == FrnState.offline) {
          _applyWakelock();
          _pttWait = null;
          unawaited(background.stop());
          unawaited(_keepAwake(false));
        } else if (e.state != FrnState.online) {
          unawaited(_updateBackground());
        }
      case FrnClientsEvent():
        if (!demo) db.upsertStations(e.stations);
        // 1.86.0: Server meldet „niemand spricht“ – Rest im Wiedergabepuffer gleich ausspielen (kein Stottern am Ende)
        if (frn.rxActive && frn.talkerFromList == 0) audio.rxEnding();
        // neue Station im Raum: Rollen bald auffrischen statt erst nach einer Minute
        if (_helloTries < 0 && e.stations.any((st) => !extrasById.containsKey(st.id))) {
          _helloTimer?.cancel();
          _helloTimer = Timer(const Duration(seconds: 4), _hello);
        }
        unawaited(_updateBackground());
      case FrnRoomsEvent():
        rooms = e.rooms;
      case FrnTextEvent():
        _onText(e);
      case FrnListEvent():
        if (e.kind == 'admins' && adminPending.isNotEmpty) _checkAdminPending();
      case FrnRxStartEvent():
        if (loopPhase.isNotEmpty) stopLoopTest();
        final st = stationByIndex(e.index);
        talker = Talker(st, e.index, DateTime.now());
        heard.insert(0, HeardEntry(talker!.callsign, talker!.name, st?.city ?? '', talker!.start, Duration.zero));
        if (heard.length > 50) heard.removeLast();
        rxCall = LiveCall(CallRecord(
            callsign: talker!.callsign, name: talker!.name, city: st?.city ?? '', band: st?.band ?? '', tx: false, start: talker!.start));
        audio.rxStart();
        gateway.rx(true);
        busylight.event('rx');
        unawaited(_updateBackground());
      case FrnRxAudioEvent():
        _lastActivity = DateTime.now();
        audio.rxAudio(e.pcm);
        rxCall?.addPcm(e.pcm);
      case FrnRxEndEvent():
        _endRx();
      case FrnTxEvent():
        if (e.state == TxState.tx && settings.grantBeep) unawaited(audio.beep(freq: 1200, ms: 70, level: .18));
        if (e.state == TxState.idle && (pttActive || _tail != null)) {
          // Server hat nicht freigegeben oder Verbindung weg
          _stopTxLocal();
        }
      case FrnInfoEvent():
        log.add(e.level, e.text);
    }
    notifyListeners();
  }

  /// Empfang beenden – zuerst den Zustand zurücksetzen, dann Statistik und Audio. Wirft ein späterer Schritt eine
  /// Ausnahme, bleibt die Anzeige trotzdem nicht auf „RX“ hängen.
  void _endRx() {
    _lastActivity = DateTime.now();
    _rxEndAt = _lastActivity;
    final t = talker;
    final c = rxCall;
    talker = null;
    rxCall = null;
    lastTalker = t;
    try {
      if (t != null && heard.isNotEmpty) heard.first.duration = DateTime.now().difference(t.start);
    } catch (_) {}
    try {
      audio.rxStop();
    } catch (e) {
      log.warn('Audio-Stopp: $e');
    }
    gateway.rx(false);
    try {
      if (c != null) {
        c.finish();
        today.add(c.rec);
        lastCall = c.rec;
        if (!demo) db.addCall(c.rec);
      }
    } catch (e) {
      log.warn('Statistik: $e');
    }
    unawaited(_updateBackground().catchError((_) {}));
  }

  /// Wächter: zeigt die Oberfläche noch „RX“, obwohl der Client keinen Empfang mehr hat (z. B. Ereignis verloren,
  /// Verbindungsabbruch mitten im Durchgang), wird der Durchgang hier beendet.
  void _rxWatchdog() {
    if (demo || talker == null) return;
    if (!frn.rxActive || frn.state != FrnState.online) {
      _endRx();
      notifyListeners();
    }
  }

  void _onText(FrnTextEvent e) {
    final st = stationById(e.fromId);
    final from = st?.callsign ?? (e.fromId == 'system' || e.fromId.isEmpty ? 'Server' : e.fromId);
    final key = e.private ? '@${st?.callsign ?? e.fromId}' : currentRoom;
    final msg = ChatMessage(
      time: DateTime.now(),
      room: currentRoom,
      fromId: e.fromId,
      from: st == null ? from : st.label,
      text: stripHtml(e.text),
      kind: e.fromId == 'system' || st == null && !e.private ? ChatKind.system : (e.private ? ChatKind.private : ChatKind.public),
    );
    (chat[key] ??= []).add(msg);
    if ((chat[key]!.length) > 500) chat[key]!.removeAt(0);
    if (settings.cacheChat && !demo) db.addChat(key, msg);
    final active = e.private ? (chatTarget == e.fromId) : chatTarget.isEmpty;
    if (!active || !_chatVisible) unread[key] = (unread[key] ?? 0) + 1;
    if (msg.kind != ChatKind.system) busylight.event(e.private ? 'pm' : 'chat');
  }

  bool _chatVisible = true;
  set chatVisible(bool v) {
    _chatVisible = v;
    if (v) markRead();
  }

  String get chatKey {
    if (chatTarget.isEmpty) return currentRoom;
    final st = stationById(chatTarget);
    return '@${st?.callsign ?? chatTarget}';
  }

  List<ChatMessage> get chatMessages => chat[chatKey] ?? const [];
  int get unreadTotal => unread.values.fold(0, (a, b) => a + b);

  void markRead() {
    if (unread.remove(chatKey) != null) notifyListeners();
  }

  /// Chat leeren: nur die gerade offene Unterhaltung (Raum bzw. privat – eine private wird dabei geschlossen)
  /// oder mit [all] alle Unterhaltungen. Betrifft nur die Anzeige hier, nicht den Server.
  void clearChat({bool all = false}) {
    if (all) {
      chat.clear();
      unread.clear();
      chatTarget = '';
      db.clearChat();
    } else {
      final k = chatKey;
      chat.remove(k);
      db.clearChat(k);
      unread.remove(k);
      if (k.startsWith('@')) chatTarget = '';
    }
    log.info(all ? 'Alle Chats geleert' : 'Chat „${all ? '' : chatKey}“ geleert');
    notifyListeners();
  }

  void openPrivate(String id) {
    chatTarget = id;
    markRead();
    notifyListeners();
  }

  void sendChat(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    if (!demo) frn.sendText(t, toId: chatTarget);
    final key = chatKey;
    final own = ChatMessage(
      time: DateTime.now(),
      room: currentRoom,
      fromId: frn.ownId,
      from: settings.account.callsign.trim().isEmpty ? 'Ich' : settings.account.onField,
      text: t,
      kind: ChatKind.own,
      toId: chatTarget.isEmpty ? null : chatTarget,
    );
    (chat[key] ??= []).add(own);
    if (settings.cacheChat && !demo) db.addChat(key, own);
    notifyListeners();
  }

  /// Betriebsart QRV (0, normal), QRL (1, nur hören – PTT gesperrt) und QRT (2, stumm – kein Ton, alles im Blick,
  /// PTT gesperrt). Am Server erscheint sie als verfügbar / nicht verfügbar / abwesend.
  static const qCodes = ['QRV', 'QRL', 'QRT'];
  String get qCode => qCodes[settings.status.clamp(0, 2)];
  bool get pttLocked => settings.status != 0;
  bool get qrt => settings.status == 2;

  void setStatus(int s) {
    settings.status = s.clamp(0, 2);
    unawaited(settings.save());
    if (frn.online) frn.setStatus(settings.status);
    audio.muted = qrt;
    if (pttLocked && pttActive) _stopTx();
    log.info('Betriebsart $qCode${pttLocked ? ' – Senden gesperrt' : ''}${qrt ? ', Ton stumm' : ''}');
    notifyListeners();
  }

  // ------------------------------------------------------------ PTT
  void pttDown(String source) {
    if (loopPhase.isNotEmpty) stopLoopTest(); // Senden hat Vorrang vor dem Schnelltest
    final mode = source == 'ble' ? settings.blePttMode : (source == 'poc' || source == 'media' || source == 'gateway' || source == 'vox' ? PttMode.hold : settings.pttMode);
    if (mode == PttMode.toggle) {
      if (pttActive) {
        pttUp(source, force: true);
      } else {
        _startTx(source);
      }
      return;
    }
    if (!pttActive) _startTx(source);
  }

  void pttUp(String source, {bool force = false}) {
    if (_pttWait != null && (_pttWait == source || force)) {
      _pttWait = null;
      notifyListeners();
    }
    final mode = source == 'ble' ? settings.blePttMode : (source == 'poc' || source == 'media' || source == 'gateway' || source == 'vox' ? PttMode.hold : settings.pttMode);
    if (!pttActive) return;
    if (!force && mode == PttMode.toggle) return;
    if (!force && pttSource != source) return;
    _stopTx();
  }

  void _startTx(String source) {
    if (pttLocked) {
      // QRL/QRT: nur hören bzw. stumm – keine Sendung, egal ob Bildschirm, Tastatur, Bluetooth- oder PoC-Taste
      log.info('Senden gesperrt ($qCode) – zum Senden auf QRV schalten');
      notifyListeners();
      return;
    }
    if (demo) {
      pttActive = true;
      pttSource = source;
      txStart = DateTime.now();
      _beginTxStats();
      notifyListeners();
      return;
    }
    if (_tail != null && frn.tx != TxState.idle) {
      // gleich wieder gedrückt, während das Mikrofon noch nachläuft: derselbe Durchgang geht weiter (kein RX0/TX0)
      _tailTimer?.cancel();
      _tailTimer = null;
      _tail = null;
      pttActive = true;
      pttSource = source;
      txStart = DateTime.now();
      _lastActivity = txStart!;
      _armTxTimeout();
      notifyListeners();
      return;
    }
    if (!frn.online) {
      if (_rememberPtt(source)) return;
      log.warn('Senden nicht möglich: nicht mit einem FRN-Server verbunden');
      notifyListeners();
      return;
    }
    if (!audio.inputReady) {
      log.warn('Senden nicht möglich: Mikrofon nicht bereit (${audio.inputError})');
      // Freigabe bzw. Mikrofon gleich nachholen – beim nächsten Druck auf PTT klappt es dann
      unawaited(_initInput().then((_) => checkPermissions()));
      notifyListeners();
      return;
    }
    pttActive = true;
    pttSource = source;
    txStart = DateTime.now();
    _lastActivity = txStart!;
    _beginTxStats();
    frn.txBegin();
    void capture() => audio.startCapture((Int16List pcm) {
          gateway.level = audio.lastMicRawDb;
          frn.txAudio(pcm);
          _txStats(pcm);
          final t = _tail;
          if (t != null && t.doneAfterChunk(DateTime.now())) _finishTx();
        });
    if (btOnDemandActive && !_btLinkOn) {
      // Bluetooth-Mikrofon erst verbinden, dann aufnehmen – die Freigabe des Servers dauert ohnehin länger
      _btHang?.cancel();
      _btHang = null;
      // _btLink wartet, bis das Headset-Mikrofon wirklich aktiv ist, und öffnet dann die Aufnahme neu
      unawaited(_btLink(true).then((_) {
        if (pttActive) capture();
      }));
    } else if (btOnDemandActive && _linkOp != null) {
      // Sprachverbindung wird gerade aufgebaut (z. B. durch Empfang oder _syncBt): erst abwarten
      unawaited(_linkOp!.then((_) {
        if (pttActive) capture();
      }));
    } else if (settings.btAudioRoute && nativeBridge && Platform.isAndroid && !btAudio.micOverBt && btAudio.voice.isNotEmpty) {
      // Headset-Modus ohne Bedarfs-Schaltung, aber Route verloren: wiederherstellen, dann aufnehmen
      unawaited(_applyBtRoute().then((_) => audio.restartInput('Bluetooth-Route wiederhergestellt')).then((_) {
        if (pttActive) capture();
      }));
    } else {
      capture();
    }
    _armTxTimeout();
    notifyListeners();
  }

  void _armTxTimeout() {
    _txTimeout?.cancel();
    if (settings.txTimeoutSec > 0) {
      _txTimeout = Timer(Duration(seconds: settings.txTimeoutSec), () {
        log.warn('Sendezeitbegrenzung (${settings.txTimeoutSec} s) erreicht – Durchgang beendet');
        _stopTx();
      });
    }
  }

  /// 1.86.0: Nachlauf nach dem Loslassen – das Mikrofon läuft weiter, bis der Block mit dem zuletzt Gesprochenen
  /// da ist (siehe audio/tx_tail.dart). Die Anzeige springt sofort auf „nicht senden“.
  TxTail? _tail;
  Timer? _tailTimer;

  void _stopTx() {
    if (!pttActive) return;
    if (demo || frn.tx == TxState.idle || !audio.capturing) {
      _stopTxLocal();
      if (!demo) _sendTxEnd();
      notifyListeners();
      return;
    }
    final now = DateTime.now();
    pttActive = false;
    pttSource = '';
    txStart = null;
    _lastActivity = now;
    _txTimeout?.cancel();
    _tail = TxTail(now);
    _tailTimer?.cancel();
    _tailTimer = Timer(TxTail.maxWait, _finishTx);
    notifyListeners();
  }

  /// Ende des Nachlaufs: Mikrofon zu, letztes Paket und „RX0“ senden.
  void _finishTx() {
    if (_tail == null) return;
    _stopTxLocal();
    _sendTxEnd();
    notifyListeners();
  }

  void _sendTxEnd() {
    frn.txEnd();
    if (settings.rogerBeep) unawaited(audio.beep(freq: 1600, freq2: 1100, ms: 160, level: .15));
  }

  void _beginTxStats() {
    _txLevelBuf.clear();
    final a = settings.account;
    txCall = LiveCall(CallRecord(callsign: a.callsign.trim().isEmpty ? 'Ich' : a.callsign.trim(), name: a.opName, city: a.city, band: a.band, tx: true, start: DateTime.now()));
  }

  void _txStats(Int16List pcm) {
    _txLevelBuf.addAll(pcm);
    while (_txLevelBuf.length >= 1600) {
      txCall?.addPcm(Int16List.fromList(_txLevelBuf.sublist(0, 1600)));
      _txLevelBuf.removeRange(0, 1600);
    }
  }

  void _endTxStats() {
    final c = txCall;
    txCall = null;
    if (c == null) return;
    c.finish();
    if (!demo && frn.txPackets > 0) c.rec.packets = frn.txPackets;
    if (c.rec.duration.inMilliseconds < 300) return;
    today.add(c.rec);
    lastCall = c.rec;
    if (!demo) db.addCall(c.rec);
  }

  void _stopTxLocal() {
    _tailTimer?.cancel();
    _tailTimer = null;
    _tail = null;
    _lastActivity = DateTime.now();
    _endTxStats();
    pttActive = false;
    pttSource = '';
    txStart = null;
    _txTimeout?.cancel();
    audio.stopCapture();
    _gatewayMonitor();
  }

  // ------------------------------------------------------------ Zurücksetzen
  /// Setzt die genannten Einstellungen auf den Standard zurück, speichert und wendet sie sofort an. [what] fürs Protokoll.
  Future<void> resetSettings(List<String> keys, String what) async {
    if (keys.isEmpty) return;
    settings.resetKeys(keys);
    await saveSettings(); // Funkgerät-Design, Lautstärke, Mikrofon-Verstärkung usw. gelten damit sofort
    bool any(Iterable<String> k) => k.any(keys.contains);
    if (any(['opMode', 'gwIf', 'gwPort', 'gwHid', 'gwPttLine', 'gwCosLine', 'gwCmCos', 'gwGpio', 'gwVox'])) await applyGateway();
    if (any(['bleLedOff', 'bleLedRx', 'bleLedTx'])) applyBleLed();
    if (any(['pocDown', 'pocUp', 'pocMode'])) await applyPocActions();
    if (any(['pocKeys', 'pocMode'])) await applyPocKeys();
    if (any(['keyMap', 'encoder'])) await applyKeyMap();
    if (keys.contains('cpsWlan')) unawaited(cps.start());
    if (any(['backgroundMode', 'preventSleep']) && !demo) {
      await _updateBackground();
      await _keepAwake(frn.online);
    }
    if (keys.contains('screenOn')) _applyWakelock();
    if (keys.contains('vox')) applyVox();
    log.info('Auf Standard zurückgesetzt: $what');
    notifyListeners();
  }

  // ------------------------------------------------------------ Gateway / Crosslink
  /// Betriebsart oder Gateway-Einstellungen geändert: Interface neu öffnen, VOX-Überwachung an/aus.
  Future<void> applyGateway() async {
    if (demo) return;
    await gateway.start();
    _gatewayMonitor();
    notifyListeners();
  }

  /// VOX (Gateway bzw. Client): Mikrofon dauerhaft abhören, damit der Pegel auch ohne Senden bekannt ist.
  void _gatewayMonitor() {
    final client = clientVoxActive;
    if (client) {
      _voxTimer ??= Timer.periodic(const Duration(milliseconds: 20), (_) => _voxTick());
    } else {
      _voxTimer?.cancel();
      _voxTimer = null;
      voxOpen = false;
      if (pttActive && pttSource == 'vox') pttUp('vox', force: true);
    }
    if (!(gateway.enabled && gateway.usesVox) && !client) {
      if (!pttActive && micTestRunning == false && loopPhase.isEmpty) audio.stopCapture();
      return;
    }
    if (pttActive || !audio.inputReady || micTestRunning || loopPhase.isNotEmpty) return;
    audio.startCapture((Int16List pcm) => gateway.level = audio.lastMicRawDb);
  }

  // ------------------------------------------------------------ Client-VOX (Senden per Stimme)
  /// VOX im Client-Betrieb eingeschaltet und verbunden?
  bool get clientVoxActive => !gateway.enabled && settings.vox && frn.online && !demo;

  /// Für die Anzeige: VOX bereit (in der Vorführung ohne echte Verbindung).
  bool get voxReady => clientVoxActive || (demo && !gateway.enabled && settings.vox);

  /// Pegel liegt über der Schwelle (für die Anzeige).
  bool voxOpen = false;
  Timer? _voxTimer;
  DateTime _voxRawSince = DateTime(2000), _voxLastAbove = DateTime(2000), _rxEndAt = DateTime(2000);
  bool _voxRaw = false;

  /// Mikrofon-Einstellungen geändert (Schalter VOX): Abhören an bzw. aus.
  void applyVox() {
    _gatewayMonitor();
    notifyListeners();
  }

  void _voxTick() {
    final now = DateTime.now();
    final raw = audio.lastMicRawDb > settings.voxDb;
    if (raw != _voxRaw) {
      _voxRaw = raw;
      _voxRawSince = now;
      voxOpen = raw;
      notifyListeners();
    }
    if (raw) _voxLastAbove = now;
    if (pttActive) {
      // VOX-Durchgang: endet, wenn der Pegel länger als die Haltezeit unter der Schwelle bleibt
      if (pttSource == 'vox' && !raw && now.difference(_voxLastAbove) > Duration(milliseconds: settings.voxHangMs)) {
        pttUp('vox', force: true);
      }
      return;
    }
    // nicht auslösen, solange (oder kurz nachdem) jemand spricht – der Lautsprecher würde die VOX sonst selbst auslösen
    final blocked = talker != null ||
        now.difference(_rxEndAt) < const Duration(milliseconds: 800) ||
        pttLocked ||
        micTestRunning ||
        loopPhase.isNotEmpty ||
        !audio.inputReady;
    if (!blocked && raw && now.difference(_voxRawSince) >= Duration(milliseconds: settings.voxAttackMs)) {
      _voxLastAbove = now;
      pttDown('vox');
      if (!pttActive) {
        // nicht begonnen (z. B. gesperrt): nicht jede 20 ms erneut versuchen
        _voxRawSince = now.add(const Duration(seconds: 2));
      }
    }
  }

  /// Squelch des Funkgeräts geöffnet bzw. geschlossen → nach FRN senden.
  void gatewayCos(bool open) {
    if (open) {
      if (!frn.online || pttActive) return;
      log.info('Gateway: Squelch offen – sende nach FRN');
      pttDown('gateway');
    } else if (pttActive && pttSource == 'gateway') {
      pttUp('gateway', force: true);
    }
  }

  // ------------------------------------------------------------ Tastatur & Medientasten
  bool _typing() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null || ctx.widget is EditableText;
  }

  bool _onKey(KeyEvent e) {
    if (learningKey) {
      if (e is KeyDownEvent) {
        settings.keyId = e.logicalKey.keyId;
        settings.keyLabel = _keyName(e.logicalKey);
        learningKey = false;
        unawaited(saveSettings());
      }
      return true;
    }
    if (!settings.keyboardPtt || e.logicalKey.keyId != settings.keyId) return false;
    if (_typing() && e.logicalKey == LogicalKeyboardKey.space) return false;
    if (e is KeyDownEvent) {
      pttDown('key');
      return true;
    }
    if (e is KeyRepeatEvent) return true;
    if (e is KeyUpEvent) {
      pttUp('key');
      return true;
    }
    return false;
  }

  String _keyName(LogicalKeyboardKey k) {
    if (k == LogicalKeyboardKey.space) return 'Leertaste';
    final l = k.keyLabel.trim();
    final d = k.debugName ?? '';
    return l.isNotEmpty && l.length <= 3 ? l.toUpperCase() : (d.isNotEmpty ? d : 'Taste 0x${k.keyId.toRadixString(16)}');
  }

  void startKeyLearn() {
    learningKey = true;
    notifyListeners();
  }

  // ------------------------------------------------------------ Bluetooth-PTT
  Future<void> _startBle() async {
    ble
      ..deviceId = settings.bleDeviceId
      ..service = settings.bleService
      ..characteristic = settings.bleCharacteristic
      ..pressedHex = settings.blePressedHex
      ..releasedHex = settings.bleReleasedHex;
    applyBleLed();
    await ble.start();
  }

  /// LED-Einstellungen an die Taste geben (nach Änderung in den Einstellungen).
  void applyBleLed() {
    ble
      ..ledService = settings.bleLedService
      ..ledCharacteristic = settings.bleLedCharacteristic
      ..ledOffHex = settings.bleLedOff
      ..ledRxHex = settings.bleLedRx
      ..ledTxHex = settings.bleLedTx;
  }

  // ------------------------------------------------------------ Bluetooth: LEDs und Sprachverbindung nach Bedarf
  bool _btLinkOn = false;
  Timer? _btHang;

  /// Bluetooth-Headset nur bei Bedarf: Sprachverbindung (SCO) beim ersten Empfangspaket bzw. bei PTT aufbauen –
  /// die Wiedergabe startet erst nach dem 250-ms-Vorrat, die Verbindung steht also vorher –, danach nach kurzem
  /// Nachlauf wieder trennen, damit zwischen den Durchgängen kein Bluetooth-Sprachverkehr läuft.
  bool get btOnDemandActive => settings.btAudioRoute && settings.btOnDemand && Platform.isAndroid;

  Future<void>? _linkOp; // laufender Auf-/Abbau der Sprachverbindung (nacheinander, nie gleichzeitig)

  /// Sprachverbindung zum Headset auf- bzw. abbauen. Wartet, bis Android das Headset-Mikrofon wirklich aktiv meldet,
  /// und öffnet dann die Aufnahme neu – erst so hängt der Mikrofon-Stream an der Bluetooth-Route. Vorher lief er nach
  /// einem Aufbau durch Empfang oft noch am Gerätemikrofon bzw. lieferte nichts.
  Future<void> _btLink(bool on) {
    if (_btLinkOn == on) return _linkOp ?? Future.value();
    _btLinkOn = on;
    final prev = _linkOp ?? Future.value();
    late final Future<void> op;
    op = prev.then((_) async {
      final (ok, name, ms) = await btAudio.setLink(on, address: settings.btVoiceAddress);
      if (on) {
        ok
            ? log.info('Bluetooth-Sprachverbindung steht${name.isEmpty ? '' : ' ($name)'} nach $ms ms')
            : log.warn('Bluetooth-Sprachverbindung nicht aufgebaut${name.isEmpty ? '' : ': $name'} – Mikrofon am Gerät');
      }
      await btAudio.refresh();
      if (_btLinkOn == on) await audio.restartInput(on ? 'Bluetooth-Sprachverbindung aufgebaut' : 'Bluetooth-Sprachverbindung getrennt');
    }).whenComplete(() {
      if (identical(_linkOp, op)) _linkOp = null;
    });
    _linkOp = op;
    return op;
  }

  /// Hinweis zur Bluetooth-Auswahl (z. B. „Im Android-Ausgabefenster … antippen“), leer = keiner.
  String btHint = '';

  /// Bluetooth-Gerät für den Medien-Ton (A2DP) wählen. Android spielt Medien über das aktive A2DP-Gerät; ist ein
  /// anderes aktiv, öffnet der Client das Ausgabe-Fenster von Android, in dem man das Gerät antippt.
  Future<void> setBtMedia(String address, String name) async {
    settings.btMediaAddress = address;
    settings.btMediaName = name;
    settings.btMedia = true;
    settings.btAudioRoute = false;
    await saveSettings();
    await _applyBtRoute();
    final (active, opened) = await btAudio.selectMedia(address);
    btHint = active || name.isEmpty
        ? ''
        : (opened == 'output'
            ? 'Android spielt Medien über das dort gewählte Gerät: im Ausgabe-Fenster „$name“ antippen.'
            : 'Android spielt Medien über das zuletzt aktive Gerät: in den Bluetooth-Einstellungen „$name“ antippen bzw. als Medien-Gerät wählen.');
    log.info('Bluetooth-Ton (Medien): $name${active ? ' – aktiv' : ' – Umschalten in Android angefragt'}');
    await btAudio.refresh();
    notifyListeners();
  }

  /// Bluetooth-Sprechgerät wählen (Headset-Modus) – leer = automatisch.
  Future<void> setBtVoice(String address, String name) async {
    btHint = '';
    settings.btVoiceAddress = address;
    settings.btVoiceName = name;
    settings.btAudioRoute = true;
    settings.btMedia = false;
    await saveSettings();
    await _applyBtRoute();
    await audio.restartInput('Bluetooth-Sprechgerät gewählt');
    notifyListeners();
  }

  // ------------------------------------------------------------ Eigene Anordnung der Funk-Ansicht
  /// Bearbeiten-Modus der Funk-Ansicht (Blöcke ziehen, Größe ändern).
  bool layoutEditing = false;

  void setLayoutEditing(bool on) {
    layoutEditing = on;
    notifyListeners();
  }

  Map<String, String> get _layoutMap {
    try {
      final m = jsonDecode(settings.layouts.isEmpty ? '{}' : settings.layouts) as Map;
      return {for (final e in m.entries) '${e.key}': '${e.value}'};
    } catch (_) {
      return {};
    }
  }

  /// Layout der Geräteklasse (eigenes oder Standard-Vorlage).
  FunkLayout layoutFor(String cls) => FunkLayout.decode(_layoutMap[cls] ?? '') ?? defaultLayout(cls);

  bool layoutCustom(String cls) => _layoutMap.containsKey(cls);

  Future<void> setLayout(String cls, FunkLayout? l) async {
    final m = _layoutMap;
    l == null ? m.remove(cls) : m[cls] = l.encode();
    settings.layouts = jsonEncode(m);
    notifyListeners();
    await saveSettings();
  }

  /// Gespeicherte eigene Layouts: (Name, Geräteklasse, Layout).
  List<(String, String, FunkLayout)> get savedLayouts {
    try {
      final l = jsonDecode(settings.layoutSaved.isEmpty ? '[]' : settings.layoutSaved) as List;
      return [
        for (final e in l)
          if (e is Map && FunkLayout.decode('${e['layout']}') != null) ('${e['name']}', '${e['cls']}', FunkLayout.decode('${e['layout']}')!)
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _storeSaved(List<(String, String, FunkLayout)> l) async {
    settings.layoutSaved = jsonEncode([
      for (final (n, c, f) in l) {'name': n, 'cls': c, 'layout': f.encode()}
    ]);
    notifyListeners();
    await saveSettings();
  }

  Future<void> saveLayoutAs(String name, String cls) async {
    final l = savedLayouts.where((e) => !(e.$1 == name && e.$2 == cls)).toList()..add((name, cls, layoutFor(cls)));
    await _storeSaved(l);
  }

  Future<void> deleteSavedLayout(String name, String cls) => _storeSaved(savedLayouts.where((e) => !(e.$1 == name && e.$2 == cls)).toList());

  String sppStatus = 'aus';
  String sppLast = '';

  /// Klassisches Bluetooth-Mikrofon mit PTT über SPP verbinden (leer = aus).
  Future<void> setSpp(String address, String name) async {
    settings.sppAddress = address;
    settings.sppName = name;
    await saveSettings();
    if (address.isEmpty) {
      await btAudio.sppStop();
      sppStatus = 'aus';
    } else {
      await btAudio.sppStart(address);
    }
    notifyListeners();
  }

  /// Gleicht LEDs und Sprachverbindung mit dem Zustand ab (RX, TX, Ruhe). Wird bei jeder Änderung aufgerufen;
  /// schreibt nur, wenn sich wirklich etwas ändert.
  void _syncBt() {
    final tx = pttActive, rx = talker != null;
    unawaited(ble.setLed(tx ? 'tx' : (rx ? 'rx' : 'off')));
    _keyLightRadio(tx ? 'tx' : (rx ? 'rx' : (frn.state == FrnState.online ? 'idle' : 'offline')));
    led.update(
      tx: tx,
      rx: rx,
      online: frn.state == FrnState.online,
      connecting: frn.state == FrnState.connecting || frn.state == FrnState.loggingIn,
      pocActive: pocActive,
    );
    busylight.update(
      tx: tx,
      rx: rx,
      online: frn.state == FrnState.online,
      connecting: frn.state == FrnState.connecting || frn.state == FrnState.loggingIn || frn.state == FrnState.error,
      unread: unreadTotal,
    );
    if (!btOnDemandActive) return;
    if (tx || rx) {
      _btHang?.cancel();
      _btHang = null;
      unawaited(_btLink(true));
    } else if (_btLinkOn && _btHang == null) {
      _btHang = Timer(Duration(milliseconds: settings.btHangMs), () {
        _btHang = null;
        if (!pttActive && talker == null) unawaited(_btLink(false));
      });
    }
  }

  @override
  void notifyListeners() {
    _syncBt();
    super.notifyListeners();
  }

  Future<void> setBleEnabled(bool on) async {
    settings.blePtt = on;
    await saveSettings();
    if (on) {
      await _startBle();
    } else {
      await ble.stop();
    }
    notifyListeners();
  }

  Future<void> applyBleLearn(String id, String name, BleLearnResult r) async {
    settings
      ..bleDeviceId = id
      ..bleDeviceName = name
      ..bleService = r.service
      ..bleCharacteristic = r.characteristic
      ..blePressedHex = r.pressedHex
      ..bleReleasedHex = r.releasedHex
      ..blePtt = true;
    await saveSettings();
    await _startBle();
  }

  /// 1.82.0: Bluetooth-PTT anlernen – BLE-Meldung oder (Android) Tastatur-/Medientaste, je nachdem, was zuerst kommt.
  /// Gemeinsam für Einstellungen und Mini-Ansicht. [progress] bekommt Zwischenstände, Rückgabe = Ergebnistext.
  Future<String> learnBluetoothButton(String id, String name, {void Function(String)? progress}) async {
    if (demo) return 'Angelernt: $name';
    final key = learnBluetoothKey();
    final r = await ble.learn(id, abort: key, progress: progress);
    if (r != null) {
      stopPocLearn();
      await applyBleLearn(id, name, r);
      return 'Angelernt: $name';
    }
    if (!Platform.isAndroid) return 'Kein Tastendruck erkannt.';
    if (pocLearning) progress?.call('Keine BLE-Meldung – PTT-Taste bitte noch einmal drücken …');
    final code = await key;
    if (code == null) return 'Kein Tastendruck erkannt.';
    final media = mediaKeyName(code);
    return 'Angelernt: $name meldet sich als Taste ${keyCodeLabel(code)}${media == null ? '' : ' ($media)'} – als PTT-Taste übernommen.';
  }

  // ------------------------------------------------------------ Audio-Geräte
  Future<void> setInputDevice(AudioDevice? d) async {
    settings.inputDevice = d?.id ?? -1;
    settings.inputDeviceName = d?.name ?? '';
    await saveSettings();
    await _initInput();
    notifyListeners();
  }

  Future<void> setOutputDevice(AudioDevice? d) async {
    settings.outputDevice = d?.id ?? -1;
    settings.outputDeviceName = d?.name ?? '';
    await saveSettings();
    await audio.initOutput(deviceId: settings.outputDevice);
    notifyListeners();
  }

  bool micTestRunning = false;
  Future<void> micTest(bool on) async {
    if (!on && !micTestRunning) return; // 1.78.0: nichts zu tun – keine Benachrichtigung
    // Mikrofon noch nicht bereit (z. B. Freigabe fehlt): erst anfragen bzw. öffnen – löst unter macOS den Dialog aus
    if (on && !audio.inputReady) {
      await _initInput();
      await checkPermissions();
      if (!audio.inputReady) {
        notifyListeners();
        return;
      }
    }
    if (on && !pttActive) {
      micTestRunning = audio.startCapture((_) {});
    } else if (!on && micTestRunning) {
      audio.stopCapture();
      micTestRunning = false;
      _gatewayMonitor();
    }
    notifyListeners();
  }

  /// Läuft gerade Ton (Senden, Empfang oder Schnelltest)? Die Anzeigen „Pegel live“ bewegen sich nur dann.
  bool get audioActive => pttActive || talker != null || loopPhase.isNotEmpty;

  /// Quelle der Anzeigen: beim Senden und bei der Schnelltest-Aufnahme das Mikrofon, sonst die Wiedergabe.
  bool get vizFromMic => pttActive || loopPhase == 'rec';

  // ------------------------------------------------------------ Aufnahme- und Wiedergabetest
  /// Phase des Schnelltests: '' (bereit), 'rec' (Aufnahme), 'play' (Wiedergabe).
  String loopPhase = '';
  double loopProgress = 0;
  String loopNote = '';
  static const int loopSeconds = 5;
  Timer? _loopTimer;
  final List<Int16List> _loopBuf = [];

  /// Nimmt [loopSeconds] Sekunden über das gewählte Mikrofon auf (Verstärkung/AGC wie beim Senden) und spielt sie
  /// danach über die gewählte Wiedergabe ab. Läuft nicht während Senden oder Empfang.
  Future<void> loopTest() async {
    if (loopPhase.isNotEmpty) return stopLoopTest();
    if (pttActive || talker != null) {
      loopNote = 'Während Senden oder Empfang nicht möglich.';
      notifyListeners();
      return;
    }
    if (demo) {
      _loopDemo();
      return;
    }
    if (!audio.inputReady) {
      await _initInput();
      await checkPermissions();
    }
    if (!audio.inputReady) {
      loopNote = 'Mikrofon nicht bereit – Freigabe unter „Berechtigungen“ prüfen.';
      notifyListeners();
      return;
    }
    if (micTestRunning) {
      audio.stopCapture();
      micTestRunning = false;
    }
    _loopBuf.clear();
    var got = 0;
    const total = AudioEngine.rate * loopSeconds;
    loopNote = 'Jetzt sprechen …';
    loopPhase = 'rec';
    loopProgress = 0;
    final ok = audio.startCapture((Int16List pcm) {
      if (loopPhase != 'rec') return;
      _loopBuf.add(Int16List.fromList(pcm));
      got += pcm.length;
      loopProgress = (got / total).clamp(0, 1).toDouble();
      if (got >= total) scheduleMicrotask(_loopPlay);
    });
    if (!ok) {
      loopPhase = '';
      loopNote = 'Mikrofon ließ sich nicht öffnen.';
    }
    // Sicherheitsnetz, falls keine Daten kommen
    _loopTimer?.cancel();
    _loopTimer = Timer(const Duration(seconds: loopSeconds + 2), () {
      if (loopPhase == 'rec') _loopPlay();
    });
    notifyListeners();
  }

  void _loopPlay() {
    if (loopPhase != 'rec') return;
    audio.stopCapture();
    _loopTimer?.cancel();
    final pcm = Int16List(_loopBuf.fold(0, (a, b) => a + b.length));
    var o = 0;
    for (final b in _loopBuf) {
      pcm.setRange(o, o + b.length, b);
      o += b.length;
    }
    _loopBuf.clear();
    if (pcm.isEmpty) {
      loopPhase = '';
      loopNote = 'Keine Mikrofondaten empfangen – Eingabegerät prüfen.';
      notifyListeners();
      return;
    }
    var peak = 0;
    for (final v in pcm) {
      if (v.abs() > peak) peak = v.abs();
    }
    final db = peak <= 0 ? -90.0 : 20 * math.log(peak / 32768) / math.ln10;
    loopNote = db < -40
        ? 'Sehr leise aufgenommen (Spitze ${db.toStringAsFixed(0)} dBFS) – Verstärkung erhöhen oder näher ans Mikrofon.'
        : db > -1
            ? 'Übersteuert (Spitze ${db.toStringAsFixed(0)} dBFS) – Verstärkung verringern.'
            : 'Aufnahme in Ordnung (Spitze ${db.toStringAsFixed(0)} dBFS). Wiedergabe läuft …';
    loopPhase = 'play';
    loopProgress = 0;
    audio.rxStart();
    const frame = AudioEngine.rate ~/ 50; // 20 ms
    var pos = 0;
    _loopTimer = Timer.periodic(const Duration(milliseconds: 20), (t) {
      if (loopPhase != 'play' || talker != null) {
        t.cancel();
        return;
      }
      if (pos >= pcm.length) {
        t.cancel();
        audio.rxStop();
        _gatewayMonitor();
        loopPhase = '';
        loopProgress = 1;
        if (loopNote.endsWith('Wiedergabe läuft …')) loopNote = loopNote.replaceFirst('Wiedergabe läuft …', 'Test abgeschlossen.');
        notifyListeners();
        return;
      }
      final end = math.min(pos + frame, pcm.length);
      audio.rxAudio(Int16List.sublistView(pcm, pos, end));
      pos = end;
      loopProgress = pos / pcm.length;
      if (pos % (frame * 5) == 0) notifyListeners();
    });
    notifyListeners();
  }

  void _loopDemo() {
    loopPhase = 'rec';
    loopProgress = 0;
    loopNote = 'Jetzt sprechen …';
    var n = 0;
    _loopTimer?.cancel();
    _loopTimer = Timer.periodic(const Duration(milliseconds: 100), (t) {
      n++;
      if (n <= loopSeconds * 10) {
        loopProgress = n / (loopSeconds * 10);
      } else if (n == loopSeconds * 10 + 1) {
        loopPhase = 'play';
        loopProgress = 0;
        loopNote = 'Aufnahme in Ordnung (Spitze -9 dBFS). Wiedergabe läuft …';
      } else if (n <= loopSeconds * 20 + 1) {
        loopProgress = (n - loopSeconds * 10 - 1) / (loopSeconds * 10);
      } else {
        t.cancel();
        loopPhase = '';
        loopNote = 'Aufnahme in Ordnung (Spitze -9 dBFS). Test abgeschlossen.';
      }
      notifyListeners();
    });
    notifyListeners();
  }

  void stopLoopTest() {
    _loopTimer?.cancel();
    if (loopPhase == 'rec' && !demo) audio.stopCapture();
    if (loopPhase == 'play' && !demo && talker == null) audio.rxStop();
    _loopBuf.clear();
    loopPhase = '';
    loopProgress = 0;
    loopNote = 'Abgebrochen.';
    notifyListeners();
  }

  // ------------------------------------------------------------ Bildschirm aus, Client läuft weiter
  Future<void> _keepAwake(bool on) async {
    if (demo) return;
    await sleepGuard.set(on && settings.preventSleep);
    if (on && Platform.isAndroid && settings.backgroundMode && !settings.batteryAsked) {
      // einmalig fragen: ohne Ausnahme von der Akku-Optimierung kann Android bei ausgeschaltetem Display die Verbindung drosseln
      settings.batteryAsked = true;
      unawaited(settings.save());
      await background.requestBatteryExemption();
    }
  }

  // ------------------------------------------------------------ Hintergrundbetrieb
  DateTime _lastTick = DateTime.now();
  int _bgCheck = 0;

  /// 1.37.0: Erkennt, wenn Android die App angehalten hat (Sekundentakt setzt aus), und prüft alle 15 s, ob der
  /// Vordergrunddienst noch läuft – sonst neu starten. Ohne Dienst hält Android bei ausgeschaltetem Display weder CPU
  /// noch Netz wach; die Verbindung riss dann ab und kam erst beim Einschalten des Displays wieder.
  void _freezeCheck() {
    final now = DateTime.now();
    final gap = now.difference(_lastTick);
    _lastTick = now;
    if (demo || !BackgroundService.supported || frn.state == FrnState.offline) return;
    if (gap > const Duration(seconds: 10)) {
      log.warn('Android hat den N8 Client ${gap.inSeconds} s angehalten (Energiesparen bei Display aus) – '
          'Hintergrundbetrieb und Akku-Optimierung in den Einstellungen prüfen');
    }
    if (!settings.backgroundMode || ++_bgCheck % 15 != 0) return;
    unawaited(background.isRunning.then((ok) async {
      if (ok || !settings.backgroundMode || frn.state == FrnState.offline) return;
      if (background.running) log.warn('Hintergrunddienst wurde von Android beendet – wird neu gestartet');
      background.running = false;
      await _updateBackground();
    }));
  }

  Future<void> _updateBackground() async {
    if (demo || !BackgroundService.supported) return;
    if (!settings.backgroundMode || frn.state == FrnState.offline) {
      await background.stop();
      return;
    }
    final online = frn.online;
    final title = online ? 'N8 Client verbunden · ${settings.account.callsign}' : 'N8 Client verbindet …';
    final t = talker;
    final text = t != null
        ? '🔊 ${t.callsign}${t.name.isNotEmpty ? ' (${t.name})' : ''} spricht · Raum $currentRoom'
        : (online ? 'Raum $currentRoom · ${stations.length} Stationen – antippen zum Öffnen' : frn.stateDetail);
    if (background.running) {
      await background.update(title, text);
    } else {
      await background.start(title, text, location: settings.aprsOn);
      if (!background.running && background.error.isNotEmpty) log.warn('Hintergrunddienst: ${background.error}');
    }
  }

  Future<void> setBackgroundMode(bool on) async {
    settings.backgroundMode = on;
    await saveSettings();
    if (on) await background.requestBatteryExemption();
    await _updateBackground();
    await checkPermissions();
  }

  // ------------------------------------------------------------ Passwort anfordern
  Future<SysmanResult> requestFrnPassword() =>
      requestPassword(settings.account, host: settings.sysmanHost, port: settings.sysmanPort);

  // ------------------------------------------------------------ System: Berechtigungen & Updates
  late final PermissionChecker permChecker = PermissionChecker(this);
  bool permBusy = false;
  List<String> permMessages = [];
  DateTime? permCheckedAt;
  String _permSig = '';

  /// Nötige Punkte, die nicht in Ordnung sind (für den Hinweis in der Kopfzeile).
  List<PermissionInfo> get permProblems => permissions.where((p) => !p.ok && p.need && !p.info).toList();

  /// Fehlende Freigaben für den Hinweis in der Kopfzeile – ohne Netzwerk und Audio-Geräte (die haben eigene Anzeigen).
  List<PermissionInfo> get permBanner => permProblems.where((p) => !const {'net', 'in', 'out'}.contains(p.key)).toList();

  Future<void> checkPermissions() async {
    if (demo) return;
    final list = await permChecker.check();
    if (demo) return; // Vorführung inzwischen gestartet: deren Liste nicht überschreiben
    permissions = list;
    permCheckedAt = DateTime.now();
    final sig = permProblems.map((p) => '${p.key}:${p.detail}').join('|');
    if (sig != _permSig) {
      for (final p in permProblems) {
        log.warn('Berechtigung: ${p.label} – ${p.detail}');
      }
      _permSig = sig;
    }
    notifyListeners();
  }

  /// Einen Punkt beheben, danach Audio neu starten (falls betroffen) und neu prüfen.
  Future<void> fixPermission(String key) async {
    permBusy = true;
    notifyListeners();
    try {
      final m = await permChecker.fix(key);
      if (m.isNotEmpty) {
        permMessages = [m];
        log.info('Berechtigung $key: $m');
      }
      if (const {'mic', 'in', 'out', 'audioServer', 'audioGroup'}.contains(key)) await _initAudio();
      if (key == 'db') await reopenCache();
      // Einstellungen anderer Apps: nach der Rückkehr noch einmal prüfen
      await Future<void>.delayed(const Duration(milliseconds: 600));
    } finally {
      permBusy = false;
      await checkPermissions();
    }
  }

  /// Fehlende Berechtigungen anfordern und Audio neu starten („prüfen und korrigieren“).
  Future<void> fixPermissions() async {
    if (demo) return;
    permBusy = true;
    notifyListeners();
    try {
      await checkPermissions();
      permMessages = await permChecker.fixAll(permissions);
      for (final m in permMessages) {
        log.info('Berechtigung: $m');
      }
      await _initAudio();
    } finally {
      permBusy = false;
      await checkPermissions();
    }
    if (permMessages.isEmpty) permMessages = [permProblems.isEmpty ? 'Alles in Ordnung.' : 'Die übrigen Punkte bitte einzeln mit ihrem Knopf beheben.'];
    log.info('Berechtigungen geprüft und Audio neu gestartet');
    notifyListeners();
  }

  /// Cache-Datenbank erneut öffnen (z. B. nach korrigierten Rechten im Datenordner).
  Future<void> reopenCache() async {
    try {
      db.close();
    } catch (_) {}
    await _openCache();
  }

  void _scheduleUpdateCheck() {
    _updateTimer?.cancel();
    if (!settings.updateCheck) return;
    unawaited(checkUpdate());
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day, now.hour + 1);
    _updateTimer = Timer(next.difference(now), _scheduleUpdateCheck);
  }

  Future<void> checkUpdate({bool manual = false}) async {
    if (demo) return;
    updateStatus = 'prüfe …';
    notifyListeners();
    if (manual && settings.updateWifiOnly) net = await NetCheck.current();
    try {
      final r = await fetchLatestRelease();
      if (demo) return; // inzwischen Vorführmodus (Screenshots): dessen Anzeige nicht überschreiben
      latest = r;
      settings.lastUpdateCheck = DateTime.now().toIso8601String();
      if (r == null) {
        updateStatus = 'Noch keine Veröffentlichung gefunden';
      } else if (compareVersions(r.version, version) > 0) {
        updateStatus = 'Version ${r.version} verfügbar';
        if (!manual) log.info('Update verfügbar: N8 Client ${r.version}');
        if (settings.autoUpdate) unawaited(downloadUpdate(auto: true));
      } else {
        updateStatus = 'Aktuell (Version $version)';
      }
    } catch (e) {
      updateStatus = 'Prüfung fehlgeschlagen ($e)';
    }
    notifyListeners();
  }

  /// „Updates nur über WLAN oder LAN“ an und gerade Mobilfunk bzw. eine getaktete Verbindung (Handy-Hotspot)?
  /// Fragt die Verbindung neu ab. „Jetzt aktualisieren“ fragt dann nach, bevor es über Mobilfunk lädt.
  Future<bool> updateBlockedByNet() async {
    if (!settings.updateWifiOnly) return false;
    net = await NetCheck.current();
    return !net.freeForUpdates;
  }

  /// Größe des Update-Pakets für dieses System in Bytes (0 = unbekannt).
  int get updateSize {
    final r = latest;
    final url = r?.assetForPlatform();
    return url == null ? 0 : (r!.sizes[url] ?? 0);
  }

  /// Wartet das Update auf WLAN/LAN, jede Minute die Verbindung prüfen und dann laden.
  void _waitForWlan() {
    if (_netWait != null) return;
    _netWait = Timer.periodic(const Duration(minutes: 1), (_) async {
      if (updater.busy) return;
      if (!settings.updateWifiOnly || !(await updateBlockedByNet())) {
        _stopNetWait();
        log.info('${net.label} verfügbar – lade Update');
        unawaited(downloadUpdate(auto: settings.autoUpdate));
      }
    });
  }

  void _stopNetWait() {
    _netWait?.cancel();
    _netWait = null;
    updateWaitsForWlan = false;
  }

  /// „Updates nur über WLAN oder LAN“ umschalten; aus → ein wartendes Update sofort laden.
  Future<void> setUpdateWifiOnly(bool v) async {
    settings.updateWifiOnly = v;
    await saveSettings();
    if (!v && updateWaitsForWlan) {
      _stopNetWait();
      unawaited(downloadUpdate(auto: settings.autoUpdate));
    } else if (v) {
      net = await NetCheck.current();
    }
    notifyListeners();
  }

  /// Update laden (und bei auto=true in einem ruhigen Moment selbst installieren).
  /// [force]: auch über Mobilfunk/getaktete Verbindung (nach Rückfrage bei „Jetzt aktualisieren“).
  Future<void> downloadUpdate({bool auto = false, bool force = false}) async {
    final r = latest;
    if (r == null || updater.busy) return;
    final pm = await SelfUpdater.detectSource();
    if (pm != null) {
      // über eine Paketquelle installiert (apt, dnf, pacman, Flatpak, Snap, Homebrew, winget, Store …):
      // der System-Paketmanager bringt die neue Version, das Selbst-Update tauscht nichts aus
      final h = pm.hint;
      updateStatus = 'Version ${r.version} verfügbar – Update über ${h.name}: ${h.command}';
      notifyListeners();
      return;
    }
    if (!SelfUpdater.supported) return;
    if (updater.readyPath != null && updater.readyVersion == r.version) {
      if (auto) _maybeInstall();
      return;
    }
    final url = r.assetForPlatform();
    if (url == null) return;
    if (!await SelfUpdater.canInstall()) {
      updateStatus = 'Version ${r.version} verfügbar – Installationsordner nicht beschreibbar, bitte manuell aktualisieren';
      notifyListeners();
      return;
    }
    if (!force && await updateBlockedByNet()) {
      // Mobilfunk oder getaktete Verbindung: nichts laden, warten bis WLAN/LAN da ist
      if (!updateWaitsForWlan) log.info('Update ${r.version} wartet auf WLAN oder LAN (gerade ${net.label})');
      updateWaitsForWlan = true;
      updateStatus = 'Version ${r.version} verfügbar – wartet auf WLAN oder LAN (gerade ${net.label})';
      _waitForWlan();
      notifyListeners();
      return;
    }
    _stopNetWait();
    try {
      await updater.download(url, r.version, (p) {
        updateProgress = p;
        notifyListeners();
      }, sha256Hex: r.digests[url]);
      log.info('Update ${r.version} heruntergeladen – wird in einem ruhigen Moment installiert');
      if (auto) _maybeInstall();
    } catch (e) {
      updateProgress = UpdateProgress('fehler', 0, 'Update fehlgeschlagen: $e');
      log.warn('Update: $e');
    }
    notifyListeners();
  }

  /// Vorführmodus: Bluetooth-PTT-Taste als verbunden darstellen (Screenshots).
  bool demoBlePtt = false;

  /// Bluetooth-PTT-Taste verbunden und einsatzbereit – dann blendet die Handy-Ansicht die PTT-Taste aus und zeigt
  /// stattdessen Leistungswerte und Grafen.
  bool get blePttReady => demo ? demoBlePtt : (settings.blePtt && ble.connected);
  /// PTT-Schaltfläche ausblenden: Bluetooth-Taste verbunden oder PoC-Funkgerät mit eigener PTT-Taste.
  bool get hidePttButton => (settings.hidePttWithBle && blePttReady) || (pocActive && settings.hidePttOnPoc);

  /// Funkgerät-Design wählen (Darstellung → Funkgerät-Design).
  Future<void> setRadioSkin(String id) async {
    settings.radioSkin = id;
    radioSkin = RadioSkin.byId(id);
    await saveSettings();
  }

  /// Linux/macOS: Einstellungen (unter Linux mit dem FRN-Passwort), Datenbank, Protokoll und Update-Cache nur für den
  /// eigenen Benutzer lesbar – andere Benutzer desselben Rechners sehen nichts davon.
  Future<void> _protectFiles() async {
    if (!(Platform.isLinux || Platform.isMacOS)) return;
    for (final f in [getApplicationSupportDirectory, getApplicationCacheDirectory]) {
      try {
        final d = await f();
        if (await d.exists()) await Process.run('chmod', ['-R', 'go-rwx', d.path]);
      } catch (_) {}
    }
  }

  // ------------------------------------------------------------ Cache (SQLite), Avatare, FreeRadioID
  Future<void> _openCache() async {
    await db.open(key: await CacheKey.read());
    if (!db.ready) {
      log.warn('Cache nicht verfügbar: ${db.error}');
      return;
    }
    if (db.recovered.isNotEmpty) log.warn(db.recovered);
    // aufräumen, verkleinern, optimieren – beim Start und danach regelmäßig im Hintergrund
    _maintainCache();
    _cacheTimer?.cancel();
    _cacheTimer = Timer.periodic(const Duration(minutes: 30), (_) {
      // nicht mitten in einem Durchgang
      if (!pttActive && db.maintenanceDue(cacheMaintainEvery)) _maintainCache();
    });
    // Statistik von heute wiederherstellen (übersteht Neustart und Update)
    final now = DateTime.now();
    for (final c in db.callsSince(DateTime(now.year, now.month, now.day))) {
      today.add(c);
    }
    if (today.calls.isNotEmpty) lastCall = today.calls.last;
    if (settings.cacheChat) {
      for (final e in db.chatHistory().entries) {
        chat[e.key] = [...e.value, ...?chat[e.key]];
      }
    }
    unawaited(_loadFrid());
  }

  /// Stammdaten von FreeRadioID.net (DMR-ID, Vorname, Ort, Land) – einmal am Tag in den Cache.
  Future<void> _loadFrid({bool force = false}) async {
    if (!settings.fridLookup || !db.ready || demo) return;
    final last = int.tryParse(db.meta('frid_loaded')) ?? 0;
    if (!force && DateTime.now().millisecondsSinceEpoch - last < const Duration(hours: 24).inMilliseconds) return;
    try {
      final r = await http.get(Uri.parse('https://freeradioid.net/api/local_subscriber_ids.json')).timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) return;
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      final list = <FridEntry>[
        for (final x in (j['results'] as List? ?? const []))
          if (x is Map && '${x['callsign'] ?? ''}'.trim().isNotEmpty)
            FridEntry('${x['callsign']}'.trim(), (x['id'] as num?)?.toInt() ?? 0, '${x['fname'] ?? ''}', '${x['city'] ?? ''}', '${x['country'] ?? ''}'),
      ];
      db.putFrid(list);
      db.setMeta('frid_loaded', '${DateTime.now().millisecondsSinceEpoch}');
      log.info('FreeRadioID.net: ${list.length} Einträge im Cache');
      notifyListeners();
    } catch (e) {
      log.warn('FreeRadioID.net nicht erreichbar: $e');
    }
  }

  Future<void> reloadFrid() => _loadFrid(force: true);

  /// Profilbilder von FreeRadioID.net – feste Adresse, je DMR-ID (500 × 500 PNG). IDs ohne eigenes Bild liefern einen
  /// grauen Platzhalter (wie idimg-0.png); der gilt als „kein Avatar“. Nicht änderbar.
  static const fridAvatarUrl = 'https://freeradioid.net/api/idimg-{id}.png';
  static const _avatarPx = 192;

  final Map<String, Uint8List?> _avatarMem = {};
  final Set<String> _avatarLoading = {};
  final List<String> _avatarQueue = [];
  int _avatarActive = 0;
  Uint8List? _fridPlaceholder;
  bool _placeholderTried = false;

  /// Avatar eines Rufzeichens: aus dem Speicher, sonst aus SQLite, sonst – wenn das Rufzeichen bei FreeRadioID.net
  /// registriert ist – über dessen DMR-ID laden, auf 192 px verkleinern und im Cache ablegen. Mit Bild wird nach
  /// 7 Tagen, ohne Bild nach 1 Tag neu nachgefragt; nicht registrierte Rufzeichen werden nie angefragt.
  Uint8List? avatarFor(String callsign) {
    final c = callsign.trim().toUpperCase();
    if (c.isEmpty || demo || !settings.fridAvatars) return null;
    if (_avatarMem.containsKey(c)) return _avatarMem[c];
    final (data, t) = db.avatar(c);
    final fresh = t != null && DateTime.now().difference(t) < Duration(days: data == null || data.isEmpty ? 1 : 7);
    _avatarMem[c] = data != null && data.isNotEmpty ? data : null;
    if (!fresh && !_avatarLoading.contains(c) && (db.frid(c)?.dmrId ?? 0) > 0) {
      _avatarLoading.add(c);
      _avatarQueue.add(c);
      _pumpAvatars();
    }
    return _avatarMem[c];
  }

  /// Höchstens drei Abrufe gleichzeitig – FreeRadioID.net nicht überlasten.
  void _pumpAvatars() {
    while (_avatarActive < 3 && _avatarQueue.isNotEmpty) {
      final c = _avatarQueue.removeAt(0);
      _avatarActive++;
      unawaited(_fetchAvatar(c).whenComplete(() {
        _avatarActive--;
        _avatarLoading.remove(c);
        _pumpAvatars();
      }));
    }
  }

  Future<Uint8List?> _getImage(int id) async {
    final r = await http.get(Uri.parse(fridAvatarUrl.replaceAll('{id}', '$id')), headers: {'User-Agent': 'N8-Client/$version'}).timeout(const Duration(seconds: 15));
    final b = r.bodyBytes;
    final isPng = b.length > 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47;
    final isJpg = b.length > 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF;
    if (r.statusCode != 200 || !(isPng || isJpg) || b.length > 8 * 1024 * 1024) return null;
    return b;
  }

  bool _same(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _fetchAvatar(String c) async {
    try {
      final id = db.frid(c)?.dmrId ?? 0;
      if (id <= 0) return;
      if (!_placeholderTried) {
        _placeholderTried = true;
        _fridPlaceholder = await _getImage(0);
      }
      final img = await _getImage(id);
      if (img == null || (_fridPlaceholder != null && _same(img, _fridPlaceholder!))) {
        db.putAvatar(c, null); // kein eigenes Bild – morgen wieder nachfragen
        _avatarMem[c] = null;
        return;
      }
      // auf 192 px verkleinern (das Original hat ~750 KB)
      final codec = await ui.instantiateImageCodec(img, targetWidth: _avatarPx, targetHeight: _avatarPx);
      final frame = await codec.getNextFrame();
      final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      final small = png?.buffer.asUint8List();
      if (small == null) return;
      db.putAvatar(c, small);
      _avatarMem[c] = small;
      notifyListeners();
    } catch (e) {
      // Netz weg: nichts vermerken, beim nächsten Anzeigen erneut versuchen
      _avatarMem.remove(c);
    }
  }

  /// So oft räumt der Client den Cache von selbst auf.
  static const cacheMaintainEvery = Duration(hours: 6);

  CacheMaintenance? _maintainCache({bool full = false}) {
    final m = db.maintain(settings.cacheDays, keepChat: settings.cacheChat, keepFrid: settings.fridLookup, full: full);
    if (m == null) return null;
    if (!m.ok) {
      log.warn('Cache-Wartung fehlgeschlagen: ${db.error}');
    } else if (m.removed > 0 || m.saved > 0 || m.vacuumed) {
      log.info('Cache gewartet: ${m.removed} alte Einträge entfernt, ${(m.saved / 1024).round()} kB frei'
          '${m.vacuumed ? ' (neu geschrieben)' : ''}');
    }
    return m;
  }

  /// „Jetzt aufräumen & optimieren“ (System → Daten & Cache): wie die automatische Wartung, aber mit VACUUM.
  CacheMaintenance? maintainCache() {
    final m = _maintainCache(full: true);
    notifyListeners();
    return m;
  }

  /// Cache-Verschlüsselung ein ([salt] nicht leer) oder aus ([salt] leer). Die Daten bleiben erhalten.
  /// Liefert '' bei Erfolg, sonst die Fehlermeldung.
  Future<String> setCacheEncryption(String salt) async {
    final old = await CacheKey.read();
    try {
      await CacheKey.write(salt);
    } catch (e) {
      return 'Schlüssel ließ sich nicht speichern: $e';
    }
    final err = db.rekey(salt);
    if (err.isNotEmpty) {
      await CacheKey.write(old);
      log.warn('Cache-Verschlüsselung: $err');
    } else {
      log.info(salt.isEmpty ? 'Cache-Verschlüsselung ausgeschaltet' : 'Cache verschlüsselt');
    }
    notifyListeners();
    return err;
  }

  /// Cache leeren (System → Daten & Cache).
  void purgeCache(String what) {
    db.purge(what);
    if (what == 'avatars' || what == 'all') _avatarMem.clear();
    if (what == 'chat' || what == 'all') {
      chat.clear();
      unread.clear();
    }
    log.info('Cache geleert: $what');
    notifyListeners();
  }

  /// Oberfläche neu zeichnen (für Änderungen von außen, z. B. aus Einstellungsseiten).
  void notify() => notifyListeners();

  /// Rückmeldung des Android-Installers.
  void _onInstallStatus(String status, String msg) {
    final text = switch (status) {
      'confirm' => deviceInfo['systemCopy'] == 'outdated'
          ? 'Bitte die Installation bestätigen … (ohne Rückfrage geht es nach „Programmieren › Fernwartung › Rechte-Check › Updates ohne Rückfrage“)'
          : 'Bitte die Installation im Android-Dialog bestätigen …',
      'success' => 'Update installiert.',
      'aborted' => 'Installation abgebrochen – über „Jetzt installieren“ erneut starten (automatisch erst wieder bei der nächsten Version).',
      'conflict' => 'Android lehnt das Update ab: anderer Signierschlüssel als die installierte App (siehe unten).',
      'storage' => 'Zu wenig Speicher für das Update.',
      'incompatible' => 'Diese Version passt nicht zu diesem Gerät.',
      'blocked' => 'Installation wurde vom System blockiert (z. B. Geräteverwaltung).',
      _ => 'Installation fehlgeschlagen${msg.isNotEmpty ? ': $msg' : ''}.',
    };
    if (status == 'confirm') {
      _installStarted = DateTime.now(); // Dialog ist offen – bis zur Antwort keinen neuen Versuch
    } else {
      _installStarted = null;
      // abgebrochen oder fehlgeschlagen: nicht automatisch wieder und wieder fragen
      if (status != 'success') _installDeclined = updater.readyVersion;
    }
    updateProgress = UpdateProgress(status == 'confirm' || status == 'success' ? 'installieren' : 'fehler', 1, text);
    log.info('Android-Installer: $status $msg');
    if (status == 'conflict') {
      unawaited(updater.apkCheck().then((c) async {
        if (c != null) keyMismatch = c;
        keyMismatchSaved = await updater.saveApkToDownloads();
        notifyListeners();
      }));
    }
    notifyListeners();
  }

  /// Ruhiger Moment: nicht senden, niemand spricht, 2 Minuten keine Aktivität (oder gar nicht verbunden).
  bool get _quiet =>
      !pttActive && talker == null && (!frn.online || DateTime.now().difference(_lastActivity) > const Duration(minutes: 2));

  /// 1.73.0: Android – wann der Installer zuletzt gestartet wurde. Solange sein Dialog offen ist oder die Installation
  /// läuft, darf das Zurückkehren in die App (Lebenszyklus „resumed“) keinen zweiten Versuch auslösen: der verwarf die
  /// gerade bestätigte Sitzung und öffnete „Diese App aktualisieren?“ endlos neu.
  DateTime? _installStarted;

  /// 1.73.0: Version, deren automatische Installation abgebrochen wurde oder fehlschlug – kein automatischer neuer
  /// Versuch, nur noch über „Jetzt installieren“.
  String? _installDeclined;

  /// Läuft gerade ein Android-Installationsvorgang (Dialog offen / Installation läuft)?
  bool get _installBusy =>
      _installStarted != null && DateTime.now().difference(_installStarted!) < const Duration(minutes: 3);

  void _maybeInstall() {
    if (updater.readyPath == null || !settings.autoUpdate || keyMismatch != null) return;
    if (Platform.isAndroid && !_foreground) return; // Installer darf nur aus dem Vordergrund starten
    if (Platform.isAndroid && (_installBusy || _installDeclined == updater.readyVersion)) return;
    if (_quiet) {
      unawaited(installUpdate(auto: true));
      return;
    }
    _installWait ??= Timer.periodic(const Duration(seconds: 30), (_) {
      if (_quiet && (!Platform.isAndroid || _foreground)) {
        _installWait?.cancel();
        _installWait = null;
        if (Platform.isAndroid && (_installBusy || _installDeclined == updater.readyVersion)) return;
        unawaited(installUpdate(auto: true));
      }
    });
  }

  /// Installiert das geladene Update; am Rechner startet der Client danach neu und verbindet sich wieder.
  Future<void> installUpdate({bool auto = false}) async {
    if (updater.readyPath == null) return;
    if (Platform.isAndroid) {
      // 1.73.0: nie zwei Installer-Sitzungen gleichzeitig – auch nicht durch doppeltes Tippen
      if (_installBusy) return;
      if (!auto) _installDeclined = null;
      _installStarted = DateTime.now();
    }
    try {
      updateProgress = UpdateProgress('installieren', 1, 'Installiere Version ${updater.readyVersion} …');
      notifyListeners();
      if (!Platform.isAndroid) {
        settings.resumeAfterUpdate = frn.state != FrnState.offline;
        await settings.save();
      }
      final bool quit;
      try {
        quit = await updater.install();
      } on KeyMismatch catch (k) {
        // Android: neue Version mit anderem Schlüssel – nicht endlos versuchen, sondern erklären und APK sichern
        _installStarted = null;
        keyMismatch = k.check;
        keyMismatchSaved = await updater.saveApkToDownloads();
        updateProgress = UpdateProgress('fehler', 1,
            'Version ${updater.readyVersion} ist mit einem anderen Schlüssel signiert – Android erlaubt dafür kein Update, nur eine Neuinstallation.');
        log.warn('Update: anderer Signierschlüssel (installiert: ${k.check.ownSubject}, neu: ${k.check.apkSubject})');
        notifyListeners();
        return;
      }
      if (quit) {
        log.info('Update wird installiert – Neustart');
        await frn.disconnect(silent: true);
        await sleepGuard.set(false);
        await background.stop();
        busylight.shutdown();
        exit(0);
      }
    } catch (e) {
      _installStarted = null; // z. B. „Apps aus dieser Quelle“ fehlt – nach der Freigabe darf es neu starten
      updateProgress = UpdateProgress('fehler', 0, '$e');
      log.warn('Update: $e');
      notifyListeners();
    }
  }

  bool get updateAvailable => latest != null && compareVersions(latest!.version, version) > 0;

  // ------------------------------------------------------------ 1.66.0: Beenden
  /// Läuft gerade „Beenden“?
  bool quitting = false;

  /// Beenden ist nur auf Android ein eigener Befehl: Dort hält der Vordergrunddienst die Verbindung, „Zurück“ schickt
  /// den Client nur in den Hintergrund, und viele PoC-Funkgeräte haben keine Übersicht der letzten Apps (oder der
  /// Vollbildmodus blendet sie aus) – ohne diesen Befehl ließ sich der Client dort nicht schließen.
  bool get canQuit => Platform.isAndroid || (demo && (poc.isPoc || showQuit || Platform.environment['N8_QUIT'] == '1'));

  /// Demo/Tests: „Beenden“ auch ohne Android zeigen.
  bool showQuit = false;

  /// Client vollständig beenden: Senden abbrechen, abmelden, Gateway/APRS/Bluetooth-Taste/Dienst stoppen, Fenster
  /// schließen. Als Startbildschirm (Home-App) startet Android den Client sofort neu – dort wird nur getrennt und der
  /// Dienst beendet; Rückgabe dann false.
  Future<bool> quit() async {
    if (quitting) return false;
    quitting = true;
    notifyListeners();
    log.info(homeDefault ? 'Beenden: Client ist Startbildschirm – nur trennen' : 'Client wird beendet');
    try {
      await disconnect();
    } catch (e) {
      log.warn('Beenden: Trennen fehlgeschlagen ($e)');
    }
    await aprs.stop();
    await gateway.stop();
    if (settings.blePtt) await ble.stop();
    await sleepGuard.set(false);
    await background.stop();
    busylight.shutdown();
    await settings.save();
    if (demo) {
      quitting = false;
      notifyListeners();
      return true;
    }
    if (Platform.isAndroid) {
      var closed = false;
      try {
        closed = await n8System.invokeMethod<bool>('quitApp', {'home': homeDefault}) ?? false;
      } catch (_) {}
      if (!closed) {
        quitting = false;
        notice('Getrennt – als Startbildschirm bleibt der N8 Client geöffnet.');
        notifyListeners();
      }
      return closed;
    }
    exit(0);
  }

  @override
  void dispose() {
    _voxTimer?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    _frnSub?.cancel();
    _roomInfoTimer?.cancel();
    _helloTimer?.cancel();
    aprs.dispose();
    busylight.dispose();
    _txTimeout?.cancel();
    _tailTimer?.cancel();
    _updateTimer?.cancel();
    _netWait?.cancel();
    _cacheTimer?.cancel();
    _tick?.cancel();
    _installWait?.cancel();
    // 1.66.0: diese Zeitgeber liefen nach dispose weiter (Vollbild, Audio-Route, BT-Nachlauf, Mithören)
    _fsTimer?.cancel();
    _routeDebounce?.cancel();
    _btHang?.cancel();
    _loopTimer?.cancel();
    _life?.dispose();
    unawaited(gateway.stop());
    unawaited(frn.dispose());
    unawaited(audio.dispose());
    unawaited(ble.stop());
    unawaited(background.stop());
    unawaited(sleepGuard.set(false));
    btAudio.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ Startmenü-Verknüpfung
  MenuShortcut get menuShortcut => MenuShortcut(installDir: SelfUpdater.installDir, exe: Platform.resolvedExecutable);

  /// Automatische Reparatur ein/aus. Unter Linux merkt sich das auch der Starter (Datei „menue-aus“ im Datenordner).
  Future<void> setAutoShortcut(bool on) async {
    settings.autoShortcut = on;
    await saveSettings();
    if (Platform.isLinux) {
      try {
        final f = File('${(await getApplicationSupportDirectory()).path}/menue-aus');
        if (!on) {
          f.writeAsStringSync('Startmenü-Reparatur im Client abgeschaltet\n');
        } else if (f.existsSync()) {
          f.deleteSync();
        }
      } catch (_) {}
    }
    if (on) await checkShortcut(repair: true);
  }

  /// Startmenü-Verknüpfung und Icon prüfen; mit [repair] fehlende oder kaputte Einträge selbst neu anlegen.
  /// Paketinstallationen (apt, Flatpak, winget, Store …) bleiben unangetastet – dort gehört das Menü dem Paket.
  Future<ShortcutStatus?> checkShortcut({bool repair = false}) async {
    if (!MenuShortcut.supported) return null;
    if (demo && shortcut != null) return shortcut;
    final pkg = await SelfUpdater.detectSource();
    if (pkg != null) {
      shortcut = ShortcutStatus(true, 'verwaltet von ${pkg.hint.name} (${InstallSource.labelFor(pkg.kind)})', fixable: false);
      notifyListeners();
      return shortcut;
    }
    var st = await menuShortcut.check();
    if (!st.ok && repair && st.fixable) {
      log.warn('Startmenü-Verknüpfung: ${st.problems.join('; ')} – wird repariert');
      final before = st.problems.join('; ');
      st = await menuShortcut.repair();
      shortcutRepaired = st.ok ? before : '';
      if (st.ok) {
        log.info('Startmenü-Verknüpfung mit Icon repariert (${st.text})');
      } else {
        log.warn('Startmenü-Verknüpfung: Reparatur hat nicht gereicht – ${st.problems.join('; ')}');
      }
    }
    shortcut = st;
    notifyListeners();
    return st;
  }

  // ------------------------------------------------------------ Demo (Screenshots & Vorführung ohne Server)
  void loadDemo({bool transmitting = false, String? preset}) {
    demo = true;
    shortcut = const ShortcutStatus(true, 'eingerichtet (für diesen Benutzer)');
    shortcutRepaired = 'Startmenü-Eintrag fehlt';
    if (preset != null) settings.preset = preset;
    settings.account
      ..callsign = 'DO1ADN'
      ..opName = 'Daniel'
      ..email = 'daniel@example.org'
      ..city = 'Minden - JO42'
      ..country = 'Germany'
      ..password = 'demo';
    currentRoom = 'Nachtschicht';
    rooms = ['Nachtschicht', 'Test', 'Plauderecke', 'Technik', 'Notfunk-Übung'];
    roomInfo = {
      'Nachtschicht': const RoomInfo('Nachtschicht', 7, []),
      'Test': const RoomInfo('Test', 1, []),
      'Plauderecke': const RoomInfo('Plauderecke', 4, []),
      'Technik': const RoomInfo('Technik', 2, []),
      'Notfunk-Übung': const RoomInfo('Notfunk-Übung', 0, []),
    };
    frn
      ..state = FrnState.online
      ..stateDetail = 'Nachtschicht · ${Platform.environment['N8_ACCESS'] ?? 'ADMIN'}'
      ..access = Platform.environment['N8_ACCESS'] ?? 'ADMIN' // Screenshots „Verwalten“ als Owner: N8_ACCESS=OWNER
      ..serverVersion = '4.15.0'
      ..connectedHost = 'frn.auf-der-nachtschicht.de'
      ..connectedPort = 10024
      ..ownId = 'c1'
      ..netInfo = 'Willkommen auf der NachtSchicht – Runde jeden Abend ab 21 Uhr.';
    String line(String on, String ct, String bc, String cl, {String s = '0', String m = '0', required String id}) =>
        '<S>$s</S><M>$m</M><NN>Germany</NN><CT>$ct</CT><BC>$bc</BC><CL>$cl</CL><ON>$on</ON><ID>$id</ID><DS>N8</DS><IP>$id</IP>';
    frn.stations = [
      FrnStation.parse(1, line('DO1ADN, Daniel', 'Minden - JO42', 'PC Only', '2', id: 'c1')),
      FrnStation.parse(2, line('DB0NS, Relais Nachtschicht', 'Porta Westfalica - JO42', '439.4125FM CTC67.0', '1', id: 'c2')),
      FrnStation.parse(3, line('DL2XYZ, Anke', 'Bielefeld - Mitte', 'PC Only', '2', id: 'c3')),
      FrnStation.parse(4, line('DG9ABC, Jürgen', 'Herford - Elverdissen', '446.00625FM CTC88.5', '1', id: 'c4')),
      FrnStation.parse(5, line('13DE123, Mike', 'Hannover - Linden', 'PC Only', '2', s: '2', id: 'c5')),
      FrnStation.parse(6, line('DM5QRP, Sabine', 'Lübbecke - Nord', 'PC Only', '2', s: '1', id: 'c6')),
      FrnStation.parse(7, line('DK7LNK, Crosslink DMR', 'Minden - Server', 'Crosslink', '0', m: '1', id: 'c7')),
    ];
    // Rollen und N8-Kennung, wie sie das Portal liefert
    extrasById = {
      'c2': const StationExtra(role: 'netowner'),
      'c3': const StationExtra(n8Version: '1.22.0', n8Os: 'android', n8Mode: 'client'),
      'c4': const StationExtra(role: 'owner', n8Version: '1.22.0', n8Os: 'linux', n8Mode: 'gateway'),
      'c6': const StationExtra(n8Version: '1.21.0', n8Os: 'ios', n8Mode: 'client'),
    };
    // Screenshots APRS (N8_APRS=1): Meldung läuft mit GPS; 1.64.0: N8_APRS=wlan (Position aus WLAN), =aus (Standort aus)
    final aprsDemo = Platform.environment['N8_APRS'] ?? '';
    if (aprsDemo.isNotEmpty) {
      settings.aprsOn = true;
      aprs.loadDemo(mode: aprsDemo);
    }
    busylight.start(); // 1.79.0: Vorführ-Busylight (N8_BUSYLIGHT=none|denied|<Zustand>)
    // 1.83.0: Android Auto – N8_CAR=1 (Auto verbunden), N8_CAR_CFG='{"style":"gross",…}' (Einstellungen für Screenshots)
    if (Platform.environment['N8_CAR'] == '1') car.connected = true;
    final carCfg = Platform.environment['N8_CAR_CFG'] ?? '';
    if (carCfg.isNotEmpty) {
      try {
        settings.carAuto = CarConfig.fromJson({...settings.carAuto.toJson(), ...(jsonDecode(carCfg) as Map).cast<String, dynamic>()});
      } catch (_) {}
    }
    helloOk = true;
    helloInfo = '🔒 Erkannt über https://frn.auf-der-nachtschicht.de (verschlüsselt) · 7 Stationen im Raum';
    helloAt = DateTime.now();
    final now = DateTime.now();
    talker = transmitting ? null : Talker(frn.stations[2], 3, now.subtract(const Duration(seconds: 14)));
    if (transmitting) {
      pttActive = true;
      pttSource = 'screen';
      txStart = now.subtract(const Duration(seconds: 7));
    }
    heard
      ..clear()
      ..addAll([
        HeardEntry('DL2XYZ', 'Anke', 'Bielefeld - Mitte', now.subtract(const Duration(seconds: 14)), Duration.zero),
        HeardEntry('DG9ABC', 'Jürgen', 'Herford - Elverdissen', now.subtract(const Duration(minutes: 1)), const Duration(seconds: 38)),
        HeardEntry('DO1ADN', 'Daniel', 'Minden - JO42', now.subtract(const Duration(minutes: 2)), const Duration(seconds: 22)),
        HeardEntry('DB0NS', 'Relais Nachtschicht', 'Porta Westfalica', now.subtract(const Duration(minutes: 6)), const Duration(seconds: 9)),
        HeardEntry('13DE123', 'Mike', 'Hannover - Linden', now.subtract(const Duration(minutes: 11)), const Duration(seconds: 51)),
      ]);
    // Statistik des Tages und laufender Durchgang für die Funkgerät-Anzeige
    final rnd = math.Random(7);
    today.calls.clear();
    const who = [
      ('DG9ABC', 'Jürgen', 'Herford - Elverdissen', '446.00625FM CTC88.5'),
      ('DL2XYZ', 'Anke', 'Bielefeld - Mitte', 'PC Only'),
      ('DB0NS', 'Relais Nachtschicht', 'Porta Westfalica', '439.4125FM CTC67.0'),
      ('13DE123', 'Mike', 'Hannover - Linden', 'PC Only'),
      ('DM5QRP', 'Sabine', 'Lübbecke - Nord', 'PC Only'),
    ];
    List<double> curve(int n, double base) => [for (var i = 0; i < n; i++) (base + 7 * math.sin(i / 2.3) + rnd.nextDouble() * 6 - 3).clamp(-58.0, -3.0)];
    for (var i = 0; i < 34; i++) {
      final tx = i % 5 == 2;
      final w = who[rnd.nextInt(who.length)];
      final n = 25 + rnd.nextInt(150);
      final loss = tx ? 0.0 : (rnd.nextDouble() < .8 ? rnd.nextDouble() * 1.6 : (rnd.nextDouble() < .7 ? 2 + rnd.nextDouble() * 4 : 8 + rnd.nextDouble() * 5));
      today.calls.add(CallRecord(
        callsign: tx ? 'DO1ADN' : w.$1,
        name: tx ? 'Daniel' : w.$2,
        city: tx ? 'Minden - JO42' : w.$3,
        band: tx ? 'PC Only' : w.$4,
        tx: tx,
        start: now.subtract(Duration(minutes: 200 - i * 6)),
        duration: Duration(milliseconds: n * 200),
        packets: (n * (1 - loss / 100)).round(),
        expected: n,
        lossPct: loss,
        jitterMs: tx ? 0 : 18 + rnd.nextDouble() * (loss > 5 ? 220 : 70),
        avgDb: -24 + rnd.nextDouble() * 10,
        peakDb: -4 - rnd.nextDouble() * 6,
        clipPct: tx ? rnd.nextDouble() * .6 : 0,
        curve: curve(n.clamp(0, 150), -24),
      ));
    }
    lastCall = today.calls.last;
    frn.rttHistory
      ..clear()
      ..addAll([for (var i = 0; i < 60; i++) 38 + 14 * math.sin(i / 4) + rnd.nextDouble() * 18 + (i % 17 == 0 ? 60 : 0)]);
    frn.rttMs = 46;
    frn.connectedAt = now.subtract(const Duration(hours: 2, minutes: 14));
    frn.connects = 2;
    frn.bytesOut = 3 * 1048576 + 400000;
    frn.bytesIn = 41 * 1048576;
    if (transmitting) {
      txCall = LiveCall(CallRecord(callsign: 'DO1ADN', name: 'Daniel', city: 'Minden - JO42', band: 'PC Only', tx: true,
          start: txStart!, duration: const Duration(seconds: 7), packets: 35, expected: 35, avgDb: -16, peakDb: -3.2, curve: curve(35, -17)));
    } else {
      rxCall = LiveCall(CallRecord(callsign: 'DL2XYZ', name: 'Anke', city: 'Bielefeld - Mitte', band: 'PC Only', tx: false,
          start: talker!.start, duration: const Duration(seconds: 14), packets: 69, expected: 70, lossPct: 1.4, jitterMs: 34,
          avgDb: -19, peakDb: -4.1, curve: curve(70, -19)));
    }
    ChatMessage m(String from, String id, String t, int minAgo, ChatKind k) => ChatMessage(
        time: now.subtract(Duration(minutes: minAgo)), room: 'Nachtschicht', fromId: id, from: from, text: t, kind: k);
    chat['Nachtschicht'] = [
      m('Server', 'system', 'Willkommen auf der NachtSchicht – Runde jeden Abend ab 21 Uhr.', 25, ChatKind.system),
      m('DG9ABC · Jürgen', 'c4', 'n\'Abend in die Runde! Wer ist heute alles dabei?', 12, ChatKind.public),
      m('DO1ADN, Daniel', 'c1', 'Moin Jürgen, ich höre dich 5/9 hier in Minden 👍', 11, ChatKind.own),
      m('DL2XYZ · Anke', 'c3', 'Bin auch da – komme gleich über das Relais rein.', 9, ChatKind.public),
      m('13DE123 · Mike', 'c5', 'Bin kurz abwesend, bis gleich.', 4, ChatKind.public),
      m('DG9ABC · Jürgen', 'c4', 'Der neue N8 Client läuft bei mir jetzt auch auf dem Handy mit BT-Taste 😀', 1, ChatKind.public),
    ];
    chat['@DL2XYZ'] = [m('DL2XYZ · Anke', 'c3', 'Kannst du mir nachher die Relais-Daten schicken?', 3, ChatKind.private)];
    unread['@DL2XYZ'] = 1;
    frn.lists['admins'] = [
      FrnListEntry(parseTags('<ON>DO1ADN, Daniel</ON><EA>daniel@example.org</EA><ID>c1</ID>'), ''),
      FrnListEntry(parseTags('<ON>DM5QRP, Sabine</ON><EA>sabine@example.org</EA><ID>c6</ID>'), ''),
    ];
    frn.listsAt['admins'] = DateTime.now();
    frn.lists['mutes'] = [FrnListEntry(parseTags('<ON>DK7LNK, Crosslink DMR</ON><CT>Minden - Server</CT><ID>c7</ID>'), '')];
    frn.lists['blocks'] = [FrnListEntry(parseTags('<ON>XX0SPAM, Unbekannt</ON><EA>spam@example.com</EA><ID>b1</ID>'), '')];
    frn.lists['access'] = [
      FrnListEntry(parseTags('<ON>DL2XYZ, Anke</ON><EA>anke@example.org</EA>'), ''),
      FrnListEntry(parseTags('<ON>DG9ABC, Jürgen</ON><EA>juergen@example.org</EA>'), ''),
    ];
    // Screenshots 1.38.0: PoC-Funkgerät (N8_POC=1 → Hytera PNC380, sonst Modellname)
    unawaited(detectPocDevice());
    // Screenshots 1.34.0: Admin-Vergabe wartet auf Bestätigung (N8_ADMIN_WAIT=<Rufzeichen>)
    final aw = Platform.environment['N8_ADMIN_WAIT'] ?? '';
    for (final st in stations.where((x) => aw.isNotEmpty && x.callsign == aw)) {
      adminPending[_pendingKey(st)] = AdminPending(true, st.callsign, st.modId, DateTime.now(), Timer(const Duration(days: 1), () {}));
      Timer(const Duration(seconds: 5), () => notice('Admin-Rechte für ${st.callsign} gesendet – warte auf Bestätigung …'));
    }
    latest = null;
    updateStatus = 'Aktuell (Version $version)';
    // Vorführung: typisches Bild eines Android-Handys mit zwei offenen Punkten
    permissions = const [
      PermissionInfo('mic', 'Mikrofon', 'freigegeben', true),
      PermissionInfo('nearby', 'Geräte in der Nähe', 'freigegeben (Bluetooth-Tasten, Headsets)', true),
      PermissionInfo('btOn', 'Bluetooth', 'eingeschaltet', true),
      PermissionInfo('notify', 'Benachrichtigungen', 'erlaubt', true),
      PermissionInfo('bg', 'Akku-Optimierung', 'an – Android kann die Verbindung im Hintergrund drosseln oder trennen', false,
          need: false, action: 'Abschalten'),
      PermissionInfo('storage', 'Datenordner', 'beschreibbar · Datenbank geöffnet', true),
      PermissionInfo('in', 'Audio-Eingang', 'bereit', true),
      PermissionInfo('out', 'Audio-Ausgang', 'bereit', true),
      PermissionInfo('net', 'Netzwerk', 'Server frn.auf-der-nachtschicht.de:10024 erreichbar (38 ms)', true, fixable: false),
      PermissionInfo('install', 'Updates installieren', 'nicht erlaubt – für automatische Updates „Apps aus dieser Quelle zulassen“', false,
          need: false, action: 'Zulassen'),
      PermissionInfo('powerSave', 'Energiesparmodus', 'eingeschaltet – Android kann Hintergrund-Apps stärker drosseln', true,
          fixable: false, info: true, need: false),
    ];
    ready = true;
    notifyListeners();
  }
}

/// 1.34.0: Admin-Vergabe (AA) bzw. -Entzug (DA), auf deren Bestätigung gewartet wird.
class AdminPending {
  final bool add;
  final String callsign, id;
  final DateTime at;
  final Timer timer;
  AdminPending(this.add, this.callsign, this.id, this.at, this.timer);
}
