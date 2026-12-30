import 'package:dio/dio.dart';
import 'package:get/get.dart';

import '../../../core/network/api_client.dart';
import '../../../services/connectivity_service.dart';
import '../../../services/sync_service.dart';

class LeavesController extends GetxController {
  final ApiClient api;
  LeavesController({required this.api});

  final isLoading = false.obs;
  final error = RxnString();
  final statusFilter = 'ALL'.obs;
  final leaves = RxList<dynamic>();

  SyncService? get _sync =>
      Get.isRegistered<SyncService>() ? Get.find<SyncService>() : null;
  ConnectivityService? get _connectivity =>
      Get.isRegistered<ConnectivityService>()
          ? Get.find<ConnectivityService>()
          : null;

  @override
  void onInit() {
    super.onInit();
    loadLeaves();
  }

  Future<void> loadLeaves() async {
    isLoading.value = true;
    error.value = null;
    try {
      final res = await api.dio.get('/leaves');
      final data = res.data;
      final rows = <Map<String, dynamic>>[];

      if (data is List) {
        for (final item in data) {
          if (item is Map) {
            rows.add(_normalizeLeave(Map<String, dynamic>.from(item)));
          }
        }
      } else if (data is Map && data['items'] is List) {
        for (final item in (data['items'] as List)) {
          if (item is Map) {
            rows.add(_normalizeLeave(Map<String, dynamic>.from(item)));
          }
        }
      }

      leaves.assignAll(rows);
    } on DioException catch (e) {
      // Offline or network failure: fall back to the SQLite cache.
      final cached = await _readCachedLeaves();
      if (cached.isNotEmpty) {
        leaves.assignAll(cached);
      }
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to load leave requests');
    } catch (e) {
      error.value = e.toString();
    } finally {
      isLoading.value = false;
    }
  }

  Future<List<Map<String, dynamic>>> _readCachedLeaves() async {
    final sync = _sync;
    if (sync == null) return const [];
    try {
      final rows = await sync.localDb.readTable('cached_leaves');
      return rows.map(_normalizeLeave).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<bool> submitLeave({
    required String studentId,
    required String reason,
    required String startDate,
    required String endDate,
  }) async {
    error.value = null;
    final online = _connectivity?.isOnline.value ?? true;
    if (!online) {
      return _queueLeaveOffline(studentId, reason, startDate, endDate);
    }
    try {
      await api.dio.post(
        '/leaves',
        data: {
          'studentId': studentId.trim(),
          'reason': reason.trim(),
          'startDate': startDate.trim(),
          'endDate': endDate.trim(),
        },
      );
      await _sync?.syncAll(reason: 'leave-created');
      await loadLeaves();
      return true;
    } on DioException catch (e) {
      // Network error while online-marked -> queue offline instead of losing it.
      final statusCode = e.response?.statusCode;
      if (statusCode == null || statusCode >= 500) {
        return _queueLeaveOffline(studentId, reason, startDate, endDate);
      }
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to submit leave request');
      return false;
    }
  }

  Future<bool> _queueLeaveOffline(
    String studentId,
    String reason,
    String startDate,
    String endDate,
  ) async {
    final sync = _sync;
    if (sync == null) {
      error.value = 'Offline queue unavailable';
      return false;
    }
    await sync.enqueue(
      operationType: 'LEAVE_CREATE',
      payload: {
        'studentId': studentId.trim(),
        'leaveType': 'PERSONAL',
        'reason': reason.trim(),
        'startDate': startDate.trim(),
        'endDate': endDate.trim(),
      },
    );
    // Reflect the pending draft in the list immediately.
    leaves.insert(0, {
      'id': 'pending-${DateTime.now().millisecondsSinceEpoch}',
      'student_id': studentId.trim(),
      'reason': reason.trim(),
      'start_date': startDate.trim(),
      'end_date': endDate.trim(),
      'status': 'PENDING_SYNC',
    });
    return true;
  }

  Future<bool> decideLeave(String id, bool approved) async {
    error.value = null;
    final status = approved ? 'APPROVED' : 'REJECTED';
    try {
      await api.dio.patch('/leaves/$id/status', data: {'status': status});
      await loadLeaves();
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to update leave status');
      return false;
    }
  }

  List<dynamic> get filteredLeaves {
    if (statusFilter.value == 'ALL') return leaves;
    return leaves.where((item) {
      final row = item as Map;
      return (row['status'] ?? '').toString().toUpperCase() ==
          statusFilter.value;
    }).toList();
  }

  Map<String, dynamic> _normalizeLeave(Map<String, dynamic> raw) {
    return <String, dynamic>{
      'id': (raw['id'] ?? '').toString(),
      'student_id': (raw['student_id'] ?? raw['studentId'] ?? '').toString(),
      'reason': (raw['reason'] ?? '').toString(),
      'start_date': (raw['start_date'] ?? raw['startDate'] ?? '').toString(),
      'end_date': (raw['end_date'] ?? raw['endDate'] ?? '').toString(),
      'status': (raw['status'] ?? 'PENDING').toString().toUpperCase(),
    };
  }
}
