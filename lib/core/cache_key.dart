// Schlüssel für den optional verschlüsselten Cache (System → Daten & Cache → Verschlüsselung).
// Liegt im Schlüsselbund des Systems (Android Keystore, iOS/macOS Keychain, Windows Credential Manager).
// Unter Linux (kein verlässlicher Secret Service) bzw. ohne Schlüsselbund in einer Datei neben dem Cache, die nur der
// eigene Benutzer lesen darf (0600). Geht der Schlüssel verloren, legt der Client den Cache einfach neu an.

import 'dart:io';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

class CacheKey {
  static const _store = FlutterSecureStorage();
  static const _name = 'cache.key';
  static bool get _useKeychain => !Platform.isLinux;

  /// Wo der Schlüssel liegt (für die Anzeige).
  static String get where => _useKeychain ? 'im Schlüsselbund des Systems' : 'in einer nur für dich lesbaren Datei im Datenordner';

  /// Zufälliges Salz (32 Byte, als 64 Hex-Zeichen) – daraus leitet SQLite3 Multiple Ciphers den Schlüssel ab.
  static String random() {
    final r = Random.secure();
    return [for (var i = 0; i < 32; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  }

  static Future<File> _file() async {
    final d = await getApplicationSupportDirectory();
    return File('${d.path}${Platform.pathSeparator}n8-cache.key');
  }

  static Future<String> read() async {
    if (_useKeychain) {
      try {
        final k = await _store.read(key: _name);
        if (k != null && k.isNotEmpty) return k;
      } catch (_) {}
    }
    try {
      final f = await _file();
      if (await f.exists()) return (await f.readAsString()).trim();
    } catch (_) {}
    return '';
  }

  /// Speichern; leer = löschen.
  static Future<void> write(String key) async {
    final f = await _file();
    if (key.isEmpty) {
      if (_useKeychain) {
        try {
          await _store.delete(key: _name);
        } catch (_) {}
      }
      try {
        if (await f.exists()) await f.delete();
      } catch (_) {}
      return;
    }
    if (_useKeychain) {
      try {
        await _store.write(key: _name, value: key);
        if (await f.exists()) await f.delete();
        return;
      } catch (_) {/* kein Schlüsselbund → Datei */}
    }
    await f.writeAsString(key, flush: true);
    if (!Platform.isWindows) {
      try {
        await Process.run('chmod', ['600', f.path]);
      } catch (_) {}
    }
  }
}
