import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../controllers/student_dashboard_controller.dart';

class MyDormAllocationCard extends GetView<StudentDashboardController> {
  const MyDormAllocationCard({super.key, this.onRefresh});

  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Obx(() {
      final Map<String, dynamic>? me = controller.me.value;
      final Map<String, dynamic>? alloc = _extractAllocation(me);

      final String blockCode =
          _firstNonEmpty([
            alloc?['blockCode'],
            alloc?['block_code'],
            alloc?['block'],
            me?['blockCode'],
          ]) ??
          'Pending';

      final String roomCode =
          _firstNonEmpty([
            alloc?['roomCode'],
            alloc?['room_code'],
            alloc?['room'],
            me?['roomCode'],
          ]) ??
          '-';

      final String bedCode =
          _firstNonEmpty([
            alloc?['bedCode'],
            alloc?['bed_code'],
            alloc?['bed'],
            me?['bedCode'],
          ]) ??
          '-';

      final int? floor = _parseFloor(alloc?['floor'] ?? me?['floor']);
      final String gender =
          (_firstNonEmpty([me?['gender'], alloc?['gender']]) ?? '')
              .toUpperCase();

      final bool specialNeeds =
          me?['specialNeeds'] == true ||
          me?['special_needs'] == true ||
          alloc?['specialNeeds'] == true ||
          alloc?['special_needs'] == true;

      final String campus =
          _firstNonEmpty([me?['campus'], alloc?['campus']]) ?? 'Main';
      final String department =
          _firstNonEmpty([me?['department'], alloc?['department']]) ?? '';
      final String academicYear =
          _firstNonEmpty([
            me?['academicYear'],
            me?['academic_year'],
            alloc?['academicYear'],
          ]) ??
          '';

      final bool hasAssignment = roomCode != '-' && bedCode != '-';
      final String status =
          (_firstNonEmpty([alloc?['status'], me?['allocationStatus']]) ??
                  (hasAssignment ? 'ASSIGNED' : 'PENDING'))
              .toUpperCase();

      final String? photoUrl = _resolvePhotoUrl(me, alloc);

      return Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundImage: photoUrl != null
                        ? NetworkImage(photoUrl)
                        : null,
                    child: photoUrl == null
                        ? const Icon(Icons.bed_outlined)
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'My Dorm Allocation',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            campus,
                            if (department.isNotEmpty) department,
                            if (academicYear.isNotEmpty) academicYear,
                          ].join(' • '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Chip(
                    label: Text(status),
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    tooltip: 'Refresh allocation',
                    onPressed: onRefresh ?? () => controller.fetchMe(),
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _MetricTile(label: 'Block', value: blockCode),
                  const SizedBox(width: 8),
                  _MetricTile(label: 'Room', value: roomCode),
                  const SizedBox(width: 8),
                  _MetricTile(label: 'Bed', value: bedCode),
                ],
              ),
              if (gender.isNotEmpty || specialNeeds || floor != null) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (gender.isNotEmpty)
                      _MetaBadge(
                        icon: Icons.verified_user_outlined,
                        text: 'Gender-matched: $gender',
                      ),
                    if (floor != null)
                      _MetaBadge(
                        icon: Icons.layers_outlined,
                        text: floor == 0 ? 'Ground Floor' : 'Floor $floor',
                      ),
                    if (specialNeeds)
                      _MetaBadge(
                        icon: Icons.accessible_forward,
                        text: 'Ground-floor priority',
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    });
  }

  Map<String, dynamic>? _extractAllocation(Map<String, dynamic>? me) {
    if (me == null) return null;
    for (final key in ['allocation', 'dormAllocation', 'dorm_allocation']) {
      final val = me[key];
      if (val is Map<String, dynamic>) return val;
    }
    return null;
  }

  String? _firstNonEmpty(List<dynamic> candidates) {
    for (final c in candidates) {
      if (c == null) continue;
      final s = c.toString().trim();
      if (s.isNotEmpty && s.toLowerCase() != 'null') return s;
    }
    return null;
  }

  int? _parseFloor(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) return raw;
    return int.tryParse(raw.toString().trim());
  }

  String? _resolvePhotoUrl(
    Map<String, dynamic>? me,
    Map<String, dynamic>? alloc,
  ) {
    final raw = _firstNonEmpty([
      alloc?['photoUrl'],
      alloc?['photo_url'],
      alloc?['roomPhotoUrl'],
      me?['photoUrl'],
      me?['photo_url'],
      me?['avatarUrl'],
    ]);
    if (raw == null) return null;
    final uri = Uri.tryParse(raw);
    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
      return raw;
    }
    final normalized = raw.startsWith('/') ? raw : '/$raw';
    return '${StudentDashboardController.baseUrl}$normalized';
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.45,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaBadge extends StatelessWidget {
  const _MetaBadge({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: theme.colorScheme.onSecondaryContainer),
          const SizedBox(width: 6),
          Text(
            text,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSecondaryContainer,
            ),
          ),
        ],
      ),
    );
  }
}
