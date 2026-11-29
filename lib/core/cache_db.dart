// Lokaler Cache in SQLite: gehörte Stationen, Durchgänge (Statistik übersteht Neustarts), Chat-Verlauf,
// Avatare und die Stammdaten von FreeRadioID.net. Alles lässt sich unter System → Daten & Cache löschen.
// Wartung: auto_vacuum (inkrementell), Indizes für das Aufräumen, PRAGMA optimize, WAL-Checkpoint, bei Bedarf VACUUM.
// Verschlüsselung optional über SQLite3 Multiple Ciphers (PRAGMA key/rekey), Standard aus.

import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../frn/models.dart';
import 'stats.dart';

class CacheStats {
  final int stations, calls, chat, avatars, frid, bytes;
  /// Seiten der Datenbank insgesamt und davon frei (wird bei der Wartung zurückgegeben).
  final int pages, freePages, pageSize;
  const CacheStats(this.stations, this.calls, this.chat, this.avatars, this.frid, this.bytes,
      [this.pages = 0, this.freePages = 0, this.pageSize = 4096]);
  int get freeBytes => freePages * pageSize;
}

/// Ergebnis einer Wartung (Aufräumen, Verkleinern, Optimieren).
class CacheMaintenance {
  final DateTime time;
  final int bytesBefore, bytesAfter, removed;
  final bool vacuumed, ok;
  const CacheMaintenance(this.time, this.bytesBefore, this.bytesAfter, this.removed, {this.vacuumed = false, this.ok = true});
  int get saved => (bytesBefore - bytesAfter).clamp(0, 1 << 62);
}

class FridEntry {
  final String callsign, fname, city, country;
  final int dmrId;
  const FridEntry(this.callsign, this.dmrId, this.fname, this.city, this.country);
}

class CacheDb {
  /// Version des Tabellenaufbaus (PRAGMA user_version). 2: auto_vacuum, Indizes für das Aufräumen.
  static const schemaVersion = 2;

  /// Höchstens so viele Nachrichten je Unterhaltung bleiben gespeichert (angezeigt werden die letzten 300).
  static const chatKeep = 2000;

  /// Vollständiges VACUUM (Datei neu schreiben, entfragmentieren) höchstens so oft …
  static const vacuumEvery = Duration(days: 7);

  /// … und nur, wenn mindestens so viel Platz frei ist (Anteil freier Seiten) – oder nach [vacuumForce] in jedem Fall.
  static const vacuumFreeShare = 0.10;
  static const vacuumForce = Duration(days: 30);

  Database? _db;
  String path = '';
  String error = '';

  /// Ist die Datei verschlüsselt (mit Schlüssel geöffnet)?
  bool encrypted = false;

  /// Kann die eingebaute SQLite-Bibliothek verschlüsseln (SQLite3 Multiple Ciphers)?
  bool cipherAvailable = false;

  /// Hinweis, falls der Cache beim Öffnen neu angelegt werden musste (beschädigt oder Schlüssel passt nicht).
  String recovered = '';

  /// Letzte Wartung (auch aus der Datenbank gelesen, damit die Anzeige Neustarts übersteht).
  CacheMaintenance? lastMaintenance;

  bool get ready => _db != null;

  static String _q(String s) => "'${s.replaceAll("'", "''")}'";

  /// Öffnet (bzw. legt an) den Cache. [dir] nur für Tests; sonst der Daten-Ordner der App.
  /// [key] leer = unverschlüsselt. Passt der Schlüssel nicht oder ist die Datei beschädigt, wird sie zur Seite gelegt
  /// (`.broken`) und neu angelegt – es ist nur ein Cache, auf dem Server bleibt alles erhalten.
  Future<void> open({String key = '', String? dir}) async {
    try {
      final base = dir ?? (await getApplicationSupportDirectory()).path;
      await Directory(base).create(recursive: true);
      path = '$base${Platform.pathSeparator}n8-cache.sqlite';
      recovered = '';
      Database db;
      try {
        db = _connect(key);
      } catch (e) {
        _setAside();
        recovered = key.isNotEmpty && '$e'.contains('not a database')
            ? 'Der Cache ließ sich mit dem gespeicherten Schlüssel nicht öffnen und wurde neu angelegt.'
            : 'Der Cache war beschädigt und wurde neu angelegt ($e).';
        db = _connect(key);
      }
      _db = db;
      encrypted = key.isNotEmpty;
      _loadLastMaintenance();
      error = '';
    } catch (e) {
      error = '$e';
      _db = null;
    }
  }

  /// Einmal prüfen (an einer Speicher-Datenbank – eine verschlüsselte Datei lässt sich ohne Schlüssel nicht abfragen).
  static final bool _cipher = () {
    try {
      final m = sqlite3.openInMemory();
      try {
        m.select('SELECT sqlite3mc_version()');
        return true;
      } finally {
        m.close();
      }
    } catch (_) {
      return false;
    }
  }();

  Database _connect(String key) {
    final db = sqlite3.open(path);
    try {
      cipherAvailable = _cipher;
      if (key.isNotEmpty) {
        if (!cipherAvailable) throw StateError('Diese SQLite-Bibliothek kann nicht verschlüsseln.');
        db.execute('PRAGMA key = ${_q(key)}');
      }
      // prüft zugleich, ob der Schlüssel passt (sonst „file is not a database“)
      final fresh = db.select('SELECT COUNT(*) AS n FROM sqlite_master').first['n'] == 0;
      if (fresh) db.execute('PRAGMA auto_vacuum = INCREMENTAL'); // vor der ersten Tabelle setzen
      db.execute('PRAGMA journal_mode = WAL');
      db.execute('PRAGMA synchronous = NORMAL');
      db.execute('PRAGMA temp_store = MEMORY');
      db.execute('PRAGMA busy_timeout = 3000');
      db.execute('PRAGMA journal_size_limit = 4194304'); // WAL-Datei nach Checkpoints auf ≤ 4 MB kürzen
      _schema(db);
      final quick = db.select('PRAGMA quick_check').first.values.first;
      if (quick != 'ok') throw StateError('quick_check: $quick');
      db.execute('PRAGMA optimize = 0x10002'); // Statistik für den Abfrageplaner beim Öffnen auffrischen
      return db;
    } catch (_) {
      try {
        db.close();
      } catch (_) {}
      rethrow;
    }
  }

  void _schema(Database db) {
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
      CREATE INDEX IF NOT EXISTS chat_time ON chat(time);
      CREATE TABLE IF NOT EXISTS avatars (callsign TEXT PRIMARY KEY, data BLOB, fetched INTEGER, ok INTEGER);
      CREATE INDEX IF NOT EXISTS avatars_fetched ON avatars(fetched);
      CREATE INDEX IF NOT EXISTS stations_last_seen ON stations(last_seen);
      CREATE TABLE IF NOT EXISTS frid (callsign TEXT PRIMARY KEY, dmr_id INTEGER, fname TEXT, city TEXT, country TEXT);
    ''');
    final v = db.select('PRAGMA user_version').first.values.first as int;
    if (v < 2) {
      // ältere Caches: auto_vacuum nachrüsten (geht nur zusammen mit einem VACUUM)
      if (db.select('PRAGMA auto_vacuum').first.values.first != 2) {
        db.execute('PRAGMA auto_vacuum = INCREMENTAL');
        db.execute('VACUUM');
      }
      db.execute('ANALYZE');
    }
    if (v != schemaVersion) db.execute('PRAGMA user_version = $schemaVersion');
  }

  /// Datei samt WAL zur Seite legen (eine ältere `.broken`-Kopie wird ersetzt).
  void _setAside() {
    for (final ext in ['', '-wal', '-shm']) {
      final f = File('$path$ext');
      try {
        if (!f.existsSync()) continue;
        if (ext.isEmpty) {
          final b = File('$path.broken');
          if (b.existsSync()) b.deleteSync();
          f.renameSync(b.path);
        } else {
          f.deleteSync();
        }
      } catch (_) {}
    }
  }

  void close() {
    try {
      _db?.execute('PRAGMA optimize');
    } catch (_) {}
    try {
      _db?.close();
    } catch (_) {}
    _db = null;
  }

  /// Verschlüsselung einschalten ([key] nicht leer), Schlüssel wechseln oder ausschalten ([key] leer).
  /// Die Daten bleiben erhalten. Liefert eine Fehlermeldung oder '' bei Erfolg.
  String rekey(String key) {
    final db = _db;
    if (db == null) return 'Cache nicht geöffnet';
    if (!cipherAvailable) return 'Diese SQLite-Bibliothek kann nicht verschlüsseln.';
    try {
      // Schlüsselwechsel geht nur außerhalb des WAL-Modus
      db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
      db.execute('PRAGMA journal_mode = DELETE');
      db.execute('PRAGMA rekey = ${_q(key)}');
      db.execute('PRAGMA journal_mode = WAL');
      encrypted = key.isNotEmpty;
      return '';
    } catch (e) {
      try {
        db.execute('PRAGMA journal_mode = WAL');
      } catch (_) {}
      return '$e';
    }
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
  int _fileBytes() {
    var bytes = 0;
    for (final f in [path, '$path-wal', '$path-shm']) {
      final file = File(f);
      try {
        if (file.existsSync()) bytes += file.lengthSync();
      } catch (_) {}
    }
    return bytes;
  }

  CacheStats stats() => _run((db) {
        int n(String t) => db.select('SELECT COUNT(*) AS n FROM $t').first['n'] as int;
        int p(String name) => db.select('PRAGMA $name').first.values.first as int;
        return CacheStats(n('stations'), n('calls'), n('chat'), n('avatars'), n('frid'), _fileBytes(), p('page_count'),
            p('freelist_count'), p('page_size'));
      }, const CacheStats(0, 0, 0, 0, 0, 0));

  /// Löschen: 'avatars' · 'calls' · 'chat' · 'stations' · 'frid' · 'all'
  void purge(String what) => _run((db) {
        final tables = what == 'all' ? ['stations', 'calls', 'chat', 'avatars', 'frid', 'meta'] : [what];
        for (final t in tables) {
          db.execute('DELETE FROM $t');
        }
        db.execute('VACUUM');
        db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
        if (what != 'all') _saveLastMaintenance(lastMaintenance);
      }, null);

  /// Alte Einträge entfernen: Durchgänge, Chat und Stationen älter als [days] Tage, je Unterhaltung höchstens
  /// [chatKeep] Nachrichten, Avatare nach 30 Tagen (ohne Bild nach 2 Tagen; danach wird ohnehin neu gefragt).
  /// [keepChat] aus: gespeicherter Chat wird gelöscht · [keepFrid] aus: FreeRadioID-Liste wird gelöscht.
  /// Liefert die Zahl der gelöschten Zeilen.
  int prune(int days, {bool keepChat = true, bool keepFrid = true}) => _run((db) {
        final now = DateTime.now();
        final cut = now.subtract(Duration(days: days)).millisecondsSinceEpoch;
        var n = 0;
        void del(String sql, [List<Object?> args = const []]) {
          db.execute(sql, args);
          n += db.updatedRows;
        }

        db.execute('BEGIN');
        try {
          del('DELETE FROM calls WHERE start < ?', [cut]);
          del('DELETE FROM stations WHERE last_seen < ?', [cut]);
          if (keepChat) {
            del('DELETE FROM chat WHERE time < ?', [cut]);
            del('''DELETE FROM chat WHERE id IN (SELECT id FROM (SELECT id, ROW_NUMBER() OVER (PARTITION BY chat_key ORDER BY time DESC, id DESC) AS r
                   FROM chat) WHERE r > ?)''', [chatKeep]);
          } else {
            del('DELETE FROM chat');
          }
          del('DELETE FROM avatars WHERE fetched < ?', [now.subtract(const Duration(days: 30)).millisecondsSinceEpoch]);
          del('DELETE FROM avatars WHERE ok = 0 AND fetched < ?', [now.subtract(const Duration(days: 2)).millisecondsSinceEpoch]);
          if (!keepFrid) {
            del('DELETE FROM frid');
            del("DELETE FROM meta WHERE key = 'frid_loaded'");
          }
          db.execute('COMMIT');
        } catch (_) {
          db.execute('ROLLBACK');
          rethrow;
        }
        return n;
      }, 0);

  /// Wartung: aufräumen ([prune]), freie Seiten zurückgeben (incremental_vacuum), Abfrageplaner auffrischen
  /// (PRAGMA optimize), WAL zurückschreiben und kürzen. Ein vollständiges VACUUM (Datei neu schreiben) läuft, wenn
  /// [full] gesetzt ist oder es fällig ist (alle [vacuumEvery] bei ≥ 10 % freiem Platz, spätestens nach [vacuumForce]).
  CacheMaintenance? maintain(int days, {bool keepChat = true, bool keepFrid = true, bool full = false}) {
    final db = _db;
    if (db == null) return null;
    final before = _fileBytes();
    final now = DateTime.now();
    try {
      final removed = prune(days, keepChat: keepChat, keepFrid: keepFrid);
      final pages = db.select('PRAGMA page_count').first.values.first as int;
      final free = db.select('PRAGMA freelist_count').first.values.first as int;
      final lastVac = DateTime.fromMillisecondsSinceEpoch(int.tryParse(meta('vacuum_last')) ?? 0);
      final since = now.difference(lastVac);
      final doVacuum = full ||
          since >= vacuumForce ||
          (since >= vacuumEvery && pages > 0 && free / pages >= vacuumFreeShare);
      if (doVacuum) {
        db.execute('VACUUM');
        setMeta('vacuum_last', '${now.millisecondsSinceEpoch}');
      } else {
        db.execute('PRAGMA incremental_vacuum');
      }
      db.execute('PRAGMA optimize');
      db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
      final m = CacheMaintenance(now, before, _fileBytes(), removed, vacuumed: doVacuum);
      _saveLastMaintenance(m);
      return m;
    } catch (e) {
      error = '$e';
      return CacheMaintenance(now, before, _fileBytes(), 0, ok: false);
    }
  }

  /// Ist eine Wartung fällig (letzte älter als [every])?
  bool maintenanceDue(Duration every) {
    final m = lastMaintenance;
    return m == null || DateTime.now().difference(m.time) >= every;
  }

  void _saveLastMaintenance(CacheMaintenance? m) {
    lastMaintenance = m;
    if (m == null) return;
    setMeta('maint_last', '${m.time.millisecondsSinceEpoch},${m.bytesBefore},${m.bytesAfter},${m.removed},${m.vacuumed ? 1 : 0}');
  }

  void _loadLastMaintenance() {
    final p = meta('maint_last').split(',');
    if (p.length < 5) {
      lastMaintenance = null;
      return;
    }
    final v = [for (final x in p) int.tryParse(x) ?? 0];
    lastMaintenance = CacheMaintenance(DateTime.fromMillisecondsSinceEpoch(v[0]), v[1], v[2], v[3], vacuumed: v[4] == 1);
  }
}
