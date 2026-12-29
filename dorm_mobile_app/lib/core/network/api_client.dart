import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

final String _defaultApiBaseUrl = kIsWeb
    ? 'http://127.0.0.1:3000'
    : defaultTargetPlatform == TargetPlatform.android
        ? 'http://10.0.2.2:3000'
        : 'http://127.0.0.1:3000';

class ApiClient {
  final Dio dio;
  FutureOr<void> Function()? onUnauthorized;
  bool _handlingUnauthorized = false;

  ApiClient({
    String? baseUrl,
    this.onUnauthorized,
  })  : dio = Dio(
          BaseOptions(
            baseUrl: baseUrl ?? _defaultApiBaseUrl,
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 15),
          ),
        ) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onError: (error, handler) async {
          final status = error.response?.statusCode;
          final path = error.requestOptions.path;
          final isAuthEndpoint =
              path.contains('/auth/login') || path.contains('/auth/refresh');

          if (status == 401 &&
              !isAuthEndpoint &&
              onUnauthorized != null &&
              !_handlingUnauthorized) {
            _handlingUnauthorized = true;
            try {
              await onUnauthorized!();
            } finally {
              _handlingUnauthorized = false;
            }
          }
          handler.next(error);
        },
      ),
    );
  }

  void setBearerToken(String? token) {
    if (token == null || token.trim().isEmpty) {
      dio.options.headers.remove('Authorization');
    } else {
      dio.options.headers['Authorization'] = 'Bearer ${token.trim()}';
    }
  }
}
