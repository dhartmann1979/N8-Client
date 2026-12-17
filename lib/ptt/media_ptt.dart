// 1.81.0: PTT über Medientasten von Bluetooth-Headsets und -Lautsprechermikrofonen (Android, AVRCP).
//
// Viele Bluetooth-Headsets schicken beim Druck auf ihre Taste sofort „gedrückt“ UND „losgelassen“ – halten lässt sich
// so eine Taste nicht. Andere (Tastatur-artige Bluetooth-Knöpfe) melden das Loslassen erst beim echten Loslassen.
// Regel: Druck startet bzw. beendet das Senden (umschalten). Kommt das Loslassen erst nach [holdAfter], war es ein
// echtes Halten – dann endet das Senden beim Loslassen.

/// Was nach einer Medientaste passieren soll.
enum MediaPttAction { none, start, stop }

/// Medientasten-Logik ohne Seiteneffekte (testbar).
class MediaPttLogic {
  /// Ab dieser Haltedauer gilt „losgelassen“ als Ende des Sendens.
  static const holdAfter = Duration(milliseconds: 600);

  DateTime? _startedAt;

  /// [down] = Taste gedrückt (true) bzw. losgelassen (false), [txActive] = sendet gerade (egal über welchen Weg).
  MediaPttAction onKey(bool down, bool txActive, DateTime now) {
    if (down) {
      if (txActive) {
        _startedAt = null;
        return MediaPttAction.stop;
      }
      _startedAt = now;
      return MediaPttAction.start;
    }
    final started = _startedAt;
    _startedAt = null;
    if (started != null && txActive && now.difference(started) >= holdAfter) return MediaPttAction.stop;
    return MediaPttAction.none;
  }

  void reset() => _startedAt = null;
}

/// Android-Keycodes der Medientasten (so meldet sie die Mediensitzung).
const mediaKeyCodes = {79, 85, 86, 87, 88, 89, 90, 126, 127, 130};

/// Lesbarer Name einer Medientaste für Hinweise und Protokoll; null = keine Medientaste.
String? mediaKeyName(int code) => switch (code) {
  79 => 'Headset-Taste',
  85 => 'Play/Pause',
  126 => 'Play',
  127 => 'Pause',
  86 => 'Stopp',
  87 => 'Weiter',
  88 => 'Zurück',
  89 => 'Zurückspulen',
  90 => 'Vorspulen',
  130 => 'Aufnahme',
  _ => null,
};
