import 'package:dio/dio.dart';
import 'package:get/get.dart';

import '../../../core/network/api_client.dart';

class ComplaintsController extends GetxController {
  final ApiClient api;
  ComplaintsController({required this.api});

  final isLoading = false.obs;
  final error = RxnString();
  final statusFilter = 'ALL'.obs;
  final complaints = RxList<dynamic>();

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

  Future<bool> submitComplaint({
    required String studentId,
    required String category,
    required String description,
  }) async {
    error.value = null;
    try {
      await api.dio.post(
        '/complaints',
        data: {
          'studentId': studentId.trim(),
          'category': category,
          'description': description.trim(),
        },
      );
      await loadComplaints();
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to submit complaint');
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
