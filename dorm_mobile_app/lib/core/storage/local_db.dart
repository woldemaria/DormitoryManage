import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class LocalDb {
  Database? _db;
  final List<Map<String, dynamic>> _webStudentCache = [];

  bool get isWeb => kIsWeb;

  Future<Database> get database async {
    if (kIsWeb) {
      throw UnsupportedError('SQLite is not supported on Flutter Web');
    }
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'dorm_cache.db');
    _db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE student_cache (
            student_id TEXT PRIMARY KEY,
            full_name TEXT NOT NULL,
            department TEXT NOT NULL,
            year_of_study INTEGER NOT NULL,
            status TEXT NOT NULL,
            current_room TEXT
          )
        ''');
      },
    );
    return _db!;
  }

  Future<void> cacheStudents(List<Map<String, dynamic>> rows) async {
    if (kIsWeb) {
      _webStudentCache
        ..clear()
        ..addAll(rows.map((r) => Map<String, dynamic>.from(r)));
      return;
    }
    final db = await database;
    final batch = db.batch();
    batch.delete('student_cache');
    for (final row in rows) {
      batch.insert(
        'student_cache',
        row,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, dynamic>>> readCachedStudents() async {
    if (kIsWeb) {
      return _webStudentCache.map((r) => Map<String, dynamic>.from(r)).toList();
    }
    final db = await database;
    return db.query('student_cache', orderBy: 'full_name ASC');
  }
}
