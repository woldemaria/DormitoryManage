import 'package:dio/dio.dart';
import 'package:get/get.dart';

import '../../../core/network/api_client.dart';

class DepartmentsController extends GetxController {
  final ApiClient api;
  DepartmentsController({required this.api});

  final isLoading = false.obs;
  final error = RxnString();
  final searchQuery = ''.obs;
  final departments = RxList<dynamic>();

  @override
  void onInit() {
    super.onInit();
    loadDepartments();
  }

  Future<void> loadDepartments() async {
    isLoading.value = true;
    error.value = null;
    try {
      final res = await api.dio.get('/departments');
      final data = res.data;
      final rows = <Map<String, dynamic>>[];

      if (data is List) {
        for (final item in data) {
          if (item is Map) {
            rows.add(_normalizeDepartment(Map<String, dynamic>.from(item)));
          }
        }
      } else if (data is Map && data['items'] is List) {
        for (final item in (data['items'] as List)) {
          if (item is Map) {
            rows.add(_normalizeDepartment(Map<String, dynamic>.from(item)));
          }
        }
      }

      departments.assignAll(rows);
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to load departments');
    } catch (e) {
      error.value = e.toString();
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> createDepartment({
    required String code,
    required String name,
    String? faculty,
  }) async {
    error.value = null;
    try {
      await api.dio.post(
        '/departments',
        data: {
          'code': code.trim().toUpperCase(),
          'name': name.trim(),
          if (faculty != null && faculty.trim().isNotEmpty)
            'faculty': faculty.trim(),
        },
      );
      await loadDepartments();
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to create department');
      return false;
    }
  }

  Future<bool> deleteDepartment(String id) async {
    error.value = null;
    try {
      await api.dio.delete('/departments/$id');
      departments.removeWhere((d) => (d as Map)['id'].toString() == id);
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to delete department');
      return false;
    }
  }

  List<dynamic> get filteredDepartments {
    final q = searchQuery.value.trim().toLowerCase();
    if (q.isEmpty) return departments;
    return departments.where((item) {
      final row = item as Map;
      final code = (row['code'] ?? '').toString().toLowerCase();
      final name = (row['name'] ?? '').toString().toLowerCase();
      final faculty = (row['faculty'] ?? '').toString().toLowerCase();
      return code.contains(q) || name.contains(q) || faculty.contains(q);
    }).toList();
  }

  Map<String, dynamic> _normalizeDepartment(Map<String, dynamic> raw) {
    return <String, dynamic>{
      'id': (raw['id'] ?? raw['code'] ?? '').toString(),
      'code': (raw['code'] ?? '').toString(),
      'name': (raw['name'] ?? '').toString(),
      'faculty': (raw['faculty'] ?? raw['college'] ?? '').toString(),
      'student_count': raw['student_count'] ?? raw['studentCount'] ?? 0,
    };
  }
}
