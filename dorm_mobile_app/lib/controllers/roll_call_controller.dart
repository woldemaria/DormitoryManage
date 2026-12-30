import 'dart:convert';

import 'package:get/get.dart';
import 'package:http/http.dart' as http;

import '../services/auth_session_service.dart';
import '../services/connectivity_service.dart';
import '../services/sync_service.dart';

class RollCallController extends GetxController {
  static const String baseUrl = 'http://127.0.0.1:3000';

  final RxList<Map<String, dynamic>> sessions = <Map<String, dynamic>>[].obs;
  final Rxn<Map<String, dynamic>> activeSession = Rxn<Map<String, dynamic>>();
  final RxList<Map<String, dynamic>> roster = <Map<String, dynamic>>[].obs;
  final RxMap<String, String> statuses = <String, String>{}.obs;
  final RxBool isLoading = false.obs;
  final RxBool isSubmitting = false.obs;
  final RxString blockFilter = ''.obs;
  final RxBool isUsingCachedData = false.obs;

  SyncService? get _sync =>
      Get.isRegistered<SyncService>() ? Get.find<SyncService>() : null;
  ConnectivityService? get _connectivity =>
      Get.isRegistered<ConnectivityService>()
          ? Get.find<ConnectivityService>()
          : null;

  String get _bearerToken {
    if (!Get.isRegistered<AuthSessionService>()) return '';
    return Get.find<AuthSessionService>().token.value.trim();
  }

  @override
  void onInit() {
    super.onInit();
    fetchOpenSessions();
  }

  String? resolveAvatarUrl(Map<String, dynamic> student) {
    final raw = (student['photoUrl'] ?? student['avatarUrl']) as String?;
    if (raw == null || raw.isEmpty) return null;
    return raw.startsWith('http') ? raw : '$baseUrl$raw';
  }

  Future<void> fetchOpenSessions({String? blockId}) async {
    final token = _bearerToken;
    if (token.isEmpty) {
      Get.snackbar('Auth required', 'Missing bearer token');
      return;
    }

    final filter = (blockId ?? blockFilter.value).trim();
    blockFilter.value = filter;

    isLoading.value = true;
    try {
      final uri = Uri.parse(
        '$baseUrl/attendance/sessions',
      ).replace(queryParameters: filter.isEmpty ? null : {'blockId': filter});
      final res = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $token'},
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('Failed to load sessions (${res.statusCode})');
      }

      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final rawList = decoded['sessions'];
      final parsed = rawList is List
          ? rawList.whereType<Map<String, dynamic>>().toList()
          : <Map<String, dynamic>>[];

      sessions.assignAll(parsed);
      isUsingCachedData.value = false;
      if (activeSession.value == null && parsed.isNotEmpty) {
        selectSession(parsed.first);
      }
    } catch (e) {
      // Offline: serve the cached sessions from SQLite.
      final cached = await _readCachedSessions();
      if (cached.isNotEmpty) {
        sessions.assignAll(cached);
        isUsingCachedData.value = true;
        if (activeSession.value == null) {
          selectSession(cached.first);
        }
      } else {
        Get.snackbar('Roll-call error', e.toString());
      }
    } finally {
      isLoading.value = false;
    }
  }

  Future<List<Map<String, dynamic>>> _readCachedSessions() async {
    final sync = _sync;
    if (sync == null) return const [];
    try {
      final rows = await sync.localDb.readTable(
        'cached_attendance_sessions',
        orderBy: 'attendance_date DESC',
      );
      return rows
          .map(
            (r) => <String, dynamic>{
              'id': (r['id'] ?? '').toString(),
              'title': r['title']?.toString() ?? 'Attendance',
              'attendanceType': r['attendance_type']?.toString(),
              'attendanceDate': r['attendance_date']?.toString(),
              'startTime': r['start_time']?.toString(),
              'status': r['status']?.toString() ?? 'SCHEDULED',
              'buildingCode': r['building_code']?.toString(),
              'students': const [],
            },
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void selectSession(Map<String, dynamic> session) {
    activeSession.value = session;
    final rawStudents = session['students'];
    final list = rawStudents is List
        ? rawStudents.whereType<Map<String, dynamic>>().toList()
        : <Map<String, dynamic>>[];

    roster.assignAll(list);
    final nextStatuses = <String, String>{};
    for (final s in list) {
      final id = '${s['studentId'] ?? s['id'] ?? ''}';
      if (id.isNotEmpty) {
        nextStatuses[id] = '${s['status'] ?? 'PRESENT'}';
      }
    }
    statuses.assignAll(nextStatuses);
  }

  void setStatus(String studentId, String status) {
    statuses[studentId] = status;
  }

  Future<void> submitRollCall() async {
    final token = _bearerToken;
    final session = activeSession.value;
    if (token.isEmpty || session == null) return;

    final sessionId = '${session['id'] ?? ''}';
    if (sessionId.isEmpty) return;

    final status = '${session['status'] ?? 'OPEN'}';
    if (status != 'OPEN') {
      Get.snackbar(
        'Session not open',
        'Attendance can only be recorded while the session is OPEN (current: $status)',
      );
      return;
    }

    final records = statuses.entries
        .map((e) => {'studentId': e.key, 'status': e.value})
        .toList();

    final online = _connectivity?.isOnline.value ?? true;
    if (!online) {
      await _queueOffline(sessionId, records);
      return;
    }

    isSubmitting.value = true;
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/attendance/sessions/$sessionId/records'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'records': records}),
      );

      if (res.statusCode < 200 || res.statusCode >= 300) {
        // 400/403/409 etc. are genuine server rejections — surface the error
        // instead of silently queueing an invalid operation.
        if (res.statusCode < 500 && res.statusCode != 408) {
          throw Exception('Submit failed (${res.statusCode}): ${res.body}');
        }
        await _queueOffline(sessionId, records);
        return;
      }

      Get.snackbar('Roll call saved', 'Submitted ${records.length} records');
      await _sync?.syncAll(reason: 'roll-call-submitted');
    } catch (e) {
      // Network error -> fall back to offline queue so nothing is lost.
      if (e is Exception && e.toString().contains('Submit failed (')) {
        Get.snackbar('Submit failed', e.toString());
        return;
      }
      await _queueOffline(sessionId, records);
    } finally {
      isSubmitting.value = false;
    }
  }

  Future<void> _queueOffline(
    String sessionId,
    List<Map<String, dynamic>> records,
  ) async {
    final sync = _sync;
    if (sync == null) {
      Get.snackbar('Offline', 'Local queue unavailable — records not saved');
      return;
    }
    // One operation per (session, student) — idempotent, retried with backoff.
    for (final r in records) {
      await sync.enqueue(
        operationType: 'ATTENDANCE_RECORD',
        payload: {
          'sessionId': sessionId,
          'studentId': r['studentId'],
          'status': r['status'],
        },
      );
    }
    Get.snackbar(
      'Saved offline',
      '${records.length} attendance record(s) queued — will sync when online',
    );
  }
}
