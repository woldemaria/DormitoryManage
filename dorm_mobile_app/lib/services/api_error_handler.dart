import 'dart:convert';

import 'package:get/get.dart';
import 'package:http/http.dart' as http;

import 'auth_session_service.dart';

class ApiException implements Exception {
  ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class ApiErrorHandler {
  static const String loginRoute = '/login';
  static bool _isHandlingUnauthorized = false;

  static void ensureSuccess(
    http.Response response, {
    String fallbackMessage = 'Request failed',
  }) {
    ensureStatusSuccess(
      response.statusCode,
      response.body,
      fallbackMessage: fallbackMessage,
    );
  }

  static void ensureStatusSuccess(
    int statusCode,
    String body, {
    String fallbackMessage = 'Request failed',
  }) {
    if (statusCode >= 200 && statusCode < 300) return;

    final message = _extractMessage(body) ?? fallbackMessage;

    if (statusCode == 401) {
      _handleUnauthorized(message);
      throw ApiException(401, message);
    }

    if (statusCode == 403) {
      Get.snackbar(
        'Access denied',
        message.isEmpty
            ? 'Your role does not have permission for this action.'
            : message,
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Get.theme.colorScheme.errorContainer,
        colorText: Get.theme.colorScheme.onErrorContainer,
      );
      throw ApiException(403, message);
    }

    throw ApiException(statusCode, message);
  }

  static void _handleUnauthorized(String message) {
    if (Get.isRegistered<AuthSessionService>()) {
      final auth = Get.find<AuthSessionService>();
      auth.token.value = '';
    }

    if (_isHandlingUnauthorized) return;
    _isHandlingUnauthorized = true;

    Get.snackbar(
      'Session expired',
      message.isEmpty ? 'Please sign in again.' : message,
      snackPosition: SnackPosition.BOTTOM,
    );

    if (Get.currentRoute != loginRoute) {
      Get.offAllNamed<void>(loginRoute)?.whenComplete(() {
        _isHandlingUnauthorized = false;
      });
    } else {
      _isHandlingUnauthorized = false;
    }
  }

  static String? _extractMessage(String body) {
    if (body.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final msg = decoded['message'];
        if (msg is List) return msg.join(', ');
        if (msg != null) return msg.toString();
      }
    } catch (_) {
      // Plain text body fallback
    }
    return body.trim();
  }
}
