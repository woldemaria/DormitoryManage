import 'package:flutter/material.dart';

import 'attendance_lifecycle_controller.dart';

class AttStatusChip extends StatelessWidget {
  final String status;

  const AttStatusChip({super.key, required this.status});

  Color _bg(ColorScheme s) {
    switch (status.toUpperCase()) {
      case 'OPEN':
        return s.primaryContainer;
      case 'SCHEDULED':
        return s.secondaryContainer;
      case 'CLOSED':
        return s.tertiaryContainer;
      case 'FINALIZED':
        return s.surfaceContainerHighest;
      case 'CANCELLED':
        return s.errorContainer;
      case 'PRESENT':
        return s.primaryContainer;
      case 'ABSENT':
        return s.errorContainer;
      case 'LATE':
        return s.tertiaryContainer;
      case 'EXCUSED':
        return s.secondaryContainer;
      default:
        return s.surfaceContainerHighest;
    }
  }

  Color _fg(ColorScheme s) {
    switch (status.toUpperCase()) {
      case 'OPEN':
      case 'PRESENT':
        return s.onPrimaryContainer;
      case 'SCHEDULED':
      case 'EXCUSED':
        return s.onSecondaryContainer;
      case 'CLOSED':
      case 'LATE':
        return s.onTertiaryContainer;
      case 'CANCELLED':
      case 'ABSENT':
        return s.onErrorContainer;
      default:
        return s.onSurfaceVariant;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final label = status
        .replaceAll('_', ' ')
        .toLowerCase()
        .replaceFirstMapped(
          RegExp(r'^[a-z]'),
          (m) => m.group(0)!.toUpperCase(),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: _bg(s),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: _fg(s),
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class AttStatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? color;

  const AttStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = color ?? theme.colorScheme.primary;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, color: accent, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.labelMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AttErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const AttErrorBanner({super.key, required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: s.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: s.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: TextStyle(color: s.onErrorContainer)),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class AttEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const AttEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: theme.colorScheme.outline),
            const SizedBox(height: 12),
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

class AttSessionTile extends StatelessWidget {
  final AttendanceSessionItem session;
  final VoidCallback? onTap;
  final Widget? trailing;

  const AttSessionTile({
    super.key,
    required this.session,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      session.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  AttStatusChip(status: session.status),
                  if (trailing != null) trailing!,
                ],
              ),
              const SizedBox(height: 4),
              Text(
                [
                  if (session.buildingCode != null) session.buildingCode!,
                  if (session.attendanceDate != null) session.attendanceDate!,
                  if (session.startTime != null) session.startTime!,
                  session.displayType,
                ].join(' • '),
                style: theme.textTheme.bodySmall,
              ),
              if (session.isOpen ||
                  session.isClosed ||
                  session.isFinalized) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    Text('Expected ${session.expectedStudents}'),
                    Text('Present ${session.present}'),
                    Text('Absent ${session.absent}'),
                    Text('Late ${session.late}'),
                    Text('Excused ${session.excused}'),
                    if (session.unrecorded > 0)
                      Text(
                        'Unrecorded ${session.unrecorded}',
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                  ],
                ),
                if (session.completionPercentage > 0) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: (session.completionPercentage / 100).clamp(0, 1),
                      minHeight: 6,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Future<bool> attConfirm(
  BuildContext context, {
  required String title,
  required Widget content,
  String confirmLabel = 'Confirm',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: content),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                )
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result == true;
}
