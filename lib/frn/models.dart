// Datenmodelle des FRN-Protokolls.

final RegExp _tagRe = RegExp(r'<(\w+)>(.*?)</\1>');

Map<String, String> parseTags(String line) {
  final out = <String, String>{};
  for (final m in _tagRe.allMatches(line)) {
    out[m.group(1)!] = m.group(2)!;
  }
  return out;
}

String stripHtml(String s) => s.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n').replaceAll(RegExp(r'<[^>]+>'), '').trim();

const Map<String, String> clientTypes = {'0': 'Crosslink', '1': 'Gateway', '2': 'PC Only'};

/// Eine Station in der Client-Liste des Raums.
class FrnStation {
  final int index; // 1-basiert, so wie der Server Sprecher kennzeichnet
  final String callsign, name, city, country, band, type, status, id, ip, description;
  final bool muted;
  const FrnStation({
    required this.index,
    required this.callsign,
    required this.name,
    required this.city,
    required this.country,
    required this.band,
    required this.type,
    required this.status,
    required this.muted,
    required this.id,
    required this.ip,
    required this.description,
  });

  factory FrnStation.parse(int index, String line) {
    final t = parseTags(line);
    final on = t['ON'] ?? '';
    final i = on.indexOf(',');
    return FrnStation(
      index: index,
      callsign: (i >= 0 ? on.substring(0, i) : on).trim(),
      name: i >= 0 ? on.substring(i + 1).trim() : '',
      city: t['CT'] ?? '',
      country: t['NN'] ?? '',
      band: t['BC'] ?? '',
      type: clientTypes[t['CL'] ?? ''] ?? (t['CL'] ?? ''),
      status: t['S'] ?? '0',
      muted: (t['M'] ?? '') == '1',
      id: t['ID'] ?? '',
      ip: t['IP'] ?? '',
      description: t['DS'] ?? '',
    );
  }

  /// Kennung für Moderationsbefehle (MC/UM/BC/UC/AA/DA): laut Protokoll das Feld `<ID>` der Client-Liste.
  String get modId => id.isNotEmpty ? id : ip;

  String get initials {
    final c = callsign.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    if (c.length >= 2) return c.substring(0, 2).toUpperCase();
    return (c.isEmpty ? '?' : c).toUpperCase();
  }

  String get statusLabel => switch (status) {
        '1' => 'nicht verfügbar',
        '2' => 'abwesend',
        _ => 'verfügbar',
      };

  String get label => name.isEmpty ? callsign : '$callsign · $name';
}

enum ChatKind { public, private, system, own }

class ChatMessage {
  final DateTime time;
  final String room;
  final String fromId;
  final String from;
  final String text;
  final ChatKind kind;
  final String? toId; // private eigene Nachricht an
  const ChatMessage({
    required this.time,
    required this.room,
    required this.fromId,
    required this.from,
    required this.text,
    required this.kind,
    this.toId,
  });
}

/// Eintrag einer Moderationsliste (Admins, Zugang, Sperren, Stumm).
class FrnListEntry {
  final Map<String, String> tags;
  final String raw;
  const FrnListEntry(this.tags, this.raw);
  String get title {
    final on = tags['ON'] ?? tags['OperatorName'] ?? '';
    if (on.isNotEmpty) return on;
    return tags['EA'] ?? stripHtml(raw);
  }

  /// Kennung für UC/UM/DA – wie bei der Client-Liste `<ID>`, ersatzweise `<IP>`.
  String get id => _nz(tags['ID']) ?? _nz(tags['IP']) ?? '';
  String get email => _nz(tags['EA']) ?? _nz(tags['EMailAddress']) ?? '';
  /// Rufzeichen aus `<ON>` („DL1AAA, Anke“ → „DL1AAA“), leer wenn unbekannt.
  String get callsign {
    final on = tags['ON'] ?? tags['OperatorName'] ?? '';
    final i = on.indexOf(',');
    return (i >= 0 ? on.substring(0, i) : on).trim().toUpperCase();
  }
  static String? _nz(String? s) => s == null || s.trim().isEmpty ? null : s.trim();
  String get subtitle => [tags['CT'], tags['NN'], tags['BC'], tags['EA']].where((e) => e != null && e.isNotEmpty).join(' · ');
}

/// Ein laufender oder letzter Sprecher.
class Talker {
  final FrnStation? station;
  final int index;
  final DateTime start;
  const Talker(this.station, this.index, this.start);
  String get callsign => station?.callsign ?? '#$index';
  String get name => station?.name ?? '';
}

class HeardEntry {
  final String callsign, name, city;
  final DateTime start;
  Duration duration;
  HeardEntry(this.callsign, this.name, this.city, this.start, this.duration);
}
