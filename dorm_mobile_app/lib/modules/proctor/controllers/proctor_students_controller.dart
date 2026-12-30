import 'dart:async';

import 'package:dio/dio.dart';
import 'package:get/get.dart';

import '../../../core/network/api_client.dart';

class ProctorStudentsController extends GetxController {
  final ApiClient api;

  ProctorStudentsController({required this.api});

  final students = <Map<String, dynamic>>[].obs;
  final isLoading = false.obs;
  final error = RxnString();

  final searchQuery = ''.obs;
  final currentPage = 1.obs;
  final pageSize = 20.obs;
  final totalItems = 0.obs;

  Timer? _searchTimer;
  int _requestNumber = 0;

  int get totalPages =>
      totalItems.value == 0 ? 1 : (totalItems.value / pageSize.value).ceil();

  @override
  void onInit() {
    super.onInit();
    loadStudents();
  }

  Future<void> loadStudents({int? page}) async {
    if (page != null) {
      currentPage.value = page;
    }

    final requestNumber = ++_requestNumber;

    isLoading.value = true;
    error.value = null;

    try {
      final response = await api.dio.get(
        '/students/assigned',
        queryParameters: {
          'page': currentPage.value,
          'limit': pageSize.value,
          if (searchQuery.value.trim().isNotEmpty)
            'search': searchQuery.value.trim(),
        },
      );

      if (requestNumber != _requestNumber) return;

      final data = response.data;
      dynamic rawItems;

      if (data is List) {
        rawItems = data;
      } else if (data is Map) {
        rawItems = data['items'] ?? data['data'] ?? [];
      }

      if (rawItems is! List) {
        throw Exception('Unexpected students API response format');
      }

      final parsed = <Map<String, dynamic>>[];

      for (final item in rawItems) {
        if (item is Map) {
          parsed.add(Map<String, dynamic>.from(item));
        }
      }

      students.assignAll(parsed);

      if (data is Map) {
        final total =
            data['total'] ??
            (data['pagination'] is Map ? data['pagination']['total'] : null);

        if (total != null) {
          totalItems.value = int.tryParse(total.toString()) ?? parsed.length;
        } else {
          totalItems.value = parsed.length;
        }
      } else {
        totalItems.value = parsed.length;
      }
    } on DioException catch (e) {
      if (requestNumber != _requestNumber) return;

      final body = e.response?.data;

      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : e.response?.statusCode == 403
          ? 'You are not authorized to view these students.'
          : e.response?.statusCode == 401
          ? 'Your session has expired. Please log in again.'
          : e.message ?? 'Unable to load assigned students.';
    } catch (e) {
      if (requestNumber == _requestNumber) {
        error.value = e.toString();
      }
    } finally {
      if (requestNumber == _requestNumber) {
        isLoading.value = false;
      }
    }
  }

  void search(String value) {
    searchQuery.value = value;
    _searchTimer?.cancel();

    _searchTimer = Timer(const Duration(milliseconds: 450), () {
      loadStudents(page: 1);
    });
  }

  Future<void> nextPage() async {
    if (currentPage.value < totalPages && !isLoading.value) {
      await loadStudents(page: currentPage.value + 1);
    }
  }

  Future<void> previousPage() async {
    if (currentPage.value > 1 && !isLoading.value) {
      await loadStudents(page: currentPage.value - 1);
    }
  }

  @override
  void onClose() {
    _searchTimer?.cancel();
    super.onClose();
  }
}
