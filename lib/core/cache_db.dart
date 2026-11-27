// Lokaler Cache in SQLite: gehörte Stationen, Durchgänge (Statistik übersteht Neustarts), Chat-Verlauf,
// Avatare und die Stammdaten von FreeRadioID.net. Alles lässt sich unter System → Daten & Cache löschen.

import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../frn/models.dart';
import 'stats.dart';

class CacheStats {
  final int stations, calls, chat, avatars, frid, bytes;
  const CacheStats(this.stations, this.calls, this.chat, this.avatars, this.frid, this.bytes);
}

class FridEntry {
  final String callsign, fname, city, country;
  final int dmrId;
  const FridEntry(this.callsign, this.dmrId, this.fname, this.city, this.country);
}

class CacheDb {
  Database? _db;
  String path = '';
  String error = '';

  bool get ready => _db != null;

  Future<void> open() async {
    try {
      final dir = await getApplicationSupportDirectory();
      await dir.create(recursive: true);
      path = '${dir.path}${Platform.pathSeparator}n8-cache.sqlite';
      final db = sqlite3.open(path);
      db.execute('PRAGMA journal_mode=WAL');
      db.execute('PRAGMA synchronous=NORMAL');
      db.execute('''
        CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT);
        CREATE TABLE IF NOT EXISTS stations (
          callsign TEXT PRIMARY KEY, name TEXT, city TEXT, band TEXT, type TEXT, last_seen INTEGER, seen INTEGER DEFAULT 1);
        CREATE TABLE IF NOT EXISTS calls (
          id INTEGER PRIMARY KEY AUTOINCREMENT, callsign TEXT, name TEXT, city TEXT, band TEXT, tx INTEGER, start INTEGER,
          dur_ms INTEGER, packets INTEGER, expected INTEGER, loss REAL, jitter REAL, avg REAL, peak REAL, clip REAL);
        CREATE INDEX IF NOT EXISTS calls_start ON calls(start);
        CREATE TABLE IF NOT EXISTS chat (
          id INTEGER PRIMARY KEY AUTOINCREMENT, chat_key TEXT, time INTEGER, room TEXT, from_id TEXT, sender TEXT,
          text TEXT, kind INTEGER, to_id TEXT);
        CREATE INDEX IF NOT EXISTS chat_key_time ON chat(chat_key, time);
        CREATE TABLE IF NOT EXISTS avatars (callsign TEXT PRIMARY KEY, data BLOB, fetched INTEGER, ok INTEGER);
        CREATE TABLE IF NOT EXISTS frid (callsign TEXT PRIMARY KEY, dmr_id INTEGER, fname TEXT, city TEXT, country TEXT);
      ''');
      _db = db;
      error = '';
    } catch (e) {
      error = '$e';
      _db = null;
    }
  }

  void close() {
    try {
      _db?.close();
    } catch (_) {}
    _db = null;
  }

  T _run<T>(T Function(Database db) f, T fallback) {
    final db = _db;
    if (db == null) return fallback;
    try {
      return f(db);
    } catch (e) {
      error = '$e';
      return fallback;
    }
  }

  // ------------------------------------------------------------ Meta
  String meta(String key) => _run((db) {
        final r = db.select('SELECT value FROM meta WHERE key = ?', [key]);
        return r.isEmpty ? '' : '${r.first['value'] ?? ''}';
      }, '');

  void setMeta(String key, String value) =>
      _run((db) => db.execute('INSERT INTO meta(key, value) VALUES(?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value', [key, value]), null);

  // ------------------------------------------------------------ Stationen
  void upsertStations(Iterable<FrnStation> list) => _run((db) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final st = db.prepare('''
          INSERT INTO stations(callsign, name, city, band, type, last_seen) VALUES(?, ?, ?, ?, ?, ?)
          ON CONFLICT(callsign) DO UPDATE SET name = excluded.name, city = excluded.city, band = excluded.band,
            type = excluded.type, last_seen = excluded.last_seen, seen = seen + 1''');
        db.execute('BEGIN');
        for (final s in list) {
          if (s.callsign.isEmpty) continue;
          st.execute([s.callsign.toUpperCase(), s.name, s.city, s.band, s.type, now]);
        }
        db.execute('COMMIT');
        st.close();
      }, null);

  // ------------------------------------------------------------ Durchgänge
  void addCall(CallRecord c) => _run(
      (db) => db.execute(
            'INSERT INTO calls(callsign, name, city, band, tx, start, dur_ms, packets, expected, loss, jitter, avg, peak, clip) '
            'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            [
              c.callsign, c.name, c.city, c.band, c.tx ? 1 : 0, c.start.millisecondsSinceEpoch, c.duration.inMilliseconds,
              c.packets, c.expected, c.lossPct, c.jitterMs, c.avgDb, c.peakDb, c.clipPct,
            ],
          ),
      null);

  List<CallRecord> callsSince(DateTime t) => _run((db) {
        final r = db.select('SELECT * FROM calls WHERE start >= ? ORDER BY start', [t.millisecondsSinceEpoch]);
        return [
          for (final x in r)
            CallRecord(
              callsign: '${x['callsign'] ?? ''}',
              name: '${x['name'] ?? ''}',
              city: '${x['city'] ?? ''}',
              band: '${x['band'] ?? ''}',
              tx: x['tx'] == 1,
              start: DateTime.fromMillisecondsSinceEpoch(x['start'] as int),
              duration: Duration(milliseconds: (x['dur_ms'] as int?) ?? 0),
              packets: (x['packets'] as int?) ?? 0,
              expected: (x['expected'] as int?) ?? 0,
              lossPct: ((x['loss'] as num?) ?? 0).toDouble(),
              jitterMs: ((x['jitter'] as num?) ?? 0).toDouble(),
              avgDb: ((x['avg'] as num?) ?? -90).toDouble(),
              peakDb: ((x['peak'] as num?) ?? -90).toDouble(),
              clipPct: ((x['clip'] as num?) ?? 0).toDouble(),
            ),
        ];
      }, const []);

  // ------------------------------------------------------------ Chat
  void addChat(String key, ChatMessage m) => _run(
      (db) => db.execute(
            'INSERT INTO chat(chat_key, time, room, from_id, sender, text, kind, to_id) VALUES(?, ?, ?, ?, ?, ?, ?, ?)',
            [key, m.time.millisecondsSinceEpoch, m.room, m.fromId, m.from, m.text, m.kind.index, m.toId],
          ),
      null);

  /// Letzte [limit] Nachrichten je Unterhaltung.
  Map<String, List<ChatMessage>> chatHistory({int limit = 300}) => _run((db) {
        final out = <String, List<ChatMessage>>{};
        final keys = db.select('SELECT DISTINCT chat_key FROM chat');
        for (final k in keys) {
          final key = '${k['chat_key']}';
          final r = db.select('SELECT * FROM (SELECT * FROM chat WHERE chat_key = ? ORDER BY time DESC LIMIT ?) ORDER BY time', [key, limit]);
          out[key] = [
            for (final x in r)
              ChatMessage(
                time: DateTime.fromMillisecondsSinceEpoch(x['time'] as int),
                room: '${x['room'] ?? ''}',
                fromId: '${x['from_id'] ?? ''}',
                from: '${x['sender'] ?? ''}',
                text: '${x['text'] ?? ''}',
                kind: ChatKind.values[((x['kind'] as int?) ?? 0).clamp(0, ChatKind.values.length - 1)],
                toId: x['to_id'] as String?,
              ),
          ];
        }
        return out;
      }, <String, List<ChatMessage>>{});

  void clearChat([String? key]) =>
      _run((db) => key == null ? db.execute('DELETE FROM chat') : db.execute('DELETE FROM chat WHERE chat_key = ?', [key]), null);

  // ------------------------------------------------------------ Avatare
  /// null = unbekannt (noch nie gefragt) · leere Bytes = es gibt keins (negativ gecacht)
  (Uint8List?, DateTime?) avatar(String callsign) => _run((db) {
        final r = db.select('SELECT data, fetched, ok FROM avatars WHERE callsign = ?', [callsign.toUpperCase()]);
        if (r.isEmpty) return (null, null);
        final ok = r.first['ok'] == 1;
        final t = DateTime.fromMillisecondsSinceEpoch((r.first['fetched'] as int?) ?? 0);
        return (ok ? r.first['data'] as Uint8List : Uint8List(0), t);
      }, (null, null));

  void putAvatar(String callsign, Uint8List? data) => _run(
      (db) => db.execute(
            'INSERT INTO avatars(callsign, data, fetched, ok) VALUES(?, ?, ?, ?) '
            'ON CONFLICT(callsign) DO UPDATE SET data = excluded.data, fetched = excluded.fetched, ok = excluded.ok',
            [callsign.toUpperCase(), data ?? Uint8List(0), DateTime.now().millisecondsSinceEpoch, data == null ? 0 : 1],
          ),
      null);

  // ------------------------------------------------------------ FreeRadioID.net
  void putFrid(List<FridEntry> list) => _run((db) {
        db.execute('BEGIN');
        db.execute('DELETE FROM frid');
        final st = db.prepare('INSERT OR REPLACE INTO frid(callsign, dmr_id, fname, city, country) VALUES(?, ?, ?, ?, ?)');
        for (final e in list) {
          st.execute([e.callsign.toUpperCase(), e.dmrId, e.fname, e.city, e.country]);
        }
        st.close();
        db.execute('COMMIT');
      }, null);

  FridEntry? frid(String callsign) => _run((db) {
        final r = db.select('SELECT * FROM frid WHERE callsign = ?', [callsign.toUpperCase()]);
        if (r.isEmpty) return null;
        final x = r.first;
        return FridEntry('${x['callsign']}', (x['dmr_id'] as int?) ?? 0, '${x['fname'] ?? ''}', '${x['city'] ?? ''}', '${x['country'] ?? ''}');
      }, null);

  // ------------------------------------------------------------ Verwaltung
  CacheStats stats() => _run((db) {
        int n(String t) => db.select('SELECT COUNT(*) AS n FROM $t').first['n'] as int;
        var bytes = 0;
        for (final f in [path, '$path-wal', '$path-shm']) {
          final file = File(f);
          if (file.existsSync()) bytes += file.lengthSync();
        }
        return CacheStats(n('stations'), n('calls'), n('chat'), n('avatars'), n('frid'), bytes);
      }, const CacheStats(0, 0, 0, 0, 0, 0));

  /// Löschen: 'avatars' · 'calls' · 'chat' · 'stations' · 'frid' · 'all'
  void purge(String what) => _run((db) {
        final tables = what == 'all' ? ['stations', 'calls', 'chat', 'avatars', 'frid', 'meta'] : [what];
        for (final t in tables) {
          db.execute('DELETE FROM $t');
        }
        db.execute('VACUUM');
      }, null);

  /// Alte Einträge entfernen (Durchgänge und Chat älter als [days] Tage, Avatare älter als 30 Tage neu laden).
  void prune(int days) => _run((db) {
        final cut = DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch;
        db.execute('DELETE FROM calls WHERE start < ?', [cut]);
        db.execute('DELETE FROM chat WHERE time < ?', [cut]);
        db.execute('DELETE FROM stations WHERE last_seen < ?', [cut]);
        db.execute('DELETE FROM avatars WHERE fetched < ?', [DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch]);
      }, null);
}
