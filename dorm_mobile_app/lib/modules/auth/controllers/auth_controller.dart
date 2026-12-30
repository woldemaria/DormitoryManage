import 'package:dio/dio.dart';
import 'package:get/get.dart';

import '../../../services/auth_session_service.dart';

import '../../../core/network/api_client.dart';

class AuthController extends GetxController {
  final RxnString avatarUrl = RxnString();

  void setAvatarUrl(String? rawUrl) {
    final trimmed = rawUrl?.trim();
    avatarUrl.value = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  void hydrateAvatarFromPayload(dynamic payload) {
    if (payload is! Map) return;
    final candidates = <dynamic>[
      payload,
      if (payload['data'] is Map) payload['data'],
      if (payload['user'] is Map) payload['user'],
      if (payload['data'] is Map && (payload['data'] as Map)['user'] is Map)
        (payload['data'] as Map)['user'],
    ];

    for (final map in candidates) {
      if (map is! Map) continue;
      final raw =
          map['avatarUrl'] ??
          map['avatar_url'] ??
          map['photoUrl'] ??
          map['photo_url'];
      if (raw != null && raw.toString().trim().isNotEmpty) {
        setAvatarUrl(raw.toString());
        return;
      }
    }
  }

  Future<void> refreshMeAvatar() async {
    try {
      final res = await api.dio.get('/auth/me');
      hydrateAvatarFromPayload(res.data);
    } catch (_) {}
  }

  final ApiClient api;
  AuthController({required this.api});

  final isLoading = false.obs;
  final error = RxnString();
  final accessToken = RxnString();
  final userRole = ''.obs;
  final userEmail = ''.obs;

  bool get isStudent => userRole.value.trim().toUpperCase() == 'STUDENT';
  bool get isAdmin => userRole.value.trim().toUpperCase() == 'ADMIN';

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
        data: {'email': email.trim(), 'password': password},
      );

      final data = res.data;
      final token = data is Map
          ? (data['accessToken'] ?? data['access_token'] ?? data['token'])
                ?.toString()
          : null;

      if (token == null || token.isEmpty) {
        error.value = 'Login succeeded but no access token returned';
        return false;
      }

      final rawRole = data is Map
          ? (data['user'] is Map
                ? (data['user']['role'] ?? data['role'])
                : data['role'])
          : null;

      final resolvedRole = (rawRole ?? '').toString().trim().toUpperCase();

      if (resolvedRole.isEmpty) {
        error.value = 'Login response does not contain a valid user role';
        return false;
      }

      accessToken.value = token;
      userRole.value = resolvedRole;
      api.dio.options.headers['Authorization'] = 'Bearer $token';

      if (!Get.isRegistered<AuthSessionService>()) {
        Get.put<AuthSessionService>(
          AuthSessionService(),
          permanent: true,
        );
      }

      Get.find<AuthSessionService>().setSession(
        accessToken: token,
        userRole: resolvedRole,
      );

      if (data is Map && data['user'] is Map) {
        final user = data['user'] as Map;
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
