import 'package:dio/dio.dart';
import 'package:get/get.dart';

import '../../../core/network/api_client.dart';
import '../../../services/connectivity_service.dart';
import '../../../services/sync_service.dart';

class ComplaintsController extends GetxController {
  final ApiClient api;
  ComplaintsController({required this.api});

  final isLoading = false.obs;
  final error = RxnString();
  final statusFilter = 'ALL'.obs;
  final complaints = RxList<dynamic>();

  SyncService? get _sync =>
      Get.isRegistered<SyncService>() ? Get.find<SyncService>() : null;
  ConnectivityService? get _connectivity =>
      Get.isRegistered<ConnectivityService>()
          ? Get.find<ConnectivityService>()
          : null;

  @override
  void onInit() {
    super.onInit();
    loadComplaints();
  }

  Future<void> loadComplaints() async {
    isLoading.value = true;
    error.value = null;
    try {
      final res = await api.dio.get('/complaints');
      final data = res.data;
      final rows = <Map<String, dynamic>>[];

      if (data is List) {
        for (final item in data) {
          if (item is Map) {
            rows.add(_normalizeComplaint(Map<String, dynamic>.from(item)));
          }
        }
      } else if (data is Map && data['items'] is List) {
        for (final item in (data['items'] as List)) {
          if (item is Map) {
            rows.add(_normalizeComplaint(Map<String, dynamic>.from(item)));
          }
        }
      }

      complaints.assignAll(rows);
    } on DioException catch (e) {
      final cached = await _readCachedComplaints();
      if (cached.isNotEmpty) {
        complaints.assignAll(cached);
      }
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to load complaints');
    } catch (e) {
      error.value = e.toString();
    } finally {
      isLoading.value = false;
    }
  }

  Future<List<Map<String, dynamic>>> _readCachedComplaints() async {
    final sync = _sync;
    if (sync == null) return const [];
    try {
      final rows = await sync.localDb.readTable('cached_complaints');
      return rows.map(_normalizeComplaint).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<bool> submitComplaint({
    required String studentId,
    required String category,
    required String description,
  }) async {
    error.value = null;
    final online = _connectivity?.isOnline.value ?? true;
    if (!online) {
      return _queueComplaintOffline(studentId, category, description);
    }
    try {
      await api.dio.post(
        '/complaints',
        data: {
          'studentId': studentId.trim(),
          'category': category,
          'description': description.trim(),
        },
      );
      await _sync?.syncAll(reason: 'complaint-created');
      await loadComplaints();
      return true;
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      if (statusCode == null || statusCode >= 500) {
        return _queueComplaintOffline(studentId, category, description);
      }
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to submit complaint');
      return false;
    }
  }

  Future<bool> _queueComplaintOffline(
    String studentId,
    String category,
    String description,
  ) async {
    final sync = _sync;
    if (sync == null) {
      error.value = 'Offline queue unavailable';
      return false;
    }
    await sync.enqueue(
      operationType: 'COMPLAINT_CREATE',
      payload: {
        'studentId': studentId.trim(),
        'category': category,
        'subject': description.trim().isEmpty ? 'Complaint' : description.trim(),
        'description': description.trim(),
      },
    );
    complaints.insert(0, {
      'id': 'pending-${DateTime.now().millisecondsSinceEpoch}',
      'student_id': studentId.trim(),
      'category': category.toString().toUpperCase(),
      'description': description.trim(),
      'resolution': '',
      'status': 'PENDING_SYNC',
    });
    return true;
  }

  Future<bool> assignComplaint(
    String id, {
    String? assignedTo,
    String? notes,
  }) async {
    error.value = null;
    try {
      await api.dio.post('/complaints/$id/assign', data: {
        'assignedTo': ?assignedTo,
        'notes': ?notes,
      });
      await loadComplaints();
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to assign complaint');
      return false;
    }
  }

  Future<bool> updateProgress(
    String id, {
    required String status,
    String? progressNotes,
  }) async {
    error.value = null;
    try {
      await api.dio.patch('/complaints/$id/progress', data: {
        'status': status,
        'progressNotes': ?progressNotes,
      });
      await loadComplaints();
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to update progress');
      return false;
    }
  }

  Future<bool> addFeedback(
    String id, {
    required String feedback,
    int? rating,
  }) async {
    error.value = null;
    try {
      await api.dio.post('/complaints/$id/feedback', data: {
        'feedback': feedback.trim(),
        'rating': ?rating,
      });
      await loadComplaints();
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to add feedback');
      return false;
    }
  }

  Future<bool> resolveComplaint(String id, {String? resolution}) async {
    error.value = null;
    try {
      await api.dio.patch(
        '/complaints/$id/resolve',
        data: {
          'status': 'RESOLVED',
          if (resolution != null && resolution.trim().isNotEmpty)
            'resolution': resolution.trim(),
        },
      );
      await loadComplaints();
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to resolve complaint');
      return false;
    }
  }

  List<dynamic> get filteredComplaints {
    if (statusFilter.value == 'ALL') return complaints;
    return complaints.where((item) {
      final row = item as Map;
      return (row['status'] ?? 'OPEN').toString().toUpperCase() ==
          statusFilter.value;
    }).toList();
  }

  Map<String, dynamic> _normalizeComplaint(Map<String, dynamic> raw) {
    return <String, dynamic>{
      'id': (raw['id'] ?? '').toString(),
      'student_id': (raw['student_id'] ?? raw['studentId'] ?? '').toString(),
      'category': (raw['category'] ?? 'GENERAL').toString().toUpperCase(),
      'description': (raw['description'] ?? raw['message'] ?? '').toString(),
      'resolution': (raw['resolution'] ?? raw['response'] ?? '').toString(),
      'status': (raw['status'] ?? 'OPEN').toString().toUpperCase(),
    };
  }
}
