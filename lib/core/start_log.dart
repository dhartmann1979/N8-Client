// 1.54.0: Startschritte der Dart-Seite festhalten und einen missglückten Start sichtbar machen.
//
// Unter Windows schreibt das Programm selbst (windows/runner/start_diag.cpp) bei jedem Start
// %APPDATA%\Die N8schicht\N8 Client\start.log – Windows-Version, Prozessor, geladene C++-Laufzeit, Intelligente
// App-Steuerung, Download-Sperre. Hier hängt die Dart-Seite ihre Schritte an. Scheitert der Start der App
// (AppController.init wirft oder hängt), zeigt [StartErrorApp] den Grund, statt unsichtbar im Hintergrund zu bleiben.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

class StartLog {
  StartLog._();

  static File? _file;

  /// Pfad von start.log (nur Windows, sonst leer).
  static String path = '';

  /// Einen Schritt anhängen. Nur Windows – andere Systeme haben ihr Protokoll im Terminal bzw. Logcat.
  static Future<void> step(String text) async {
    if (!Platform.isWindows) return;
    try {
      if (_file == null) {
        final dir = await getApplicationSupportDirectory();
        await dir.create(recursive: true);
        _file = File('${dir.path}${Platform.pathSeparator}start.log');
        path = _file!.path;
      }
      await _file!.writeAsString('${stamp(DateTime.now())} Dart: $text\r\n', mode: FileMode.append, flush: true);
    } catch (_) {}
  }

  /// Uhrzeit wie im Protokoll des Programms (hh:mm:ss.mmm).
  static String stamp(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}.${t.millisecond.toString().padLeft(3, '0')}';
  }

  /// Text für die Fehlerseite: was passiert ist und wo das Protokoll liegt.
  static String report(Object error, StackTrace? stack) {
    final b = StringBuffer()
      ..writeln('N8 Client – Startfehler')
      ..writeln('System: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}')
      ..writeln('Fehler: $error');
    if (path.isNotEmpty) b.writeln('Startprotokoll: $path');
    if (stack != null) b.writeln('\n$stack');
    return b.toString().trim();
  }
}

/// Ersatzoberfläche, wenn der Start der App scheitert – statt eines unsichtbaren Prozesses.
class StartErrorApp extends StatelessWidget {
  final String report;
  const StartErrorApp(this.report, {super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'N8 Client',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, colorSchemeSeed: const Color(0xFFE0A030)),
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Der N8 Client konnte nicht starten',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                const Text('Bitte den folgenden Bericht kopieren und an die N8schicht schicken.'),
                const SizedBox(height: 16),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1C1C22),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(report, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Builder(
                  builder: (context) => FilledButton.icon(
                    icon: const Icon(Icons.copy),
                    label: const Text('Bericht kopieren'),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: report));
                      ScaffoldMessenger.maybeOf(context)
                          ?.showSnackBar(const SnackBar(content: Text('Bericht kopiert')));
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
