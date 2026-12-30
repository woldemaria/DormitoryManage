import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/notifications_controller.dart';

/// In-app notifications screen — read/unread states, mark-read, offline cache.
class NotificationsView extends StatelessWidget {
  final NotificationsController controller;

  const NotificationsView({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: controller.loadNotifications,
            icon: const Icon(Icons.refresh),
          ),
          Obx(
            () => controller.unreadCount.value > 0
                ? IconButton(
                    tooltip: 'Mark all read',
                    onPressed: controller.markAllRead,
                    icon: const Icon(Icons.done_all),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
      body: Obx(() {
        if (controller.isLoading.value && controller.notifications.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (controller.error.value != null &&
            controller.notifications.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline, color: theme.colorScheme.error),
                  const SizedBox(height: 8),
                  Text(controller.error.value!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: controller.loadNotifications,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }
        if (controller.notifications.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.notifications_none_outlined,
                    size: 56,
                    color: theme.colorScheme.outline,
                  ),
                  const SizedBox(height: 12),
                  Text('No notifications', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text(
                    'Notifications about attendance sessions, allocations and maintenance will appear here.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: controller.loadNotifications,
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: controller.notifications.length,
            itemBuilder: (context, index) {
              final n = controller.notifications[index];
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 8),
                color: n.isRead
                    ? null
                    : theme.colorScheme.primaryContainer.withValues(
                        alpha: 0.35,
                      ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                child: ListTile(
                  onTap: () => controller.markRead(n.id),
                  leading: Icon(
                    n.isRead
                        ? Icons.notifications_outlined
                        : Icons.notifications_active_outlined,
                    color: n.isRead
                        ? theme.colorScheme.onSurfaceVariant
                        : theme.colorScheme.primary,
                  ),
                  title: Text(
                    n.title,
                    style: TextStyle(
                      fontWeight: n.isRead ? FontWeight.w500 : FontWeight.w700,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(n.message),
                      if (n.createdAt != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            n.createdAt!,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                    ],
                  ),
                  trailing: n.isRead
                      ? null
                      : Icon(
                          Icons.circle,
                          size: 10,
                          color: theme.colorScheme.primary,
                        ),
                ),
              );
            },
          ),
        );
      }),
    );
  }
}
