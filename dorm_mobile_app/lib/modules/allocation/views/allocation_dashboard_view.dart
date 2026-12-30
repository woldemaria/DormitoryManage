import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/allocation_management_controller.dart';
import '../widgets/allocation_widgets.dart';

/// Allocation Dashboard — real statistics from GET /allocations/stats/dashboard.
class AllocationDashboardView extends StatefulWidget {
  final AllocationManagementController controller;

  const AllocationDashboardView({super.key, required this.controller});

  @override
  State<AllocationDashboardView> createState() =>
      _AllocationDashboardViewState();
}

class _AllocationDashboardViewState extends State<AllocationDashboardView> {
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
        title: const Text('Allocation Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => c.loadDashboard(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Obx(() {
        if (c.isLoadingDashboard.value && c.dashboard.value == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (c.dashboardError.value != null && c.dashboard.value == null) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: AllocationErrorBanner(
              message: c.dashboardError.value!,
              onRetry: () => c.loadDashboard(),
            ),
          );
        }
        final d = c.dashboard.value;
        if (d == null) {
          return const AllocationEmptyState(
            icon: Icons.dashboard_outlined,
            title: 'No data',
            message: 'Dashboard statistics will appear once students are registered.',
          );
        }
        return RefreshIndicator(
          onRefresh: () => c.loadDashboard(),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 900;
              return SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (d.allocationCompletionPercentage > 0 ||
                        d.totalStudents > 0)
                      _HeadlineCard(d: d),
                    const SizedBox(height: 16),
                    _StatGrid(d: d, wide: wide),
                    const SizedBox(height: 20),
                    AllocationSectionHeader(
                      title: 'Building Occupancy',
                      subtitle: 'Occupied vs available beds per building',
                    ),
                    if (d.buildings.isEmpty)
                      const AllocationEmptyState(
                        icon: Icons.apartment_outlined,
                        title: 'No buildings yet',
                        message: 'Occupancy appears once buildings, rooms and beds are configured.',
                      )
                    else
                      _BuildingsList(buildings: d.buildings),
                    const SizedBox(height: 20),
                    AllocationSectionHeader(
                      title: 'Room Occupancy',
                      subtitle:
                          '${d.rooms.totalRooms} rooms across all buildings',
                    ),
                    _RoomSummary(d: d),
                    const SizedBox(height: 20),
                    if (d.genderOccupancy.isNotEmpty) ...[
                      AllocationSectionHeader(
                        title: 'Gender Distribution',
                        subtitle: 'Allocated students by gender',
                      ),
                      _GenderList(items: d.genderOccupancy),
                      const SizedBox(height: 20),
                    ],
                    if (d.departmentOccupancy.isNotEmpty) ...[
                      AllocationSectionHeader(
                        title: 'Department Distribution',
                        subtitle: 'Allocated students by department',
                      ),
                      _DepartmentList(items: d.departmentOccupancy),
                    ],
                    if (d.recentAllocations.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      AllocationSectionHeader(
                        title: 'Recent Allocations',
                        subtitle: 'Latest allocation records',
                      ),
                      _RecentList(items: d.recentAllocations),
                    ],
                    const SizedBox(height: 24),
                    Text(
                      'Statistics are computed from the live database.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      }),
    );
  }
}

class _HeadlineCard extends StatelessWidget {
  final AllocationDashboardData d;
  const _HeadlineCard({required this.d});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.primaryContainer,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.insights, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Allocation progress',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            AllocationProgressBar(
              value: d.allocationCompletionPercentage,
              label:
                  '${d.allocatedStudents} of ${d.eligibleStudents} eligible students allocated',
            ),
            const SizedBox(height: 8),
            AllocationProgressBar(
              value: d.bedOccupancyPercentage,
              label: '${d.occupiedBeds} of ${d.totalBeds} beds occupied',
            ),
          ],
        ),
      ),
    );
  }
}

class _StatGrid extends StatelessWidget {
  final AllocationDashboardData d;
  final bool wide;
  const _StatGrid({required this.d, required this.wide});

  @override
  Widget build(BuildContext context) {
    final cards = [
      AllocationStatCard(
        label: 'Registered Students',
        value: '${d.totalStudents}',
        icon: Icons.people_alt_outlined,
      ),
      AllocationStatCard(
        label: 'Eligible Students',
        value: '${d.eligibleStudents}',
        icon: Icons.verified_user_outlined,
        color: Colors.teal,
      ),
      AllocationStatCard(
        label: 'Allocated',
        value: '${d.allocatedStudents}',
        icon: Icons.check_circle_outline,
        color: Colors.green.shade700,
      ),
      AllocationStatCard(
        label: 'Unallocated',
        value: '${d.unallocatedStudents}',
        icon: Icons.pending_actions_outlined,
        color: Colors.orange.shade700,
      ),
      AllocationStatCard(
        label: 'Available Beds',
        value: '${d.availableBeds}',
        icon: Icons.bed_outlined,
        color: Colors.blue.shade700,
      ),
      AllocationStatCard(
        label: 'Occupied Beds',
        value: '${d.occupiedBeds}',
        icon: Icons.hotel_outlined,
        color: Colors.indigo.shade600,
      ),
      AllocationStatCard(
        label: 'Reserved Beds',
        value: '${d.reservedBeds}',
        icon: Icons.bookmark_outline,
        color: Colors.purple.shade600,
      ),
      AllocationStatCard(
        label: 'Completion',
        value: '${d.allocationCompletionPercentage.toStringAsFixed(1)}%',
        icon: Icons.trending_up,
        color: Colors.deepOrange.shade600,
      ),
    ];

    final columns = wide ? 4 : 2;
    return GridView.count(
      crossAxisCount: columns,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: wide ? 1.5 : 1.28,
      children: cards,
    );
  }
}

class _BuildingsList extends StatelessWidget {
  final List<BuildingOccupancy> buildings;
  const _BuildingsList({required this.buildings});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: buildings.map((b) {
        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${b.name} (${b.code})',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (b.gender != null)
                      Chip(
                        label: Text(
                          b.gender!,
                          style: const TextStyle(fontSize: 11),
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                AllocationProgressBar(
                  value: b.occupancyPercentage,
                  label:
                      '${b.occupiedBeds}/${b.totalBeds} beds occupied • ${b.availableBeds} available',
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    _MiniStat(label: 'Rooms', value: '${b.totalRooms}'),
                    _MiniStat(label: 'Occupied', value: '${b.occupiedBeds}'),
                    _MiniStat(label: 'Reserved', value: '${b.reservedBeds}'),
                    _MiniStat(
                      label: 'Maintenance',
                      value: '${b.maintenanceBeds}',
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _RoomSummary extends StatelessWidget {
  final AllocationDashboardData d;
  const _RoomSummary({required this.d});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _SummaryChip(
          icon: Icons.meeting_room_outlined,
          label: 'Total rooms',
          value: '${d.rooms.totalRooms}',
        ),
        _SummaryChip(
          icon: Icons.door_front_door_outlined,
          label: 'Fully occupied',
          value: '${d.rooms.fullyOccupied}',
        ),
        _SummaryChip(
          icon: Icons.people_outline,
          label: 'Partially occupied',
          value: '${d.rooms.partiallyOccupied}',
        ),
        _SummaryChip(
          icon: Icons.home_outlined,
          label: 'Empty',
          value: '${d.rooms.empty}',
        ),
        _SummaryChip(
          icon: Icons.build_outlined,
          label: 'Maintenance',
          value: '${d.rooms.maintenance}',
        ),
        _SummaryChip(
          icon: Icons.pie_chart_outline,
          label: 'Occupancy',
          value: '${d.rooms.occupancyPercentage.toStringAsFixed(1)}%',
        ),
      ],
    );
  }
}

class _GenderList extends StatelessWidget {
  final List<GenderOccupancy> items;
  const _GenderList({required this.items});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: items.map((g) {
        final rate = g.totalStudents == 0
            ? 0.0
            : (g.allocatedStudents / g.totalStudents) * 100;
        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: AllocationProgressBar(
              value: rate,
              label:
                  '${g.gender}: ${g.allocatedStudents}/${g.totalStudents} allocated',
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _DepartmentList extends StatelessWidget {
  final List<DepartmentOccupancy> items;
  const _DepartmentList({required this.items});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: items.map((d) {
        final rate = d.totalStudents == 0
            ? 0.0
            : (d.allocatedStudents / d.totalStudents) * 100;
        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: AllocationProgressBar(
              value: rate,
              label:
                  '${d.department}: ${d.allocatedStudents}/${d.totalStudents} allocated',
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _RecentList extends StatelessWidget {
  final List<RecentAllocation> items;
  const _RecentList({required this.items});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: items.map((a) {
        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            dense: true,
            leading: Icon(
              a.status == 'ACTIVE' ? Icons.check_circle_outline : Icons.history,
              color: a.status == 'ACTIVE'
                  ? Colors.green.shade700
                  : theme.colorScheme.onSurfaceVariant,
            ),
            title: Text('${a.fullName} (${a.studentCode})'),
            subtitle: Text(
              [
                if (a.buildingCode != null) a.buildingCode!,
                if (a.roomNumber != null) a.roomNumber!,
                if (a.bedNumber != null) a.bedNumber!,
              ].join(' / '),
            ),
            trailing: AllocationStatusChip(status: a.status),
          ),
        );
      }).toList(),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  const _MiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        style: Theme.of(context).textTheme.bodySmall,
        children: [
          TextSpan(
            text: '$label: ',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          TextSpan(
            text: value,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _SummaryChip({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: theme.textTheme.titleSmall),
              Text(label, style: theme.textTheme.bodySmall),
            ],
          ),
        ],
      ),
    );
  }
}
