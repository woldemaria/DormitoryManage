import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/allocation_management_controller.dart';
import 'allocation_dashboard_view.dart';
import 'allocation_history_view.dart';
import 'allocation_import_view.dart';
import 'allocation_reports_view.dart';
import 'allocation_settings_view.dart';
import 'allocation_student_list_view.dart';
import 'auto_allocation_view.dart';
import 'room_bed_availability_view.dart';

/// Allocation Module Home — entry point listing every allocation screen.
///
/// The module is opened from the main navigation (see main.dart) and mounts
/// its own [AllocationManagementController] bound to the shared [ApiClient].
class AllocationHomeView extends StatefulWidget {
  final AllocationManagementController controller;

  const AllocationHomeView({super.key, required this.controller});

  @override
  State<AllocationHomeView> createState() => _AllocationHomeViewState();
}

class _AllocationHomeViewState extends State<AllocationHomeView> {
  @override
  void initState() {
    super.initState();
    widget.controller.loadDashboard();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Allocation System'),
        actions: [
          IconButton(
            tooltip: 'Refresh dashboard',
            onPressed: () => c.loadDashboard(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Builder(
        builder: (context) {
          final wide = MediaQuery.of(context).size.width >= 900;
          final tiles = <_NavTile>[
            _NavTile(
              icon: Icons.dashboard_outlined,
              title: 'Allocation Dashboard',
              subtitle: 'Real statistics, occupancy and progress',
              builder: () => AllocationDashboardView(controller: c),
            ),
            _NavTile(
              icon: Icons.people_alt_outlined,
              title: 'Student Allocation List',
              subtitle: 'Search, filter and manage allocations',
              builder: () => AllocationStudentListView(controller: c),
            ),
            _NavTile(
              icon: Icons.auto_fix_high_outlined,
              title: 'Automatic Allocation',
              subtitle: 'Preview and commit the deterministic engine',
              builder: () => AutoAllocationView(controller: c),
            ),
            _NavTile(
              icon: Icons.upload_file_outlined,
              title: 'Excel / CSV Import',
              subtitle: 'Template, validation report, preview and confirm',
              builder: () => AllocationImportView(controller: c),
            ),
            _NavTile(
              icon: Icons.add_task_outlined,
              title: 'Manual Allocation',
              subtitle: 'Choose building, room and an available bed',
              builder: () => AllocationStudentListView(controller: c),
            ),
            _NavTile(
              icon: Icons.bed_outlined,
              title: 'Room & Bed Availability',
              subtitle: 'Live occupancy and maintenance status',
              builder: () => RoomBedAvailabilityView(controller: c),
            ),
            _NavTile(
              icon: Icons.history,
              title: 'Allocation History',
              subtitle: 'Allocation and transfer records',
              builder: () => AllocationHistoryView(controller: c),
            ),
            _NavTile(
              icon: Icons.summarize_outlined,
              title: 'Allocation Reports',
              subtitle: 'Excel, CSV and PDF exports',
              builder: () => AllocationReportsView(controller: c),
            ),
            _NavTile(
              icon: Icons.settings_outlined,
              title: 'Allocation Settings',
              subtitle: 'Rules, priorities and ordering',
              builder: () => AllocationSettingsView(controller: c),
            ),
          ];

          return GridView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: tiles.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: wide ? 3 : 1,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: wide ? 2.8 : 3.4,
            ),
            itemBuilder: (context, index) {
              final tile = tiles[index];
              return Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Get.to(tile.builder),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            tile.icon,
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tile.title,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                tile.subtitle,
                                style: theme.textTheme.bodySmall,
                                maxLines: 2,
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
          );
        },
      ),
    );
  }
}

class _NavTile {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget Function() builder;

  _NavTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.builder,
  });
}
