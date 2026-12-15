// Selbst-Update: neues Paket aus dem GitHub-Release laden und ohne Handarbeit installieren.
// • Windows: ZIP entpacken, Hilfsskript (PowerShell) wartet auf das Programmende, kopiert die Dateien über die
//   installierte Version und startet den Client neu.
// • Linux:   tar.gz entpacken, Hilfsskript ersetzt die Dateien, prüft und korrigiert die Berechtigungen, startet neu.
// • macOS:   ZIP mit ditto entpacken, App-Bundle ersetzen, Quarantäne-Kennzeichen entfernen, neu starten.
// • Android: APK laden und an den System-Installer übergeben (Android verlangt dafür immer eine Bestätigung).
// • iOS:     nicht möglich (Apple erlaubt keine Selbst-Updates) – Link zum Release.

import 'dart:async';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'binary_arch.dart';
import 'install_source.dart';
import 'updater.dart' show ReleaseInfo;

const MethodChannel _sys = MethodChannel('de.dien8schicht.n8/system');

class UpdateProgress {
  final String phase; // laden | entpacken | bereit | installieren | fehler
  final double fraction;
  final String text;
  final String version;
  final int got, total; // Bytes beim Laden
  final DateTime? started;
  const UpdateProgress(this.phase, this.fraction, this.text, {this.version = '', this.got = 0, this.total = 0, this.started});

  /// Übertragungsrate in Byte/s (beim Laden).
  double get rate {
    final s = started;
    if (s == null || got == 0) return 0;
    final ms = DateTime.now().difference(s).inMilliseconds;
    return ms <= 0 ? 0 : got * 1000 / ms;
  }
}

class SelfUpdater {
  String? readyPath; // heruntergeladenes und entpacktes Update
  String readyVersion = '';
  bool busy = false;

  /// Selbst-Update möglich? Nicht, wenn der Client über eine Paketquelle installiert wurde (apt, dnf, pacman, AUR,
  /// Flatpak, Snap, Homebrew, winget, Microsoft Store, Google Play, F-Droid …) – dann bringt der System-Paketmanager
  /// die neue Version. Siehe [InstallSource].
  static bool get supported =>
      (Platform.isWindows || Platform.isLinux || Platform.isMacOS || Platform.isAndroid) && source == null;

  /// Erkannte Installationsquelle (null = selbst installiert). Wird beim Start mit [detectSource] ermittelt.
  static InstallSource? source;
  static Future<InstallSource?>? _detecting;

  /// Installationsquelle einmal ermitteln (weitere Aufrufe warten auf dasselbe Ergebnis).
  static Future<InstallSource?> detectSource() => _detecting ??= InstallSource.detect().then((s) => source = s);

  /// Paketart der Installation (z. B. `deb`, `flatpak`, `playstore`), sonst null.
  static String? get packageManager => source?.kind;

  /// Kennzeichen-Datei auswerten (siehe [InstallSource.parseMarker]).
  static String? parsePackageMarker(String content) => InstallSource.parseMarker(content);

  /// Name der Paketverwaltung und Befehl für das Update – für Hinweise in den Einstellungen.
  static ({String name, String command}) packageUpdateHint(String pm) => InstallSource.hintFor(pm);

  /// Ordner bzw. App-Bundle der laufenden Installation.
  static String get installDir {
    final exe = File(Platform.resolvedExecutable);
    if (Platform.isMacOS) return exe.parent.parent.parent.path; // …/N8 Client.app/Contents/MacOS/N8 Client
    return exe.parent.path;
  }

  /// Kann das Update installiert werden? Schreibbarer Ordner oder Administratorrechte mit Rückfrage
  /// (Linux: pkexec, Windows: UAC, macOS: Administrator-Passwort).
  static Future<bool> canInstall() async {
    if (await installWritable()) return true;
    if (Platform.isLinux) {
      final r = await Process.run('sh', ['-c', 'command -v pkexec']);
      return r.exitCode == 0;
    }
    // App-Translokation (macOS, aus „Downloads“ gestartet): Ziel ist schreibgeschützt und nur vorübergehend
    if (Platform.isMacOS) return !installDir.contains('/AppTranslocation/');
    return Platform.isWindows;
  }

  static Future<bool> installWritable() async {
    if (Platform.isAndroid) return true;
    try {
      final dir = Platform.isMacOS ? Directory(installDir).parent : Directory(installDir);
      final f = File('${dir.path}${Platform.pathSeparator}.n8-update-test');
      await f.writeAsString('x');
      await f.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Lädt das Paket und bereitet es vor (entpackt). Gibt den Pfad des fertigen Updates zurück.
  /// Lädt ein Update. [sha256] (von GitHub zum Paket gemeldet): Prüfsumme muss stimmen, sonst wird verworfen.
  Future<String> download(String url, String version, void Function(UpdateProgress) progress, {String? sha256Hex}) async {
    final pm = await detectSource();
    if (pm != null) throw 'Installiert über ${pm.hint.name} – Updates bringt die Paketverwaltung';
    busy = true;
    try {
      // eigener Cache-Ordner des Benutzers (Linux: ~/.cache/de.dien8schicht.n8_client) – nicht das gemeinsame /tmp,
      // dort könnte ein Ordner eines anderen Benutzers liegen
      final base = Platform.isAndroid || Platform.isIOS ? await getTemporaryDirectory() : await getApplicationCacheDirectory();
      final tmp = Directory('${base.path}${Platform.pathSeparator}updates');
      if (await tmp.exists()) await tmp.delete(recursive: true);
      await tmp.create(recursive: true);
      final name = Uri.parse(url).pathSegments.last;
      final file = File('${tmp.path}${Platform.pathSeparator}$name');
      final req = http.Request('GET', Uri.parse(url));
      // 1.78.0: Client wird wieder geschlossen (bis 1.77 blieb je Update eine Verbindung offen)
      final client = http.Client();
      final http.StreamedResponse res;
      try {
        res = await client.send(req).timeout(const Duration(seconds: 30));
      } catch (_) {
        client.close();
        rethrow;
      }
      if (res.statusCode != 200) {
        client.close();
        throw 'Download: HTTP ${res.statusCode}';
      }
      final total = res.contentLength ?? 0;
      var got = 0;
      final sink = file.openWrite();
      final started = DateTime.now();
      var last = DateTime(2000);
      UpdateProgress p() => UpdateProgress('laden', total > 0 ? got / total : 0,
          'Lade Version $version … ${(got / 1048576).toStringAsFixed(1)}${total > 0 ? ' / ${(total / 1048576).toStringAsFixed(1)}' : ''} MB',
          version: version, got: got, total: total, started: started);
      progress(p());
      final hashOut = _DigestSink();
      final hasher = sha256.startChunkedConversion(hashOut);
      try {
        // 1.78.0: hängt der Download (Funkloch, WLAN weg), bricht er nach 60 s ohne Daten ab statt ewig zu warten
        await for (final chunk in res.stream.timeout(const Duration(seconds: 60),
            onTimeout: (s) => s.addError(TimeoutException('Download hängt – seit 60 s keine Daten')))) {
          sink.add(chunk);
          hasher.add(chunk);
          got += chunk.length;
          // höchstens 8 Anzeigen pro Sekunde – ruhige Anzeige, wenig Arbeit
          final now = DateTime.now();
          if (now.difference(last).inMilliseconds >= 125) {
            last = now;
            progress(p());
          }
        }
      } finally {
        // Datei immer schließen (Windows sperrt sie sonst bis zum Programmende) und Verbindung freigeben
        await sink.close();
        client.close();
      }
      progress(p());
      hasher.close();
      if (total > 0 && got != total) throw 'Download unvollständig';
      if (sha256Hex != null && sha256Hex.isNotEmpty && hashOut.value.toString() != sha256Hex) {
        await file.delete();
        throw 'Prüfsumme stimmt nicht – Download verworfen';
      }
      String ready = file.path;
      if (!Platform.isAndroid) {
        progress(UpdateProgress('entpacken', 1, 'Entpacke …', version: version));
        final out = Directory('${tmp.path}${Platform.pathSeparator}neu');
        await out.create();
        if (Platform.isMacOS) {
          final r = await Process.run('ditto', ['-x', '-k', file.path, out.path]);
          if (r.exitCode != 0) throw 'Entpacken: ${r.stderr}';
          final app = out.listSync().whereType<Directory>().firstWhere((d) => d.path.endsWith('.app'), orElse: () => throw 'Kein App-Bundle im Paket');
          ready = app.path;
        } else if (Platform.isLinux) {
          final r = await Process.run('tar', ['-xzf', file.path, '-C', out.path]);
          if (r.exitCode != 0) throw 'Entpacken: ${r.stderr}';
          ready = Directory('${out.path}/n8-client').existsSync() ? '${out.path}/n8-client' : out.path;
        } else {
          await extractFileToDisk(file.path, out.path);
          ready = out.path;
          if (!File('$ready\\n8_client.exe').existsSync()) throw 'n8_client.exe fehlt im Paket';
        }
        await checkPackage(ready);
      }
      readyPath = ready;
      readyVersion = version;
      progress(UpdateProgress('bereit', 1, 'Version $version ist bereit zur Installation', version: version));
      return ready;
    } finally {
      busy = false;
    }
  }

  /// Passt das entpackte Paket zu diesem Rechner? Programmdatei vorhanden und für die eigene Prozessor-Architektur
  /// gebaut (ELF/PE-Kopf). Sonst wird das Update verworfen, bevor es irgendetwas ersetzt – ein ARM64-Programm auf
  /// einem x64-Rechner (oder umgekehrt) startet nicht.
  static Future<void> checkPackage(String dir) async {
    if (!Platform.isLinux && !Platform.isWindows) return;
    final exe = Platform.isWindows ? '$dir\\n8_client.exe' : '$dir/n8_client';
    if (!File(exe).existsSync()) throw 'Programmdatei fehlt im Paket – Update verworfen';
    final bin = await binaryArch(exe);
    final host = ReleaseInfo.hostArch();
    if (!archRunsOn(bin, host, windows: Platform.isWindows)) {
      throw 'Paket ist für ${bin ?? 'eine unbekannte Architektur'}, dieser Rechner ist $host – Update verworfen';
    }
  }

  /// Android: Prüfdaten der geladenen APK (Versionscode, Signierschlüssel im Vergleich zur installierten App).
  Future<ApkCheck?> apkCheck([String? path]) async {
    if (!Platform.isAndroid) return null;
    try {
      final m = await _sys.invokeMapMethod<String, dynamic>('apkInfo', {'path': path ?? readyPath ?? ''});
      return m == null ? null : ApkCheck(m);
    } catch (_) {
      return null;
    }
  }

  /// Android: APK zusätzlich unter „Downloads“ ablegen; Rückgabe: Anzeige-Pfad oder leer.
  Future<String> saveApkToDownloads() async {
    final p = readyPath;
    if (!Platform.isAndroid || p == null) return '';
    try {
      return await _sys.invokeMethod<String>('saveApkToDownloads', {'path': p}) ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> uninstallSelf() async {
    if (Platform.isAndroid) await _sys.invokeMethod('uninstallSelf');
  }

  /// Installiert das vorbereitete Update. Auf dem Desktop beendet sich der Client danach selbst und startet neu.
  /// Rückgabe: true, wenn das Programm jetzt beendet werden soll.
  Future<bool> install() async {
    final src = readyPath;
    if (src == null) throw 'Kein Update vorbereitet';
    // Paket-Installation: nie Dateien austauschen, die der System-Paketmanager verwaltet
    final pm = await detectSource();
    if (pm != null) throw 'Installiert über ${pm.hint.name} – Updates bringt die Paketverwaltung, nicht das Selbst-Update';
    if (Platform.isAndroid) {
      final chk = await apkCheck(src);
      if (chk != null && chk.ok && !chk.sameKey) throw KeyMismatch(chk);
      final ok = await _sys.invokeMethod<bool>('installApk', {'path': src}) ?? false;
      if (!ok) throw 'Installation bitte erlauben: „Apps aus dieser Quelle zulassen“ für den N8 Client aktivieren und erneut versuchen';
      return false;
    }
    final dst = installDir;
    final tmp = Directory(src).parent.parent.path;
    // Pfade landen in Installationsskripten: Zeichen, die dort etwas auslösen könnten, gar nicht erst zulassen
    if (!Platform.isWindows && [src, dst, tmp].any((p) => p.contains(RegExp(r'["`$\\]')))) {
      throw 'Installationspfad enthält Sonderzeichen (", `, \$ oder \\) – bitte manuell aktualisieren';
    }
    if (Platform.isWindows) {
      // Arbeitsskript: Dateien ersetzen, Download-Sperre entfernen, Rechte prüfen und korrigieren. Läuft ohne
      // Administratorrechte, wenn der Programmordner beschreibbar ist – sonst einmal mit UAC-Rückfrage; danach dürfen
      // alle Benutzer ändern, künftige Updates laufen ohne Rückfrage.
      final work = File('$tmp\\n8-update-work.ps1');
      await work.writeAsString('''
\$ErrorActionPreference = 'SilentlyContinue'
\$src = '${src.replaceAll("'", "''")}'
\$dst = '${dst.replaceAll("'", "''")}'
for (\$i = 0; \$i -lt 10; \$i++) {
  robocopy \$src \$dst /E /R:3 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
  if (\$LASTEXITCODE -lt 8) { break }
  Start-Sleep -Seconds 1
}
Get-ChildItem -LiteralPath \$dst -Recurse -File | Unblock-File
icacls \$dst /grant "\${env:USERNAME}:(OI)(CI)M" /T /C /Q | Out-Null
icacls \$dst /grant "*S-1-5-32-545:(OI)(CI)M" /T /C /Q | Out-Null
''');
      final writable = await installWritable();
      final script = File('$tmp\\n8-update.ps1');
      await script.writeAsString('''
\$ErrorActionPreference = 'SilentlyContinue'
Wait-Process -Id $pid -Timeout 60
Start-Sleep -Milliseconds 800
\$dst = '${dst.replaceAll("'", "''")}'
\$work = '${work.path.replaceAll("'", "''")}'
${writable ? '& powershell.exe -NoProfile -ExecutionPolicy Bypass -File \$work' : "Start-Process powershell.exe -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File',\"`\"\$work`\"\""}
# Startmenü-Verknüpfung (und vorhandene Desktop-Verknüpfung) mit Icon für den angemeldeten Benutzer
\$exe = Join-Path \$dst 'n8_client.exe'
\$sh = New-Object -ComObject WScript.Shell
\$links = @((Join-Path ([Environment]::GetFolderPath('Programs')) 'N8 Client.lnk'))
\$desk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'N8 Client.lnk'
if (Test-Path \$desk) { \$links += \$desk }
foreach (\$l in \$links) {
  \$s = \$sh.CreateShortcut(\$l); \$s.TargetPath = \$exe; \$s.WorkingDirectory = \$dst
  \$s.IconLocation = "\$exe,0"; \$s.Description = 'N8 Client – FRN'; \$s.Save()
}
Start-Process -FilePath \$exe -WorkingDirectory \$dst
''');
      await Process.start('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', script.path],
          mode: ProcessStartMode.detached);
      return true;
    }
    final script = File('$tmp/n8-update.sh');
    if (Platform.isMacOS) {
      // Arbeitsskript: ersetzen, Quarantäne entfernen, Rechte prüfen und korrigieren. Ist „Programme“ für den Benutzer
      // nicht beschreibbar (Standardbenutzer), einmal mit Administrator-Passwort – danach gehört die App dem Benutzer.
      final work = File('$tmp/n8-update-work.sh');
      final user = Platform.environment['USER'] ?? '';
      await work.writeAsString('''#!/bin/sh
rm -rf "$dst.alt"
mv "$dst" "$dst.alt" && ditto "$src" "$dst" && rm -rf "$dst.alt" || { rm -rf "$dst"; mv "$dst.alt" "$dst"; }
xattr -dr com.apple.quarantine "$dst" 2>/dev/null
[ "\$(id -u)" -eq 0 ] && [ -n "$user" ] && chown -R "$user" "$dst"
chmod -R u+rwX,go+rX "$dst"
chmod 755 "$dst/Contents/MacOS/"* 2>/dev/null
exit 0
''');
      await script.writeAsString('''#!/bin/sh
while kill -0 $pid 2>/dev/null; do sleep 0.5; done
sleep 0.5
if [ -w "\$(dirname "$dst")" ] && [ -w "$dst" ]; then
  /bin/sh "${work.path}"
else
  osascript -e 'do shell script "/bin/sh \\"${work.path}\\"" with administrator privileges'
fi
# Icon in Finder, Dock und Launchpad erneuern
touch "$dst"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$dst" 2>/dev/null
killall Dock 2>/dev/null
open "$dst"
''');
    } else {
      // Linux: Arbeitsskript ersetzt die Installation atomar – das neue Paket wird neben der alten Version vollständig
      // aufgebaut und geprüft (Programmdatei vorhanden, ausführbar, richtige Prozessor-Architektur), erst dann werden die
      // Ordner getauscht. Die bisherige Version bleibt als „<Ordner>.vorher“ liegen; der Starter (~/.local/bin/n8-client)
      // holt sie zurück, falls die neue nicht startet. Rechte werden geprüft und korrigiert, Startmenü und Icons
      // (GNOME, KDE, XFCE …) neu eingerichtet. Ist der Ordner nicht beschreibbar (z. B. /opt), läuft es über pkexec.
      await checkPackage(src);
      final want = ReleaseInfo.hostArch() == 'arm64' ? 'b7' : '3e'; // ELF e_machine: AArch64 bzw. x86-64
      final work = File('$tmp/n8-update-work.sh');
      await work.writeAsString('''#!/bin/sh
# N8 Client – Update: neue Version prüfen, atomar austauschen, Berechtigungen prüfen und korrigieren
set -u
src="$src"; dst="$dst"; want="$want"
elf() { [ "\$(head -c4 "\$1" 2>/dev/null | od -An -tx1 | tr -d ' \\n')" = 7f454c46 ] && od -An -tx1 -j18 -N1 "\$1" | tr -d ' \\n'; }
fix_rights() {
  find "\$1" -type d -exec chmod 755 {} +
  find "\$1" -type f -exec chmod 644 {} +
  chmod 755 "\$1/n8_client"
  [ -f "\$1/install.sh" ] && chmod 755 "\$1/install.sh"
  [ -f "\$1/n8-client-start.sh" ] && chmod 755 "\$1/n8-client-start.sh"
  find "\$1/lib" -name '*.so*' -exec chmod 755 {} +
  [ "\$(id -u)" -eq 0 ] && chown -R root:root "\$1"
  return 0
}
check() { [ -s "\$1/n8_client" ] && [ -x "\$1/n8_client" ] && [ -d "\$1/lib" ] && [ -d "\$1/data" ] && [ "\$(elf "\$1/n8_client")" = "\$want" ]; }
got="\$(elf "\$src/n8_client")"
if [ "\$got" != "\$want" ]; then
  echo "Abbruch: Paket hat die falsche Prozessor-Architektur (ELF \$got, erwartet \$want) – nichts ersetzt."
  exit 2
fi
echo "Berechtigungen prüfen und korrigieren …"
parent="\$(dirname "\$dst")"
if [ -w "\$parent" ]; then
  new="\$dst.neu"; old="\$dst.vorher"
  rm -rf "\$new"
  mkdir -p "\$new" && cp -r "\$src/." "\$new/" || { rm -rf "\$new"; echo "Abbruch: Kopieren fehlgeschlagen"; exit 1; }
  rm -f "\$new/n8-client.desktop"
  fix_rights "\$new"
  check "\$new" || { rm -rf "\$new"; echo "Abbruch: neue Version unvollständig – nichts ersetzt."; exit 1; }
  rm -rf "\$old"
  if mv "\$dst" "\$old" && mv "\$new" "\$dst"; then
    echo "Ausgetauscht, vorherige Version unter \$old"
  else
    [ -e "\$dst" ] || mv "\$old" "\$dst"
    rm -rf "\$new"
    echo "Abbruch: Austausch fehlgeschlagen – alte Version bleibt."
    exit 1
  fi
else
  # Elternordner nicht beschreibbar: Dateien wie bisher an Ort und Stelle ersetzen (Prüfung oben ist bereits erfolgt)
  rm -rf "\$dst/lib" "\$dst/data" "\$dst/icons"
  cp -r "\$src/lib" "\$src/data" "\$src/n8_client" "\$dst/" || exit 1
  [ -d "\$src/icons" ] && cp -r "\$src/icons" "\$dst/"
  for f in install.sh n8-client-start.sh de.dien8schicht.n8_client.desktop de.dien8schicht.n8_client.metainfo.xml n8-client.png; do
    [ -f "\$src/\$f" ] && cp "\$src/\$f" "\$dst/"
  done
  rm -f "\$dst/n8-client.desktop"
  fix_rights "\$dst"
fi
# Starter, Startmenü-Eintrag, Icon-Set (GNOME/KDE), AppStream und Caches – als root systemweit, sonst für den Benutzer
[ -x "\$dst/install.sh" ] && "\$dst/install.sh" --integrate
exit 0
''');
      await script.writeAsString('''#!/bin/sh
# N8 Client – Update starten, danach neu starten
LOG="$tmp/n8-update.log"
while kill -0 $pid 2>/dev/null; do sleep 0.5; done
sleep 0.5
if [ -w "$dst" ]; then
  /bin/sh "${work.path}" >"\$LOG" 2>&1
else
  pkexec /bin/sh "${work.path}" >"\$LOG" 2>&1
  # Menü-Caches auch für den Benutzer auffrischen (KDE: kbuildsycoca, GNOME: Desktop-Datenbank)
  [ -x "$dst/install.sh" ] && "$dst/install.sh" --refresh >>"\$LOG" 2>&1
fi
nohup "$dst/n8_client" >/dev/null 2>&1 &
''');
    }
    await Process.run('chmod', ['755', script.path]);
    await Process.start('/bin/sh', [script.path], mode: ProcessStartMode.detached);
    return true;
  }
}


/// Ergebnis der APK-Prüfung (Android).
class ApkCheck {
  final Map<String, dynamic> raw;
  ApkCheck(this.raw);
  bool get ok => raw['ok'] == true;
  bool get sameKey => raw['sameKey'] == true;
  String get ownSubject => '${raw['ownSubject'] ?? ''}';
  String get apkSubject => '${raw['apkSubject'] ?? ''}';
  bool get ownDebug => ownSubject.contains('Android Debug');
  bool get apkDebug => apkSubject.contains('Android Debug');
  String get ownCert => '${raw['ownCert'] ?? ''}';
  String get apkCert => '${raw['apkCert'] ?? ''}';
}

/// Die neue APK ist mit einem anderen Schlüssel signiert als die installierte App – Android lehnt das Update ab.
class KeyMismatch implements Exception {
  final ApkCheck check;
  KeyMismatch(this.check);
  @override
  String toString() => 'Signierschlüssel passt nicht';
}

class _DigestSink implements Sink<Digest> {
  Digest? value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}
