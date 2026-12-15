// Protokoll und Absturzerkennung (Vorgabe für alle N8-Systeme: Abstürze erkennen, mit Fehlerlog festhalten,
// beim nächsten Start als Hinweis melden und den betroffenen Dienst automatisch neu starten).

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

class LogEntry {
  final DateTime time;
  final String level; // info | warn | error
  final String text;
  const LogEntry(this.time, this.level, this.text);
}

class AppLog extends ChangeNotifier {
  static final AppLog instance = AppLog._();
  AppLog._();

  final List<LogEntry> entries = [];
  File? _crashFile;

  Future<void> init() async {
    try {
      final dir = await getApplicationSupportDirectory();
      await dir.create(recursive: true);
      _crashFile = File('${dir.path}${Platform.pathSeparator}crash.log');
    } catch (_) {}
  }

  void add(String level, String text) {
    entries.add(LogEntry(DateTime.now(), level, text));
    if (entries.length > 500) entries.removeRange(0, entries.length - 500);
    if (kDebugMode) debugPrint('[$level] $text');
    notifyListeners();
  }

  void info(String t) => add('info', t);
  void warn(String t) => add('warn', t);
  void error(String t) => add('error', t);

  /// Absturz festhalten – wird beim nächsten Start angezeigt.
  void crash(Object error, StackTrace? stack) {
    // 1.37.0: Netzfehler eines bereits toten Sockets (z. B. errno 103 nach Display aus) sind kein Absturz – die
    // Verbindung baut sich selbst neu auf. Nur als Hinweis protokollieren, nicht als Absturzbericht.
    if (error is SocketException) {
      add('warn', 'Netzwerk: ${error.osError?.message ?? error.message}'
          '${error.osError != null ? ' (errno ${error.osError!.errorCode})' : ''} – Verbindung wird neu aufgebaut');
      return;
    }
    add('error', 'Absturz: $error');
    try {
      // 1.78.0: Absturzberichte begrenzen (eine Fehlerschleife schrieb sonst ohne Ende)
      final cf = _crashFile;
      if (cf != null && cf.existsSync() && cf.lengthSync() > 512 * 1024) return;
      _crashFile?.writeAsStringSync(
        '${DateTime.now().toIso8601String()}\n$error\n${stack ?? ''}\n\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {}
  }

  /// Gespeicherte Absturzberichte lesen (und danach als gemeldet markieren).
  Future<String?> takeCrashReport() async {
    final f = _crashFile;
    if (f == null || !await f.exists()) return null;
    final t = await f.readAsString();
    final old = File('${f.path}.gemeldet');
    try {
      // bereits gemeldete Berichte: nur die letzten ~256 KB behalten
      final prev = await old.exists() ? await old.readAsString() : '';
      final all = '$prev$t';
      await old.writeAsString(all.length > 262144 ? all.substring(all.length - 262144) : all);
      await f.delete();
    } catch (_) {}
    return t.trim().isEmpty ? null : t.trim();
  }

  String export() => entries
      .map((e) => '${e.time.toIso8601String().substring(0, 19).replaceFirst('T', ' ')} [${e.level}] ${e.text}')
      .join('\n');
}
