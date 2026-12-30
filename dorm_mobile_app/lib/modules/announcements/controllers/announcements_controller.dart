import 'package:dio/dio.dart';
import 'package:get/get.dart';

import '../../../core/network/api_client.dart';

class AnnouncementsController extends GetxController {
  final ApiClient api;
  AnnouncementsController({required this.api});

  final isLoading = false.obs;
  final error = RxnString();
  final audienceFilter = 'ALL'.obs;
  final announcements = RxList<dynamic>();

  @override
  void onInit() {
    super.onInit();
    loadAnnouncements();
  }

  Future<void> loadAnnouncements() async {
    isLoading.value = true;
    error.value = null;
    try {
      final res = await api.dio.get('/announcements');
      final data = res.data;
      final rows = <Map<String, dynamic>>[];

      if (data is List) {
        for (final item in data) {
          if (item is Map) {
            rows.add(_normalizeAnnouncement(Map<String, dynamic>.from(item)));
          }
        }
      } else if (data is Map && data['items'] is List) {
        for (final item in (data['items'] as List)) {
          if (item is Map) {
            rows.add(_normalizeAnnouncement(Map<String, dynamic>.from(item)));
          }
        }
      }

      announcements.assignAll(rows);
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to load announcements');
    } catch (e) {
      error.value = e.toString();
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> publishAnnouncement({
    required String title,
    required String body,
    String audience = 'ALL',
    String priority = 'NORMAL',
  }) async {
    error.value = null;
    try {
      await api.dio.post(
        '/announcements',
        data: {
          'title': title.trim(),
          'body': body.trim(),
          'audience': audience,
          'priority': priority,
        },
      );
      await loadAnnouncements();
      return true;
    } on DioException catch (e) {
      final resp = e.response?.data;
      error.value = resp is Map && resp['message'] != null
          ? resp['message'].toString()
          : (e.message ?? 'Failed to publish announcement');
      return false;
    }
  }

  List<dynamic> get filteredAnnouncements {
    if (audienceFilter.value == 'ALL') return announcements;
    return announcements.where((item) {
      final row = item as Map;
      return (row['audience'] ?? 'ALL').toString().toUpperCase() ==
          audienceFilter.value;
    }).toList();
  }

  Map<String, dynamic> _normalizeAnnouncement(Map<String, dynamic> raw) {
    return <String, dynamic>{
      'id': (raw['id'] ?? '').toString(),
      'title': (raw['title'] ?? '').toString(),
      'body': (raw['body'] ?? raw['content'] ?? raw['message'] ?? '')
          .toString(),
      'audience': (raw['audience'] ?? 'ALL').toString().toUpperCase(),
      'priority': (raw['priority'] ?? 'NORMAL').toString().toUpperCase(),
      'created_at': (raw['created_at'] ?? raw['createdAt'] ?? '').toString(),
    };
  }
}
