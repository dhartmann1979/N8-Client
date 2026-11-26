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
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

const MethodChannel _sys = MethodChannel('de.dien8schicht.n8/system');

class UpdateProgress {
  final String phase; // laden | entpacken | bereit | installieren | fehler
  final double fraction;
  final String text;
  const UpdateProgress(this.phase, this.fraction, this.text);
}

class SelfUpdater {
  String? readyPath; // heruntergeladenes und entpacktes Update
  String readyVersion = '';
  bool busy = false;

  static bool get supported => Platform.isWindows || Platform.isLinux || Platform.isMacOS || Platform.isAndroid;

  /// Ordner bzw. App-Bundle der laufenden Installation.
  static String get installDir {
    final exe = File(Platform.resolvedExecutable);
    if (Platform.isMacOS) return exe.parent.parent.parent.path; // …/N8 Client.app/Contents/MacOS/N8 Client
    return exe.parent.path;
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
  Future<String> download(String url, String version, void Function(UpdateProgress) progress) async {
    busy = true;
    try {
      final tmp = Directory('${(await getTemporaryDirectory()).path}${Platform.pathSeparator}updates');
      if (await tmp.exists()) await tmp.delete(recursive: true);
      await tmp.create(recursive: true);
      final name = Uri.parse(url).pathSegments.last;
      final file = File('${tmp.path}${Platform.pathSeparator}$name');
      final req = http.Request('GET', Uri.parse(url));
      final res = await http.Client().send(req).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw 'Download: HTTP ${res.statusCode}';
      final total = res.contentLength ?? 0;
      var got = 0;
      final sink = file.openWrite();
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) progress(UpdateProgress('laden', got / total, 'Lade Version $version … ${(got / 1048576).toStringAsFixed(1)} / ${(total / 1048576).toStringAsFixed(1)} MB'));
      }
      await sink.close();
      if (total > 0 && got != total) throw 'Download unvollständig';
      String ready = file.path;
      if (!Platform.isAndroid) {
        progress(UpdateProgress('entpacken', 1, 'Entpacke …'));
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
      }
      readyPath = ready;
      readyVersion = version;
      progress(UpdateProgress('bereit', 1, 'Version $version ist bereit zur Installation'));
      return ready;
    } finally {
      busy = false;
    }
  }

  /// Installiert das vorbereitete Update. Auf dem Desktop beendet sich der Client danach selbst und startet neu.
  /// Rückgabe: true, wenn das Programm jetzt beendet werden soll.
  Future<bool> install() async {
    final src = readyPath;
    if (src == null) throw 'Kein Update vorbereitet';
    if (Platform.isAndroid) {
      final ok = await _sys.invokeMethod<bool>('installApk', {'path': src}) ?? false;
      if (!ok) throw 'Installation bitte erlauben: „Apps aus dieser Quelle zulassen“ für den N8 Client aktivieren und erneut versuchen';
      return false;
    }
    final dst = installDir;
    final tmp = Directory(src).parent.parent.path;
    if (Platform.isWindows) {
      final script = File('$tmp\\n8-update.ps1');
      await script.writeAsString('''
\$ErrorActionPreference = 'SilentlyContinue'
Wait-Process -Id $pid -Timeout 60
Start-Sleep -Milliseconds 800
\$src = '${src.replaceAll("'", "''")}'
\$dst = '${dst.replaceAll("'", "''")}'
for (\$i = 0; \$i -lt 10; \$i++) {
  robocopy \$src \$dst /E /R:3 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
  if (\$LASTEXITCODE -lt 8) { break }
  Start-Sleep -Seconds 1
}
Start-Process -FilePath (Join-Path \$dst 'n8_client.exe') -WorkingDirectory \$dst
''');
      await Process.start('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', script.path],
          mode: ProcessStartMode.detached);
      return true;
    }
    final script = File('$tmp/n8-update.sh');
    if (Platform.isMacOS) {
      await script.writeAsString('''#!/bin/sh
while kill -0 $pid 2>/dev/null; do sleep 0.5; done
sleep 0.5
rm -rf "$dst.alt"
mv "$dst" "$dst.alt" && ditto "$src" "$dst" && rm -rf "$dst.alt" || { rm -rf "$dst"; mv "$dst.alt" "$dst"; }
xattr -dr com.apple.quarantine "$dst" 2>/dev/null
chmod -R u+rwX,go+rX "$dst"
open "$dst"
''');
    } else {
      await script.writeAsString('''#!/bin/sh
# N8 Client – Update: Dateien ersetzen, Berechtigungen prüfen und korrigieren, neu starten
while kill -0 $pid 2>/dev/null; do sleep 0.5; done
sleep 0.5
rm -rf "$dst/lib" "$dst/data" "$dst/icons"
cp -r "$src/lib" "$src/data" "$src/n8_client" "$dst/"
[ -d "$src/icons" ] && cp -r "$src/icons" "$dst/"
for f in install.sh de.dien8schicht.n8_client.desktop de.dien8schicht.n8_client.metainfo.xml; do
  [ -f "$src/\$f" ] && cp "$src/\$f" "$dst/"
done
rm -f "$dst/n8-client.desktop"
find "$dst" -type d -exec chmod 755 {} +
find "$dst" -type f -exec chmod 644 {} +
chmod 755 "$dst/n8_client" "$dst/install.sh" 2>/dev/null
find "$dst/lib" -name '*.so*' -exec chmod 755 {} +
# Startmenü-Eintrag und Icons für GNOME/KDE erneuern (nur bei Installation über install.sh)
if [ -x "$dst/install.sh" ] && { [ -f "\$HOME/.local/share/applications/n8-client.desktop" ] || [ -f "\$HOME/.local/share/applications/de.dien8schicht.n8_client.desktop" ]; }; then
  "$dst/install.sh" --integrate >/dev/null 2>&1
fi
nohup "$dst/n8_client" >/dev/null 2>&1 &
''');
    }
    await Process.run('chmod', ['755', script.path]);
    await Process.start('/bin/sh', [script.path], mode: ProcessStartMode.detached);
    return true;
  }
}
