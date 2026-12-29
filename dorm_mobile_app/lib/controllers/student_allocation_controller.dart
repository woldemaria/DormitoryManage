import 'dart:convert';

import 'package:get/get.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../services/api_error_handler.dart';
import '../services/auth_session_service.dart';

class StudentAllocationController extends GetxController {
  final isLoading = false.obs;
  final allocation = Rxn<Map<String, dynamic>>();
  final lastError = ''.obs;

  String get _token => Get.isRegistered<AuthSessionService>()
      ? Get.find<AuthSessionService>().token.value.trim()
      : '';

  Future<void> loadMyAllocation() async {
    if (_token.isEmpty) return;
    isLoading.value = true;
    lastError.value = '';
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/auth/me');
      final res = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $_token'},
      );
      ApiErrorHandler.ensureSuccess(
        res,
        fallbackMessage: 'Failed to load allocation',
      );

      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        final nested = decoded['allocation'] ?? decoded['dormAllocation'];
        allocation.value = nested is Map<String, dynamic> ? nested : decoded;
      }
    } catch (e) {
      lastError.value = e.toString();
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> requestAutoAllocation() async {
    if (_token.isEmpty) {
      Get.snackbar('Auth required', 'Missing bearer token');
      return false;
    }
    isLoading.value = true;
    lastError.value = '';
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/allocations/auto-assign');
      final res = await http.post(
        uri,
        headers: {
          'Authorization': 'Bearer $_token',
          'Content-Type': 'application/json',
        },
      );
      ApiErrorHandler.ensureSuccess(
        res,
        fallbackMessage: 'Auto-allocation failed',
      );
      await loadMyAllocation();
      Get.snackbar('Allocation updated', 'Bed assigned successfully');
      return true;
    } catch (e) {
      lastError.value = e.toString();
      Get.snackbar('Allocation failed', lastError.value);
      return false;
    } finally {
      isLoading.value = false;
    }
  }
}
