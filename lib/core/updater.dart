// Update-Prüfung über die GitHub-Releases von dhartmann1979/N8-Client (stündlich zur vollen Stunde,
// wie in den übrigen N8-Systemen) – „Jetzt aktualisieren“ öffnet das passende Paket für die Plattform.

import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:http/http.dart' as http;

const String repoSlug = 'dhartmann1979/N8-Client';
const String repoUrl = 'https://github.com/$repoSlug';

class ReleaseInfo {
  final String version, name, body, htmlUrl;
  final Map<String, String> assets; // Dateiname -> Download-URL
  final Map<String, String> digests; // Download-URL -> SHA-256 (hex), soweit GitHub sie liefert
  final Map<String, int> sizes; // Download-URL -> Größe in Bytes (für die Rückfrage über Mobilfunk)
  const ReleaseInfo(this.version, this.name, this.body, this.htmlUrl, this.assets, [this.digests = const {}, this.sizes = const {}]);

  /// Passendes Paket für das laufende System und seine Prozessor-Architektur ([arch]: `x64` oder `arm64`,
  /// Standard: die des laufenden Programms). Linux und Windows gibt es seit 1.30.0 für x64 und ARM64 –
  /// ein ARM64-Linux bekommt nie das x64-Paket (es liefe dort nicht) und umgekehrt. Windows auf ARM64 nimmt notfalls
  /// das x64-Paket (läuft in der Emulation), bis ein Release ein eigenes ARM64-Paket hat.
  ///
  /// Seit 1.31.0 heißen die ARM64-Pakete `…-arm64-linux.tgz` und `…-arm64-win.zip`: Clients bis 1.29 kennen keine
  /// Architekturen und nahmen das erste Paket mit „linux“/„windows“ im Namen – das war in 1.30.0 das ARM64-Paket.
  /// Die neuen Namen passen nicht mehr in deren Suchmuster, so finden alte x64-Clients wieder ihr x64-Paket.
  /// Die alten Namen (`linux-arm64.tar.gz`, `windows-arm64.zip`) werden weiter erkannt.
  String? assetForPlatform({String? arch}) {
    final a = arch ?? hostArch();
    String? find(bool Function(String n) f) {
      for (final e in assets.entries) {
        if (f(e.key.toLowerCase())) return e.value;
      }
      return null;
    }

    bool isArm(String n) => n.contains('-arm64') || n.contains('aarch64');
    bool forArch(String n) => a == 'arm64' ? isArm(n) : !isArm(n);
    if (Platform.isWindows || _os == 'windows') {
      bool win(String n) => (n.contains('windows') || n.contains('-win.')) && (n.endsWith('.exe') || n.endsWith('.zip'));
      return find((n) => win(n) && forArch(n)) ?? (a == 'arm64' ? find((n) => win(n) && !isArm(n)) : null);
    }
    if (Platform.isMacOS) return find((n) => n.contains('macos') && (n.endsWith('.dmg') || n.endsWith('.zip')));
    if (Platform.isLinux || _os == 'linux') {
      return find((n) =>
          n.contains('linux') && (n.endsWith('.appimage') || n.endsWith('.tar.gz') || n.endsWith('.tgz')) && forArch(n));
    }
    if (Platform.isAndroid) return find((n) => n.endsWith('.apk'));
    return null; // iOS: über TestFlight/App Store bzw. eigenes Signieren
  }

  /// Nur für Tests: tut so, als liefe das Programm unter diesem System (`linux`, `windows`).
  static String? debugOs;
  static String? get _os => debugOs;

  /// Prozessor-Architektur des laufenden Programms: `arm64` (Raspberry Pi 4/5, Apple Silicon, Snapdragon-Notebooks …) oder `x64`.
  static String hostArch() => switch (Abi.current()) {
        Abi.linuxArm64 || Abi.windowsArm64 || Abi.macosArm64 || Abi.androidArm64 => 'arm64',
        _ => 'x64',
      };
}

/// Vergleicht „1.2.3“-Versionen; >0 wenn a neuer als b.
int compareVersions(String a, String b) {
  List<int> p(String v) => v.replaceFirst(RegExp(r'^v'), '').split(RegExp(r'[.+-]')).map((e) => int.tryParse(e) ?? 0).toList();
  final x = p(a), y = p(b);
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d;
  }
  return 0;
}

Future<ReleaseInfo?> fetchLatestRelease() async {
  final r = await http
      .get(Uri.parse('https://api.github.com/repos/$repoSlug/releases/latest'), headers: {'Accept': 'application/vnd.github+json'})
      .timeout(const Duration(seconds: 15));
  if (r.statusCode != 200) return null;
  final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  final assets = <String, String>{};
  final digests = <String, String>{};
  final sizes = <String, int>{};
  for (final a in (j['assets'] as List? ?? const [])) {
    if (a is! Map) continue;
    final url = a['browser_download_url'].toString();
    // nur Pakete aus diesem Repository über HTTPS von GitHub
    if (!isTrustedDownload(url)) continue;
    assets[a['name'].toString()] = url;
    final d = '${a['digest'] ?? ''}';
    if (d.startsWith('sha256:')) digests[url] = d.substring(7).toLowerCase();
    final n = a['size'];
    if (n is num && n > 0) sizes[url] = n.toInt();
  }
  return ReleaseInfo(
    (j['tag_name'] ?? '').toString().replaceFirst(RegExp(r'^v'), ''),
    (j['name'] ?? '').toString(),
    (j['body'] ?? '').toString(),
    (j['html_url'] ?? '$repoUrl/releases').toString(),
    assets,
    digests,
    sizes,
  );
}

/// Download-Adresse eines Release-Pakets dieses Repositorys (HTTPS, github.com)?
bool isTrustedDownload(String url) {
  final u = Uri.tryParse(url);
  return u != null && u.scheme == 'https' && u.host == 'github.com' && u.path.startsWith('/$repoSlug/releases/download/');
}
