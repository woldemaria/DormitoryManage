import 'package:dio/dio.dart';
import 'package:get/get.dart';

import '../../../core/network/api_client.dart';
import '../../../services/connectivity_service.dart';
import '../../../services/sync_service.dart';

class AppNotificationItem {
  final String id;
  final String title;
  final String message;
  final bool isRead;
  final String? createdAt;

  const AppNotificationItem({
    required this.id,
    required this.title,
    required this.message,
    required this.isRead,
    this.createdAt,
  });

  factory AppNotificationItem.fromJson(Map<String, dynamic> j) =>
      AppNotificationItem(
        id: (j['id'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        message: (j['message'] ?? '').toString(),
        isRead: j['is_read'] == true || j['is_read'] == 1,
        createdAt: j['created_at']?.toString(),
      );
}

/// In-app notifications controller: lists the user's notifications, supports
/// mark-as-read, and falls back to the offline SQLite cache when offline.
class NotificationsController extends GetxController {
  final ApiClient api;
  NotificationsController({required this.api});

  final isLoading = false.obs;
  final error = RxnString();
  final notifications = <AppNotificationItem>[].obs;
  final unreadCount = 0.obs;

  SyncService? get _sync =>
      Get.isRegistered<SyncService>() ? Get.find<SyncService>() : null;
  ConnectivityService? get _connectivity =>
      Get.isRegistered<ConnectivityService>()
      ? Get.find<ConnectivityService>()
      : null;

  @override
  void onInit() {
    super.onInit();
    loadNotifications();
  }

  Future<void> loadNotifications() async {
    isLoading.value = true;
    error.value = null;
    try {
      final res = await api.dio.get('/notifications');
      final data = res.data;
      final raw = data is List
          ? data
          : (data is Map
                ? (data['items'] ?? data['data'] ?? const [])
                : const []);
      final items = (raw as List)
          .whereType<Map>()
          .map(
            (e) => AppNotificationItem.fromJson(Map<String, dynamic>.from(e)),
          )
          .toList();
      notifications.assignAll(items);
      _recount();
      await _cache(items);
    } on DioException catch (e) {
      // Offline fallback from the cache.
      final cached = await _readCache();
      if (cached.isNotEmpty) {
        notifications.assignAll(cached);
        _recount();
      } else {
        final body = e.response?.data;
        error.value = body is Map && body['message'] != null
            ? body['message'].toString()
            : (e.message ?? 'Failed to load notifications');
      }
    } catch (e) {
      error.value = e.toString();
    } finally {
      isLoading.value = false;
    }
  }

  void _recount() {
    unreadCount.value = notifications.where((n) => !n.isRead).length;
  }

  Future<bool> markRead(String id) async {
    final idx = notifications.indexWhere((n) => n.id == id);
    if (idx < 0) return false;
    final current = notifications[idx];
    if (current.isRead) return true;
    // Optimistic UI update.
    notifications[idx] = AppNotificationItem(
      id: current.id,
      title: current.title,
      message: current.message,
      isRead: true,
      createdAt: current.createdAt,
    );
    _recount();
    final online = _connectivity?.isOnline.value ?? true;
    if (!online) {
      // Will be reconciled on next sync; cache the read state locally.
      await _cache(notifications);
      return true;
    }
    try {
      await api.dio.patch('/notifications/$id/read');
      await _cache(notifications);
      return true;
    } on DioException catch (e) {
      // Revert on a real server error (4xx), keep optimistic on network error.
      if (e.response?.statusCode != null && e.response!.statusCode! < 500) {
        notifications[idx] = current;
        _recount();
        final body = e.response?.data;
        error.value = body is Map && body['message'] != null
            ? body['message'].toString()
            : 'Failed to mark notification read';
        return false;
      }
      await _cache(notifications);
      return true;
    }
  }

  Future<void> markAllRead() async {
    for (final n in notifications.where((n) => !n.isRead).toList()) {
      await markRead(n.id);
    }
  }

  Future<void> _cache(List<AppNotificationItem> items) async {
    final sync = _sync;
    if (sync == null) return;
    try {
      final syncedAt = DateTime.now().toUtc().toIso8601String();
      await sync.localDb.replaceTable(
        'cached_notifications',
        items
            .map(
              (n) => {
                'id': n.id,
                'title': n.title,
                'message': n.message,
                'is_read': n.isRead ? 1 : 0,
                'created_at': n.createdAt,
                'synced_at': syncedAt,
              },
            )
            .toList(),
      );
    } catch (_) {}
  }

  Future<List<AppNotificationItem>> _readCache() async {
    final sync = _sync;
    if (sync == null) return const [];
    try {
      final rows = await sync.localDb.readTable(
        'cached_notifications',
        orderBy: 'created_at DESC',
      );
      return rows.map(AppNotificationItem.fromJson).toList();
    } catch (_) {
      return const [];
    }
  }
}
