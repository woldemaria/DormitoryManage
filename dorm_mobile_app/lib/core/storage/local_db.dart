import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

/// Local SQLite database for offline-first caching and the sync queue.
///
/// Schema versioning is explicit: `_onCreate` builds the full schema and
/// `_onUpgrade` applies incremental migrations. All cache tables carry a
/// `_synced_at` marker so the UI can tell cached vs synchronized data apart.
class LocalDb {
  Database? _db;
  final List<Map<String, dynamic>> _webStudentCache = [];

  /// In-memory fallback for web/test environments where sqflite is unavailable.
  final Map<String, List<Map<String, dynamic>>> _memTables = {};
  bool get isWeb => kIsWeb;

  static const int schemaVersion = 3;

  Future<Database> get database async {
    if (kIsWeb) {
      throw UnsupportedError('SQLite is not supported on Flutter Web');
    }
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'dorm_cache.db');
    _db = await openDatabase(
      path,
      version: schemaVersion,
      onCreate: (db, version) async {
        await _createV1(db);
        await _migrateToV2(db);
        await _migrateToV3(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _migrateToV2(db);
        if (oldVersion < 3) await _migrateToV3(db);
      },
    );
    return _db!;
  }

  // -------------------------------------------------------------------------
  // Schema (version 1 — original student cache)
  // -------------------------------------------------------------------------
  Future<void> _createV1(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS student_cache (
        student_id TEXT PRIMARY KEY,
        full_name TEXT NOT NULL,
        department TEXT NOT NULL,
        year_of_study INTEGER NOT NULL,
        status TEXT NOT NULL,
        current_room TEXT
      )
    ''');
  }

  // -------------------------------------------------------------------------
  // Migration to version 2 — offline-first cache + sync queue
  // -------------------------------------------------------------------------
  Future<void> _migrateToV2(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_metadata (
        key TEXT PRIMARY KEY,
        value TEXT,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cached_profile (
        id TEXT PRIMARY KEY,
        email TEXT,
        role TEXT,
        student_id TEXT,
        full_name TEXT,
        gender TEXT,
        year_of_study INTEGER,
        department TEXT,
        raw_json TEXT NOT NULL,
        synced_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cached_students (
        id TEXT PRIMARY KEY,
        student_id TEXT NOT NULL,
        full_name TEXT NOT NULL,
        gender TEXT,
        year_of_study INTEGER,
        department TEXT,
        status TEXT NOT NULL DEFAULT 'CACHED',
        synced_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_cached_students_code ON cached_students(student_id)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cached_buildings (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        code TEXT NOT NULL,
        campus TEXT,
        gender TEXT,
        status TEXT NOT NULL DEFAULT 'ACTIVE',
        synced_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_cached_buildings_code ON cached_buildings(code)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cached_rooms (
        id TEXT PRIMARY KEY,
        building_id TEXT,
        building_code TEXT,
        floor_id TEXT,
        floor_number INTEGER,
        room_number TEXT NOT NULL,
        room_type TEXT,
        capacity INTEGER,
        status TEXT,
        gender_restriction TEXT,
        synced_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_cached_rooms_building ON cached_rooms(building_id)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cached_beds (
        id TEXT PRIMARY KEY,
        room_id TEXT,
        bed_number TEXT NOT NULL,
        status TEXT,
        student_code TEXT,
        student_name TEXT,
        synced_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_cached_beds_room ON cached_beds(room_id)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cached_allocations (
        id TEXT PRIMARY KEY,
        student_id TEXT NOT NULL,
        full_name TEXT,
        building_code TEXT,
        room_number TEXT,
        bed_number TEXT,
        status TEXT,
        allocated_at TEXT,
        synced_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_cached_allocations_student ON cached_allocations(student_id)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cached_attendance_sessions (
        id TEXT PRIMARY KEY,
        title TEXT,
        attendance_type TEXT,
        attendance_date TEXT,
        start_time TEXT,
        scheduled_close_time TEXT,
        building_id TEXT,
        building_code TEXT,
        building_name TEXT,
        expected_students INTEGER,
        status TEXT,
        instructions TEXT,
        synced_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_cached_attendance_sessions_status ON cached_attendance_sessions(status)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cached_attendance_records (
        id TEXT PRIMARY KEY,
        session_id TEXT NOT NULL,
        student_code TEXT NOT NULL,
        full_name TEXT,
        status TEXT NOT NULL,
        remarks TEXT,
        recorded_at TEXT,
        verified INTEGER NOT NULL DEFAULT 0,
        synced_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_cached_attendance_records_session ON cached_attendance_records(session_id)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cached_leaves (
        id TEXT PRIMARY KEY,
        student_id TEXT,
        full_name TEXT,
        leave_type TEXT,
        start_date TEXT,
        end_date TEXT,
        reason TEXT,
        status TEXT,
        synced_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cached_complaints (
        id TEXT PRIMARY KEY,
        student_id TEXT,
        full_name TEXT,
        category TEXT,
        subject TEXT,
        description TEXT,
        status TEXT,
        synced_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cached_notifications (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        message TEXT NOT NULL,
        is_read INTEGER NOT NULL DEFAULT 0,
        created_at TEXT,
        synced_at TEXT NOT NULL
      )
    ''');
  }

  // -------------------------------------------------------------------------
  // Migration to version 3 — sync queue (outbox) + drafts
  // -------------------------------------------------------------------------
  Future<void> _migrateToV3(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_queue (
        operation_id TEXT PRIMARY KEY,
        operation_type TEXT NOT NULL,
        entity_id TEXT,
        payload_json TEXT NOT NULL,
        device_id TEXT,
        client_created_at TEXT NOT NULL,
        created_at TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'PENDING',
        attempts INTEGER NOT NULL DEFAULT 0,
        next_attempt_at TEXT,
        last_error TEXT,
        server_entity_id TEXT,
        synced_at TEXT,
        conflict_message TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_sync_queue_status ON sync_queue(status)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_sync_queue_next_attempt ON sync_queue(next_attempt_at)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS offline_drafts (
        draft_id TEXT PRIMARY KEY,
        draft_type TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_offline_drafts_type ON offline_drafts(draft_type)',
    );
  }

  // -------------------------------------------------------------------------
  // Metadata helpers
  // -------------------------------------------------------------------------
  Future<void> setMetadata(String key, String value) async {
    if (kIsWeb) return;
    final db = await database;
    await db.insert('app_metadata', {
      'key': key,
      'value': value,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String?> getMetadata(String key) async {
    if (kIsWeb) return null;
    final db = await database;
    final rows = await db.query(
      'app_metadata',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<DateTime?> getLastSyncedAt() async {
    final raw = await getMetadata('last_synced_at');
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }

  Future<void> setLastSyncedAt(DateTime at) =>
      setMetadata('last_synced_at', at.toUtc().toIso8601String());

  Future<String?> getDeviceId() async {
    if (kIsWeb) return null;
    final db = await database;
    final rows = await db.query(
      'app_metadata',
      where: 'key = ?',
      whereArgs: ['device_id'],
      limit: 1,
    );
    if (rows.isNotEmpty) return rows.first['value'] as String?;
    final id =
        'device-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
    await setMetadata('device_id', id);
    return id;
  }

  // -------------------------------------------------------------------------
  // Generic cache helpers
  // -------------------------------------------------------------------------
  Future<void> replaceTable(
    String table,
    List<Map<String, dynamic>> rows,
  ) async {
    if (kIsWeb) {
      _memTables[table] = rows
          .map((r) => Map<String, dynamic>.from(r))
          .toList();
      return;
    }
    final db = await database;
    final batch = db.batch();
    batch.delete(table);
    for (final row in rows) {
      batch.insert(table, row, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, dynamic>>> readTable(
    String table, {
    String? orderBy,
    String? where,
    List<dynamic>? whereArgs,
    int? limit,
  }) async {
    if (kIsWeb) return _memTables[table] ?? const [];
    final db = await database;
    return db.query(
      table,
      where: where,
      whereArgs: whereArgs,
      orderBy: orderBy,
      limit: limit,
    );
  }

  // -------------------------------------------------------------------------
  // Legacy student cache (kept for backward compatibility with StudentsController)
  // -------------------------------------------------------------------------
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

  // -------------------------------------------------------------------------
  // Sync queue (outbox) helpers
  // -------------------------------------------------------------------------
  Future<void> enqueueOperation({
    required String operationId,
    required String operationType,
    required Map<String, dynamic> payload,
    String? entityId,
    String? deviceId,
  }) async {
    if (kIsWeb) return;
    final db = await database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('sync_queue', {
      'operation_id': operationId,
      'operation_type': operationType,
      'entity_id': entityId,
      'payload_json': jsonEncode(payload),
      'device_id': deviceId,
      'client_created_at': now,
      'created_at': now,
      'status': 'PENDING',
      'attempts': 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, dynamic>>> pendingOperations() async {
    if (kIsWeb) return const [];
    final db = await database;
    return db.query(
      'sync_queue',
      where: "status IN ('PENDING','FAILED','CONFLICT')",
      orderBy: 'client_created_at ASC',
    );
  }

  Future<int> pendingCount() async {
    if (kIsWeb) return 0;
    final db = await database;
    final rows = await db.rawQuery(
      "SELECT COUNT(*) AS c FROM sync_queue WHERE status IN ('PENDING','FAILED','CONFLICT')",
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  Future<void> markOperationStatus(
    String operationId, {
    required String status,
    String? lastError,
    String? serverEntityId,
    String? conflictMessage,
    int? attempts,
    String? nextAttemptAt,
  }) async {
    if (kIsWeb) return;
    final db = await database;
    final fields = <String, dynamic>{
      'status': status,
      if (lastError != null) 'last_error': lastError,
      if (serverEntityId != null) 'server_entity_id': serverEntityId,
      if (conflictMessage != null) 'conflict_message': conflictMessage,
      if (attempts != null) 'attempts': attempts,
      if (nextAttemptAt != null) 'next_attempt_at': nextAttemptAt,
      if (status == 'SYNCED')
        'synced_at': DateTime.now().toUtc().toIso8601String(),
    };
    await db.update(
      'sync_queue',
      fields,
      where: 'operation_id = ?',
      whereArgs: [operationId],
    );
  }

  Future<void> removeOperation(String operationId) async {
    if (kIsWeb) return;
    final db = await database;
    await db.delete(
      'sync_queue',
      where: 'operation_id = ?',
      whereArgs: [operationId],
    );
  }

  // -------------------------------------------------------------------------
  // Drafts (leaves / complaints saved locally before submission)
  // -------------------------------------------------------------------------
  Future<void> saveDraft(
    String draftId,
    String draftType,
    Map<String, dynamic> payload,
  ) async {
    if (kIsWeb) return;
    final db = await database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('offline_drafts', {
      'draft_id': draftId,
      'draft_type': draftType,
      'payload_json': jsonEncode(payload),
      'created_at': now,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, dynamic>>> draftsByType(String draftType) async {
    if (kIsWeb) return const [];
    final db = await database;
    return db.query(
      'offline_drafts',
      where: 'draft_type = ?',
      whereArgs: [draftType],
      orderBy: 'updated_at DESC',
    );
  }

  Future<void> deleteDraft(String draftId) async {
    if (kIsWeb) return;
    final db = await database;
    await db.delete(
      'offline_drafts',
      where: 'draft_id = ?',
      whereArgs: [draftId],
    );
  }

  // -------------------------------------------------------------------------
  // Security — clear all cached data on logout
  // -------------------------------------------------------------------------
  Future<void> clearAllCachedData() async {
    if (kIsWeb) {
      _webStudentCache.clear();
      _memTables.clear();
      return;
    }
    final db = await database;
    final batch = db.batch();
    for (final table in const [
      'student_cache',
      'cached_profile',
      'cached_students',
      'cached_buildings',
      'cached_rooms',
      'cached_beds',
      'cached_allocations',
      'cached_attendance_sessions',
      'cached_attendance_records',
      'cached_leaves',
      'cached_complaints',
      'cached_notifications',
      'sync_queue',
      'offline_drafts',
      'app_metadata',
    ]) {
      batch.delete(table);
    }
    await batch.commit(noResult: true);
  }
}
