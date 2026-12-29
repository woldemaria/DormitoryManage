import 'dart:async';
import 'package:dio/dio.dart';

class ApiClient {
  final Dio dio;
  FutureOr<void> Function()? onUnauthorized;
  bool _handlingUnauthorized = false;

  ApiClient({
    String baseUrl = 'http://10.0.2.2:3000',
    this.onUnauthorized,
  }) : dio = Dio(
          BaseOptions(
            baseUrl: baseUrl,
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
