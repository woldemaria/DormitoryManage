import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../core/network/api_client.dart';
import '../core/storage/local_db.dart';
import 'connectivity_service.dart';

class SyncOperationResult {
  final String operationId;
  final String status; // APPLIED | DUPLICATE | CONFLICT | FAILED
  final String? entityId;
  final String? error;

  const SyncOperationResult({
    required this.operationId,
    required this.status,
    this.entityId,
    this.error,
  });

  factory SyncOperationResult.fromJson(Map<String, dynamic> j) =>
      SyncOperationResult(
        operationId: (j['operationId'] ?? '').toString(),
        status: (j['status'] ?? 'FAILED').toString(),
        entityId: j['entityId']?.toString(),
        error: j['error']?.toString(),
      );
}

/// Offline-first synchronization engine.
///
/// Responsibilities:
///  - Push the local outbox (`sync_queue`) to `POST /sync/push` with
///    idempotent operation IDs, exponential backoff and conflict reporting.
///  - Pull server data into SQLite (`GET /sync/pull`) for offline reading.
///  - Maintain reactive UI state: online status, last sync time, pending count,
///    sync progress, and failed/conflict notifications.
class SyncService extends GetxService {
  final ApiClient api;
  final LocalDb localDb;
  final ConnectivityService connectivity;
  final Uuid _uuid = const Uuid();

  SyncService({
    required this.api,
    required this.localDb,
    required this.connectivity,
  });

  // Reactive state
  final isSyncing = false.obs;
  final pendingCount = 0.obs;
  final lastSyncedAt = Rxn<DateTime>();
  final lastSyncError = RxnString();
  final syncProgress = 0.0.obs; // 0..1
  final failedOperations = <Map<String, dynamic>>[].obs;
  final conflictOperations = <Map<String, dynamic>>[].obs;
  final lastSyncSummary = Rxn<Map<String, dynamic>>();

  bool _initialized = false;

  @override
  void onInit() {
    super.onInit();
    _initialize();
  }

  Future<void> _initialize() async {
    if (_initialized) return;
    _initialized = true;
    await refreshLocalState();
    connectivity.onReconnect(() => syncAll(reason: 'reconnect'));
  }

  /// Re-read the pending count and last-synced timestamp from SQLite.
  Future<void> refreshLocalState() async {
    try {
      pendingCount.value = await localDb.pendingCount();
      lastSyncedAt.value = await localDb.getLastSyncedAt();
      final failed = await localDb.readTable(
        'sync_queue',
        where: "status IN ('FAILED','CONFLICT')",
        orderBy: 'created_at DESC',
      );
      failedOperations.assignAll(
        failed.where((r) => r['status'] == 'FAILED').toList(),
      );
      conflictOperations.assignAll(
        failed.where((r) => r['status'] == 'CONFLICT').toList(),
      );
    } catch (_) {
      // Local DB may not be available on web.
    }
  }

  /// Create an operation ID for a new queued write.
  String newOperationId() => _uuid.v4();

  // =========================================================================
  // Queue an offline write
  // =========================================================================

  Future<void> enqueue({
    required String operationType,
    required Map<String, dynamic> payload,
    String? entityId,
    String? operationId,
  }) async {
    final deviceId = await localDb.getDeviceId();
    await localDb.enqueueOperation(
      operationId: operationId ?? newOperationId(),
      operationType: operationType,
      payload: payload,
      entityId: entityId,
      deviceId: deviceId,
    );
    await refreshLocalState();
  }

  // =========================================================================
  // Full sync: push then pull
  // =========================================================================

  Future<void> syncAll({String reason = 'manual'}) async {
    if (isSyncing.value) return;
    if (!connectivity.isOnline.value) {
      lastSyncError.value = 'Offline — will sync when connectivity returns';
      return;
    }
    isSyncing.value = true;
    lastSyncError.value = null;
    syncProgress.value = 0.0;
    try {
      final pushSummary = await _pushPending();
      syncProgress.value = 0.6;
      final pulled = await _pull();
      syncProgress.value = 1.0;
      if (pulled) {
        await localDb.setLastSyncedAt(DateTime.now());
      }
      lastSyncedAt.value = DateTime.now();
      lastSyncSummary.value = {
        'reason': reason,
        ...pushSummary,
        'pulled': pulled,
      };
      await refreshLocalState();
    } catch (e) {
      lastSyncError.value = e.toString();
    } finally {
      isSyncing.value = false;
      await refreshLocalState();
    }
  }

  // =========================================================================
  // PUSH
  // =========================================================================

  Future<Map<String, dynamic>> _pushPending() async {
    final pending = await localDb.pendingOperations();
    if (pending.isEmpty) {
      return {
        'pushed': 0,
        'applied': 0,
        'duplicates': 0,
        'conflicts': 0,
        'failed': 0,
      };
    }
    final now = DateTime.now().toUtc();
    final due = pending.where((row) {
      final nextRaw = row['next_attempt_at'] as String?;
      if (nextRaw == null) return true;
      final next = DateTime.tryParse(nextRaw);
      return next == null || !next.isAfter(now);
    }).toList();

    if (due.isEmpty) {
      return {
        'pushed': 0,
        'applied': 0,
        'duplicates': 0,
        'conflicts': 0,
        'failed': 0,
      };
    }

    final deviceId = await localDb.getDeviceId();
    final operations = due.map((row) {
      return {
        'operationId': row['operation_id'],
        'type': row['operation_type'],
        'payload': jsonDecode(row['payload_json'] as String),
        'clientCreatedAt': row['client_created_at'],
      };
    }).toList();

    final res = await api.dio.post(
      '/sync/push',
      data: {'deviceId': deviceId, 'operations': operations},
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final results = ((data['results'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => SyncOperationResult.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    int applied = 0;
    int duplicates = 0;
    int conflicts = 0;
    int failed = 0;

    for (final result in results) {
      final row = due.firstWhere(
        (r) => r['operation_id'] == result.operationId,
        orElse: () => const <String, dynamic>{},
      );
      final attempts = ((row['attempts'] as int?) ?? 0) + 1;
      if (result.status == 'APPLIED' || result.status == 'DUPLICATE') {
        if (result.status == 'APPLIED') {
          applied++;
        } else {
          duplicates++;
        }
        await localDb.markOperationStatus(
          result.operationId,
          status: 'SYNCED',
          serverEntityId: result.entityId,
          attempts: attempts,
        );
      } else if (result.status == 'CONFLICT') {
        conflicts++;
        await localDb.markOperationStatus(
          result.operationId,
          status: 'CONFLICT',
          conflictMessage: result.error ?? 'Conflict with server state',
          lastError: result.error,
          attempts: attempts,
        );
      } else {
        failed++;
        final backoff = _backoffSeconds(attempts);
        await localDb.markOperationStatus(
          result.operationId,
          status: 'FAILED',
          lastError: result.error ?? 'Sync failed',
          attempts: attempts,
          nextAttemptAt: DateTime.now()
              .toUtc()
              .add(Duration(seconds: backoff))
              .toIso8601String(),
        );
      }
    }

    return {
      'pushed': results.length,
      'applied': applied,
      'duplicates': duplicates,
      'conflicts': conflicts,
      'failed': failed,
    };
  }

  /// Exponential backoff: 5s, 10s, 20s, 40s, capped at 5 minutes.
  int _backoffSeconds(int attempts) {
    final base = 5 * pow(2, max(0, attempts - 1)).toInt();
    return min(base, 300);
  }

  // =========================================================================
  // PULL — cache server data for offline reading
  // =========================================================================

  Future<bool> _pull() async {
    final res = await api.dio.get('/sync/pull');
    final data = Map<String, dynamic>.from(res.data as Map);
    final syncedAt = DateTime.now().toUtc().toIso8601String();

    // Profile
    final profile = data['profile'];
    if (profile is Map) {
      final p = Map<String, dynamic>.from(profile);
      await localDb.replaceTable('cached_profile', [
        {
          'id': (p['id'] ?? '').toString(),
          'email': p['email']?.toString(),
          'role': p['role']?.toString(),
          'student_id': p['student_id']?.toString(),
          'full_name': p['full_name']?.toString(),
          'gender': p['gender']?.toString(),
          'year_of_study': p['year_of_study'] is num
              ? (p['year_of_study'] as num).toInt()
              : null,
          'department': p['department']?.toString(),
          'raw_json': jsonEncode(p),
          'synced_at': syncedAt,
        },
      ]);
    }

    // Students
    final students = (data['students'] as List?) ?? const [];
    await localDb.replaceTable(
      'cached_students',
      students.whereType<Map>().map((s) {
        final m = Map<String, dynamic>.from(s);
        return {
          'id': (m['id'] ?? '').toString(),
          'student_id': (m['student_id'] ?? '').toString(),
          'full_name': (m['full_name'] ?? '').toString(),
          'gender': m['gender']?.toString(),
          'year_of_study': m['year_of_study'] is num
              ? (m['year_of_study'] as num).toInt()
              : null,
          'department': m['department']?.toString(),
          'status': 'SYNCED',
          'synced_at': syncedAt,
        };
      }).toList(),
    );

    // Buildings
    final buildings = (data['buildings'] as List?) ?? const [];
    await localDb.replaceTable(
      'cached_buildings',
      buildings.whereType<Map>().map((b) {
        final m = Map<String, dynamic>.from(b);
        return {
          'id': (m['id'] ?? '').toString(),
          'name': (m['name'] ?? '').toString(),
          'code': (m['code'] ?? '').toString(),
          'campus': m['campus']?.toString(),
          'gender': m['gender']?.toString(),
          'status': (m['status'] ?? 'ACTIVE').toString(),
          'synced_at': syncedAt,
        };
      }).toList(),
    );

    // Rooms
    final rooms = (data['rooms'] as List?) ?? const [];
    await localDb.replaceTable(
      'cached_rooms',
      rooms.whereType<Map>().map((r) {
        final m = Map<String, dynamic>.from(r);
        return {
          'id': (m['id'] ?? '').toString(),
          'building_id': m['building_id']?.toString(),
          'building_code': m['building_code']?.toString(),
          'floor_id': m['floor_id']?.toString(),
          'floor_number': m['floor_number'] is num
              ? (m['floor_number'] as num).toInt()
              : null,
          'room_number': (m['room_number'] ?? '').toString(),
          'room_type': m['room_type']?.toString(),
          'capacity': m['capacity'] is num
              ? (m['capacity'] as num).toInt()
              : null,
          'status': m['status']?.toString(),
          'gender_restriction': m['gender_restriction']?.toString(),
          'synced_at': syncedAt,
        };
      }).toList(),
    );

    // Beds
    final beds = (data['beds'] as List?) ?? const [];
    await localDb.replaceTable(
      'cached_beds',
      beds.whereType<Map>().map((b) {
        final m = Map<String, dynamic>.from(b);
        return {
          'id': (m['id'] ?? '').toString(),
          'room_id': m['room_id']?.toString(),
          'bed_number': (m['bed_number'] ?? '').toString(),
          'status': m['status']?.toString(),
          'student_code': m['student_code']?.toString(),
          'student_name': m['student_name']?.toString(),
          'synced_at': syncedAt,
        };
      }).toList(),
    );

    // Allocations
    final allocations = (data['allocations'] as List?) ?? const [];
    await localDb.replaceTable(
      'cached_allocations',
      allocations.whereType<Map>().map((a) {
        final m = Map<String, dynamic>.from(a);
        return {
          'id': (m['id'] ?? '').toString(),
          'student_id': (m['student_id'] ?? '').toString(),
          'full_name': m['full_name']?.toString(),
          'building_code': m['building_code']?.toString(),
          'room_number': m['room_number']?.toString(),
          'bed_number': m['bed_number']?.toString(),
          'status': m['status']?.toString(),
          'allocated_at': m['allocated_at']?.toString(),
          'synced_at': syncedAt,
        };
      }).toList(),
    );

    // Attendance sessions
    final sessions = (data['attendanceSessions'] as List?) ?? const [];
    await localDb.replaceTable(
      'cached_attendance_sessions',
      sessions.whereType<Map>().map((s) {
        final m = Map<String, dynamic>.from(s);
        return {
          'id': (m['id'] ?? '').toString(),
          'title': m['title']?.toString(),
          'attendance_type': m['attendance_type']?.toString(),
          'attendance_date': m['attendance_date']?.toString(),
          'start_time': m['start_time']?.toString(),
          'scheduled_close_time': m['scheduled_close_time']?.toString(),
          'building_id': m['building_id']?.toString(),
          'building_code': m['building_code']?.toString(),
          'building_name': m['building_name']?.toString(),
          'expected_students': m['expected_students'] is num
              ? (m['expected_students'] as num).toInt()
              : null,
          'status': m['status']?.toString(),
          'instructions': m['instructions']?.toString(),
          'synced_at': syncedAt,
        };
      }).toList(),
    );

    // Leaves
    final leaves = (data['leaves'] as List?) ?? const [];
    await localDb.replaceTable(
      'cached_leaves',
      leaves.whereType<Map>().map((l) {
        final m = Map<String, dynamic>.from(l);
        return {
          'id': (m['id'] ?? '').toString(),
          'student_id': (m['student_id'] ?? '').toString(),
          'full_name': m['full_name']?.toString(),
          'leave_type': m['leave_type']?.toString(),
          'start_date': m['start_date']?.toString(),
          'end_date': m['end_date']?.toString(),
          'reason': m['reason']?.toString(),
          'status': m['status']?.toString(),
          'synced_at': syncedAt,
        };
      }).toList(),
    );

    // Complaints
    final complaints = (data['complaints'] as List?) ?? const [];
    await localDb.replaceTable(
      'cached_complaints',
      complaints.whereType<Map>().map((c) {
        final m = Map<String, dynamic>.from(c);
        return {
          'id': (m['id'] ?? '').toString(),
          'student_id': (m['student_id'] ?? '').toString(),
          'full_name': m['full_name']?.toString(),
          'category': m['category']?.toString(),
          'subject': m['subject']?.toString(),
          'description': m['description']?.toString(),
          'status': m['status']?.toString(),
          'synced_at': syncedAt,
        };
      }).toList(),
    );

    // Notifications
    final notifications = (data['notifications'] as List?) ?? const [];
    await localDb.replaceTable(
      'cached_notifications',
      notifications.whereType<Map>().map((n) {
        final m = Map<String, dynamic>.from(n);
        return {
          'id': (m['id'] ?? '').toString(),
          'title': (m['title'] ?? '').toString(),
          'message': (m['message'] ?? '').toString(),
          'is_read': m['is_read'] == true ? 1 : 0,
          'created_at': m['created_at']?.toString(),
          'synced_at': syncedAt,
        };
      }).toList(),
    );

    return true;
  }

  // =========================================================================
  // Conflict / failed operation management
  // =========================================================================

  /// Discard a conflicting/failed operation (explicit user action — never
  /// silently). Returns the removed row so the caller can inform the user.
  Future<void> discardOperation(String operationId) async {
    await localDb.removeOperation(operationId);
    await refreshLocalState();
  }

  /// Retry a failed operation immediately (clears backoff).
  Future<void> retryOperation(String operationId) async {
    await localDb.markOperationStatus(
      operationId,
      status: 'PENDING',
      nextAttemptAt: null,
    );
    await syncAll(reason: 'manual-retry');
  }

  /// Retry all failed/conflict operations.
  Future<void> retryAllFailed() async {
    final failed = await localDb.readTable(
      'sync_queue',
      where: "status IN ('FAILED','CONFLICT')",
    );
    for (final row in failed) {
      await localDb.markOperationStatus(
        row['operation_id'] as String,
        status: 'PENDING',
        nextAttemptAt: null,
      );
    }
    await syncAll(reason: 'manual-retry-all');
  }
}
