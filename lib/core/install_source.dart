// Installationsquelle erkennen: Wurde der N8 Client über eine Paketquelle installiert (apt/dpkg, dnf/rpm, pacman, AUR,
// Flatpak, Snap, Nix, Homebrew, MacPorts, Mac App Store, Microsoft Store, winget, Chocolatey, Scoop, Google Play,
// F-Droid …), darf das eingebaute Selbst-Update nichts austauschen – dann bringt der System-Paketmanager die Updates.
//
// Erkennung in dieser Reihenfolge (das Erste, was zutrifft, gilt):
//  1. Umgebung der Laufzeit: Flatpak (/.flatpak-info, FLATPAK_ID), Snap (SNAP_NAME), Nix-Store-Pfad
//  2. Kennzeichen-Datei `.n8-paket` neben dem Programm (macOS: in Contents/Resources), die alle N8-Pakete mitliefern –
//     Inhalt = Paketart (deb, rpm, arch, aur, flatpak, snap, homebrew, winget, chocolatey, scoop, msstore …)
//  3. Installationspfad (WindowsApps, WinGet\Packages, chocolatey\lib, scoop\apps, Homebrew-Caskroom, MacPorts …)
//     bzw. Kaufbeleg des Mac App Store (Contents/_MASReceipt)
//  4. Paketdatenbank (Linux): gehört die Programmdatei einem Paket? `dpkg-query -S`, `rpm -qf`, `pacman -Qqo` –
//     fängt auch Pakete ab, die andere gebaut haben (eigene AUR-Pakete, Distributionspakete) und kein Kennzeichen tragen
//  5. Android: installierende App (Google Play, F-Droid, Galaxy Store, Amazon, AppGallery, Aurora, Obtainium)
//  iOS: immer App Store bzw. TestFlight.
//
// Zum Ausprobieren und für Screenshots: Umgebungsvariable N8_PAKET=<Paketart>[:<erkannt über>[:<Zusatz>]] (z. B. N8_PAKET=deb).

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

class InstallSource {
  /// Paketart, z. B. deb, rpm, arch, aur, flatpak, snap, nix, homebrew, macports, appstore, msstore, winget,
  /// chocolatey, scoop, playstore, fdroid … – oder `paket` für eine unbekannte Paketverwaltung.
  final String kind;

  /// Woran erkannt: Kennzeichen, Paketdatenbank, Installationspfad, Laufzeitumgebung, Installationsquelle, Vorgabe.
  final String via;

  /// Zusatz, z. B. Paketname aus der Datenbank (`n8-client`) oder die installierende App.
  final String detail;

  const InstallSource(this.kind, this.via, [this.detail = '']);

  /// Bekannte Paketarten (alles andere wird zu `paket`).
  static const kinds = {
    'deb', 'rpm', 'arch', 'aur', 'flatpak', 'snap', 'nix', 'homebrew', 'macports', 'appstore', 'testflight', //
    'msstore', 'winget', 'chocolatey', 'scoop', 'playstore', 'fdroid', 'galaxystore', 'amazon', 'appgallery', //
    'aurora', 'obtainium', 'paket',
  };

  /// Anzeigename der Paketverwaltung / des Stores und wie man aktualisiert.
  ({String name, String command}) get hint => hintFor(kind);

  /// Klartext für die Einstellungen, z. B. „DEB-Paket (Paketdatenbank: n8-client)“.
  String get label => '${labelFor(kind)} ($via${detail.isNotEmpty ? ': $detail' : ''})';

  /// Kommen die Updates aus der Paketquelle der N8schicht (apt/dnf/pacman)?
  bool get n8Repo => const {'deb', 'rpm', 'arch'}.contains(kind);

  @override
  String toString() => label;

  static String labelFor(String kind) => switch (kind) {
        'deb' => 'DEB-Paket',
        'rpm' => 'RPM-Paket',
        'arch' => 'Arch-Paket',
        'aur' => 'AUR-Paket (PKGBUILD)',
        'flatpak' => 'Flatpak',
        'snap' => 'Snap',
        'nix' => 'Nix',
        'homebrew' => 'Homebrew',
        'macports' => 'MacPorts',
        'appstore' => 'App Store',
        'testflight' => 'TestFlight',
        'msstore' => 'Microsoft Store',
        'winget' => 'winget',
        'chocolatey' => 'Chocolatey',
        'scoop' => 'Scoop',
        'playstore' => 'Google Play',
        'fdroid' => 'F-Droid',
        'galaxystore' => 'Galaxy Store',
        'amazon' => 'Amazon Appstore',
        'appgallery' => 'Huawei AppGallery',
        'aurora' => 'Aurora Store',
        'obtainium' => 'Obtainium',
        _ => 'Paket',
      };

  static ({String name, String command}) hintFor(String kind) => switch (kind) {
        'deb' => (name: 'apt', command: 'sudo apt update && sudo apt upgrade'),
        'rpm' => (name: 'dnf', command: 'sudo dnf upgrade --refresh n8-client'),
        'arch' => (name: 'pacman', command: 'sudo pacman -Syu'),
        'aur' => (name: 'AUR-Helfer (yay/paru)', command: 'yay -Syu  (oder paru -Syu, bzw. PKGBUILD neu bauen: makepkg -si)'),
        'flatpak' => (name: 'Flatpak', command: 'flatpak update'),
        'snap' => (name: 'Snap', command: 'sudo snap refresh'),
        'nix' => (name: 'Nix', command: 'Update über Nix (nixos-rebuild switch --upgrade, home-manager oder nix profile upgrade)'),
        'homebrew' => (name: 'Homebrew', command: 'brew update && brew upgrade'),
        'macports' => (name: 'MacPorts', command: 'sudo port selfupdate && sudo port upgrade outdated'),
        'appstore' => (name: 'App Store', command: 'Update über den App Store'),
        'testflight' => (name: 'TestFlight', command: 'Update über die TestFlight-App'),
        'msstore' => (name: 'Microsoft Store', command: 'Update über den Microsoft Store (Bibliothek → Updates abrufen)'),
        'winget' => (name: 'winget', command: 'winget upgrade --all'),
        'chocolatey' => (name: 'Chocolatey', command: 'choco upgrade all'),
        'scoop' => (name: 'Scoop', command: 'scoop update *'),
        'playstore' => (name: 'Google Play', command: 'Update über Google Play'),
        'fdroid' => (name: 'F-Droid', command: 'Update über F-Droid'),
        'galaxystore' => (name: 'Galaxy Store', command: 'Update über den Galaxy Store'),
        'amazon' => (name: 'Amazon Appstore', command: 'Update über den Amazon Appstore'),
        'appgallery' => (name: 'AppGallery', command: 'Update über die Huawei AppGallery'),
        'aurora' => (name: 'Aurora Store', command: 'Update über den Aurora Store'),
        'obtainium' => (name: 'Obtainium', command: 'Update über Obtainium'),
        _ => (name: 'Paketverwaltung', command: 'Update über die Paketverwaltung des Systems'),
      };

  /// Inhalt der Kennzeichen-Datei `.n8-paket` auswerten: erstes Wort = Paketart; Unbekanntes (nicht leer) gilt als „paket“.
  static String? parseMarker(String content) {
    final v = content.trim().toLowerCase().split(RegExp(r'\s+')).first;
    if (v.isEmpty) return null;
    return kinds.contains(v) ? v : 'paket';
  }

  /// Laufzeitumgebung (Linux): Flatpak, Snap.
  static InstallSource? fromEnvironment(Map<String, String> env, {bool flatpakInfo = false}) {
    if (flatpakInfo || (env['FLATPAK_ID'] ?? '').isNotEmpty) return InstallSource('flatpak', 'Laufzeitumgebung', env['FLATPAK_ID'] ?? '');
    if ((env['SNAP_NAME'] ?? '').isNotEmpty) return InstallSource('snap', 'Laufzeitumgebung', env['SNAP_NAME']!);
    return null;
  }

  /// Installationspfad der Programmdatei einordnen. [os]: linux, macos, windows.
  static InstallSource? fromPath(String exe, String os) {
    final p = exe.replaceAll('\\', '/').toLowerCase();
    InstallSource src(String k) => InstallSource(k, 'Installationspfad');
    switch (os) {
      case 'windows':
        if (p.contains('/windowsapps/')) return src('msstore');
        if (p.contains('/microsoft/winget/packages/') || p.contains('/microsoft/winget/links/')) return src('winget');
        if (p.contains('/chocolatey/lib/')) return src('chocolatey');
        if (p.contains('/scoop/apps/')) return src('scoop');
        return null;
      case 'macos':
        if (p.startsWith('/nix/store/')) return src('nix');
        if (p.contains('/caskroom/') || p.contains('/cellar/')) return src('homebrew');
        if (p.startsWith('/opt/local/') || p.startsWith('/applications/macports/')) return src('macports');
        return null;
      default:
        if (p.startsWith('/nix/store/')) return src('nix');
        if (p.startsWith('/snap/')) return src('snap');
        if (p.startsWith('/var/lib/flatpak/') || p.contains('/.local/share/flatpak/')) return src('flatpak');
        if (p.startsWith('/home/linuxbrew/.linuxbrew/') || p.contains('/.linuxbrew/')) return src('homebrew');
        return null;
    }
  }

  /// Android: Paketname der App, die den Client installiert hat. Eigene Updates (Paketname des Clients), der
  /// Paket-Installer des Systems (APK von Hand) und adb zählen nicht als Paketquelle.
  static InstallSource? fromAndroidInstaller(String? installer) {
    final i = (installer ?? '').trim();
    final kind = switch (i) {
      'com.android.vending' => 'playstore',
      'org.fdroid.fdroid' || 'org.fdroid.basic' || 'org.fdroid.fdroid.privileged' || 'com.looker.droidify' || //
      'com.machiav3lli.fdroid' || 'eu.bubu1.fdroidclassic' || 'in.sunilpaulmathew.izzyondroid' => 'fdroid',
      'com.sec.android.app.samsungapps' => 'galaxystore',
      'com.amazon.venezia' => 'amazon',
      'com.huawei.appmarket' => 'appgallery',
      'com.aurora.store' => 'aurora',
      'dev.imranr.obtainium' || 'dev.imranr.obtainium.fdroid' => 'obtainium',
      _ => null,
    };
    return kind == null ? null : InstallSource(kind, 'Installationsquelle', i);
  }

  /// Programmdateien, die nie über die Paketdatenbank geprüft werden (eigene Installation im Benutzerordner).
  static bool _inHome(String exe, Map<String, String> env) {
    final home = env['HOME'] ?? '';
    return home.isNotEmpty && home != '/' && exe.startsWith('$home/');
  }

  /// Installationsquelle des laufenden Clients ermitteln – null = selbst installiert (Selbst-Update erlaubt).
  static Future<InstallSource?> detect() async {
    final env = Platform.environment;
    // N8_PAKET=<Paketart>[:<erkannt über>[:<Zusatz>]], z. B. N8_PAKET=deb oder N8_PAKET=deb:Paketdatenbank:n8-client
    final f = (env['N8_PAKET'] ?? '').split(':');
    final forced = parseMarker(f.first);
    if (forced != null) return InstallSource(forced, f.length > 1 && f[1].isNotEmpty ? f[1] : 'Vorgabe N8_PAKET', f.length > 2 ? f.sublist(2).join(':') : '');
    try {
      if (Platform.isIOS) return const InstallSource('appstore', 'Plattform');
      if (Platform.isAndroid) return fromAndroidInstaller(await _androidInstaller());
      final exe = Platform.resolvedExecutable;
      final dir = File(exe).parent.path;
      if (Platform.isLinux) {
        final e = fromEnvironment(env, flatpakInfo: File('/.flatpak-info').existsSync());
        if (e != null) return e;
        final m = _marker('$dir/.n8-paket');
        if (m != null) return m;
        final p = fromPath(exe, 'linux');
        if (p != null) return p;
        if (_inHome(exe, env)) return null;
        return await _linuxPackageDb(exe);
      }
      if (Platform.isMacOS) {
        final app = File(exe).parent.parent.parent.path; // …/N8 Client.app/Contents/MacOS/N8 Client
        final m = _marker('$app/Contents/Resources/.n8-paket') ?? _marker('$dir/.n8-paket');
        if (m != null) return m;
        if (File('$app/Contents/_MASReceipt/receipt').existsSync()) return const InstallSource('appstore', 'Kaufbeleg');
        final p = fromPath(exe, 'macos');
        if (p != null) return p;
        for (final c in ['/opt/homebrew/Caskroom/n8-client', '/usr/local/Caskroom/n8-client']) {
          if (Directory(c).existsSync()) return const InstallSource('homebrew', 'Caskroom', 'n8-client');
        }
        return null;
      }
      if (Platform.isWindows) {
        return _marker('$dir\\.n8-paket') ?? fromPath(exe, 'windows');
      }
    } catch (_) {}
    return null;
  }

  static InstallSource? _marker(String path) {
    try {
      final f = File(path);
      if (!f.existsSync()) return null;
      final k = parseMarker(f.readAsStringSync());
      return k == null ? null : InstallSource(k, 'Kennzeichen');
    } catch (_) {
      return null;
    }
  }

  /// Linux: gehört die Programmdatei einem installierten Paket? (dpkg, rpm, pacman – je höchstens 4 s)
  static Future<InstallSource?> _linuxPackageDb(String exe) async {
    Future<ProcessResult?> run(String cmd, List<String> args) async {
      try {
        return await Process.run(cmd, args, environment: const {'LC_ALL': 'C'}).timeout(const Duration(seconds: 4));
      } catch (_) {
        return null; // Programm fehlt oder hängt
      }
    }

    String out(ProcessResult r) => '${r.stdout}'.trim().split('\n').first.trim();

    final d = await run('dpkg-query', ['-S', exe]);
    if (d != null && d.exitCode == 0 && out(d).contains(':')) {
      return InstallSource('deb', 'Paketdatenbank', out(d).split(':').first.trim());
    }
    final r = await run('rpm', ['-qf', '--qf', '%{NAME}\n', exe]);
    if (r != null && r.exitCode == 0 && out(r).isNotEmpty && !out(r).contains(' ')) {
      return InstallSource('rpm', 'Paketdatenbank', out(r));
    }
    final a = await run('pacman', ['-Qqo', exe]);
    if (a != null && a.exitCode == 0 && out(a).isNotEmpty) {
      final name = out(a);
      // „fremdes“ Paket (nicht aus einer eingebundenen Paketquelle) = AUR oder selbst gebaut
      final foreign = await run('pacman', ['-Qqm', name]);
      return InstallSource(foreign != null && foreign.exitCode == 0 ? 'aur' : 'arch', 'Paketdatenbank', name);
    }
    return null;
  }

  static Future<String?> _androidInstaller() async {
    try {
      return await const MethodChannel('de.dien8schicht.n8/system').invokeMethod<String>('installSource');
    } catch (_) {
      return null;
    }
  }
}
