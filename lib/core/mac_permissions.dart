// macOS und iOS: Mikrofon-Freigabe über den eigenen Kanal (AVFoundation). permission_handler hat für macOS keine Umsetzung –
// die Abfrage lief deshalb ins Leere, der Client öffnete das Mikrofon nie und macOS fragte nie nach der Freigabe.

import 'dart:io';

import 'package:flutter/services.dart';

class MacMic {
  static const _ch = MethodChannel('de.dien8schicht.n8/system');

  static bool get supported => Platform.isMacOS || Platform.isIOS;

  /// granted · denied · restricted · notDetermined · unknown
  static Future<String> status() async {
    try {
      return await _ch.invokeMethod<String>('micStatus') ?? 'unknown';
    } catch (_) {
      return 'unknown';
    }
  }

  /// Fragt nach der Freigabe (System-Dialog beim ersten Mal). true = freigegeben.
  static Future<bool> request() async {
    try {
      return await _ch.invokeMethod<bool>('requestMic') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Öffnet Systemeinstellungen → Datenschutz & Sicherheit → Mikrofon (bzw. Bluetooth).
  static Future<void> openSettings({String kind = 'mic'}) async {
    try {
      await _ch.invokeMethod('openPrivacy', {'kind': kind});
    } catch (_) {}
  }

  static String describe(String s) => switch (s) {
        'granted' => 'freigegeben',
        'denied' => 'abgelehnt – in den Systemeinstellungen unter Datenschutz & Sicherheit → Mikrofon „N8 Client“ einschalten',
        'restricted' => 'durch eine Richtlinie gesperrt (Geräteverwaltung)',
        'notDetermined' => 'noch nicht gefragt – „Prüfen und korrigieren“ zeigt den Freigabe-Dialog',
        _ => 'unbekannt',
      };
}
