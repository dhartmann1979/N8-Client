// Berechtigungen und Systemvoraussetzungen – genau geprüft und, wo möglich, selbst korrigiert.
//
// • Android: Mikrofon, Geräte in der Nähe (Bluetooth) bzw. Standort bis Android 11, Bluetooth an, Standortdienst,
//   Benachrichtigungen, Akku-Optimierung, Hintergrund-Beschränkung, Datensparmodus, Standby-Gruppe,
//   „Apps aus dieser Quelle“ (Updates), Mikrofon stummgeschaltet
// • iOS: Mikrofon und Bluetooth direkt über iOS (permission_handler meldet dort ohne Podfile-Schalter immer
//   „abgelehnt“), Hintergrundmodi
// • macOS: Mikrofon und Bluetooth (TCC), App-Translokation, Quarantäne, Schreibrechte fürs Update
// • Windows: Mikrofon-Datenschutz (Gerät, Apps, Desktop-Apps, Gruppenrichtlinie), Bluetooth, Schreibrechte und
//   Download-Sperre (Zone.Identifier) im Programmordner
// • Linux: Audio-Server (PipeWire/PulseAudio), Gerätezugriff (Gruppe audio), Bluetooth (rfkill, bluetoothd),
//   Rechte im Programmordner, Startmenü-Eintrag
// • überall: Datenordner beschreibbar, Datenbank, Audio-Ein-/Ausgabe, Netzwerk (Namensauflösung + Verbindung zum Server)

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:universal_ble/universal_ble.dart';

import 'app_controller.dart';
import 'install_source.dart';
import 'self_update.dart';

const _sys = MethodChannel('de.dien8schicht.n8/system');

Future<T?> _call<T>(String m, [Map<String, dynamic>? a]) async {
  try {
    return await _sys.invokeMethod<T>(m, a);
  } catch (_) {
    return null;
  }
}

Future<Map<String, dynamic>> _map(String m) async {
  try {
    return await _sys.invokeMapMethod<String, dynamic>(m) ?? {};
  } catch (_) {
    return {};
  }
}

Future<ProcessResult?> _run(String exe, List<String> args) async {
  try {
    return await Process.run(exe, args).timeout(const Duration(seconds: 20));
  } catch (_) {
    return null;
  }
}

String _apple(String s) => switch (s) {
      'granted' => 'freigegeben',
      'denied' => 'abgelehnt',
      'restricted' => 'durch eine Richtlinie gesperrt (Geräteverwaltung)',
      'notDetermined' => 'noch nicht gefragt',
      _ => 'unbekannt',
    };

class PermissionChecker {
  final AppController app;
  PermissionChecker(this.app);

  bool get _btWanted => app.settings.blePtt || app.settings.btAudioRoute || app.settings.sppAddress.isNotEmpty;

  // ============================================================ Prüfen
  Future<List<PermissionInfo>> check() async {
    final out = <PermissionInfo>[];
    try {
      if (Platform.isAndroid) {
        out.addAll(await _android());
      } else if (Platform.isIOS) {
        out.addAll(await _ios());
      } else if (Platform.isMacOS) {
        out.addAll(await _macos());
      } else if (Platform.isWindows) {
        out.addAll(await _windows());
      } else if (Platform.isLinux) {
        out.addAll(await _linux());
      }
      // Startmenü-Verknüpfung mit Icon (GNOME, KDE, XFCE …, Windows-Startmenü, macOS-Launchpad)
      final sc = await app.checkShortcut();
      if (sc != null) {
        out.add(PermissionInfo('desktop', Platform.isMacOS ? 'Launchpad & Icon' : 'Startmenü & Icon',
            sc.ok ? sc.text : (sc.problems.length > 1 ? sc.problems.join(' · ') : sc.text), sc.ok,
            need: false, fixable: sc.fixable, action: Platform.isMacOS ? 'Neu registrieren' : 'Reparieren'));
      }
    } catch (e) {
      out.add(PermissionInfo('err', 'Prüfung', 'Fehler bei der Prüfung: $e', false, fixable: false));
    }
    out.addAll(await _common());
    return out;
  }

  // ------------------------------------------------------------ Android
  Future<List<PermissionInfo>> _android() async {
    final out = <PermissionInfo>[];
    final st = await _map('permState');
    final sdk = (st['sdk'] as int?) ?? 33;
    final mic = await Permission.microphone.status;
    out.add(PermissionInfo(
      'mic',
      'Mikrofon',
      // 1.53.0: AudioManager.isMicrophoneMute ist auf PoC-Funkgeräten (z. B. YM-258) außerhalb des Sendens dauerhaft an,
      // das Mikrofon funktioniert trotzdem → nur Hinweis, kein Fehler (vorher falsches „! Mikrofon“).
      mic.isGranted
          ? (st['micMuted'] == true ? 'freigegeben (System meldet Stummschaltung – bei PoC-Funkgeräten außerhalb des Sendens normal)' : 'freigegeben')
          : (mic.isPermanentlyDenied
              ? 'dauerhaft abgelehnt – in den App-Einstellungen unter Berechtigungen → Mikrofon „Zulassen“ wählen'
              : 'nicht freigegeben – zum Senden nötig'),
      mic.isGranted,
      action: mic.isPermanentlyDenied ? 'App-Einstellungen' : 'Freigeben',
    ));
    // Bluetooth: Android 12+ „Geräte in der Nähe“, bis Android 11 Standort (BLE-Suche) und Standortdienst
    if (sdk >= 31) {
      final scan = await Permission.bluetoothScan.status, conn = await Permission.bluetoothConnect.status;
      final ok = scan.isGranted && conn.isGranted;
      out.add(PermissionInfo(
        'nearby',
        'Geräte in der Nähe',
        ok
            ? 'freigegeben (Bluetooth-Tasten, Headsets)'
            : '${scan.isPermanentlyDenied || conn.isPermanentlyDenied ? 'dauerhaft abgelehnt' : 'nicht freigegeben'} – für Bluetooth-PTT-Tasten und Headset-Auswahl',
        ok,
        need: _btWanted,
        action: scan.isPermanentlyDenied || conn.isPermanentlyDenied ? 'App-Einstellungen' : 'Freigeben',
      ));
    } else {
      final loc = await Permission.locationWhenInUse.status;
      out.add(PermissionInfo('location', 'Standort (für Bluetooth-Suche)',
          loc.isGranted ? 'freigegeben' : 'nicht freigegeben – Android bis Version 11 verlangt ihn für die Suche nach BLE-Tasten', loc.isGranted,
          need: _btWanted, action: loc.isPermanentlyDenied ? 'App-Einstellungen' : 'Freigeben'));
      if (st['locationOn'] == false) {
        out.add(PermissionInfo('locationOn', 'Standortdienst', 'ausgeschaltet – ohne ihn findet Android bis Version 11 keine BLE-Tasten', false,
            need: _btWanted, action: 'Einschalten'));
      }
    }
    if (st['btPresent'] != false) {
      final on = st['btOn'] == true;
      out.add(PermissionInfo('btOn', 'Bluetooth', on ? 'eingeschaltet' : 'ausgeschaltet', on, need: _btWanted, action: 'Einschalten'));
    }
    if (sdk >= 33) {
      final n = await Permission.notification.status;
      final ok = n.isGranted && st['notifyOn'] != false;
      out.add(PermissionInfo('notify', 'Benachrichtigungen', ok ? 'erlaubt' : 'nicht erlaubt – für die Anzeige „N8 Client verbunden“ im Hintergrund und Chat-Hinweise', ok,
          need: app.settings.backgroundMode, action: n.isPermanentlyDenied ? 'Einstellungen' : 'Erlauben'));
    } else if (st['notifyOn'] == false) {
      out.add(PermissionInfo('notify', 'Benachrichtigungen', 'in den Systemeinstellungen ausgeschaltet', false,
          need: app.settings.backgroundMode, action: 'Einstellungen'));
    }
    final exempt = st['batteryExempt'] == true;
    out.add(PermissionInfo('bg', 'Akku-Optimierung',
        exempt ? 'aus – die Verbindung bleibt im Hintergrund stabil' : 'an – Android kann die Verbindung im Hintergrund drosseln oder trennen', exempt,
        need: app.settings.backgroundMode, action: 'Abschalten'));
    if (st['bgRestricted'] == true) {
      out.add(PermissionInfo('bgRestricted', 'Hintergrund-Beschränkung',
          'aktiv – Android stoppt den N8 Client im Hintergrund (App-Info → Akku → „Nicht eingeschränkt“)', false,
          need: app.settings.backgroundMode, action: 'App-Einstellungen'));
    }
    final bucket = st['standbyBucket'] as int?;
    if (bucket != null && bucket >= 45) {
      out.add(PermissionInfo('standby', 'Standby-Gruppe', bucket >= 50 ? 'eingeschränkt – kaum Hintergrundbetrieb' : 'selten genutzt – Hintergrundbetrieb gedrosselt',
          false, need: app.settings.backgroundMode, action: 'Akku-Optimierung aus'));
    }
    if (st['dataSaver'] == 3) {
      out.add(PermissionInfo('dataSaver', 'Datensparmodus', 'aktiv – im Hintergrund keine Daten, die FRN-Verbindung bricht ab', false,
          need: app.settings.backgroundMode, action: 'Ausnahme erlauben'));
    }
    if (st['powerSave'] == true) {
      out.add(const PermissionInfo('powerSave', 'Energiesparmodus', 'eingeschaltet – Android kann Hintergrund-Apps stärker drosseln', true,
          fixable: false, info: true, need: false));
    }
    final inst = st['canInstall'] != false;
    out.add(PermissionInfo('install', 'Updates installieren', inst ? 'erlaubt („Apps aus dieser Quelle“)' : 'nicht erlaubt – für automatische Updates „Apps aus dieser Quelle zulassen“',
        inst, need: false, action: 'Zulassen'));
    return out;
  }

  // ------------------------------------------------------------ iOS
  Future<List<PermissionInfo>> _ios() async {
    final out = <PermissionInfo>[];
    final mic = await _call<String>('micStatus') ?? 'unknown';
    out.add(PermissionInfo('mic', 'Mikrofon', mic == 'denied' ? 'abgelehnt – in den iOS-Einstellungen → N8 Client → Mikrofon einschalten' : _apple(mic),
        mic == 'granted', fixable: mic != 'restricted', action: mic == 'denied' ? 'Einstellungen' : 'Freigeben'));
    final bt = await _call<String>('btStatus') ?? 'unknown';
    out.add(PermissionInfo('bt', 'Bluetooth', bt == 'denied' ? 'abgelehnt – in den iOS-Einstellungen → N8 Client → Bluetooth einschalten' : '${_apple(bt)} – für Bluetooth-PTT-Tasten',
        bt == 'granted', fixable: bt != 'restricted', need: _btWanted, action: bt == 'denied' ? 'Einstellungen' : 'Freigeben'));
    final modes = (await _call<List<dynamic>>('backgroundModes'))?.map((e) => '$e').toList() ?? const [];
    final ok = modes.contains('audio');
    out.add(PermissionInfo('bgModes', 'Hintergrund',
        ok ? 'Hintergrund-Audio${modes.contains('bluetooth-central') ? ' und Bluetooth' : ''} aktiv – solange verbunden, läuft die App weiter' : 'Hintergrundmodus „audio“ fehlt in der App',
        ok, fixable: false));
    out.add(const PermissionInfo('localNet', 'Lokales Netzwerk',
        'nur für Server im eigenen Netz nötig – iOS fragt beim ersten Verbinden; ändern unter Einstellungen → N8 Client', true,
        fixable: false, need: false, info: true));
    return out;
  }

  // ------------------------------------------------------------ macOS
  Future<List<PermissionInfo>> _macos() async {
    final out = <PermissionInfo>[];
    final mic = await _call<String>('micStatus') ?? 'unknown';
    out.add(PermissionInfo(
        'mic',
        'Mikrofon',
        mic == 'denied'
            ? 'abgelehnt – Systemeinstellungen → Datenschutz & Sicherheit → Mikrofon → „N8 Client“ einschalten'
            : (mic == 'notDetermined' ? 'noch nicht gefragt – „Freigeben“ zeigt den Dialog' : _apple(mic)),
        mic == 'granted',
        fixable: mic != 'restricted',
        action: mic == 'denied' ? 'Systemeinstellungen' : 'Freigeben'));
    final bt = await _call<String>('btStatus') ?? 'granted';
    out.add(PermissionInfo('bt', 'Bluetooth',
        bt == 'denied' ? 'abgelehnt – Systemeinstellungen → Datenschutz & Sicherheit → Bluetooth → „N8 Client“' : '${_apple(bt)} – für Bluetooth-PTT-Tasten',
        bt == 'granted', fixable: bt != 'restricted', need: _btWanted, action: bt == 'denied' ? 'Systemeinstellungen' : 'Freigeben'));
    final b = await _map('bundleInfo');
    if (b['translocated'] == true) {
      out.add(const PermissionInfo('transloc', 'Speicherort',
          'Die App läuft aus einem schreibgeschützten Zwischenordner (App-Translokation, aus „Downloads“ gestartet). '
              'Bitte in den Ordner „Programme“ ziehen und von dort starten – sonst funktionieren Updates nicht.',
          false,
          action: 'Im Finder zeigen'));
    }
    if (b['quarantined'] == true) {
      out.add(const PermissionInfo('quarantine', 'Download-Sperre', 'Die App trägt noch die Quarantäne-Markierung des Downloads', false,
          need: false, action: 'Entfernen'));
    }
    final w = b['writable'] != false;
    out.add(PermissionInfo('installDir', 'Updates installieren',
        w ? 'App-Ordner beschreibbar – Updates laufen ohne Passwort' : 'App-Ordner nicht beschreibbar – Updates brauchen einmal das Administrator-Passwort',
        w, need: false, action: 'Rechte korrigieren'));
    out.add(const PermissionInfo('localNet', 'Lokales Netzwerk',
        'nur für Server im eigenen Netz nötig – macOS 15+ fragt beim ersten Verbinden (Datenschutz & Sicherheit → Lokales Netzwerk)', true,
        fixable: false, need: false, info: true));
    return out;
  }

  // ------------------------------------------------------------ Windows
  static const _cam = r'Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone';

  Future<String?> _reg(String key, String value) async {
    final r = await _run('reg', ['query', key, '/v', value]);
    if (r == null || r.exitCode != 0) return null;
    final m = RegExp('$value\\s+REG_\\w+\\s+(\\S+)', caseSensitive: false).firstMatch('${r.stdout}');
    return m?.group(1);
  }

  Future<List<PermissionInfo>> _windows() async {
    final out = <PermissionInfo>[];
    final policy = await _reg(r'HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy', 'LetAppsAccessMicrophone');
    final device = await _reg('HKLM\\$_cam', 'Value');
    final user = await _reg('HKCU\\$_cam', 'Value');
    final desktop = await _reg('HKCU\\$_cam\\NonPackaged', 'Value');
    String? why;
    var fixable = true;
    if (policy == '0x2') {
      why = 'durch eine Gruppenrichtlinie gesperrt (Administrator fragen)';
      fixable = false;
    } else if (device?.toLowerCase() == 'deny') {
      why = 'für das ganze Gerät ausgeschaltet (Einstellungen → Datenschutz → Mikrofon → „Mikrofonzugriff“)';
    } else if (user?.toLowerCase() == 'deny') {
      why = 'für Apps ausgeschaltet („Apps den Zugriff auf Ihr Mikrofon erlauben“)';
    } else if (desktop?.toLowerCase() == 'deny') {
      why = 'für Desktop-Apps ausgeschaltet („Desktop-Apps den Zugriff auf Ihr Mikrofon erlauben“)';
    }
    out.add(PermissionInfo('mic', 'Mikrofon-Datenschutz', why ?? 'Zugriff für Desktop-Apps erlaubt', why == null,
        fixable: fixable, action: device?.toLowerCase() == 'deny' ? 'Freigeben (Admin)' : 'Freigeben'));
    out.add(await _bleAvailability());
    final w = await SelfUpdater.installWritable();
    final pkg = await SelfUpdater.detectSource();
    out.add(pkg != null
        ? PermissionInfo('installDir', 'Programmordner', 'verwaltet von ${pkg.label} – Updates über ${pkg.hint.name}', true, need: false)
        : PermissionInfo('installDir', 'Programmordner',
            w ? 'beschreibbar – Updates laufen ohne Rückfrage' : 'nicht beschreibbar (z. B. unter „Programme“) – Updates brauchen Administratorrechte',
            w, need: false, action: 'Rechte korrigieren (Admin)'));
    final zone = File('${Platform.resolvedExecutable}:Zone.Identifier');
    var blocked = false;
    try {
      blocked = zone.existsSync();
    } catch (_) {}
    if (blocked) {
      out.add(const PermissionInfo('zone', 'Download-Sperre',
          'Die Programmdateien tragen noch die Markierung „aus dem Internet“ (SmartScreen-Rückfragen, blockierte DLLs)', false,
          need: false, action: 'Entsperren'));
    }
    return out;
  }

  Future<PermissionInfo> _bleAvailability() async {
    try {
      final s = await UniversalBle.getBluetoothAvailabilityState().timeout(const Duration(seconds: 4));
      final (ok, txt) = switch (s) {
        AvailabilityState.poweredOn => (true, 'eingeschaltet'),
        AvailabilityState.poweredOff => (false, 'ausgeschaltet'),
        AvailabilityState.unsupported => (false, 'kein Bluetooth-Adapter (oder ohne BLE)'),
        AvailabilityState.unauthorized => (false, 'Zugriff verweigert'),
        _ => (false, 'Zustand unbekannt'),
      };
      return PermissionInfo('btOn', 'Bluetooth', '$txt – für Bluetooth-PTT-Tasten', ok,
          need: _btWanted, fixable: s != AvailabilityState.unsupported, action: 'Einstellungen');
    } catch (_) {
      return PermissionInfo('btOn', 'Bluetooth', 'nicht abfragbar', false, need: false, fixable: false, info: true);
    }
  }

  // ------------------------------------------------------------ Linux

  /// Datei für den eigenen Benutzer les- und schreibbar? Über access() („test“), ohne die Gerätedatei zu öffnen –
  /// das Öffnen eines seriellen Ports würde unter Linux RTS/DTR setzen und das Funkgerät kurz tasten.
  Future<bool> _rw(String path) async => (await _run('test', ['-r', path, '-a', '-w', path]))?.exitCode == 0;

  Future<List<PermissionInfo>> _linux() async {
    final out = <PermissionInfo>[];
    final rt = Platform.environment['XDG_RUNTIME_DIR'] ?? '/run/user/${await _uid()}';
    final pw = File('$rt/pipewire-0').existsSync(), pa = File('$rt/pulse/native').existsSync();
    final server = pw && pa ? 'PipeWire (mit Pulse-Schnittstelle)' : (pw ? 'PipeWire' : (pa ? 'PulseAudio' : ''));
    final groups = '${(await _run('id', ['-nG']))?.stdout ?? ''}'.split(RegExp(r'\s+'));
    out.add(PermissionInfo(
        'audioServer',
        'Audio-Server',
        server.isNotEmpty ? '$server läuft' : 'kein PipeWire/PulseAudio gefunden – der Client greift direkt auf ALSA zu',
        server.isNotEmpty || groups.contains('audio') || (app.audio.outputReady && app.audio.inputReady),
        action: 'Audio neu starten'));
    if (server.isEmpty && !(app.audio.outputReady && app.audio.inputReady)) {
      out.add(PermissionInfo('audioGroup', 'Gruppe „audio“',
          groups.contains('audio') ? 'Mitglied – direkter Zugriff auf die Soundkarte' : 'kein Mitglied – ohne Audio-Server kein Zugriff auf die Soundkarte', groups.contains('audio'),
          action: 'Hinzufügen (Admin)'));
    }
    // Gateway: COM-Port (Gruppe dialout/uucp) und USB-Soundkarte (hidraw, udev-Regel)
    final gs = app.settings;
    if (gs.opMode != 'client' && gs.gwIf == 'serial') {
      final grp = groups.contains('dialout') || groups.contains('uucp');
      final port = gs.gwPort;
      final access = port.isNotEmpty && File(port).existsSync() && await _rw(port);
      out.add(PermissionInfo('serial', 'COM-Port (Gateway)',
          access ? '$port beschreibbar' : (grp ? 'Gruppe „dialout“ gesetzt${port.isEmpty ? ' – noch kein Port gewählt' : ' – bitte ab- und wieder anmelden'}' : 'kein Zugriff auf serielle Ports – Gruppe „dialout“ fehlt'),
          access || grp,
          action: 'Gruppe „dialout“ setzen (Admin)'));
    }
    if (gs.opMode != 'client' && gs.gwIf == 'cm108') {
      final rule = File('/etc/udev/rules.d/99-n8-cm108.rules').existsSync();
      final dev = gs.gwHid;
      final access = dev.isNotEmpty && File(dev).existsSync() && await _rw(dev);
      out.add(PermissionInfo('hidraw', 'USB-Soundkarte (Gateway)',
          access ? '$dev beschreibbar – PTT und Squelch möglich' : (rule ? 'udev-Regel vorhanden – Soundkarte einmal ab- und anstecken' : 'kein Zugriff auf /dev/hidraw… – udev-Regel fehlt'),
          access || rule,
          action: 'udev-Regel einrichten (Admin)'));
    }
    // 1.79.0: Kuando Busylight (hidraw, udev-Regel) – nur wenn eins angesteckt ist oder die Regel fehlt und es benutzt wird
    final bl = app.busylight;
    if (gs.busylight && (bl.devices.isNotEmpty || bl.denied.isNotEmpty)) {
      final rule = File('/etc/udev/rules.d/99-n8-busylight.rules').existsSync() || File('/usr/lib/udev/rules.d/99-n8-busylight.rules').existsSync();
      final ok = bl.denied.isEmpty;
      out.add(PermissionInfo('busylight', 'Kuando Busylight',
          ok ? '${bl.deviceName.isEmpty ? 'Busylight' : bl.deviceName} beschreibbar – Licht und Töne möglich' : (rule ? 'udev-Regel vorhanden – Busylight einmal ab- und anstecken' : 'kein Zugriff auf ${bl.denied.join(', ')} – udev-Regel fehlt'),
          ok,
          action: 'udev-Regel einrichten (Admin)'));
    }
    // Bluetooth: rfkill und bluetoothd
    var blockedSoft = false, blockedHard = false, adapter = false;
    try {
      for (final d in Directory('/sys/class/rfkill').listSync()) {
        final t = File('${d.path}/type');
        if (!t.existsSync() || t.readAsStringSync().trim() != 'bluetooth') continue;
        adapter = true;
        if (File('${d.path}/soft').readAsStringSync().trim() == '1') blockedSoft = true;
        if (File('${d.path}/hard').readAsStringSync().trim() == '1') blockedHard = true;
      }
    } catch (_) {}
    if (adapter) {
      final active = '${(await _run('systemctl', ['is-active', 'bluetooth']))?.stdout ?? ''}'.trim() == 'active';
      final ok = active && !blockedSoft && !blockedHard;
      out.add(PermissionInfo(
          'btOn',
          'Bluetooth',
          blockedHard
              ? 'per Schalter/Taste am Gerät ausgeschaltet (rfkill hard)'
              : blockedSoft
                  ? 'blockiert (rfkill)'
                  : (active ? 'Dienst bluetoothd läuft' : 'Dienst bluetoothd läuft nicht'),
          ok,
          need: _btWanted,
          fixable: !blockedHard,
          action: 'Einschalten'));
    } else {
      out.add(PermissionInfo('btOn', 'Bluetooth', 'kein Bluetooth-Adapter gefunden – nur für Bluetooth-PTT-Tasten nötig', false,
          need: _btWanted, fixable: false, info: !_btWanted));
    }
    // Programmordner: ausführbar, Bibliotheken lesbar, Updates möglich
    final dir = SelfUpdater.installDir;
    final exeOk = (await _run('test', ['-x', Platform.resolvedExecutable]))?.exitCode == 0;
    final libsOk = (await _run('sh', ['-c', r'find "$1/lib" -name "*.so*" ! -perm -u=r | head -1 | grep -q . && exit 1 || exit 0', 'sh', dir]))?.exitCode == 0;
    final writable = await SelfUpdater.installWritable();
    final pkexec = (await _run('sh', ['-c', 'command -v pkexec']))?.exitCode == 0;
    final pm = (await SelfUpdater.detectSource())?.kind;
    out.add(PermissionInfo(
        'installDir',
        'Programmordner',
        pm != null && exeOk && libsOk
            ? 'Rechte in Ordnung – ${InstallSource.labelFor(pm)}, Updates über ${SelfUpdater.packageUpdateHint(pm).name}'
            : !exeOk || !libsOk
            ? 'Rechte fehlerhaft (Programm oder Bibliotheken nicht lesbar/ausführbar)'
            : (writable ? 'Rechte in Ordnung, beschreibbar – Updates ohne Passwort' : 'Rechte in Ordnung; Updates ${pkexec ? 'fragen einmal nach dem Passwort (pkexec)' : 'brauchen pkexec (fehlt)'}'),
        exeOk && libsOk && (writable || pkexec || pm != null),
        action: 'Rechte korrigieren'));
    return out;
  }

  Future<String> _uid() async => '${(await _run('id', ['-u']))?.stdout ?? '1000'}'.trim();

  // ------------------------------------------------------------ überall
  Future<List<PermissionInfo>> _common() async {
    final out = <PermissionInfo>[];
    // Datenordner (Einstellungen, Cache-Datenbank, Protokoll) und Update-Ordner beschreibbar
    Future<String?> probe(Future<Directory> Function() f) async {
      try {
        final d = await f();
        if (!d.existsSync()) d.createSync(recursive: true);
        final t = File('${d.path}${Platform.pathSeparator}.n8-test-${DateTime.now().microsecondsSinceEpoch}');
        await t.writeAsString('x');
        await t.delete();
        return null;
      } catch (e) {
        return '$e';
      }
    }

    final data = await probe(getApplicationSupportDirectory);
    final cache = await probe(getApplicationCacheDirectory);
    out.add(PermissionInfo(
        'storage',
        'Datenordner',
        data == null && cache == null
            ? 'beschreibbar${app.db.ready ? ' · Datenbank geöffnet' : ''}'
            : 'nicht beschreibbar: ${data ?? cache}',
        data == null && cache == null,
        action: 'Rechte korrigieren'));
    if (data == null && !app.db.ready) {
      out.add(const PermissionInfo('db', 'Datenbank', 'nicht geöffnet – Verlauf und Cache werden nicht gespeichert', false, action: 'Neu öffnen'));
    }
    // Audio
    out.add(PermissionInfo('in', 'Audio-Eingang', app.audio.inputReady ? 'bereit' : (app.audio.inputError.isEmpty ? 'wird geprüft' : app.audio.inputError),
        app.audio.inputReady, action: 'Audio neu starten'));
    out.add(PermissionInfo('out', 'Audio-Ausgang', app.audio.outputReady ? 'bereit' : (app.audio.outputError.isEmpty ? 'wird geprüft' : app.audio.outputError),
        app.audio.outputReady, action: 'Audio neu starten'));
    // Netzwerk: Namensauflösung und Verbindung zum FRN-Server
    out.add(await _net());
    return out;
  }

  Future<PermissionInfo> _net() async {
    final s = app.settings.server;
    // Schon angemeldet: die Verbindung selbst ist der Beweis. Eine zusätzliche Probe-Verbindung ohne Anmeldung
    // protokolliert der Java-FRN-Server als „Client behaviour not FRN protocol compliant (no input)“ – bei jeder
    // Rückkehr in die App (Android/iOS) wieder. Deshalb nur prüfen, wenn der Client nicht verbunden ist.
    final frn = app.frn;
    if (frn.online) {
      final rtt = frn.rttMs > 0 ? ', Antwortzeit ${frn.rttMs.round()} ms' : '';
      return PermissionInfo('net', 'Netzwerk', 'verbunden mit ${frn.connectedHost}:${frn.connectedPort}$rtt', true, fixable: false);
    }
    final sw = Stopwatch()..start();
    try {
      final addrs = await InternetAddress.lookup(s.host).timeout(const Duration(seconds: 5));
      if (addrs.isEmpty) throw 'keine Adresse';
      final sock = await Socket.connect(addrs.first, s.port, timeout: const Duration(seconds: 5));
      sock.destroy();
      return PermissionInfo('net', 'Netzwerk', 'Server ${s.host}:${s.port} erreichbar (${sw.elapsedMilliseconds} ms)', true, fixable: false);
    } on SocketException catch (e) {
      final dns = e.message.contains('lookup') || e.osError?.errorCode == 7 || e.osError?.errorCode == -2;
      return PermissionInfo('net', 'Netzwerk',
          dns ? 'Name ${s.host} nicht auflösbar – Internet bzw. DNS prüfen' : 'Server ${s.host}:${s.port} nicht erreichbar (${e.osError?.message ?? e.message}) – Firewall, Proxy oder Server prüfen',
          false, fixable: false);
    } catch (e) {
      return PermissionInfo('net', 'Netzwerk', 'Server ${s.host}:${s.port} nicht erreichbar ($e)', false, fixable: false);
    }
  }

  // ============================================================ Korrigieren
  /// Behebt einen Punkt; gibt eine kurze Meldung zurück.
  Future<String> fix(String key) async {
    switch (key) {
      // ---- Mikrofon
      case 'mic':
        if (Platform.isAndroid) {
          final st = await Permission.microphone.status;
          if (st.isPermanentlyDenied) {
            await openAppSettings();
            return 'App-Einstellungen geöffnet – Mikrofon „Zulassen“ wählen';
          }
          final r = await Permission.microphone.request();
          return r.isGranted ? 'Mikrofon freigegeben' : 'Mikrofon nicht freigegeben';
        }
        if (Platform.isIOS || Platform.isMacOS) {
          final st = await _call<String>('micStatus');
          if (st == 'notDetermined') return (await _call<bool>('requestMic') ?? false) ? 'Mikrofon freigegeben' : 'Mikrofon nicht freigegeben';
          await _call('openPrivacy', {'kind': 'mic'});
          return 'Einstellungen geöffnet – Mikrofon für den N8 Client einschalten';
        }
        if (Platform.isWindows) {
          // Benutzer-Schalter selbst setzen; Geräte-Schalter (HKLM) braucht Administratorrechte
          await _run('reg', ['add', 'HKCU\\$_cam', '/v', 'Value', '/t', 'REG_SZ', '/d', 'Allow', '/f']);
          await _run('reg', ['add', 'HKCU\\$_cam\\NonPackaged', '/v', 'Value', '/t', 'REG_SZ', '/d', 'Allow', '/f']);
          if ((await _reg('HKLM\\$_cam', 'Value'))?.toLowerCase() == 'deny') {
            await _elevatedPs("reg add 'HKLM\\$_cam' /v Value /t REG_SZ /d Allow /f");
          }
          return 'Mikrofonzugriff erlaubt';
        }
        return '';
      // ---- Bluetooth
      case 'nearby':
        final r = await [Permission.bluetoothScan, Permission.bluetoothConnect].request();
        if (r.values.any((s) => s.isPermanentlyDenied)) {
          await openAppSettings();
          return 'App-Einstellungen geöffnet – „Geräte in der Nähe“ erlauben';
        }
        return r.values.every((s) => s.isGranted) ? 'Geräte in der Nähe erlaubt' : 'nicht erlaubt';
      case 'location':
        final r = await Permission.locationWhenInUse.request();
        if (r.isPermanentlyDenied) await openAppSettings();
        return r.isGranted ? 'Standort erlaubt' : 'Standort nicht erlaubt';
      case 'locationOn':
        await _call('openSettings', {'kind': 'location'});
        return 'Standort-Einstellungen geöffnet';
      case 'bt':
        final st = await _call<String>('btStatus');
        if (st == 'notDetermined') return 'Bluetooth: ${_apple(await _call<String>('requestBt') ?? '')}';
        await _call('openPrivacy', {'kind': 'bt'});
        return 'Einstellungen geöffnet – Bluetooth für den N8 Client einschalten';
      case 'btOn':
        if (Platform.isAndroid) {
          if (!await Permission.bluetoothConnect.isGranted) await Permission.bluetoothConnect.request();
          await _call('openSettings', {'kind': 'bluetooth'});
          return 'Bluetooth einschalten bestätigen';
        }
        if (Platform.isWindows) {
          await _run('explorer.exe', ['ms-settings:bluetooth']);
          return 'Bluetooth-Einstellungen geöffnet';
        }
        if (Platform.isLinux) {
          var r = await _run('rfkill', ['unblock', 'bluetooth']);
          if (r == null || r.exitCode != 0) r = await _run('pkexec', ['rfkill', 'unblock', 'bluetooth']);
          if ('${(await _run('systemctl', ['is-active', 'bluetooth']))?.stdout ?? ''}'.trim() != 'active') {
            await _run('pkexec', ['systemctl', 'enable', '--now', 'bluetooth']);
          }
          return 'Bluetooth entsperrt und Dienst gestartet';
        }
        return '';
      // ---- Android: Hintergrund & Co.
      case 'notify':
        final r = await Permission.notification.request();
        if (!r.isGranted || r.isPermanentlyDenied) await _call('openSettings', {'kind': 'notifications'});
        return r.isGranted ? 'Benachrichtigungen erlaubt' : 'Benachrichtigungs-Einstellungen geöffnet';
      case 'bg':
      case 'standby':
        await app.background.requestBatteryExemption();
        return 'Akku-Optimierung: Ausnahme angefragt';
      case 'bgRestricted':
        await _call('openSettings', {'kind': 'app'});
        return 'App-Einstellungen geöffnet – Akku → „Nicht eingeschränkt“ wählen';
      case 'dataSaver':
        await _call('openSettings', {'kind': 'datasaver'});
        return '„Uneingeschränkte Datennutzung“ für den N8 Client einschalten';
      case 'install':
        await _call('openSettings', {'kind': 'install'});
        return '„Apps aus dieser Quelle zulassen“ einschalten';
      // ---- macOS
      case 'transloc':
        await _call('revealBundle');
        return 'Finder geöffnet – „N8 Client“ in „Programme“ ziehen und neu starten';
      case 'quarantine':
        await _call('fixBundle');
        return 'Download-Sperre entfernt';
      // ---- Programmordner
      case 'installDir':
        return _fixInstallDir();
      case 'zone':
        await _run('powershell.exe', [
          '-NoProfile',
          '-ExecutionPolicy',
          'Bypass',
          '-Command',
          "Get-ChildItem -LiteralPath '${SelfUpdater.installDir.replaceAll("'", "''")}' -Recurse -File | Unblock-File"
        ]);
        return 'Programmdateien entsperrt';
      // ---- Linux
      case 'audioServer':
        await _run('systemctl', ['--user', 'restart', 'pipewire', 'pipewire-pulse', 'wireplumber']);
        await Future<void>.delayed(const Duration(seconds: 2));
        return 'Audio-Server neu gestartet';
      case 'serial':
        final u = Platform.environment['USER'] ?? '';
        final grp = (await _run('getent', ['group', 'dialout']))?.exitCode == 0 ? 'dialout' : 'uucp';
        final r = await _run('pkexec', ['usermod', '-aG', grp, u]);
        if (r?.exitCode == 0) await app.applyGateway();
        return r?.exitCode == 0 ? 'zur Gruppe „$grp“ hinzugefügt – bitte ab- und wieder anmelden' : 'nicht geändert';
      case 'hidraw':
        const rule = 'SUBSYSTEM=="hidraw", ATTRS{idVendor}=="0d8c", MODE="0666"\n'
            'SUBSYSTEM=="hidraw", ATTRS{idVendor}=="1209", ATTRS{idProduct}=="7388", MODE="0666"\n';
        final r = await _run('pkexec', [
          'sh',
          '-c',
          "printf '%b' '$rule' > /etc/udev/rules.d/99-n8-cm108.rules && udevadm control --reload-rules && udevadm trigger --subsystem-match=hidraw",
        ]);
        await Future<void>.delayed(const Duration(seconds: 1));
        if (r?.exitCode == 0) await app.applyGateway();
        return r?.exitCode == 0 ? 'udev-Regel eingerichtet – USB-Soundkarte ist freigegeben' : 'nicht geändert';
      case 'busylight':
        const rule = 'SUBSYSTEM=="hidraw", ATTRS{idVendor}=="27bb", MODE="0666"\n'
            'SUBSYSTEM=="hidraw", ATTRS{idVendor}=="04d8", ATTRS{idProduct}=="f848", MODE="0666"\n';
        final r = await _run('pkexec', [
          'sh',
          '-c',
          "printf '%b' '$rule' > /etc/udev/rules.d/99-n8-busylight.rules && udevadm control --reload-rules && udevadm trigger --subsystem-match=hidraw",
        ]);
        await Future<void>.delayed(const Duration(seconds: 1));
        if (r?.exitCode == 0) await app.busylight.rescan(force: true);
        return r?.exitCode == 0 ? 'udev-Regel eingerichtet – Busylight ist freigegeben' : 'nicht geändert';
      case 'audioGroup':
        final u = Platform.environment['USER'] ?? '';
        final r = await _run('pkexec', ['usermod', '-aG', 'audio', u]);
        return r?.exitCode == 0 ? 'zur Gruppe „audio“ hinzugefügt – bitte ab- und wieder anmelden' : 'nicht geändert';
      case 'desktop':
        final st = await app.checkShortcut(repair: true);
        return st == null ? '' : (st.ok ? 'Startmenü-Verknüpfung mit Icon eingerichtet' : 'Nicht vollständig: ${st.text}');
      // ---- überall
      case 'storage':
        return _fixStorage();
      case 'db':
      case 'in':
      case 'out':
        return '';
    }
    return '';
  }

  /// Programmordner: Rechte korrigieren – ohne Administrator, wenn möglich; sonst einmal mit Rückfrage.
  Future<String> _fixInstallDir() async {
    final dir = SelfUpdater.installDir;
    if (Platform.isWindows) {
      final d = dir.replaceAll("'", "''");
      final ok = await _elevatedPs("icacls '$d' /grant '*S-1-5-32-545:(OI)(CI)M' /T /C /Q; Get-ChildItem -LiteralPath '$d' -Recurse -File | Unblock-File");
      return ok ? 'Programmordner für Benutzer beschreibbar gemacht' : 'Abgebrochen';
    }
    if (Platform.isMacOS) {
      final r = await _call<bool>('fixBundleAdmin') ?? false;
      return r ? 'Rechte im App-Paket korrigiert' : 'Abgebrochen';
    }
    if (Platform.isLinux) {
      // Pfad als Argument ($1), nicht in den Skripttext eingesetzt – Sonderzeichen im Pfad können nichts ausführen
      const script = r'''
find "$1" -type d -exec chmod 755 {} +
find "$1" -type f -exec chmod 644 {} +
chmod 755 "$1/n8_client"
[ -f "$1/install.sh" ] && chmod 755 "$1/install.sh"
find "$1/lib" -name '*.so*' -exec chmod 755 {} +
''';
      final writable = await SelfUpdater.installWritable();
      final r = writable ? await _run('sh', ['-c', script, 'sh', dir]) : await _run('pkexec', ['sh', '-c', script, 'sh', dir]);
      return r?.exitCode == 0 ? 'Rechte im Programmordner korrigiert' : 'Abgebrochen';
    }
    return '';
  }

  Future<String> _fixStorage() async {
    try {
      final d = await getApplicationSupportDirectory();
      if (Platform.isLinux || Platform.isMacOS) {
        final u = '${(await _run('id', ['-un']))?.stdout ?? ''}'.trim();
        var r = await _run('chmod', ['-R', 'u+rwX', d.path]);
        if (r == null || r.exitCode != 0) {
          r = Platform.isLinux ? await _run('pkexec', ['chown', '-R', u, d.path]) : null;
          await _run('chmod', ['-R', 'u+rwX', d.path]);
        }
      } else if (Platform.isWindows) {
        await _run('icacls', [d.path, '/grant', '${Platform.environment['USERNAME']}:(OI)(CI)F', '/T', '/C', '/Q']);
      }
      await app.reopenCache();
      return 'Datenordner korrigiert';
    } catch (e) {
      return 'Datenordner: $e';
    }
  }

  /// PowerShell-Befehl mit Administratorrechten (UAC-Rückfrage). true = ausgeführt.
  Future<bool> _elevatedPs(String cmd) async {
    final enc = cmd.replaceAll('"', r'\"');
    final r = await _run('powershell.exe', [
      '-NoProfile',
      '-ExecutionPolicy',
      'Bypass',
      '-Command',
      'try { Start-Process powershell.exe -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList \'-NoProfile\',\'-ExecutionPolicy\',\'Bypass\',\'-Command\',"$enc"; exit 0 } catch { exit 1 }'
    ]);
    return r?.exitCode == 0;
  }

  /// Alle offenen, behebbaren Punkte nacheinander angehen – nötige zuerst. Nur Abfragen, die ohne Umweg über die
  /// Einstellungen gehen, werden automatisch ausgelöst; der Rest bekommt im Zweifel einen eigenen Knopf.
  Future<List<String>> fixAll(List<PermissionInfo> list) async {
    final msgs = <String>[];
    const auto = {'mic', 'nearby', 'location', 'notify', 'bt', 'bg', 'quarantine', 'zone', 'storage', 'audioServer', 'desktop'};
    final todo = list.where((p) => !p.ok && p.fixable && !p.info && (p.need || p.key == 'mic') && auto.contains(p.key)).toList()
      ..sort((a, b) => (b.need ? 1 : 0) - (a.need ? 1 : 0));
    for (final p in todo) {
      final m = await fix(p.key);
      if (m.isNotEmpty) msgs.add('${p.label}: $m');
    }
    return msgs;
  }
}
