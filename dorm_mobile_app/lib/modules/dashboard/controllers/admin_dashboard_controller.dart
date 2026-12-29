import 'package:dio/dio.dart';
import 'package:get/get.dart';
import '../../../core/network/api_client.dart';
import '../../allocation/controllers/allocation_controller.dart';

class AdminDashboardController extends GetxController {
  final ApiClient api;
  final AllocationController allocationController;

  AdminDashboardController({
    required this.api,
    required this.allocationController,
  });

  final isLoading = false.obs;
  final error = RxnString();
  final pendingClearances = 0.obs;
  final openMaintenance = 0.obs;
  final recentAuditCount = 0.obs;

  @override
  void onInit() {
    super.onInit();
    refreshSummary();
  }

  Future<void> refreshSummary() async {
    isLoading.value = true;
    error.value = null;
    try {
      final results = await Future.wait([
        _safeGetCount('/clearance/pending'),
        _safeGetCount('/settings/audit-logs', query: {'limit': 20}),
      ]);
      pendingClearances.value = results[0];
      recentAuditCount.value = results[1];
    } on DioException catch (e) {
      error.value = e.message ?? 'Failed to load dashboard metrics';
    } catch (e) {
      error.value = e.toString();
    } finally {
      isLoading.value = false;
    }
  }

  Future<int> _safeGetCount(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    try {
      final res = await api.dio.get(path, queryParameters: query);
      final data = res.data;
      if (data is List) return data.length;
      if (data is Map) {
        if (data['total'] is int) return data['total'] as int;
        if (data['items'] is List) return (data['items'] as List).length;
      }
      return 0;
    } on DioException {
      return 0;
    }
  }
}
