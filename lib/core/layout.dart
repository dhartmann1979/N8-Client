// Eigene Anordnung der Funk-Ansicht: Blöcke (Funkgerät, Anzeige, PTT, Chat, Stationen, Grafen …) in einem Raster
// von 12 Spalten × 24 Zeilen, das immer genau die verfügbare Fläche füllt – nichts blättert. Je Geräteklasse
// (Desktop, Tablet, Handy hochkant, Handy quer) ein eigenes Layout, dazu fertige Vorlagen und eigene gespeicherte.

import 'dart:convert';

import 'package:material_ui/material_ui.dart';

const kLayoutCols = 12;
const kLayoutRows = 24;

/// Geräteklassen mit eigenem Layout.
const layoutClasses = <(String, String, IconData)>[
  ('desktop', 'Desktop', Icons.desktop_windows_outlined),
  ('tablet', 'Tablet', Icons.tablet_mac_outlined),
  ('portrait', 'Handy hochkant', Icons.stay_current_portrait),
  ('landscape', 'Handy quer', Icons.stay_current_landscape),
];

String layoutClassName(String c) => layoutClasses.firstWhere((e) => e.$1 == c, orElse: () => layoutClasses.first).$2;

/// Bausteine der Funk-Ansicht.
class BlockKind {
  final String id, name, note;
  final IconData icon;
  final Color color; // Farbe in Vorschaubildern und im Bearbeiten-Modus
  final int minW, minH;
  const BlockKind(this.id, this.name, this.note, this.icon, this.color, this.minW, this.minH);
}

const blockKinds = <BlockKind>[
  BlockKind('radio', 'Funkgerät', 'Display mit Sprecher, LEDs, ZULETZT, Bluetooth und Statistik-Leiste', Icons.radio_outlined, Color(0xFF5AC8FA), 4, 6),
  BlockKind('stage', 'Anzeige mit PTT', 'Anzeige „Pegel live“ groß, PTT-Taste davor (mit BT-Taste: deren Zustand)', Icons.graphic_eq, Color(0xFFBF5AF2), 3, 6),
  BlockKind('viz', 'Anzeige', 'Wellenform, Spektrum, Wasserfall, VU-Meter oder Oszilloskop', Icons.equalizer, Color(0xFF64D2FF), 3, 3),
  BlockKind('ptt', 'PTT-Taste', 'Große Sendetaste mit Betriebsart und Hinweisen', Icons.mic_rounded, Color(0xFFFF2DD1), 2, 4),
  BlockKind('chat', 'Chat', 'Raum-Chat und private Nachrichten', Icons.forum_outlined, Color(0xFF30D158), 3, 6),
  BlockKind('stations', 'Räume & Stationen', 'Raum-Auswahl und Liste der Stationen', Icons.people_alt_outlined, Color(0xFFFFD60A), 3, 6),
  BlockKind('perf', 'Grafen', 'Ping, Jitter, Verlust, Qualität, Heute – so viele, wie Platz ist', Icons.insights_outlined, Color(0xFFFF9F0A), 3, 4),
  BlockKind('heard', 'Zuletzt gehört', 'Die letzten Sprecher mit Uhrzeit und Dauer', Icons.history, Color(0xFF8E8CF8), 3, 4),
  BlockKind('btkey', 'Bluetooth-Taste', 'Zustand, Akku, Signal und Tastendrücke der BT-PTT-Taste', Icons.bluetooth_connected, Color(0xFF0A84FF), 3, 2),
];

BlockKind blockKind(String id) => blockKinds.firstWhere((k) => k.id == id, orElse: () => blockKinds.first);

class LayoutBlock {
  final String id;
  int x, y, w, h;
  LayoutBlock(this.id, this.x, this.y, this.w, this.h);
  LayoutBlock copy() => LayoutBlock(id, x, y, w, h);
  Rect get rect => Rect.fromLTWH(x.toDouble(), y.toDouble(), w.toDouble(), h.toDouble());
  bool overlaps(LayoutBlock o) => x < o.x + o.w && o.x < x + w && y < o.y + o.h && o.y < y + h;
  bool get inBounds => x >= 0 && y >= 0 && x + w <= kLayoutCols && y + h <= kLayoutRows;
  List<int> toJson() => [x, y, w, h];
}

class FunkLayout {
  final List<LayoutBlock> blocks;
  FunkLayout(this.blocks);

  FunkLayout copy() => FunkLayout([for (final b in blocks) b.copy()]);
  bool has(String id) => blocks.any((b) => b.id == id);
  LayoutBlock? operator [](String id) => blocks.where((b) => b.id == id).firstOrNull;

  String encode() => jsonEncode({for (final b in blocks) b.id: b.toJson()});

  static FunkLayout? decode(String s) {
    if (s.trim().isEmpty) return null;
    try {
      final m = jsonDecode(s) as Map;
      final out = <LayoutBlock>[];
      for (final e in m.entries) {
        final id = '${e.key}';
        if (!blockKinds.any((k) => k.id == id)) continue;
        final l = (e.value as List).map((v) => (v as num).toInt()).toList();
        final b = LayoutBlock(id, l[0], l[1], l[2], l[3]);
        if (!b.inBounds || b.w < 1 || b.h < 1) continue;
        if (out.any((o) => o.overlaps(b))) continue;
        out.add(b);
      }
      return out.isEmpty ? null : FunkLayout(out);
    } catch (_) {
      return null;
    }
  }

  /// Block [id] gegen [other] austauschen: steht [other] schon in der Ansicht, tauschen beide die Plätze,
  /// sonst übernimmt [other] Platz und Größe von [id] (wächst bei Bedarf auf die Mindestgröße, wenn frei).
  FunkLayout exchange(String id, String other) {
    final next = copy();
    final a = next[id];
    if (a == null || id == other) return next;
    final b = next[other];
    if (b != null) {
      final (ax, ay, aw, ah) = (a.x, a.y, a.w, a.h);
      a
        ..x = b.x
        ..y = b.y
        ..w = b.w
        ..h = b.h;
      b
        ..x = ax
        ..y = ay
        ..w = aw
        ..h = ah;
      return next;
    }
    final k = blockKind(other);
    final n = LayoutBlock(other, a.x, a.y, a.w, a.h);
    next.blocks.remove(a);
    final grown = LayoutBlock(other, n.x, n.y, n.w < k.minW ? k.minW : n.w, n.h < k.minH ? k.minH : n.h);
    final fits = grown.inBounds && !next.blocks.any(grown.overlaps);
    next.blocks.add(fits ? grown : n);
    return next;
  }

  /// Freien Platz für einen neuen Block suchen: erst die Mindestgröße, dann so groß wie möglich ausdehnen.
  LayoutBlock? place(String id) {
    final k = blockKind(id);
    for (var y = 0; y + k.minH <= kLayoutRows; y++) {
      for (var x = 0; x + k.minW <= kLayoutCols; x++) {
        final b = LayoutBlock(id, x, y, k.minW, k.minH);
        if (blocks.any(b.overlaps)) continue;
        // nach rechts und unten wachsen, solange frei
        while (b.x + b.w < kLayoutCols && !blocks.any((o) => (LayoutBlock(id, b.x, b.y, b.w + 1, b.h)).overlaps(o))) {
          b.w++;
        }
        while (b.y + b.h < kLayoutRows && !blocks.any((o) => (LayoutBlock(id, b.x, b.y, b.w, b.h + 1)).overlaps(o))) {
          b.h++;
        }
        return b;
      }
    }
    return null;
  }
}

FunkLayout _l(Map<String, List<int>> m) => FunkLayout([for (final e in m.entries) LayoutBlock(e.key, e.value[0], e.value[1], e.value[2], e.value[3])]);

/// Vorlage: Name, Beschreibung, Layout.
class LayoutPreset {
  final String id, name, note;
  final FunkLayout layout;
  const LayoutPreset(this.id, this.name, this.note, this.layout);
}

/// Fertige Vorlagen je Geräteklasse – die erste ist der Standard.
List<LayoutPreset> layoutPresets(String cls) => switch (cls) {
  'tablet' => [
    LayoutPreset(
      'standard',
      'Standard',
      'Funkgerät und Anzeige mit PTT links, Chat rechts',
      _l({
        'radio': [0, 0, 7, 10],
        'stage': [0, 10, 7, 14],
        'chat': [7, 0, 5, 24],
      }),
    ),
    LayoutPreset(
      'cockpit',
      'Cockpit',
      'Mit Grafen neben der Anzeige – alles im Blick',
      _l({
        'radio': [0, 0, 7, 10],
        'stage': [0, 10, 4, 14],
        'perf': [4, 10, 3, 14],
        'chat': [7, 0, 5, 24],
      }),
    ),
    LayoutPreset(
      'stationen',
      'Stationen',
      'Räume und Stationen links, Funkgerät rechts',
      _l({
        'stations': [0, 0, 4, 24],
        'radio': [4, 0, 8, 10],
        'stage': [4, 10, 8, 14],
      }),
    ),
    LayoutPreset(
      'breit',
      'Breit',
      'Funkgerät über die ganze Breite, darunter Anzeige und Chat',
      _l({
        'radio': [0, 0, 12, 10],
        'stage': [0, 10, 6, 14],
        'chat': [6, 10, 6, 14],
      }),
    ),
    LayoutPreset(
      'klassisch',
      'Klassisch',
      'Wie früher: Funkgerät, runde PTT-Taste, Chat',
      _l({
        'radio': [0, 0, 7, 12],
        'ptt': [0, 12, 7, 12],
        'chat': [7, 0, 5, 24],
      }),
    ),
  ],
  'portrait' => [
    LayoutPreset(
      'standard',
      'Standard',
      'Funkgerät oben, darunter die Anzeige mit der PTT-Taste davor',
      _l({
        'radio': [0, 0, 12, 9],
        'stage': [0, 9, 12, 15],
      }),
    ),
    LayoutPreset(
      'cockpit',
      'Cockpit',
      'Funkgerät, Anzeige mit PTT und Grafen',
      _l({
        'radio': [0, 0, 12, 9],
        'stage': [0, 9, 12, 9],
        'perf': [0, 18, 12, 6],
      }),
    ),
    LayoutPreset(
      'chat',
      'Chat-Funk',
      'Chat direkt in der Funk-Ansicht, PTT unten',
      _l({
        'radio': [0, 0, 12, 9],
        'chat': [0, 9, 12, 9],
        'ptt': [0, 18, 12, 6],
      }),
    ),
    LayoutPreset(
      'getrennt',
      'Getrennt',
      'Anzeige und PTT-Taste als eigene Blöcke',
      _l({
        'radio': [0, 0, 12, 9],
        'viz': [0, 9, 12, 7],
        'ptt': [0, 16, 12, 8],
      }),
    ),
    LayoutPreset(
      'hoerer',
      'Hörer',
      'Zum Zuhören: Funkgerät, zuletzt gehört und große Anzeige',
      _l({
        'radio': [0, 0, 12, 9],
        'heard': [0, 9, 12, 6],
        'stage': [0, 15, 12, 9],
      }),
    ),
  ],
  'landscape' => [
    LayoutPreset(
      'standard',
      'Standard',
      'Funkgerät links, Anzeige mit PTT rechts',
      _l({
        'radio': [0, 0, 7, 24],
        'stage': [7, 0, 5, 24],
      }),
    ),
    LayoutPreset(
      'cockpit',
      'Cockpit',
      'Funkgerät, Anzeige mit PTT und Grafen',
      _l({
        'radio': [0, 0, 6, 24],
        'stage': [6, 0, 6, 14],
        'perf': [6, 14, 6, 10],
      }),
    ),
    LayoutPreset(
      'chat',
      'Chat-Funk',
      'Funkgerät, Chat und Anzeige mit PTT nebeneinander',
      _l({
        'radio': [0, 0, 4, 24],
        'chat': [4, 0, 4, 24],
        'stage': [8, 0, 4, 24],
      }),
    ),
    LayoutPreset(
      'getrennt',
      'Getrennt',
      'Anzeige oben, PTT-Taste darunter',
      _l({
        'radio': [0, 0, 6, 24],
        'viz': [6, 0, 6, 12],
        'ptt': [6, 12, 6, 12],
      }),
    ),
  ],
  _ => [
    LayoutPreset(
      'standard',
      'Standard',
      'Stationen, Funkgerät mit PTT-Taste, Chat – drei gleich hohe Spalten',
      _l({
        'stations': [0, 0, 3, 24],
        'radio': [3, 0, 6, 11],
        'ptt': [3, 11, 6, 13],
        'chat': [9, 0, 3, 24],
      }),
    ),
    LayoutPreset(
      'buehne',
      'Bühne',
      'Wie Standard, aber die Anzeige groß hinter der PTT-Taste',
      _l({
        'stations': [0, 0, 3, 24],
        'radio': [3, 0, 6, 10],
        'stage': [3, 10, 6, 14],
        'chat': [9, 0, 3, 24],
      }),
    ),
    LayoutPreset(
      'cockpit',
      'Cockpit',
      'Anzeige mit PTT und Grafen nebeneinander',
      _l({
        'stations': [0, 0, 3, 24],
        'radio': [3, 0, 6, 10],
        'stage': [3, 10, 3, 14],
        'perf': [6, 10, 3, 14],
        'chat': [9, 0, 3, 24],
      }),
    ),
    LayoutPreset(
      'leitstelle',
      'Leitstelle',
      'Alles auf einen Blick: Stationen, zuletzt gehört, Anzeige, PTT, Chat',
      _l({
        'stations': [0, 0, 3, 15],
        'heard': [0, 15, 3, 9],
        'radio': [3, 0, 6, 10],
        'viz': [3, 10, 6, 7],
        'ptt': [3, 17, 6, 7],
        'chat': [9, 0, 3, 24],
      }),
    ),
    LayoutPreset(
      'gross',
      'Großes Funkgerät',
      'Funkgerät und Anzeige groß, Chat rechts – ohne Stationsliste',
      _l({
        'radio': [0, 0, 8, 11],
        'stage': [0, 11, 8, 13],
        'chat': [8, 0, 4, 24],
      }),
    ),
  ],
};

FunkLayout defaultLayout(String cls) => layoutPresets(cls).first.layout.copy();
