import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

// 缓存只参与当前会话已经重新列出的文件的识别，不用来枚举媒体。
class ScanCache {
  final String scope;
  ScanCache(this.scope);

  static final _database = _open();
  static final _memory = <String, Map<String, Map<String, Object?>>>{};

  static Future<Database?> _open() async {
    if (kIsWeb ||
        !{TargetPlatform.android, TargetPlatform.iOS, TargetPlatform.macOS}
            .contains(defaultTargetPlatform)) {
      return null;
    }
    try {
      return await openDatabase('cinema.db',
          version: 1,
          onCreate: (db, _) => db.execute(
              'CREATE TABLE media(scope TEXT, directory TEXT, path TEXT, signature TEXT, metadata TEXT, generation INTEGER, PRIMARY KEY(scope,path))'));
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, Map<String, Object?>>> load(String directory) async {
    final db = await _database;
    if (db == null) return _memory[scope] ?? {};
    final rows = await db.query('media',
        where: 'scope=? AND directory=?', whereArgs: [scope, directory]);
    return {for (final row in rows) row['path'] as String: row};
  }

  Future<void> save(List<Map<String, Object?>> rows) async {
    if (rows.isEmpty) return;
    final db = await _database;
    if (db == null) {
      final memory = _memory.putIfAbsent(scope, () => {});
      for (final row in rows) {
        memory[row['path'] as String] = row;
      }
      return;
    }
    final batch = db.batch();
    for (final row in rows) {
      batch.insert('media', row, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<void> clear({int? keep}) async {
    final db = await _database;
    if (db == null) {
      if (keep == null) {
        _memory.remove(scope);
      } else {
        _memory[scope]?.removeWhere((_, row) => row['generation'] != keep);
      }
      return;
    }
    await db.delete('media',
        where: keep == null ? 'scope=?' : 'scope=? AND generation<>?',
        whereArgs: [scope, if (keep != null) keep]);
  }
}
