// Startmenü-Verknüpfung mit Icon prüfen und selbst reparieren.
//
// • Linux (GNOME, KDE Plasma, XFCE, Cinnamon, MATE …): Menü-Eintrag `de.dien8schicht.n8_client.desktop` (Benutzer:
//   ~/.local/share/applications, systemweit: /usr/share bzw. /usr/local/share) und das Icon-Set im Thema „hicolor“
//   (PNG 16–512 px, HiDPI, SVG, symbolisch). Geprüft wird: Eintrag vorhanden, Programm aus Exec/TryExec startbar
//   (fehlt es, blendet das Menü den Eintrag aus), Icon in allen Pflichtgrößen. Reparatur über `install.sh --integrate`
//   aus dem Programmordner (Starter, Menü, Icons, AppStream, Caches); fehlt das Skript, legt der Client Eintrag und
//   Icons selbst an (Icons aus dem Paket bzw. PNG 16–512 px aus den eingebauten Programm-Assets) und frischt die Menü-Caches auf.
// • Windows: Verknüpfung „N8 Client.lnk“ im Startmenü (Benutzer oder alle Benutzer) mit Icon aus n8_client.exe.
//   Fehlt sie oder zeigt sie ins Leere, wird sie für den Benutzer neu angelegt; eine vorhandene Desktop-Verknüpfung,
//   die ins Leere zeigt, wird mit repariert (neue Desktop-Verknüpfungen legt der Client nicht ungefragt an).
// • macOS: Launchpad zeigt Apps aus „Programme“ – der Client meldet, wenn er woanders liegt, und registriert das
//   App-Paket auf Wunsch neu bei LaunchServices (Icon in Finder, Dock und Launchpad).
// • Paketinstallationen (apt, dnf, pacman, AUR, Flatpak, Snap, winget, Store …): nichts anfassen – das Menü gehört
//   dort der Paketverwaltung (siehe InstallSource).

import 'dart:async';
import 'dart:convert';
import 'dart:io';

class ShortcutStatus {
  /// Alles in Ordnung (Eintrag vorhanden, Programm startbar, Icon vollständig).
  final bool ok;

  /// Kann der Client es selbst reparieren?
  final bool fixable;

  /// Kurztext für Einstellungen und Prüfbericht.
  final String text;

  /// Gefundene Mängel (leer, wenn [ok]).
  final List<String> problems;

  const ShortcutStatus(this.ok, this.text, {this.fixable = true, this.problems = const []});

  @override
  String toString() => problems.isEmpty ? text : '$text (${problems.join('; ')})';
}

class MenuShortcut {
  static const id = 'de.dien8schicht.n8_client';

  /// Icon-Größen, die vorhanden sein müssen (das Paket bringt zusätzlich 22, 24, 96, 192 px und HiDPI mit).
  static const requiredSizes = [16, 32, 48, 64, 128, 256, 512];

  /// Programm-Assets mit dem Icon (liegen in jeder Desktop-Installation unter data/flutter_assets).
  static const assetSizes = [16, 32, 48, 64, 128, 192, 256, 512];

  static const linkName = 'N8 Client.lnk';

  static bool get supported => Platform.isLinux || Platform.isWindows || Platform.isMacOS;

  // ------------------------------------------------------------ reine Hilfsfunktionen (getestet)

  /// Schlüssel der Gruppe [Desktop Entry] einer .desktop-Datei (ohne Übersetzungen wie Name[en]).
  static Map<String, String> parseDesktop(String text) {
    final out = <String, String>{};
    var inMain = false;
    for (final raw in const LineSplitter().convert(text)) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('[')) {
        inMain = line == '[Desktop Entry]';
        continue;
      }
      if (!inMain) continue;
      final i = line.indexOf('=');
      if (i <= 0) continue;
      final k = line.substring(0, i).trim();
      if (k.contains('[')) continue;
      out.putIfAbsent(k, () => line.substring(i + 1).trim());
    }
    return out;
  }

  /// Programm aus einer Exec-Zeile: erstes Wort, Anführungszeichen und Escapes entfernt (`"/a b/n8-client" %u` → `/a b/n8-client`).
  static String execProgram(String exec) {
    final s = exec.trim();
    if (s.isEmpty) return '';
    if (s.startsWith('"')) {
      final b = StringBuffer();
      for (var i = 1; i < s.length; i++) {
        final c = s[i];
        if (c == r'\' && i + 1 < s.length) {
          b.write(s[++i]);
        } else if (c == '"') {
          break;
        } else {
          b.write(c);
        }
      }
      return b.toString();
    }
    return s.split(RegExp(r'\s+')).first;
  }

  /// Mängel eines Linux-Menü-Eintrags. [desktop] = Inhalt der .desktop-Datei (null = fehlt), [runnable] prüft, ob ein
  /// Programm (absoluter Pfad oder Name im PATH) startbar ist, [iconSizes] = gefundene PNG-Größen des Icons.
  static List<String> linuxProblems({
    required String? desktop,
    required bool Function(String program) runnable,
    required Set<int> iconSizes,
    bool Function(String path)? fileExists,
  }) {
    final p = <String>[];
    if (desktop == null) {
      p.add('Startmenü-Eintrag fehlt');
    } else {
      final e = parseDesktop(desktop);
      final exec = execProgram(e['Exec'] ?? '');
      final tryExec = execProgram(e['TryExec'] ?? '');
      if (exec.isEmpty) {
        p.add('Startmenü-Eintrag ohne Programm (Exec)');
      } else if (!runnable(exec)) {
        p.add('Startmenü-Eintrag zeigt ins Leere ($exec)');
      } else if (tryExec.isNotEmpty && tryExec != exec && !runnable(tryExec)) {
        p.add('Startmenü-Eintrag ausgeblendet (TryExec $tryExec fehlt)');
      }
      final icon = e['Icon'] ?? '';
      if (icon.isEmpty) {
        p.add('Startmenü-Eintrag ohne Icon');
      } else if (icon.startsWith('/') && !(fileExists ?? (f) => File(f).existsSync())(icon)) {
        p.add('Icon-Datei fehlt ($icon)');
      }
    }
    final missing = requiredSizes.where((s) => !iconSizes.contains(s)).toList();
    if (missing.length == requiredSizes.length) {
      p.add('Icon fehlt');
    } else if (missing.isNotEmpty) {
      p.add('Icon-Set unvollständig (fehlt: ${missing.join(', ')} px)');
    }
    return p;
  }

  /// .desktop-Datei aus der Vorlage mit Exec/TryExec auf [exe] (in Anführungszeichen, Pfade mit Leerzeichen gehen so auch).
  static String desktopEntry(String template, String exe) {
    final q = '"${exe.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
    var hasTry = false;
    final lines = const LineSplitter().convert(template).map((l) {
      if (l.startsWith('Exec=')) return 'Exec=$q';
      if (l.startsWith('TryExec=')) {
        hasTry = true;
        return 'TryExec=$exe';
      }
      if (l.startsWith('Icon=')) return 'Icon=$id';
      return l;
    }).toList();
    if (!hasTry) {
      final i = lines.indexWhere((l) => l.startsWith('Exec='));
      if (i >= 0) lines.insert(i + 1, 'TryExec=$exe');
    }
    return '${lines.join('\n')}\n';
  }

  /// Eingebaute Vorlage (falls neben dem Programm keine .desktop-Datei liegt).
  static const desktopTemplate = '''[Desktop Entry]
Type=Application
Version=1.5
Name=N8 Client
GenericName=FRN-Client
GenericName[en]=FRN client
Comment=FreeRadioNetwork-Client im Die-N8schicht-Design – sprechen, chatten, moderieren
Comment[en]=FreeRadioNetwork client in Die N8schicht design – talk, chat, moderate
Exec=n8-client
TryExec=n8-client
Icon=$id
Terminal=false
SingleMainWindow=true
Categories=Network;HamRadio;
Keywords=FRN;FreeRadioNetwork;Funk;PTT;N8schicht;Amateurfunk;Radio;
StartupNotify=true
StartupWMClass=$id
X-GNOME-UsesNotifications=true
X-KDE-StartupNotify=true
''';

  // ------------------------------------------------------------ Prüfen und Reparieren

  /// [installDir] = Programmordner (bzw. App-Paket auf macOS), [exe] = laufendes Programm.
  final String installDir;
  final String exe;
  final Map<String, String> env;

  MenuShortcut({required this.installDir, required this.exe, Map<String, String>? env}) : env = env ?? Platform.environment;

  String get _home => env['HOME'] ?? env['USERPROFILE'] ?? '';
  String get _userData => (env['XDG_DATA_HOME'] ?? '').isNotEmpty ? env['XDG_DATA_HOME']! : '$_home/.local/share';
  List<String> get _dataDirs => [
        _userData,
        ...((env['XDG_DATA_DIRS'] ?? '').isNotEmpty ? env['XDG_DATA_DIRS']! : '/usr/local/share:/usr/share').split(':').where((d) => d.isNotEmpty),
      ];

  Future<ShortcutStatus> check() async {
    try {
      if (Platform.isLinux) return _checkLinux();
      if (Platform.isWindows) return await _checkWindows();
      if (Platform.isMacOS) return _checkMac();
    } catch (e) {
      return ShortcutStatus(false, 'Prüfung fehlgeschlagen: $e', fixable: false);
    }
    return const ShortcutStatus(true, 'nicht nötig', fixable: false);
  }

  /// Repariert und prüft danach erneut. Rückgabe: Ergebnis der neuen Prüfung.
  Future<ShortcutStatus> repair() async {
    try {
      if (Platform.isLinux) {
        await _repairLinux();
      } else if (Platform.isWindows) {
        await _repairWindows();
      } else if (Platform.isMacOS) {
        await _ps('/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister', ['-f', installDir]);
        await _ps('touch', [installDir]);
        await _ps('killall', ['Dock']);
      }
    } catch (_) {}
    return check();
  }

  // ---- Linux
  bool _runnable(String prog) {
    bool exec(String f) {
      try {
        final st = File(f).statSync();
        return st.type == FileSystemEntityType.file && (st.mode & 0x49) != 0; // irgendein x-Bit
      } catch (_) {
        return false;
      }
    }

    if (prog.contains('/')) return exec(prog);
    return (env['PATH'] ?? '/usr/local/bin:/usr/bin:/bin').split(':').any((d) => d.isNotEmpty && exec('$d/$prog'));
  }

  String? _findDesktop() {
    for (final d in _dataDirs) {
      final f = File('$d/applications/$id.desktop');
      if (f.existsSync()) return f.path;
    }
    return null;
  }

  Set<int> _iconSizes() {
    final out = <int>{};
    for (final d in _dataDirs) {
      for (final s in requiredSizes) {
        if (File('$d/icons/hicolor/${s}x$s/apps/$id.png').existsSync()) out.add(s);
      }
    }
    return out;
  }

  ShortcutStatus _checkLinux() {
    final path = _findDesktop();
    String? text;
    if (path != null) {
      try {
        text = File(path).readAsStringSync();
      } catch (_) {}
    }
    final p = linuxProblems(desktop: text, runnable: _runnable, iconSizes: _iconSizes());
    if (p.isEmpty) return ShortcutStatus(true, 'eingerichtet (${path!.startsWith(_userData) ? 'für diesen Benutzer' : 'systemweit'})');
    return ShortcutStatus(false, p.first, problems: p);
  }

  /// Starter (selbstheilend) bevorzugen, sonst das Programm selbst – wie install.sh.
  String _launcher() {
    for (final f in ['$_home/.local/bin/n8-client', '/usr/local/bin/n8-client']) {
      try {
        if (FileSystemEntity.isLinkSync(f)) continue;
        final t = File(f).readAsStringSync();
        if (t.startsWith('#!') && t.contains(installDir) && _runnable(f)) return f;
      } catch (_) {}
    }
    return exe;
  }

  Future<void> _repairLinux() async {
    final script = File('$installDir/install.sh');
    final tpl = File('$installDir/$id.desktop');
    if (script.existsSync() && tpl.existsSync()) {
      final r = await _ps('bash', [script.path, '--integrate']) ?? await _ps(script.path, ['--integrate']);
      if (r != null && r.exitCode == 0 && _checkLinux().ok) return;
    }
    // ohne Skript (oder wenn es nicht half): selbst für den Benutzer einrichten
    final apps = Directory('$_userData/applications')..createSync(recursive: true);
    final icons = '$_userData/icons/hicolor';
    final pkgIcons = Directory('$installDir/icons/hicolor');
    if (pkgIcons.existsSync()) {
      for (final f in pkgIcons.listSync(recursive: true).whereType<File>()) {
        final rel = f.path.substring(pkgIcons.path.length);
        final dst = File('$icons$rel');
        dst.parent.createSync(recursive: true);
        f.copySync(dst.path);
      }
    }
    final assets = '$installDir/data/flutter_assets/assets/brand';
    for (final s in assetSizes) {
      final dst = File('$icons/${s}x$s/apps/$id.png');
      final src = File('$assets/icons/n8-client-$s.png');
      if (!dst.existsSync() && src.existsSync()) {
        dst.parent.createSync(recursive: true);
        src.copySync(dst.path);
      }
    }
    final theme = File('$icons/index.theme');
    if (!theme.existsSync() && File('/usr/share/icons/hicolor/index.theme').existsSync()) {
      File('/usr/share/icons/hicolor/index.theme').copySync(theme.path);
    }
    final template = tpl.existsSync() ? tpl.readAsStringSync() : desktopTemplate;
    final out = File('${apps.path}/$id.desktop');
    out.writeAsStringSync(desktopEntry(template, _launcher()));
    await _ps('chmod', ['644', out.path]);
    // Caches der Arbeitsumgebung auffrischen (GNOME, KDE Plasma 5/6, XFCE …)
    await _ps('gtk-update-icon-cache', ['-q', '-t', '-f', icons]);
    await _ps('update-desktop-database', ['-q', apps.path]);
    await _ps('xdg-desktop-menu', ['forceupdate']);
    final k6 = await _ps('kbuildsycoca6', ['--noincremental']);
    if (k6 == null) await _ps('kbuildsycoca5', ['--noincremental']);
  }

  // ---- Windows
  String get _psExe => exe.replaceAll("'", "''");

  Future<ShortcutStatus> _checkWindows() async {
    final r = await _ps('powershell.exe', [
      '-NoProfile',
      '-ExecutionPolicy',
      'Bypass',
      '-Command',
      r'''$sh = New-Object -ComObject WScript.Shell
$out = @()
foreach ($p in @(@('user', [Environment]::GetFolderPath('Programs')), @('all', [Environment]::GetFolderPath('CommonPrograms')), @('desk', [Environment]::GetFolderPath('Desktop')))) {
  $l = Join-Path $p[1] 'N8 Client.lnk'
  if (Test-Path -LiteralPath $l) {
    $s = $sh.CreateShortcut($l); $ic = ($s.IconLocation -split ',')[0]
    $out += @{ where = $p[0]; target = $s.TargetPath; ok = [bool]($s.TargetPath -and (Test-Path -LiteralPath $s.TargetPath)); icon = [bool](-not $ic -or (Test-Path -LiteralPath $ic)) }
  }
}
ConvertTo-Json -Compress -InputObject @($out)''',
    ]);
    if (r == null || r.exitCode != 0) return const ShortcutStatus(false, 'Prüfung nicht möglich (PowerShell)', fixable: false);
    final list = (jsonDecode('${r.stdout}'.trim().isEmpty ? '[]' : '${r.stdout}'.trim()) as List).cast<Map>();
    return windowsStatus(list);
  }

  /// Auswertung der Windows-Prüfung (getestet): Einträge {where: user|all|desk, target, ok, icon}.
  static ShortcutStatus windowsStatus(List<Map> links) {
    final menu = links.where((l) => l['where'] != 'desk').toList();
    final good = menu.where((l) => l['ok'] == true && l['icon'] == true).toList();
    final p = <String>[];
    if (menu.isEmpty) {
      p.add('Startmenü-Verknüpfung fehlt');
    } else if (good.isEmpty) {
      p.add(menu.any((l) => l['ok'] != true) ? 'Startmenü-Verknüpfung zeigt ins Leere' : 'Startmenü-Verknüpfung ohne Icon');
    }
    if (links.any((l) => l['where'] == 'desk' && (l['ok'] != true || l['icon'] != true))) p.add('Desktop-Verknüpfung zeigt ins Leere');
    if (p.isEmpty) return ShortcutStatus(true, 'eingerichtet (${good.first['where'] == 'all' ? 'für alle Benutzer' : 'für diesen Benutzer'})');
    return ShortcutStatus(false, p.first, problems: p);
  }

  Future<void> _repairWindows() async {
    final dir = File(exe).parent.path.replaceAll("'", "''");
    await _ps('powershell.exe', [
      '-NoProfile',
      '-ExecutionPolicy',
      'Bypass',
      '-Command',
      '''\$exe = '$_psExe'; \$dir = '$dir'
\$sh = New-Object -ComObject WScript.Shell
\$links = @()
\$user = Join-Path ([Environment]::GetFolderPath('Programs')) '$linkName'
\$all = Join-Path ([Environment]::GetFolderPath('CommonPrograms')) '$linkName'
\$ok = { param(\$l) \$s = \$sh.CreateShortcut(\$l); \$s.TargetPath -and (Test-Path -LiteralPath \$s.TargetPath) }
if (-not ((Test-Path -LiteralPath \$all) -and (& \$ok \$all))) { \$links += \$user }
\$desk = Join-Path ([Environment]::GetFolderPath('Desktop')) '$linkName'
if ((Test-Path -LiteralPath \$desk) -and -not (& \$ok \$desk)) { \$links += \$desk }
foreach (\$l in \$links) {
  \$s = \$sh.CreateShortcut(\$l); \$s.TargetPath = \$exe; \$s.WorkingDirectory = \$dir
  \$s.IconLocation = "\$exe,0"; \$s.Description = 'N8 Client – FRN'; \$s.Save()
}''',
    ]);
  }

  // ---- macOS
  ShortcutStatus _checkMac() {
    final inApps = installDir.startsWith('/Applications/') || installDir.startsWith('$_home/Applications/');
    if (inApps) return const ShortcutStatus(true, 'im Ordner „Programme“ – erscheint im Launchpad');
    return ShortcutStatus(false, 'liegt nicht unter „Programme“ – erscheint nicht im Launchpad',
        fixable: false, problems: ['App liegt in ${File(installDir).parent.path}; bitte in den Ordner „Programme“ ziehen']);
  }

  Future<ProcessResult?> _ps(String exe, List<String> args) async {
    try {
      return await Process.run(exe, args).timeout(const Duration(seconds: 30));
    } catch (_) {
      return null;
    }
  }
}
