import 'package:get/get.dart';

import '../../../core/network/api_client.dart';

class AuditLogsController extends GetxController {
  final ApiClient api;
  AuditLogsController({required this.api});

  final isLoading = false.obs;
  final error = RxnString();
  final logs = RxList<dynamic>();
  final entityFilter = ''.obs;

  @override
  void onInit() {
    super.onInit();
    fetchLogs();
  }

  Future<void> fetchLogs() async {
    isLoading.value = true;
    error.value = null;
    try {
      final res = await api.dio.get(
        '/settings/audit-logs',
        queryParameters: {
          if (entityFilter.value.isNotEmpty) 'entity': entityFilter.value,
          'limit': 50,
        },
      );
      final data = res.data;
      if (data is List) {
        logs.assignAll(
          data.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        );
      } else if (data is Map && data['items'] is List) {
        logs.assignAll(
          (data['items'] as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList(),
        );
      } else {
        logs.clear();
      }
    } catch (e) {
      error.value = e.toString();
    } finally {
      isLoading.value = false;
    }
  }
}
