import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

// 缓存只参与当前会话已经重新列出的文件的识别，不用来枚举媒体。
class ScanCache {
  final String scope;
  ScanCache(this.scope);

  // A superseded stream may still enter finally after its source was removed.
  static final _writers = <String, ScanCache>{};
  bool _retired = false;
  void begin() {
    _writers[scope]?._retired = true;
    _writers[scope] = this;
  }

  void end() {
    if (identical(_writers[scope], this)) _writers.remove(scope);
    _retired = true;
  }

  static final _database = _open();
  static final _memory = <String, Map<String, Map<String, Object?>>>{};

  static final _finished = <String, Set<String>>{};
  static Future<void> _createCheckpoints(Database db) => db.execute(
      'CREATE TABLE scan_done(scope TEXT, directory TEXT, PRIMARY KEY(scope,directory))');

  // Only hints for traversal order. Never enumerate files from these paths.
  Future<Set<String>> completed() async {
    final db = await _database;
    if (db == null) return {...?_finished[scope]};
    final rows = await db.query('scan_done',
        columns: ['directory'], where: 'scope=?', whereArgs: [scope]);
    return rows.map((row) => row['directory'] as String).toSet();
  }

  Future<void> markDone(String directory) async {
    final db = await _database;
    if (_retired) return;
    if (db == null) {
      _finished.putIfAbsent(scope, () => {}).add(directory);
      return;
    }
    await db.insert('scan_done', {'scope': scope, 'directory': directory},
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  static Future<Database?> _open() async {
    if (kIsWeb ||
        !{TargetPlatform.android, TargetPlatform.iOS, TargetPlatform.macOS}
            .contains(defaultTargetPlatform)) {
      return null;
    }
    try {
      return await openDatabase('cinema.db', version: 2,
          onUpgrade: (db, oldVersion, _) async {
        if (oldVersion < 2) await _createCheckpoints(db);
      }, onCreate: (db, _) async {
        await _createCheckpoints(db);
        await db.execute(
            'CREATE TABLE media(scope TEXT, directory TEXT, path TEXT, signature TEXT, metadata TEXT, generation INTEGER, PRIMARY KEY(scope,path))');
      });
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
    if (_retired) return;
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
    if (_retired) return;
    if (keep == null && !identical(_writers[scope], this)) {
      _writers.remove(scope)?._retired = true;
    }
    final db = await _database;
    if (_retired) return;
    if (db == null) {
      _finished.remove(scope);
      if (keep == null) {
        _memory.remove(scope);
      } else {
        _memory[scope]?.removeWhere((_, row) => row['generation'] != keep);
      }
      return;
    }
    await db.delete('scan_done', where: 'scope=?', whereArgs: [scope]);
    if (_retired) return;
    await db.delete('media',
        where: keep == null ? 'scope=?' : 'scope=? AND generation<>?',
        whereArgs: [scope, if (keep != null) keep]);
  }
}
