import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../services/auth_session_service.dart';

class RoleMiddleware extends GetMiddleware {
  RoleMiddleware({
    required this.allowedRoles,
    this.loginRoute = '/login',
    this.fallbackRoute = '/student/dashboard',
    super.priority,
  });

  final List<String> allowedRoles;
  final String loginRoute;
  final String fallbackRoute;

  @override
  RouteSettings? redirect(String? route) {
    if (!Get.isRegistered<AuthSessionService>()) {
      return RouteSettings(name: loginRoute);
    }

    final auth = Get.find<AuthSessionService>();

    if (auth.token.value.trim().isEmpty) {
      return RouteSettings(name: loginRoute);
    }

    final currentRole = auth.role.value.trim().toUpperCase();

    final allowed = allowedRoles
        .map((role) => role.trim().toUpperCase())
        .toSet();

    if (currentRole.isEmpty || !allowed.contains(currentRole)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Get.snackbar(
          'Access denied',
          'You do not have permission to access this page.',
          snackPosition: SnackPosition.BOTTOM,
        );
      });

      return RouteSettings(name: fallbackRoute);
    }

    return null;
  }
}
