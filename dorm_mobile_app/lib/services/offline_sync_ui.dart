import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'connectivity_service.dart';
import 'sync_service.dart';

/// Compact online/offline status chip with pending count and last sync time.
/// Shows a spinner while syncing and opens a detail sheet on tap.
class OfflineStatusChip extends StatelessWidget {
  const OfflineStatusChip({super.key});

  @override
  Widget build(BuildContext context) {
    final connectivity = Get.find<ConnectivityService>();
    final sync = Get.find<SyncService>();
    final theme = Theme.of(context);

    return Obx(() {
      final online = connectivity.isOnline.value;
      final pending = sync.pendingCount.value;
      final syncing = sync.isSyncing.value;
      final color = online
          ? (pending > 0
                ? theme.colorScheme.tertiary
                : theme.colorScheme.primary)
          : theme.colorScheme.error;
      final label = syncing
          ? 'Syncing…'
          : online
          ? (pending > 0 ? 'Online • $pending pending' : 'Online • Synced')
          : (pending > 0 ? 'Offline • $pending pending' : 'Offline');

      return InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => showSyncDetailsSheet(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (syncing)
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: color,
                  ),
                )
              else
                Icon(
                  online ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                  size: 14,
                  color: color,
                ),
              const SizedBox(width: 5),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}

/// Banner shown above content when offline or when pending records exist.
/// Displays the pending sync counter, last sync time and a manual sync button.
class OfflineSyncBanner extends StatelessWidget {
  const OfflineSyncBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final connectivity = Get.find<ConnectivityService>();
    final sync = Get.find<SyncService>();
    final theme = Theme.of(context);

    return Obx(() {
      final online = connectivity.isOnline.value;
      final pending = sync.pendingCount.value;
      final syncing = sync.isSyncing.value;
      final failed = sync.failedOperations.length;
      final conflicts = sync.conflictOperations.length;
      final lastSync = sync.lastSyncedAt.value;

      final showBanner =
          !online || pending > 0 || syncing || failed > 0 || conflicts > 0;
      if (!showBanner) return const SizedBox.shrink();

      final bg = !online
          ? theme.colorScheme.errorContainer
          : conflicts > 0
          ? theme.colorScheme.errorContainer
          : pending > 0
          ? theme.colorScheme.secondaryContainer
          : theme.colorScheme.surfaceContainerHighest;
      final fg = !online
          ? theme.colorScheme.onErrorContainer
          : conflicts > 0
          ? theme.colorScheme.onErrorContainer
          : pending > 0
          ? theme.colorScheme.onSecondaryContainer
          : theme.colorScheme.onSurfaceVariant;

      return Container(
        width: double.infinity,
        color: bg,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(
              !online
                  ? Icons.cloud_off_outlined
                  : syncing
                  ? Icons.sync
                  : conflicts > 0
                  ? Icons.report_problem_outlined
                  : Icons.cloud_upload_outlined,
              size: 18,
              color: fg,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    syncing
                        ? 'Synchronizing…'
                        : !online
                        ? 'You are offline${pending > 0 ? ' • $pending change(s) waiting' : ''}'
                        : conflicts > 0
                        ? '$conflicts conflict(s) need attention'
                        : failed > 0
                        ? '$failed operation(s) failed to sync'
                        : '$pending change(s) pending synchronization',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (lastSync != null)
                    Text(
                      'Last sync: ${_formatDateTime(lastSync)}',
                      style: theme.textTheme.labelSmall?.copyWith(color: fg),
                    ),
                ],
              ),
            ),
            if (syncing)
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: fg),
              )
            else
              TextButton(
                onPressed: online ? () => sync.syncAll(reason: 'manual') : null,
                child: Text('Sync now', style: TextStyle(color: fg)),
              ),
          ],
        ),
      );
    });
  }

  String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} $h:$m';
  }
}

/// Detail sheet showing sync state, failed/conflicting operations with
/// retry/discard actions and a manual sync button.
Future<void> showSyncDetailsSheet(BuildContext context) async {
  final connectivity = Get.find<ConnectivityService>();
  final sync = Get.find<SyncService>();
  await sync.refreshLocalState();

  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        minChildSize: 0.3,
        maxChildSize: 0.9,
        builder: (context, controller) {
          return Obx(() {
            final online = connectivity.isOnline.value;
            final pending = sync.pendingCount.value;
            final syncing = sync.isSyncing.value;
            final lastSync = sync.lastSyncedAt.value;
            final failed = sync.failedOperations;
            final conflicts = sync.conflictOperations;

            return ListView(
              controller: controller,
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Synchronization',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Chip(
                      label: Text(online ? 'Online' : 'Offline'),
                      avatar: Icon(
                        online
                            ? Icons.cloud_done_outlined
                            : Icons.cloud_off_outlined,
                        size: 16,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text('Pending operations: $pending'),
                Text(
                  'Last synchronized: ${lastSync == null ? 'never' : lastSync.toLocal().toString()}',
                ),
                if (sync.lastSyncError.value != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      sync.lastSyncError.value!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: syncing || !online
                        ? null
                        : () => sync.syncAll(reason: 'manual-from-sheet'),
                    icon: syncing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sync),
                    label: Text(syncing ? 'Synchronizing…' : 'Synchronize now'),
                  ),
                ),
                if (conflicts.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Conflicts (${conflicts.length})',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.error,
                    ),
                  ),
                  ...conflicts.map(
                    (row) =>
                        _operationCard(context, row, sync, isConflict: true),
                  ),
                ],
                if (failed.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Failed operations (${failed.length})',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  ...failed.map(
                    (row) =>
                        _operationCard(context, row, sync, isConflict: false),
                  ),
                ],
                if (conflicts.isEmpty && failed.isEmpty && pending == 0) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Everything is synchronized. Cached data is available offline.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ],
            );
          });
        },
      );
    },
  );
}

Widget _operationCard(
  BuildContext context,
  Map<String, dynamic> row,
  SyncService sync, {
  required bool isConflict,
}) {
  final theme = Theme.of(context);
  final operationId = (row['operation_id'] ?? '').toString();
  final type = (row['operation_type'] ?? '').toString();
  final error = (row['conflict_message'] ?? row['last_error'] ?? '').toString();

  return Card(
    elevation: 0,
    margin: const EdgeInsets.only(top: 8),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: theme.colorScheme.outlineVariant),
    ),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            type.replaceAll('_', ' '),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                isConflict ? 'Conflict: $error' : 'Error: $error',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          Row(
            children: [
              if (!isConflict)
                TextButton(
                  onPressed: () => sync.retryOperation(operationId),
                  child: const Text('Retry'),
                ),
              TextButton(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Discard operation?'),
                      content: const Text(
                        'This locally queued change will be discarded. '
                        'This cannot be undone.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Discard'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await sync.discardOperation(operationId);
                  }
                },
                child: Text(
                  isConflict ? 'Dismiss conflict' : 'Discard',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
