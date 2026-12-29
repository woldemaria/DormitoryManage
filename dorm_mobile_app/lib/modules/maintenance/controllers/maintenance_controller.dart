import 'package:dio/dio.dart';
import 'package:get/get.dart';
import '../../../core/network/api_client.dart';

class MaintenanceController extends GetxController {
  final ApiClient api;
  MaintenanceController({required this.api});

  final isLoading = false.obs;
  final error = RxnString();
  final statusFilter = 'ALL'.obs;
  final tickets = RxList<dynamic>();

  @override
  void onInit() {
    super.onInit();
    loadTickets();
  }

  Future<void> loadTickets() async {
    isLoading.value = true;
    error.value = null;
    try {
      final res = await api.dio.get('/maintenance');
      final data = res.data;
      final rows = <Map<String, dynamic>>[];

      if (data is List) {
        for (final item in data) {
          if (item is Map) {
            rows.add(_normalizeTicket(Map<String, dynamic>.from(item)));
          }
        }
      } else if (data is Map && data['items'] is List) {
        for (final item in (data['items'] as List)) {
          if (item is Map) {
            rows.add(_normalizeTicket(Map<String, dynamic>.from(item)));
          }
        }
      }

      tickets.assignAll(rows);
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to load maintenance tickets');
    } catch (e) {
      error.value = e.toString();
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> createTicket({
    required String studentId,
    required String roomNumber,
    required String issue,
    String priority = 'MEDIUM',
  }) async {
    error.value = null;
    try {
      await api.dio.post(
        '/maintenance',
        data: {
          'studentId': studentId.trim(),
          'roomNumber': roomNumber.trim(),
          'issue': issue.trim(),
          'priority': priority,
        },
      );
      await loadTickets();
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to create maintenance ticket');
      return false;
    }
  }

  Future<bool> updateStatus(String id, String status) async {
    error.value = null;
    try {
      await api.dio.patch(
        '/maintenance/$id/status',
        data: {'status': status},
      );
      await loadTickets();
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to update ticket status');
      return false;
    }
  }

  List<dynamic> get filteredTickets {
    if (statusFilter.value == 'ALL') return tickets;
    return tickets.where((item) {
      final row = item as Map;
      return (row['status'] ?? '').toString().toUpperCase() == statusFilter.value;
    }).toList();
  }

  Map<String, dynamic> _normalizeTicket(Map<String, dynamic> raw) {
    return <String, dynamic>{
      'id': (raw['id'] ?? '').toString(),
      'student_id': (raw['student_id'] ?? raw['studentId'] ?? '').toString(),
      'room_number': (raw['room_number'] ?? raw['roomNumber'] ?? '').toString(),
      'issue': (raw['issue'] ?? raw['description'] ?? '').toString(),
      'priority': (raw['priority'] ?? 'MEDIUM').toString().toUpperCase(),
      'status': (raw['status'] ?? 'OPEN').toString().toUpperCase(),
    };
  }
}
