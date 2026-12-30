import 'package:get/get.dart';

import '../../../core/network/api_client.dart';

class SettingsController extends GetxController {
  final ApiClient api;
  SettingsController({required this.api});

  final baseUrl = 'http://10.0.2.2:3000'.obs;
  final offlineCacheEnabled = true.obs;
  final statusMessage = RxnString();

  @override
  void onInit() {
    super.onInit();
    final current = api.dio.options.baseUrl;
    if (current.isNotEmpty) {
      baseUrl.value = current;
    }
  }

  void updateBaseUrl(String url) {
    final cleaned = url.trim();
    if (cleaned.isEmpty) return;
    api.dio.options.baseUrl = cleaned;
    baseUrl.value = cleaned;
    statusMessage.value = 'API base URL updated to $cleaned';
  }
}
