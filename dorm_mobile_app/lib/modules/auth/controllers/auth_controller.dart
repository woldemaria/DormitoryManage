import 'package:dio/dio.dart';
import 'package:get/get.dart';
import '../../../core/network/api_client.dart';

class AuthController extends GetxController {
  final ApiClient api;
  AuthController({required this.api});

  final isLoading = false.obs;
  final error = RxnString();
  final accessToken = RxnString();
  final userRole = ''.obs;
  final userEmail = ''.obs;

  Future<bool> login({
    required String email,
    required String password,
    String? baseUrl,
  }) async {
    isLoading.value = true;
    error.value = null;
    try {
      if (baseUrl != null && baseUrl.trim().isNotEmpty) {
        api.dio.options.baseUrl = baseUrl.trim();
      }

      final res = await api.dio.post(
        '/auth/login',
        data: {
          'email': email.trim(),
          'password': password,
        },
      );

      final data = res.data;
      final token = data is Map
          ? (data['accessToken'] ?? data['access_token'] ?? data['token'])?.toString()
          : null;

      if (token == null || token.isEmpty) {
        error.value = 'Login succeeded but no access token returned';
        return false;
      }

      accessToken.value = token;
      api.dio.options.headers['Authorization'] = 'Bearer $token';

      if (data is Map && data['user'] is Map) {
        final user = data['user'] as Map;
        userRole.value = (user['role'] ?? '').toString();
        userEmail.value = (user['email'] ?? email).toString();
      } else {
        userEmail.value = email.trim();
      }

      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Login failed');
      return false;
    } catch (e) {
      error.value = e.toString();
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  void logout() {
    accessToken.value = null;
    userRole.value = '';
    userEmail.value = '';
    api.dio.options.headers.remove('Authorization');
  }
}
