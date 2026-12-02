import 'dart:convert';

import 'package:sqflite/sqflite.dart';

/// A small SQLite mirror plus a write queue so the app opens with data even
/// without a connection and replays mutations once it comes back.
///
/// Every method swallows platform errors (for example on desktop/web where
/// sqflite is unavailable): caching is an optimisation, never a requirement.
class LocalCache {
  LocalCache._();
  static final LocalCache instance = LocalCache._();

  Database? _db;
  Future<Database?>? _opening;

  Future<Database?> _database() async {
    if (_db != null) return _db;
    _opening ??= _open();
    return _opening;
  }

  Future<Database?> _open() async {
    try {
      final path = '${await getDatabasesPath()}/padhora_cache.db';
      _db = await openDatabase(
        path,
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            create table if not exists cache_rows (
              table_name text not null,
              row_id text not null,
              data text not null,
              updated_at integer not null,
              primary key (table_name, row_id)
            )''');
          await db.execute('''
            create table if not exists pending_ops (
              id integer primary key autoincrement,
              table_name text not null,
              op text not null,
              payload text not null,
              created_at integer not null
            )''');
        },
      );
      return _db;
    } catch (_) {
      return null;
    }
  }

  Future<void> replaceTable(String table, List<Map<String, dynamic>> rows) async {
    final db = await _database();
    if (db == null) return;
    try {
      await db.transaction((txn) async {
        await txn.delete('cache_rows', where: 'table_name = ?', whereArgs: [table]);
        final batch = txn.batch();
        for (final row in rows) {
          final id = row['id'];
          if (id == null) continue;
          batch.insert(
            'cache_rows',
            {
              'table_name': table,
              'row_id': '$id',
              'data': jsonEncode(row),
              'updated_at': DateTime.now().millisecondsSinceEpoch,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        await batch.commit(noResult: true);
      });
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> readTable(String table) async {
    final db = await _database();
    if (db == null) return const [];
    try {
      final rows = await db.query(
        'cache_rows',
        where: 'table_name = ?',
        whereArgs: [table],
        orderBy: 'updated_at desc',
      );
      return rows
          .map((r) => Map<String, dynamic>.from(jsonDecode(r['data'] as String) as Map))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> enqueue(String table, String op, Map<String, dynamic> payload) async {
    final db = await _database();
    if (db == null) return;
    try {
      await db.insert('pending_ops', {
        'table_name': table,
        'op': op,
        'payload': jsonEncode(payload),
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (_) {}
  }

  Future<List<PendingOp>> pending() async {
    final db = await _database();
    if (db == null) return const [];
    try {
      final rows = await db.query('pending_ops', orderBy: 'id');
      return rows
          .map((r) => PendingOp(
                id: r['id'] as int,
                table: r['table_name'] as String,
                op: r['op'] as String,
                payload: Map<String, dynamic>.from(
                    jsonDecode(r['payload'] as String) as Map),
              ))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> remove(int id) async {
    final db = await _database();
    if (db == null) return;
    try {
      await db.delete('pending_ops', where: 'id = ?', whereArgs: [id]);
    } catch (_) {}
  }

  Future<void> clear() async {
    final db = await _database();
    if (db == null) return;
    try {
      await db.delete('cache_rows');
      await db.delete('pending_ops');
    } catch (_) {}
  }
}

class PendingOp {
  final int id;
  final String table;
  final String op; // insert | upsert | update | delete
  final Map<String, dynamic> payload;

  const PendingOp({
    required this.id,
    required this.table,
    required this.op,
    required this.payload,
  });
}
