import 'package:flutter/material.dart';
import 'package:get/get.dart';

class StudentQuickActionsRow extends StatelessWidget {
  const StudentQuickActionsRow({
    super.key,
    this.onLeaveTap,
    this.onMaintenanceTap,
    this.onSwapTap,
  });

  final VoidCallback? onLeaveTap;
  final VoidCallback? onMaintenanceTap;
  final VoidCallback? onSwapTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        Expanded(
          child: _ActionTile(
            icon: Icons.swap_horiz,
            label: 'Room Swap',
            color: theme.colorScheme.primaryContainer,
            onColor: theme.colorScheme.onPrimaryContainer,
            onTap:
                onSwapTap ??
                () => Get.snackbar('Room Swap', 'Open RoomSwapSheet.open()'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ActionTile(
            icon: Icons.directions_walk_outlined,
            label: 'Leave / Exeat',
            color: theme.colorScheme.secondaryContainer,
            onColor: theme.colorScheme.onSecondaryContainer,
            onTap: onLeaveTap ?? () => Get.toNamed<void>('/student/leave'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ActionTile(
            icon: Icons.build_outlined,
            label: 'Maintenance',
            color: theme.colorScheme.tertiaryContainer,
            onColor: theme.colorScheme.onTertiaryContainer,
            onTap:
                onMaintenanceTap ??
                () => Get.toNamed<void>('/student/maintenance'),
          ),
        ),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color onColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: color,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: onColor, size: 22),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: onColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
