import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'reading.dart';

/// Local SQLite outbox. A reading is stored here before it is considered
/// captured, and it is only marked as sent after the backend acknowledges it.
class OutboxDb {
  OutboxDb._(this._db);

  final Database _db;

  static Future<OutboxDb> open() async {
    final path = p.join(await getDatabasesPath(), 'offsense.db');
    final db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE readings (
            uuid  TEXT PRIMARY KEY,
            seq   INTEGER NOT NULL,
            ts_ms INTEGER NOT NULL,
            x     REAL NOT NULL,
            y     REAL NOT NULL,
            z     REAL NOT NULL,
            sent  INTEGER NOT NULL DEFAULT 0
          )''');
        await db.execute('CREATE INDEX idx_unsent ON readings(sent, seq)');
      },
    );
    return OutboxDb._(db);
  }

  /// Writes readings in one transaction. Duplicate uuids are ignored.
  Future<void> insertAll(List<Reading> readings) async {
    if (readings.isEmpty) return;
    final batch = _db.batch();
    for (final r in readings) {
      batch.insert(
        'readings',
        r.toRow(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<Reading>> nextUnsent(int limit) async {
    final rows = await _db.query(
      'readings',
      where: 'sent = 0',
      orderBy: 'seq ASC',
      limit: limit,
    );
    return rows.map(Reading.fromRow).toList();
  }

  Future<void> markSent(Iterable<String> uuids) async {
    final list = uuids.toList();
    if (list.isEmpty) return;
    final batch = _db.batch();
    for (final uuid in list) {
      batch.update('readings', {'sent': 1},
          where: 'uuid = ?', whereArgs: [uuid]);
    }
    await batch.commit(noResult: true);
  }

  Future<int> pendingCount() async {
    final rows =
        await _db.rawQuery('SELECT COUNT(*) AS c FROM readings WHERE sent = 0');
    return Sqflite.firstIntValue(rows) ?? 0;
  }

  /// Next sequence number to use, continuing after any stored readings.
  Future<int> nextSeq() async {
    final rows = await _db
        .rawQuery('SELECT COALESCE(MAX(seq), 0) + 1 AS n FROM readings');
    return Sqflite.firstIntValue(rows) ?? 1;
  }
}
