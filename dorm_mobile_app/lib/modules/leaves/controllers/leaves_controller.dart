import 'package:dio/dio.dart';
import 'package:get/get.dart';
import '../../../core/network/api_client.dart';

class LeavesController extends GetxController {
  final ApiClient api;
  LeavesController({required this.api});

  final isLoading = false.obs;
  final error = RxnString();
  final statusFilter = 'ALL'.obs;
  final leaves = RxList<dynamic>();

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

  Future<bool> submitLeave({
    required String studentId,
    required String reason,
    required String startDate,
    required String endDate,
  }) async {
    error.value = null;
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
      await loadLeaves();
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to submit leave request');
      return false;
    }
  }

  Future<bool> decideLeave(String id, bool approved) async {
    error.value = null;
    final status = approved ? 'APPROVED' : 'REJECTED';
    try {
      await api.dio.patch(
        '/leaves/$id/status',
        data: {'status': status},
      );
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
      return (row['status'] ?? '').toString().toUpperCase() == statusFilter.value;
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
