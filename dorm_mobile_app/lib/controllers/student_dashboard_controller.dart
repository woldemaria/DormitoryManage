import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../services/auth_session_service.dart';

class StudentDashboardController extends GetxController {
  static const String baseUrl =
      'http://127.0.0.1:3000'; // Use 10.0.2.2 on Android emulator

  final ImagePicker _picker = ImagePicker();

  final RxString authToken = ''.obs;
  final me = Rxn<Map<String, dynamic>>();
  final RxBool isLoadingMe = false.obs;
  final RxBool isUploadingPhoto = false.obs;
  final RxInt avatarCacheBust = 0.obs;

  String get _effectiveToken {
    if (Get.isRegistered<AuthSessionService>()) {
      final shared = Get.find<AuthSessionService>().token.value.trim();
      if (shared.isNotEmpty) return shared;
    }
    return authToken.value.trim();
  }

  @override
  void onInit() {
    super.onInit();

    final args = Get.arguments;
    if (args is String && args.trim().isNotEmpty) {
      authToken.value = args.trim();
    } else if (args is Map && args['token'] is String) {
      authToken.value = (args['token'] as String).trim();
    }

    if (Get.isRegistered<AuthSessionService>()) {
      final session = Get.find<AuthSessionService>();
      authToken.value = session.token.value;
      ever<String>(session.token, (nextToken) {
        authToken.value = nextToken;
        if (nextToken.trim().isNotEmpty) {
          fetchMe();
        }
      });
    }

    if (_effectiveToken.isNotEmpty) {
      fetchMe();
    }
  }

  String? get resolvedPhotoUrl {
    final student = me.value?['student'] as Map<String, dynamic>?;
    final raw = student?['photoUrl'] as String?;
    if (raw == null || raw.isEmpty) return null;

    final full = raw.startsWith('http') ? raw : '$baseUrl$raw';
    final sep = full.contains('?') ? '&' : '?';
    return '$full${sep}v=${avatarCacheBust.value}';
  }

  Future<void> fetchMe() async {
    final token = _effectiveToken;
    if (token.isEmpty) return;

    isLoadingMe.value = true;
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/auth/me'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        me.value = jsonDecode(res.body) as Map<String, dynamic>;
      } else {
        throw Exception('Failed to load /auth/me (${res.statusCode})');
      }
    } finally {
      isLoadingMe.value = false;
    }
  }

  Future<void> pickAndUploadMyPhoto({
    ImageSource source = ImageSource.gallery,
  }) async {
    final token = _effectiveToken;
    if (token.isEmpty) {
      Get.snackbar('Auth required', 'Missing bearer token');
      return;
    }

    final XFile? picked = await _picker.pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1280,
    );
    if (picked == null) return;

    isUploadingPhoto.value = true;
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/students/me/photo'),
      );
      request.headers['Authorization'] = 'Bearer $token';

      if (kIsWeb) {
        final bytes = await picked.readAsBytes();
        request.files.add(
          http.MultipartFile.fromBytes(
            'photo',
            bytes,
            filename: picked.name.isEmpty ? 'avatar.jpg' : picked.name,
          ),
        );
      } else {
        request.files.add(
          await http.MultipartFile.fromPath('photo', File(picked.path).path),
        );
      }

      final streamed = await request.send();
      final body = await streamed.stream.bytesToString();

      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        throw Exception('Upload failed (${streamed.statusCode}): $body');
      }

      avatarCacheBust.value = DateTime.now().millisecondsSinceEpoch;
      await fetchMe();
      Get.snackbar('Profile photo', 'Avatar updated');
    } catch (e) {
      Get.snackbar('Upload failed', e.toString());
    } finally {
      isUploadingPhoto.value = false;
    }
  }
}
