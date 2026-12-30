import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/admin_dashboard_controller.dart';
import '../../../core/network/api_client.dart';
import '../../../widgets/profile_avatar.dart';
import '../../../services/offline_sync_ui.dart';

class DashboardShortcut {
  final String title;
  final String subtitle;
  final IconData icon;
  final int? targetTabIndex;
  final String? moduleKey;
  final String? pendingModuleName;

  const DashboardShortcut({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.targetTabIndex,
    this.moduleKey,
    this.pendingModuleName,
  });
}

class AdminDashboardView extends StatelessWidget {
  final AdminDashboardController controller;
  final void Function(int tabIndex)? onOpenTab;
  final void Function(String moduleKey)? onOpenModule;
  final VoidCallback? onLogout;
  final ApiClient? apiClient;
  final String? adminEmail;
  final String? avatarUrl;

  const AdminDashboardView({
    super.key,
    required this.controller,
    this.onOpenTab,
    this.onOpenModule,
    this.onLogout,
    this.apiClient,
    this.adminEmail,
    this.avatarUrl,
  });

  @override
  Widget build(BuildContext context) {
    final alloc = controller.allocationController;

    final shortcuts = <DashboardShortcut>[
      const DashboardShortcut(
        title: 'Room Allocation',
        subtitle: 'Assign beds & check occupancy',
        icon: Icons.bed,
        moduleKey: 'allocation',
      ),
      const DashboardShortcut(
        title: 'Clearance Queue',
        subtitle: 'Inspect & approve checkout',
        icon: Icons.fact_check,
        moduleKey: 'clearance',
      ),
      const DashboardShortcut(
        title: 'Audit Logs',
        subtitle: 'Track actor actions & history',
        icon: Icons.history,
        moduleKey: 'audit',
      ),
      const DashboardShortcut(
        title: 'Students',
        subtitle: 'Profiles & sqflite cache',
        icon: Icons.people_outline,
        moduleKey: 'students',
      ),
      const DashboardShortcut(
        title: 'Departments',
        subtitle: 'Academic departments',
        icon: Icons.account_tree_outlined,
        moduleKey: 'departments',
      ),
      const DashboardShortcut(
        title: 'Buildings',
        subtitle: 'Dormitory blocks & wings',
        icon: Icons.apartment_outlined,
        moduleKey: 'buildings',
      ),
      const DashboardShortcut(
        title: 'Rooms & Beds',
        subtitle: 'Bed states & capacity',
        icon: Icons.meeting_room_outlined,
        moduleKey: 'rooms',
      ),
      const DashboardShortcut(
        title: 'Attendance',
        subtitle: 'Check-in & roll calls',
        icon: Icons.how_to_reg_outlined,
        moduleKey: 'attendance',
      ),
      const DashboardShortcut(
        title: 'Leave Requests',
        subtitle: 'Student leave approvals',
        icon: Icons.event_busy_outlined,
        moduleKey: 'leaves',
      ),
      const DashboardShortcut(
        title: 'Maintenance',
        subtitle: 'Open tickets & 409 guards',
        icon: Icons.build_outlined,
        moduleKey: 'maintenance',
      ),
      const DashboardShortcut(
        title: 'Announcements',
        subtitle: 'Notices & broadcasts',
        icon: Icons.campaign_outlined,
        moduleKey: 'announcements',
      ),
      const DashboardShortcut(
        title: 'Complaints',
        subtitle: 'Issue tracking & replies',
        icon: Icons.report_problem_outlined,
        moduleKey: 'complaints',
      ),
      const DashboardShortcut(
        title: 'Reports',
        subtitle: 'Occupancy & exports',
        icon: Icons.assessment_outlined,
        moduleKey: 'reports',
      ),
      const DashboardShortcut(
        title: 'Settings',
        subtitle: 'API base URL & policies',
        icon: Icons.settings_outlined,
        moduleKey: 'settings',
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
        actions: [
          const Padding(
            padding: EdgeInsets.only(right: 4),
            child: OfflineStatusChip(),
          ),
          IconButton(
            onPressed: controller.refreshSummary,
            icon: const Icon(Icons.refresh),
          ),
          if (onLogout != null)
            IconButton(
              onPressed: onLogout,
              icon: const Icon(Icons.logout),
              tooltip: 'Sign out',
            ),
        ],
      ),
      body: Column(
        children: [
          const OfflineSyncBanner(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: controller.refreshSummary,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    ProfileAvatar(
                      label: adminEmail ?? 'Admin',
                      avatarUrl: avatarUrl,
                      apiClient: apiClient,
                      uploadPath: '/auth/me/avatar',
                      fieldName: 'file',
                      size: 56,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (adminEmail == null || adminEmail!.trim().isEmpty)
                                ? 'Administrator'
                                : adminEmail!.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          const Text('Role: ADMIN'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Obx(
              () => Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _KpiCard(
                    label: 'Total Students',
                    value: '${alloc.totalStudents.value}',
                    icon: Icons.groups,
                  ),
                  _KpiCard(
                    label: 'Allocated',
                    value: '${alloc.allocatedCount.value}',
                    icon: Icons.check_circle_outline,
                  ),
                  _KpiCard(
                    label: 'Pending Alloc.',
                    value: '${alloc.pendingCount.value}',
                    icon: Icons.hourglass_top,
                  ),
                  _KpiCard(
                    label: 'Clearance Queue',
                    value: '${controller.pendingClearances.value}',
                    icon: Icons.fact_check,
                  ),
                  _KpiCard(
                    label: 'Recent Audits',
                    value: '${controller.recentAuditCount.value}',
                    icon: Icons.history,
                  ),
                  _KpiCard(
                    label: 'Occupancy Rate',
                    value: '${alloc.allocationRate.toStringAsFixed(1)}%',
                    icon: Icons.pie_chart_outline,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text('Modules', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: shortcuts.length,
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 260,
                mainAxisExtent: 86,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemBuilder: (context, index) {
                final item = shortcuts[index];
                return Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      if (item.moduleKey != null && onOpenModule != null) {
                        onOpenModule!(item.moduleKey!);
                      } else if (item.targetTabIndex != null &&
                          onOpenTab != null) {
                        onOpenTab!(item.targetTabIndex!);
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              '${item.pendingModuleName ?? item.title} is not connected yet',
                            ),
                          ),
                        );
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(item.icon),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  style: Theme.of(context).textTheme.titleSmall,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  item.subtitle,
                                  style: Theme.of(context).textTheme.bodySmall,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
        ),
      ],
    ),
  );
  }
}

class _KpiCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _KpiCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 170,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20),
              const SizedBox(height: 8),
              Text(value, style: Theme.of(context).textTheme.headlineSmall),
              Text(label, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
