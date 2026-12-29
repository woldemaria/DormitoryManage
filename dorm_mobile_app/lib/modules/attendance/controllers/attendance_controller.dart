import 'package:dio/dio.dart';
import 'package:get/get.dart';
import '../../../core/network/api_client.dart';

class AttendanceController extends GetxController {
  final ApiClient api;

  AttendanceController({required this.api});

  final isLoading = false.obs;
  final isSubmitting = false.obs;
  final error = RxnString();
  final statusFilter = 'ALL'.obs;
  final records = <Map<String, dynamic>>[].obs;

  @override
  void onInit() {
    super.onInit();
    loadAttendance();
  }

  Future<void> loadAttendance() async {
    isLoading.value = true;
    error.value = null;

    try {
      final response = await api.dio.get('/attendance/report');
      final data = response.data;
      final rows = <Map<String, dynamic>>[];

      if (data is Map && data['records'] is List) {
        for (final item in data['records'] as List) {
          if (item is Map) {
            rows.add(_normalizeRecord(
              Map<String, dynamic>.from(item),
            ));
          }
        }
      } else if (data is List) {
        for (final item in data) {
          if (item is Map) {
            rows.add(_normalizeRecord(
              Map<String, dynamic>.from(item),
            ));
          }
        }
      }

      records.assignAll(rows);
    } on DioException catch (e) {
      error.value = _extractError(e);
    } catch (e) {
      error.value = e.toString();
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> recordCheckIn({
    required String studentId,
    required String status,
    String? notes,
  }) async {
    error.value = null;
    isSubmitting.value = true;

    try {
      await api.dio.post(
        '/attendance/check-in',
        data: {
          'studentNumber': studentId.trim(),
          'status': status.toUpperCase(),
          'sessionType': 'NIGHT_CHECK',
          if (notes != null && notes.trim().isNotEmpty)
            'notes': notes.trim(),
        },
      );

      await loadAttendance();
      return true;
    } on DioException catch (e) {
      error.value = _extractError(e);
      return false;
    } catch (e) {
      error.value = e.toString();
      return false;
    } finally {
      isSubmitting.value = false;
    }
  }

  List<Map<String, dynamic>> get filteredRecords {
    if (statusFilter.value == 'ALL') {
      return records.toList();
    }

    return records.where((item) {
      return (item['status'] ?? '').toString().toUpperCase() ==
          statusFilter.value;
    }).toList();
  }

  Map<String, dynamic> _normalizeRecord(Map<String, dynamic> raw) {
    return {
      'id': (raw['id'] ?? '').toString(),
      'student_id': (
        raw['student_id'] ??
        raw['student_number'] ??
        raw['studentId'] ??
        ''
      ).toString(),
      'student_name': (
        raw['student_name'] ??
        raw['studentName'] ??
        ''
      ).toString(),
      'status': (raw['status'] ?? 'PRESENT').toString().toUpperCase(),
      'timestamp': (
        raw['timestamp'] ??
        raw['created_at'] ??
        raw['createdAt'] ??
        ''
      ).toString(),
      'notes': (raw['notes'] ?? '').toString(),
    };
  }

  String _extractError(DioException e) {
    final body = e.response?.data;

    if (body is Map && body['message'] != null) {
      final message = body['message'];

      if (message is List) {
        return message.join(', ');
      }

      return message.toString();
    }

    return e.message ?? 'Attendance request failed';
  }
}
