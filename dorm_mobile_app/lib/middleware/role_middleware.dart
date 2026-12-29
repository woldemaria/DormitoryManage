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
    final token = auth.token.value.trim();
    if (token.isEmpty) {
      return RouteSettings(name: loginRoute);
    }

    final currentRole = _resolveRole(auth);
    final allowed = allowedRoles.map((r) => r.trim().toUpperCase()).toSet();
    if (allowed.isNotEmpty && !allowed.contains(currentRole)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (Get.currentRoute != fallbackRoute) {
          Get.snackbar(
            'Access denied',
            'Your role ($currentRole) cannot open this screen.',
            snackPosition: SnackPosition.BOTTOM,
          );
        }
      });
      return RouteSettings(name: fallbackRoute);
    }

    return null;
  }

  String _resolveRole(AuthSessionService auth) {
    final dynamic dyn = auth;
    try {
      final rxRole = dyn.role;
      final value = rxRole is RxString ? rxRole.value : rxRole?.toString();
      if (value != null && value.trim().isNotEmpty) {
        return value.trim().toUpperCase();
      }
    } catch (_) {
      // Fallback if AuthSessionService exposes role inside user/profile map
    }
    return '';
  }
}
