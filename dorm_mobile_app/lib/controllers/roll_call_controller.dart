import 'dart:convert';

import 'package:get/get.dart';
import 'package:http/http.dart' as http;

import '../services/auth_session_service.dart';

class RollCallController extends GetxController {
  static const String baseUrl = 'http://127.0.0.1:3000';

  final RxList<Map<String, dynamic>> sessions = <Map<String, dynamic>>[].obs;
  final Rxn<Map<String, dynamic>> activeSession = Rxn<Map<String, dynamic>>();
  final RxList<Map<String, dynamic>> roster = <Map<String, dynamic>>[].obs;
  final RxMap<String, String> statuses = <String, String>{}.obs;
  final RxBool isLoading = false.obs;
  final RxBool isSubmitting = false.obs;
  final RxString blockFilter = ''.obs;

  String get _bearerToken {
    if (!Get.isRegistered<AuthSessionService>()) return '';
    return Get.find<AuthSessionService>().token.value.trim();
  }

  @override
  void onInit() {
    super.onInit();
    fetchOpenSessions();
  }

  String? resolveAvatarUrl(Map<String, dynamic> student) {
    final raw = (student['photoUrl'] ?? student['avatarUrl']) as String?;
    if (raw == null || raw.isEmpty) return null;
    return raw.startsWith('http') ? raw : '$baseUrl$raw';
  }

  Future<void> fetchOpenSessions({String? blockId}) async {
    final token = _bearerToken;
    if (token.isEmpty) {
      Get.snackbar('Auth required', 'Missing bearer token');
      return;
    }

    final filter = (blockId ?? blockFilter.value).trim();
    blockFilter.value = filter;

    isLoading.value = true;
    try {
      final uri = Uri.parse(
        '$baseUrl/attendance/sessions',
      ).replace(queryParameters: filter.isEmpty ? null : {'blockId': filter});
      final res = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $token'},
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('Failed to load sessions (${res.statusCode})');
      }

      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final rawList = decoded['sessions'];
      final parsed = rawList is List
          ? rawList.whereType<Map<String, dynamic>>().toList()
          : <Map<String, dynamic>>[];

      sessions.assignAll(parsed);
      if (activeSession.value == null && parsed.isNotEmpty) {
        selectSession(parsed.first);
      }
    } catch (e) {
      Get.snackbar('Roll-call error', e.toString());
    } finally {
      isLoading.value = false;
    }
  }

  void selectSession(Map<String, dynamic> session) {
    activeSession.value = session;
    final rawStudents = session['students'];
    final list = rawStudents is List
        ? rawStudents.whereType<Map<String, dynamic>>().toList()
        : <Map<String, dynamic>>[];

    roster.assignAll(list);
    final nextStatuses = <String, String>{};
    for (final s in list) {
      final id = '${s['studentId'] ?? s['id'] ?? ''}';
      if (id.isNotEmpty) {
        nextStatuses[id] = '${s['status'] ?? 'PRESENT'}';
      }
    }
    statuses.assignAll(nextStatuses);
  }

  void setStatus(String studentId, String status) {
    statuses[studentId] = status;
  }

  Future<void> submitRollCall() async {
    final token = _bearerToken;
    final session = activeSession.value;
    if (token.isEmpty || session == null) return;

    final sessionId = '${session['id'] ?? ''}';
    if (sessionId.isEmpty) return;

    isSubmitting.value = true;
    try {
      final records = statuses.entries
          .map((e) => {'studentId': e.key, 'status': e.value})
          .toList();

      final res = await http.post(
        Uri.parse('$baseUrl/attendance/sessions/$sessionId/records'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'records': records}),
      );

      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('Submit failed (${res.statusCode}): ${res.body}');
      }

      Get.snackbar('Roll call saved', 'Submitted ${records.length} records');
    } catch (e) {
      Get.snackbar('Submit failed', e.toString());
    } finally {
      isSubmitting.value = false;
    }
  }
}
