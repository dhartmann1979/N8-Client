// Einstellungen des N8 Client – gespeichert in shared_preferences, das FRN-Passwort im sicheren Speicher des Systems.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'busylight.dart';
import 'car_auto.dart';
import 'codeplug.dart';
import 'mini_layout.dart';

/// Ein FRN-Server (Netz, Ports & Domains).
class ServerProfile {
  String name;
  String host;
  int port;
  String backupHost;
  int backupPort;
  String room;
  ServerProfile({
    this.name = 'Auf der NachtSchicht',
    this.host = 'frn.auf-der-nachtschicht.de',
    this.port = 10024,
    this.backupHost = 'frn-backup.auf-der-nachtschicht.de',
    this.backupPort = 10024,
    this.room = '',
  });

  Map<String, dynamic> toJson() =>
      {'name': name, 'host': host, 'port': port, 'backupHost': backupHost, 'backupPort': backupPort, 'room': room};

  factory ServerProfile.fromJson(Map<String, dynamic> j) => ServerProfile(
        name: j['name'] ?? '',
        host: j['host'] ?? '',
        port: (j['port'] ?? 10024) as int,
        backupHost: j['backupHost'] ?? '',
        backupPort: (j['backupPort'] ?? 10024) as int,
        room: j['room'] ?? '',
      );

  ServerProfile copy() => ServerProfile.fromJson(toJson());
  String get label => name.isNotEmpty ? name : '$host:$port';
}

/// FRN-Konto (Benutzer & Zugang).
class FrnAccount {
  String callsign;
  String opName;
  String email;
  String password;
  String city; // „Ort - Ortsteil“
  String country;
  String band; // „PC Only“
  String description;
  FrnAccount({
    this.callsign = '',
    this.opName = '',
    this.email = '',
    this.password = '',
    this.city = '',
    this.country = 'Germany',
    this.band = 'PC Only',
    this.description = 'N8 Client',
  });
  bool get complete => callsign.trim().isNotEmpty && opName.trim().isNotEmpty && email.trim().isNotEmpty && password.isNotEmpty;
  String get onField => '${callsign.trim()}, ${opName.trim()}';
}

enum PttMode { hold, toggle }

class AppSettings {
  // Benutzer & Zugang
  FrnAccount account = FrnAccount();
  int status = 0; // 0 verfügbar · 1 nicht verfügbar · 2 abwesend
  String sysmanHost = 'sysman.freeradionetwork.eu';
  int sysmanPort = 10025;

  // Netz, Ports & Domains
  List<ServerProfile> servers = [ServerProfile()];
  int serverIndex = 0;
  bool autoConnect = false;
  bool useBackup = true;
  bool roomCountsFromDashboard = true;
  bool n8Hello = true; // am Server-Portal als N8-Client melden, Rollen der Stationen holen
  String n8Portal = ''; // Adresse des N8-Portals, leer = automatisch (Adresse des FRN-Servers)

  // APRS (1.56.0): GPS-Position smart an APRS-IS melden – Standard aus (Datenschutz)
  bool aprsOn = false;
  String aprsCall = ''; // 1.64.0: leer = Rufzeichen aus dem FRN-Konto übernehmen
  String aprsLocMode = 'auto'; // 1.64.0: auto = GPS + WLAN/Bluetooth/Mobilfunk-Ortung, gps = nur GPS
  bool aprsAutoLoc = true; // 1.64.0: Standort bei Bedarf einschalten (Android, mit Root bzw. Systemdialog)
  String aprsServer = 'aprs.die-n8schicht.de';
  int aprsPort = 14580;
  int aprsSsid = -1; // -1 = automatisch (Handy/PoC 9, Rechner 10), 0 = ohne
  String aprsPasscode = ''; // leer = aus dem Rufzeichen berechnen
  String aprsSymbol = 'auto'; // auto · person · car · bike · house · phone
  String aprsComment = ''; // leer = „N8-Client FRN <Raum>“
  bool aprsRoom = true; // FRN-Raum und Server mitsenden
  bool aprsOnlyOnline = true; // nur melden, solange mit dem FRN-Server verbunden
  int aprsAmbiguity = 0; // 0 genau … 4 nur auf ~1 Grad
  int aprsMaxAccM = 50; // ungenauere Positionen (WLAN/IP-Ortung) nicht melden
  int aprsSlowMin = 30; // SmartBeaconing: im Stand alle 30 min
  int aprsFastSec = 60; // schnell: jede Minute
  int aprsLowKmh = 5;
  int aprsHighKmh = 90;
  int aprsTurnDeg = 25;
  int aprsTurnSlope = 400;
  int aprsTurnSec = 15;

  // Audio
  int inputDevice = -1; // -1 = Standard
  String inputDeviceName = '';
  int outputDevice = -1;
  String outputDeviceName = '';
  double txGainDb = 0;
  double rxVolume = 1.0;
  bool agc = true;
  bool grantBeep = true;
  bool rogerBeep = false;
  bool noiseGate = false;
  bool micCompat = false; // Android: robuster Aufnahmeweg (OpenSL, Sprach-Preset)
  double noiseGateDb = -50;

  // Betriebsart und Gateway (Funkgerät an Soundkarte, PTT/Squelch über COM-Port, CM108-GPIO oder VOX)
  String opMode = 'client'; // Betriebsart: client · crosslink · gateway
  String gwFreq = '446.00625'; // Gateway: Frequenz in MHz
  String gwMod = 'FM'; // FM · AM · DIG
  String gwTone = 'CTC'; // CTC · DCS · NONE
  String gwToneVal = '88.5';
  String gwIf = 'vox'; // Interface: vox · serial · cm108
  String gwPort = ''; // COM-Port (Pfad bzw. COMx)
  String gwPttLine = 'rts'; // rts · dtr · none
  bool gwPttInvert = false;
  String gwCosLine = 'cts'; // cts · dsr · dcd · ri · none (none = VOX)
  bool gwCosInvert = false;
  String gwHid = ''; // CM108: Geräte-ID
  String gwHidName = '';
  int gwGpio = 3; // CM108: PTT-GPIO 1…4
  bool gwGpioInvert = false;
  String gwCmCos = 'voldn'; // CM108: Squelch-Eingang voldn · volup · play · rec · none (none = VOX)
  bool gwCmCosInvert = false;
  bool vox = false; // Client-VOX: Senden per Stimme statt Taste (Standard: aus)
  double voxDb = -35.0; // Schwelle dBFS (ungeregelter Mikrofonpegel)
  int voxAttackMs = 120;
  int voxHangMs = 1500;
  bool gwVox = false; // VOX ein/aus (Standard: aus) – nur wirksam ohne Squelch-Leitung
  double gwVoxDb = -38.0; // VOX: Schwelle dBFS
  int gwVoxAttackMs = 80;
  int gwVoxHangMs = 1200;
  int gwSqlHangMs = 250; // Squelch-Leitung: Nachlauf
  int gwTailMs = 400; // Funkgeräte-PTT: Nachlauf nach Empfangsende
  int gwLockoutMs = 600; // nach eigenem Senden Squelch so lange ignorieren
  int gwRadioTimeoutSec = 300; // Funkgerät höchstens so lange tasten

  /// Band-Angabe (BC) für Gateway: „446.00625FM CTC88.5“.
  String get gatewayBand {
    final f = gwFreq.trim().replaceAll(',', '.');
    final tone = gwTone == 'NONE' ? '' : ' $gwTone${gwToneVal.trim()}';
    return '$f$gwMod$tone';
  }

  // PTT & Tasten
  PttMode pttMode = PttMode.hold;
  int txTimeoutSec = 180;
  bool keyboardPtt = true;
  int keyId = 0x00000020; // Leertaste (LogicalKeyboardKey.space.keyId)
  String keyLabel = 'Leertaste';
  bool blePtt = false;
  String bleDeviceId = '';
  String bleDeviceName = '';
  String bleService = '';
  String bleCharacteristic = '';
  // Status-LEDs der Bluetooth-Taste bzw. des Bluetooth-Mikrofons (optional)
  String bleLedService = '', bleLedCharacteristic = '', bleLedOff = '', bleLedRx = '', bleLedTx = '';
  bool btOnDemand = true; // Headset-Modus: Sprachverbindung nur bei Empfang/Senden, danach trennen
  int btHangMs = 2000; // Nachlauf, bevor die Sprachverbindung wieder getrennt wird
  String btVoiceAddress = ''; // gewähltes Bluetooth-Sprechgerät (leer = automatisch)
  String btVoiceName = '';
  String btMediaAddress = ''; // gewähltes Bluetooth-Gerät für den Medien-Ton (leer = das aktive)
  String btMediaName = '';
  String sppAddress = ''; // klassisches BT-Mikrofon mit PTT über SPP (leer = aus)
  String sppName = '';
  String blePressedHex = '';
  String bleReleasedHex = '';
  PttMode blePttMode = PttMode.hold;
  String radioSkin = 'n8';
  String vizStyle = 'wave'; // Anzeige „Pegel live“: wave · spectrum · waterfall · vu · scope
  // Eigene Anordnung der Funk-Ansicht (lib/core/layout.dart)
  String layouts = ''; // JSON {Geräteklasse: Layout}
  String layoutSaved = ''; // JSON [{name, cls, layout}]
  double layoutGap = 14; // Abstand zwischen den Blöcken (px)
  // Inhalt des Funkgeräts
  bool rcLeds = true, rcLast = true, rcBt = true, rcStats = true;
  String rcLevel = 'auto'; // Pegel-Display im Gehäuse: auto (nur ohne Anzeige-Block) · on · off
  // Cache (SQLite)
  int cacheDays = 90; // Durchgänge und Chat so lange aufheben
  bool cacheChat = true; // Chat-Verlauf speichern
  bool fridLookup = true; // Stammdaten von FreeRadioID.net laden (DMR-ID, Ort, Land)
  bool fridAvatars = true; // Profilbilder von FreeRadioID.net (feste Adresse, nur registrierte DMR-IDs) // Design des Funkgeräts (lib/theme/radio_skins.dart)
  bool hidePttWithBle = true; // Handy/Tablet: PTT-Taste ausblenden, solange die Bluetooth-Taste verbunden ist

  // Darstellung
  String preset = 'n8';
  String font = 'plex';
  double uiScale = 1.0;
  bool keepScreenOn = false; // Bildschirm darf ausgehen – der Client läuft im Hintergrund weiter
  bool preventSleep = true; // Rechner: kein Ruhezustand, solange verbunden
  bool batteryAsked = false;
  bool autoUpdate = true; // Updates selbst laden und installieren
  bool updateWifiOnly = true; // Updates nur über WLAN oder LAN laden, nicht über Mobilfunk/getaktete Verbindungen
  bool autoShortcut = true; // Startmenü-Verknüpfung mit Icon beim Start prüfen und reparieren
  bool radioStats = false; // Instrumente der Funkgerät-Anzeige aufgeklappt
  bool resumeAfterUpdate = false;
  bool chatNotify = true;
  bool backgroundMode = true;
  bool reduceEffects = false; // Glas-Unschärfe aus (schwache Geräte, PoC)
  bool btAudioRoute = false; // Mikrofon/Ton über Bluetooth-Headset (Freisprechprofil)
  bool btMedia = false; // Ton über Bluetooth als Medien (A2DP, volle Qualität), Mikrofon am Gerät
  String pocDown = ''; // zusätzliche PTT-Broadcasts (Android, PoC), durch Komma getrennt
  String pocUp = '';
  String pocMode = 'auto'; // PoC-Funkgerät: auto (erkennen), on (immer), off (nie)
  bool hidePttOnPoc = true; // PoC-Gerät: PTT-Schaltfläche ausblenden, das Gerät hat eine eigene PTT-Taste
  bool pocPttBar = true; // 1.80.0: PoC-Gerät mit Touchscreen: trotzdem eine flache PTT-Leiste unten zeigen (z. B. Hytera P50)
  // 1.46.0: PoC ohne Zello – was passiert, wenn die PTT-Taste gedrückt wird, während der Client nicht vorne ist
  bool pttFront = true; // Client nach vorne holen (gesendet wird so oder so)
  bool pttWake = true; // Client starten, wenn er gar nicht läuft (Taste noch gedrückt → senden, sobald verbunden)
  bool bootStart = false; // nach dem Einschalten des Geräts starten (Home-App startet ohnehin)
  String pocKeys = ''; // zusätzliche PTT-Tastencodes (Android), durch Komma getrennt
  String infoLevel = 'auto'; // Informationsgrad kleiner Displays: auto, low, mid, high
  String miniView = 'auto'; // Mini-Ansicht mit Tastenbedienung (160×128, ELINK YM-258): auto, on, off
  String fullscreen = 'auto'; // 1.46.0: Vollbild ohne Android-Status-/Navigationsleiste: auto (PoC mit kleinem Display), on, off
  MiniLayout miniLayout = MiniLayout.defaults(); // 1.46.0: Seiten, Module und Optionen der Mini-Ansicht (N8 CPS)

  // Status-LED des Geräts (PoC, 1.44.0) – siehe core/device_led.dart
  String ledMode = 'auto'; // auto, sysfs, input, notify, broadcast, off
  bool ledOnlyPoc = true; // nur auf PoC-Funkgeräten ansteuern (normale Handys bleiben unberührt)
  String ledTx = 'red:on', ledRx = 'green:on', ledIdle = 'green:flash', ledConnect = 'yellow:blink', ledOffline = 'red:flash';
  String ledMap = ''; // Farbkanal je LED von Hand: „red=g, led2=r“ (1.58.0, falls Namen und Farben nicht passen)
  String ledIntents = ''; // eigene Hersteller-Nachrichten, eine je Zeile („AKTION feld={color} … @paket“)

  /// Farbe:Muster eines LED-Zustands über den Einstellungs-Schlüssel (ledTx …).
  String ledSpec(String key) => switch (key) {
        'ledTx' => ledTx,
        'ledRx' => ledRx,
        'ledIdle' => ledIdle,
        'ledConnect' => ledConnect,
        _ => ledOffline,
      };

  void setLedSpec(String key, String v) {
    switch (key) {
      case 'ledTx':
        ledTx = v;
      case 'ledRx':
        ledRx = v;
      case 'ledIdle':
        ledIdle = v;
      case 'ledConnect':
        ledConnect = v;
      default:
        ledOffline = v;
    }
  }

  // Kuando Busylight (1.79.0) – siehe core/busylight.dart
  bool busylight = true; // ansteuern, sobald eins angeschlossen ist
  int blBright = 100; // Helligkeit in %
  bool blSound = true; // Töne bei Ereignissen (Hauptschalter)
  int blVolume = 4; // Lautstärke 1…7
  /// Licht je Zustand („Farbe:Muster“) und Ton je Ereignis („ton:Sekunden“), Schlüssel blTx … blSndPm.
  Map<String, String> bl = Map.of(busylightDefaults);
  String blSpec(String key) => bl[key] ?? busylightDefaults[key] ?? 'off:on';

  // Android Auto (1.83.0) – siehe core/car_auto.dart
  CarConfig carAuto = CarConfig.defaults();

  // Gerät programmieren (N8 CPS, 1.40.0)
  List<Channel> channels = []; // Kanalliste (Server + Raum) für Drehknopf und Kanaltasten; leer = Räume des Servers
  int homeChannel = 0;
  List<KeySlot> keyMap = []; // Tastenbelegung (Android-Keycode → Funktion kurz/lang)
  EncoderCfg encoder = EncoderCfg();
  String deviceAlias = ''; // eigener Gerätename, in der CPS angezeigt
  bool cpsWlan = false; // Programmieren über WLAN erlauben (USB geht immer, beides nur nach Bestätigung am Gerät)
  bool cpsTab = false; // 1.68.0: Reiter „Programmieren“ auch am Handy/Tablet zeigen (am Rechner immer)

  // System
  bool updateCheck = true;
  String lastUpdateCheck = '';

  ServerProfile get server => servers[serverIndex.clamp(0, servers.length - 1)];

  static const _store = FlutterSecureStorage();

  /// Schlüsselbund des Systems (Android Keystore, iOS/macOS Keychain, Windows Credential Manager).
  /// Unter Linux nicht: libsecret bricht ohne laufenden Secret Service das ganze Programm ab.
  static bool get _useKeychain => !Platform.isLinux;

  static String _hide(String s) => s.isEmpty ? '' : 'b64:${base64Encode(utf8.encode(s))}';
  static String _unhide(String s) {
    if (!s.startsWith('b64:')) return s;
    try {
      return utf8.decode(base64Decode(s.substring(4)));
    } catch (_) {
      return '';
    }
  }

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('n8client.settings');
    if (raw != null) {
      try {
        _fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {/* beschädigte Einstellungen → Standardwerte */}
    }
    account.password = _unhide(p.getString('n8client.pw') ?? '');
    if (_useKeychain) {
      try {
        account.password = await _store.read(key: 'frn.password') ?? account.password;
      } catch (_) {}
    }
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('n8client.settings', jsonEncode(toJson()));
    if (_useKeychain) {
      try {
        await _store.write(key: 'frn.password', value: account.password);
        await p.remove('n8client.pw');
        return;
      } catch (_) {}
    }
    // Linux bzw. kein Schlüsselbund: in den Einstellungen des Benutzers (nur verschleiert, nicht verschlüsselt)
    await p.setString('n8client.pw', _hide(account.password));
    // die Datei darf nur der eigene Benutzer lesen (shared_preferences legt sie sonst mit 0644 an)
    if (Platform.isLinux) {
      try {
        final home = Platform.environment['HOME'] ?? '';
        final f = File('${Platform.environment['XDG_DATA_HOME'] ?? '$home/.local/share'}/de.dien8schicht.n8_client/shared_preferences.json');
        // 1.78.0: nur wenn nötig – bis 1.77 startete jedes Speichern einen chmod-Prozess
        if (f.existsSync() && f.statSync().mode & 0x1ff != 0x180) await Process.run('chmod', ['600', f.path]);
      } catch (_) {}
    }
  }

  Map<String, dynamic> toJson() => {
        'account': {
          'callsign': account.callsign,
          'opName': account.opName,
          'email': account.email,
          'city': account.city,
          'country': account.country,
          'band': account.band,
          'description': account.description,
        },
        'status': status,
        'sysmanHost': sysmanHost,
        'sysmanPort': sysmanPort,
        'servers': servers.map((s) => s.toJson()).toList(),
        'serverIndex': serverIndex,
        'autoConnect': autoConnect,
        'useBackup': useBackup,
        'roomCountsFromDashboard': roomCountsFromDashboard,
        'n8Hello': n8Hello,
        'n8Portal': n8Portal,
        'inputDevice': inputDevice,
        'inputDeviceName': inputDeviceName,
        'outputDevice': outputDevice,
        'outputDeviceName': outputDeviceName,
        'txGainDb': txGainDb,
        'rxVolume': rxVolume,
        'agc': agc,
        'grantBeep': grantBeep,
        'rogerBeep': rogerBeep,
        'noiseGate': noiseGate,
        'micCompat': micCompat,
        'noiseGateDb': noiseGateDb,
        'opMode': opMode,
        'gwFreq': gwFreq,
        'gwMod': gwMod,
        'gwTone': gwTone,
        'gwToneVal': gwToneVal,
        'gwIf': gwIf,
        'gwPort': gwPort,
        'gwPttLine': gwPttLine,
        'gwPttInvert': gwPttInvert,
        'gwCosLine': gwCosLine,
        'gwCosInvert': gwCosInvert,
        'gwHid': gwHid,
        'gwHidName': gwHidName,
        'gwGpio': gwGpio,
        'gwGpioInvert': gwGpioInvert,
        'gwCmCos': gwCmCos,
        'gwCmCosInvert': gwCmCosInvert,
        'vox': vox,
        'voxDb': voxDb,
        'voxAttackMs': voxAttackMs,
        'voxHangMs': voxHangMs,
        'gwVox': gwVox,
        'gwVoxDb': gwVoxDb,
        'gwVoxAttackMs': gwVoxAttackMs,
        'gwVoxHangMs': gwVoxHangMs,
        'gwSqlHangMs': gwSqlHangMs,
        'gwTailMs': gwTailMs,
        'gwLockoutMs': gwLockoutMs,
        'gwRadioTimeoutSec': gwRadioTimeoutSec,
        'pttMode': pttMode.name,
        'txTimeoutSec': txTimeoutSec,
        'keyboardPtt': keyboardPtt,
        'keyId': keyId,
        'keyLabel': keyLabel,
        'blePtt': blePtt,
        'bleDeviceId': bleDeviceId,
        'bleDeviceName': bleDeviceName,
        'bleService': bleService,
        'bleCharacteristic': bleCharacteristic,
        'bleLedService': bleLedService,
        'bleLedCharacteristic': bleLedCharacteristic,
        'bleLedOff': bleLedOff,
        'bleLedRx': bleLedRx,
        'bleLedTx': bleLedTx,
        'btOnDemand': btOnDemand,
        'btHangMs': btHangMs,
        'btVoiceAddress': btVoiceAddress,
        'btVoiceName': btVoiceName,
        'btMediaAddress': btMediaAddress,
        'btMediaName': btMediaName,
        'sppAddress': sppAddress,
        'sppName': sppName,
        'blePressedHex': blePressedHex,
        'bleReleasedHex': bleReleasedHex,
        'blePttMode': blePttMode.name,
        'hidePttWithBle': hidePttWithBle,
        'radioSkin': radioSkin,
        'vizStyle': vizStyle,
        'layouts': layouts,
        'layoutSaved': layoutSaved,
        'layoutGap': layoutGap,
        'rcLeds': rcLeds,
        'rcLast': rcLast,
        'rcBt': rcBt,
        'rcStats': rcStats,
        'rcLevel': rcLevel,
        'cacheDays': cacheDays,
        'cacheChat': cacheChat,
        'fridLookup': fridLookup,
        'fridAvatars': fridAvatars,
        'preset': preset,
        'font': font,
        'uiScale': uiScale,
        'screenOn': keepScreenOn,
        'preventSleep': preventSleep,
        'batteryAsked': batteryAsked,
        'autoUpdate': autoUpdate,
        'updateWifiOnly': updateWifiOnly,
        'aprsOn': aprsOn,
        'aprsCall': aprsCall,
        'aprsLocMode': aprsLocMode,
        'aprsAutoLoc': aprsAutoLoc,
        'aprsServer': aprsServer,
        'aprsPort': aprsPort,
        'aprsSsid': aprsSsid,
        'aprsPasscode': aprsPasscode,
        'aprsSymbol': aprsSymbol,
        'aprsComment': aprsComment,
        'aprsRoom': aprsRoom,
        'aprsOnlyOnline': aprsOnlyOnline,
        'aprsAmbiguity': aprsAmbiguity,
        'aprsMaxAccM': aprsMaxAccM,
        'aprsSlowMin': aprsSlowMin,
        'aprsFastSec': aprsFastSec,
        'aprsLowKmh': aprsLowKmh,
        'aprsHighKmh': aprsHighKmh,
        'aprsTurnDeg': aprsTurnDeg,
        'aprsTurnSlope': aprsTurnSlope,
        'aprsTurnSec': aprsTurnSec,
        'autoShortcut': autoShortcut,
        'radioStats': radioStats,
        'resumeAfterUpdate': resumeAfterUpdate,
        'chatNotify': chatNotify,
        'backgroundMode': backgroundMode,
        'reduceEffects': reduceEffects,
        'btAudioRoute': btAudioRoute,
        'btMedia': btMedia,
        'pocDown': pocDown,
        'pocUp': pocUp,
        'pocMode': pocMode,
        'hidePttOnPoc': hidePttOnPoc,
        'pocPttBar': pocPttBar,
        'pttFront': pttFront,
        'pttWake': pttWake,
        'bootStart': bootStart,
        'pocKeys': pocKeys,
        'infoLevel': infoLevel,
        'miniView': miniView,
        'miniLayout': miniLayout.toJson(),
        'carAuto': carAuto.toJson(),
        'fullscreen': fullscreen,
        'ledMode': ledMode,
        'ledOnlyPoc': ledOnlyPoc,
        'ledTx': ledTx,
        'ledRx': ledRx,
        'ledIdle': ledIdle,
        'ledConnect': ledConnect,
        'ledOffline': ledOffline,
        'ledIntents': ledIntents,
        'ledMap': ledMap,
        'busylight': busylight,
        'blBright': blBright,
        'blSound': blSound,
        'blVolume': blVolume,
        for (final k in busylightDefaults.keys) k: blSpec(k),
        'channels': [for (final c in channels) c.toJson()],
        'homeChannel': homeChannel,
        'keyMap': [for (final k in keyMap) k.toJson()],
        'encoder': encoder.toJson(),
        'deviceAlias': deviceAlias,
        'cpsWlan': cpsWlan,
        'cpsTab': cpsTab,
        'updateCheck': updateCheck,
        'lastUpdateCheck': lastUpdateCheck,
      };

  /// Setzt die genannten Einstellungen (Schlüssel wie in [toJson]) auf den Werkszustand zurück – alles andere bleibt.
  void resetKeys(Iterable<String> keys) {
    Map<String, dynamic> rt(Map<String, dynamic> m) => jsonDecode(jsonEncode(m)) as Map<String, dynamic>;
    final d = rt(AppSettings().toJson());
    final j = rt(toJson());
    for (final k in keys) {
      if (d.containsKey(k)) {
        j[k] = d[k];
      } else {
        j.remove(k);
      }
    }
    final pw = account.password; // steht nicht in toJson()
    _fromJson(j);
    account.password = pw;
  }

  /// Codeplug übernehmen (N8 CPS): nur die enthaltenen Schlüssel ändern sich, das Kennwort nur, wenn mitgegeben.
  void applyCodeplug(Map<String, dynamic> cp, {String? password}) {
    final j = jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>;
    final rt = jsonDecode(jsonEncode(cp)) as Map<String, dynamic>;
    for (final k in codeplugKeys) {
      if (rt.containsKey(k)) j[k] = rt[k];
    }
    final pw = account.password;
    _fromJson(j);
    account.password = (password != null && password.isNotEmpty) ? password : pw;
  }

  void _fromJson(Map<String, dynamic> j) {
    final a = (j['account'] ?? {}) as Map<String, dynamic>;
    account = FrnAccount(
      callsign: a['callsign'] ?? '',
      opName: a['opName'] ?? '',
      email: a['email'] ?? '',
      city: a['city'] ?? '',
      country: a['country'] ?? 'Germany',
      band: a['band'] ?? 'PC Only',
      description: a['description'] ?? 'N8 Client',
    );
    T v<T>(String k, T d) => j[k] is T ? j[k] as T : d;
    status = v('status', 0);
    sysmanHost = v('sysmanHost', sysmanHost);
    sysmanPort = v('sysmanPort', sysmanPort);
    final sv = j['servers'];
    if (sv is List && sv.isNotEmpty) {
      servers = sv.map((e) => ServerProfile.fromJson(e as Map<String, dynamic>)).toList();
    }
    serverIndex = v('serverIndex', 0).clamp(0, servers.length - 1);
    autoConnect = v('autoConnect', false);
    useBackup = v('useBackup', true);
    roomCountsFromDashboard = v('roomCountsFromDashboard', true);
    n8Hello = v('n8Hello', true);
    n8Portal = v('n8Portal', '');
    inputDevice = v('inputDevice', -1);
    inputDeviceName = v('inputDeviceName', '');
    outputDevice = v('outputDevice', -1);
    outputDeviceName = v('outputDeviceName', '');
    txGainDb = (j['txGainDb'] ?? 0).toDouble();
    rxVolume = (j['rxVolume'] ?? 1.0).toDouble();
    agc = v('agc', true);
    grantBeep = v('grantBeep', true);
    rogerBeep = v('rogerBeep', false);
    noiseGate = v('noiseGate', false);
    micCompat = v('micCompat', false);
    noiseGateDb = (j['noiseGateDb'] ?? -50).toDouble();
    opMode = v('opMode', 'client');
    gwFreq = v('gwFreq', '446.00625');
    gwMod = v('gwMod', 'FM');
    gwTone = v('gwTone', 'CTC');
    gwToneVal = v('gwToneVal', '88.5');
    gwIf = v('gwIf', 'vox');
    gwPort = v('gwPort', '');
    gwPttLine = v('gwPttLine', 'rts');
    gwPttInvert = v('gwPttInvert', false);
    gwCosLine = v('gwCosLine', 'cts');
    gwCosInvert = v('gwCosInvert', false);
    gwHid = v('gwHid', '');
    gwHidName = v('gwHidName', '');
    gwGpio = v('gwGpio', 3);
    gwGpioInvert = v('gwGpioInvert', false);
    gwCmCos = v('gwCmCos', 'voldn');
    gwCmCosInvert = v('gwCmCosInvert', false);
    vox = j['vox'] == true;
    voxDb = (j['voxDb'] ?? -35.0).toDouble();
    voxAttackMs = v('voxAttackMs', 120);
    voxHangMs = v('voxHangMs', 1500);
    gwVox = j['gwVox'] == true;
    gwVoxDb = (j['gwVoxDb'] ?? -38.0).toDouble();
    gwVoxAttackMs = v('gwVoxAttackMs', 80);
    gwVoxHangMs = v('gwVoxHangMs', 1200);
    gwSqlHangMs = v('gwSqlHangMs', 250);
    gwTailMs = v('gwTailMs', 400);
    gwLockoutMs = v('gwLockoutMs', 600);
    gwRadioTimeoutSec = v('gwRadioTimeoutSec', 300);
    pttMode = j['pttMode'] == 'toggle' ? PttMode.toggle : PttMode.hold;
    txTimeoutSec = v('txTimeoutSec', 180);
    keyboardPtt = v('keyboardPtt', true);
    keyId = v('keyId', keyId);
    keyLabel = v('keyLabel', keyLabel);
    blePtt = v('blePtt', false);
    bleDeviceId = v('bleDeviceId', '');
    bleDeviceName = v('bleDeviceName', '');
    bleService = v('bleService', '');
    bleLedService = v('bleLedService', '');
    bleLedCharacteristic = v('bleLedCharacteristic', '');
    bleLedOff = v('bleLedOff', '');
    bleLedRx = v('bleLedRx', '');
    bleLedTx = v('bleLedTx', '');
    btOnDemand = v('btOnDemand', true);
    btHangMs = v('btHangMs', 2000);
    btVoiceAddress = v('btVoiceAddress', '');
    btVoiceName = v('btVoiceName', '');
    btMediaAddress = v('btMediaAddress', '');
    btMediaName = v('btMediaName', '');
    sppAddress = v('sppAddress', '');
    sppName = v('sppName', '');
    bleCharacteristic = v('bleCharacteristic', '');
    blePressedHex = v('blePressedHex', '');
    bleReleasedHex = v('bleReleasedHex', '');
    blePttMode = j['blePttMode'] == 'toggle' ? PttMode.toggle : PttMode.hold;
    hidePttWithBle = v('hidePttWithBle', true);
    radioSkin = v('radioSkin', 'n8');
    vizStyle = v('vizStyle', 'wave');
    layouts = v('layouts', '');
    layoutSaved = v('layoutSaved', '');
    layoutGap = (v<num>('layoutGap', 14)).toDouble();
    rcLeds = v('rcLeds', true);
    rcLast = v('rcLast', true);
    rcBt = v('rcBt', true);
    rcStats = v('rcStats', true);
    rcLevel = v('rcLevel', 'auto');
    cacheDays = v('cacheDays', 90);
    cacheChat = v('cacheChat', true);
    fridLookup = v('fridLookup', true);
    fridAvatars = v('fridAvatars', true);
    preset = v('preset', 'n8');
    font = v('font', 'plex');
    uiScale = (j['uiScale'] ?? 1.0).toDouble();
    keepScreenOn = v('screenOn', false);
    preventSleep = v('preventSleep', true);
    batteryAsked = v('batteryAsked', false);
    autoUpdate = v('autoUpdate', true);
    updateWifiOnly = v('updateWifiOnly', true);
    aprsOn = v('aprsOn', false);
    aprsCall = v('aprsCall', '');
    aprsLocMode = v('aprsLocMode', 'auto');
    aprsAutoLoc = v('aprsAutoLoc', true);
    aprsServer = v('aprsServer', 'aprs.die-n8schicht.de');
    aprsPort = v('aprsPort', 14580);
    aprsSsid = v('aprsSsid', -1);
    aprsPasscode = v('aprsPasscode', '');
    aprsSymbol = v('aprsSymbol', 'auto');
    aprsComment = v('aprsComment', '');
    aprsRoom = v('aprsRoom', true);
    aprsOnlyOnline = v('aprsOnlyOnline', true);
    aprsAmbiguity = v('aprsAmbiguity', 0);
    aprsMaxAccM = v('aprsMaxAccM', 50);
    aprsSlowMin = v('aprsSlowMin', 30);
    aprsFastSec = v('aprsFastSec', 60);
    aprsLowKmh = v('aprsLowKmh', 5);
    aprsHighKmh = v('aprsHighKmh', 90);
    aprsTurnDeg = v('aprsTurnDeg', 25);
    aprsTurnSlope = v('aprsTurnSlope', 400);
    aprsTurnSec = v('aprsTurnSec', 15);
    autoShortcut = v('autoShortcut', true);
    radioStats = v('radioStats', false);
    resumeAfterUpdate = v('resumeAfterUpdate', false);
    chatNotify = v('chatNotify', true);
    backgroundMode = v('backgroundMode', true);
    reduceEffects = v('reduceEffects', false);
    btAudioRoute = v('btAudioRoute', false);
    btMedia = v('btMedia', false);
    pocDown = v('pocDown', '');
    pocUp = v('pocUp', '');
    pocMode = v('pocMode', 'auto');
    hidePttOnPoc = v('hidePttOnPoc', true);
    pocPttBar = v('pocPttBar', true);
    pttFront = v('pttFront', true);
    pttWake = v('pttWake', true);
    bootStart = v('bootStart', false);
    pocKeys = v('pocKeys', '');
    infoLevel = v('infoLevel', 'auto');
    miniView = v('miniView', 'auto');
    fullscreen = v('fullscreen', 'auto');
    if (!const ['auto', 'on', 'off'].contains(fullscreen)) fullscreen = 'auto';
    miniLayout = MiniLayout.fromJson(j['miniLayout'] is Map ? (j['miniLayout'] as Map).cast<String, dynamic>() : null);
    carAuto = CarConfig.fromJson(j['carAuto'] is Map ? (j['carAuto'] as Map).cast<String, dynamic>() : null);
    ledMode = v('ledMode', 'auto');
    ledOnlyPoc = v('ledOnlyPoc', true);
    ledTx = v('ledTx', 'red:on');
    ledRx = v('ledRx', 'green:on');
    ledIdle = v('ledIdle', 'green:flash');
    ledConnect = v('ledConnect', 'yellow:blink');
    ledOffline = v('ledOffline', 'red:flash');
    ledIntents = v('ledIntents', '');
    ledMap = v('ledMap', '');
    busylight = v('busylight', true);
    blBright = v('blBright', 100).clamp(5, 100);
    blSound = v('blSound', true);
    blVolume = v('blVolume', 4).clamp(1, 7);
    bl = {for (final e in busylightDefaults.entries) e.key: v(e.key, e.value)};
    List<Map<String, dynamic>> maps(Object? o) => [for (final e in (o is List ? o : const [])) if (e is Map) e.cast<String, dynamic>()];
    channels = [for (final m in maps(j['channels'])) Channel.fromJson(m)];
    homeChannel = v('homeChannel', 0);
    keyMap = [for (final m in maps(j['keyMap'])) KeySlot.fromJson(m)];
    encoder = j['encoder'] is Map ? EncoderCfg.fromJson((j['encoder'] as Map).cast()) : EncoderCfg();
    deviceAlias = v('deviceAlias', '');
    cpsWlan = v('cpsWlan', false);
    cpsTab = v('cpsTab', false);
    updateCheck = v('updateCheck', true);
    lastUpdateCheck = v('lastUpdateCheck', '');
  }
}
