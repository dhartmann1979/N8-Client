import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:n8_client/core/cache_db.dart';
import 'package:n8_client/core/stats.dart';
import 'package:n8_client/frn/models.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('n8-cache-test'));
  tearDown(() => dir.deleteSync(recursive: true));

  ChatMessage msg(DateTime t, String text) => ChatMessage(time: t, room: 'R', fromId: '1', from: 'DL0TEST', text: text, kind: ChatKind.public);

  CallRecord call(DateTime t) => CallRecord(
        callsign: 'DL0TEST', name: 'Test', city: 'Ort', band: 'PMR', tx: false, start: t, duration: const Duration(seconds: 5),
        packets: 100, expected: 100, lossPct: 0, jitterMs: 1, avgDb: -20, peakDb: -3, clipPct: 0);

  test('neuer Cache: auto_vacuum inkrementell, Indizes, Schema-Version', () async {
    final c = CacheDb();
    await c.open(dir: dir.path);
    expect(c.ready, isTrue, reason: c.error);
    c.close();
    final db = sqlite3.open('${dir.path}/n8-cache.sqlite');
    expect(db.select('PRAGMA auto_vacuum').first.values.first, 2);
    expect(db.select('PRAGMA user_version').first.values.first, CacheDb.schemaVersion);
    final idx = {for (final r in db.select("SELECT name FROM sqlite_master WHERE type = 'index'")) r['name']};
    expect(idx, containsAll(['calls_start', 'chat_key_time', 'chat_time', 'avatars_fetched', 'stations_last_seen']));
    db.close();
  });

  test('alter Cache ohne auto_vacuum wird beim Öffnen umgestellt', () async {
    final old = sqlite3.open('${dir.path}/n8-cache.sqlite');
    old.execute('CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)');
    old.execute("INSERT INTO meta VALUES ('x', 'y')");
    expect(old.select('PRAGMA auto_vacuum').first.values.first, 0);
    old.close();
    final c = CacheDb();
    await c.open(dir: dir.path);
    expect(c.meta('x'), 'y');
    c.close();
    final db = sqlite3.open('${dir.path}/n8-cache.sqlite');
    expect(db.select('PRAGMA auto_vacuum').first.values.first, 2);
    db.close();
  });

  test('Aufräumen: Alter, Höchstzahl je Unterhaltung, Chat aus', () async {
    final c = CacheDb();
    await c.open(dir: dir.path);
    final now = DateTime.now();
    c.addCall(call(now.subtract(const Duration(days: 100))));
    c.addCall(call(now));
    for (var i = 0; i < CacheDb.chatKeep + 50; i++) {
      c.addChat('room', msg(now.subtract(Duration(minutes: i)), 'm$i'));
    }
    c.addChat('alt', msg(now.subtract(const Duration(days: 100)), 'alt'));
    final removed = c.prune(90);
    expect(removed, 1 + 50 + 1);
    expect(c.stats().calls, 1);
    expect(c.stats().chat, CacheDb.chatKeep);
    // die neuesten bleiben
    expect(c.chatHistory(limit: 1)['room']!.single.text, 'm0');
    c.prune(90, keepChat: false);
    expect(c.stats().chat, 0);
    c.close();
  });

  test('Wartung gibt Platz zurück und merkt sich das Ergebnis', () async {
    final c = CacheDb();
    await c.open(dir: dir.path);
    c.putFrid([for (var i = 0; i < 20000; i++) FridEntry('DL$i', i, 'Name $i', 'Ort $i', 'Germany')]);
    c.maintain(90, full: true);
    final big = c.stats().bytes;
    c.purge('frid');
    final m = c.maintain(90)!;
    expect(m.ok, isTrue, reason: c.error);
    expect(c.stats().freePages, 0);
    expect(c.stats().bytes, lessThan(big ~/ 2));
    c.close();
    final again = CacheDb();
    await again.open(dir: dir.path);
    expect(again.lastMaintenance, isNotNull);
    expect(again.maintenanceDue(const Duration(hours: 6)), isFalse);
    again.close();
  });

  test('Verschlüsselung optional: ein, wieder öffnen, falscher Schlüssel, aus', () async {
    final c = CacheDb();
    await c.open(dir: dir.path);
    expect(c.cipherAvailable, isTrue);
    c.setMeta('k', 'v');
    expect(c.rekey('geheim-123'), '');
    c.close();

    // ohne Schlüssel nicht lesbar
    final raw = File('${dir.path}/n8-cache.sqlite').readAsBytesSync();
    expect(String.fromCharCodes(raw.take(15)), isNot('SQLite format 3'));

    final e = CacheDb();
    await e.open(key: 'geheim-123', dir: dir.path);
    expect(e.recovered, '');
    expect(e.ready, isTrue, reason: e.error);
    expect(e.encrypted, isTrue);
    expect(e.meta('k'), 'v');
    expect(e.rekey(''), '');
    e.close();

    final p = CacheDb();
    await p.open(dir: dir.path);
    expect(p.meta('k'), 'v');
    expect(p.rekey('neu'), '');
    p.close();

    // falscher Schlüssel: Datei wird zur Seite gelegt, frischer Cache
    final w = CacheDb();
    await w.open(key: 'falsch', dir: dir.path);
    expect(w.ready, isTrue, reason: w.error);
    expect(w.recovered, isNotEmpty);
    expect(w.meta('k'), '');
    expect(File('${dir.path}/n8-cache.sqlite.broken').existsSync(), isTrue);
    w.close();
  });
}
