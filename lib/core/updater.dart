// Update-Prüfung über die GitHub-Releases von dhartmann1979/N8-Client (stündlich zur vollen Stunde,
// wie in den übrigen N8-Systemen) – „Jetzt aktualisieren“ öffnet das passende Paket für die Plattform.

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

const String repoSlug = 'dhartmann1979/N8-Client';
const String repoUrl = 'https://github.com/$repoSlug';

class ReleaseInfo {
  final String version, name, body, htmlUrl;
  final Map<String, String> assets; // Dateiname -> Download-URL
  const ReleaseInfo(this.version, this.name, this.body, this.htmlUrl, this.assets);

  /// Passendes Paket für das laufende System.
  String? assetForPlatform() {
    String? find(bool Function(String n) f) {
      for (final e in assets.entries) {
        if (f(e.key.toLowerCase())) return e.value;
      }
      return null;
    }

    if (Platform.isWindows) return find((n) => n.contains('windows') && (n.endsWith('.exe') || n.endsWith('.zip')));
    if (Platform.isMacOS) return find((n) => n.contains('macos') && (n.endsWith('.dmg') || n.endsWith('.zip')));
    if (Platform.isLinux) return find((n) => n.contains('linux') && (n.endsWith('.appimage') || n.endsWith('.tar.gz')));
    if (Platform.isAndroid) return find((n) => n.endsWith('.apk'));
    return null; // iOS: über TestFlight/App Store bzw. eigenes Signieren
  }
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
  for (final a in (j['assets'] as List? ?? const [])) {
    if (a is Map) assets[a['name'].toString()] = a['browser_download_url'].toString();
  }
  return ReleaseInfo(
    (j['tag_name'] ?? '').toString().replaceFirst(RegExp(r'^v'), ''),
    (j['name'] ?? '').toString(),
    (j['body'] ?? '').toString(),
    (j['html_url'] ?? '$repoUrl/releases').toString(),
    assets,
  );
}
