import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/accommodations_controller.dart';
import '../widgets/accommodation_widgets.dart';
import 'building_details_view.dart';
import 'building_list_view.dart';
import 'furniture_inventory_view.dart';
import 'maintenance_management_view.dart';
import 'occupancy_report_view.dart';
import 'room_list_view.dart';

/// Building Dashboard — real stats for the whole accommodation estate.
class BuildingDashboardView extends StatefulWidget {
  final AccommodationsController controller;

  const BuildingDashboardView({super.key, required this.controller});

  @override
  State<BuildingDashboardView> createState() => _BuildingDashboardViewState();
}

class _BuildingDashboardViewState extends State<BuildingDashboardView> {
  Map<String, dynamic>? _stats;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    await widget.controller.loadBuildings();
    final stats = await widget.controller.buildingStats();
    if (!mounted) return;
    setState(() {
      _stats = stats;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stats = _stats ?? const <String, dynamic>{};
    final int total = _int(stats['totalBuildings']);
    final int active = _int(stats['activeBuildings']);
    final int floors = _int(stats['totalFloors']);
    final int rooms = _int(stats['totalRooms']);
    final int beds = _int(stats['totalBeds']);
    final int occupied = _int(stats['occupiedBeds']);
    final int available = _int(stats['availableBeds']);
    final int reserved = _int(stats['reservedBeds']);
    final int maintenance = _int(stats['maintenanceBeds']);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Accommodation Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Obx(
                      () => widget.controller.buildingsError.value != null
                          ? Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: AccErrorBanner(
                                message:
                                    widget.controller.buildingsError.value!,
                                onRetry: _load,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                    Card(
                      elevation: 0,
                      color: theme.colorScheme.primaryContainer,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.apartment_outlined, size: 22),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Estate occupancy',
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: theme
                                              .colorScheme
                                              .onPrimaryContainer,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            AccProgressBar(
                              value: total == 0 ? 0 : (occupied / total) * 100,
                              label: '$occupied of $beds beds occupied',
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    GridView.count(
                      crossAxisCount: MediaQuery.of(context).size.width >= 900
                          ? 4
                          : 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.25,
                      children: [
                        AccStatCard(
                          label: 'Buildings',
                          value: '$total',
                          subtitle: '$active active',
                          icon: Icons.apartment_outlined,
                        ),
                        AccStatCard(
                          label: 'Floors',
                          value: '$floors',
                          icon: Icons.stairs_outlined,
                          color: Colors.teal,
                        ),
                        AccStatCard(
                          label: 'Rooms',
                          value: '$rooms',
                          icon: Icons.meeting_room_outlined,
                          color: Colors.blue.shade700,
                        ),
                        AccStatCard(
                          label: 'Total Beds',
                          value: '$beds',
                          icon: Icons.bed_outlined,
                          color: Colors.indigo.shade600,
                        ),
                        AccStatCard(
                          label: 'Occupied',
                          value: '$occupied',
                          icon: Icons.person_outline,
                          color: Colors.green.shade700,
                        ),
                        AccStatCard(
                          label: 'Available',
                          value: '$available',
                          icon: Icons.check_circle_outline,
                          color: Colors.cyan.shade700,
                        ),
                        AccStatCard(
                          label: 'Reserved',
                          value: '$reserved',
                          icon: Icons.bookmark_outline,
                          color: Colors.purple.shade600,
                        ),
                        AccStatCard(
                          label: 'Maintenance',
                          value: '$maintenance',
                          icon: Icons.build_outlined,
                          color: Colors.orange.shade700,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    AccSectionHeader(
                      title: 'Manage',
                      subtitle:
                          'Open a module to manage the accommodation estate',
                    ),
                    GridView.count(
                      crossAxisCount: MediaQuery.of(context).size.width >= 900
                          ? 3
                          : 1,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: MediaQuery.of(context).size.width >= 900
                          ? 3.0
                          : 3.6,
                      children: [
                        _navTile(
                          context,
                          icon: Icons.apartment_outlined,
                          title: 'Buildings',
                          subtitle: 'List, create, edit and view buildings',
                          onTap: () => Get.to(
                            () =>
                                BuildingListView(controller: widget.controller),
                          ),
                        ),
                        _navTile(
                          context,
                          icon: Icons.meeting_room_outlined,
                          title: 'Rooms',
                          subtitle: 'Rooms, occupancy and bed assignment',
                          onTap: () => Get.to(
                            () => RoomListView(controller: widget.controller),
                          ),
                        ),
                        _navTile(
                          context,
                          icon: Icons.chair_outlined,
                          title: 'Furniture & Equipment',
                          subtitle: 'Asset inventory and condition history',
                          onTap: () => Get.to(
                            () => FurnitureInventoryView(
                              controller: widget.controller,
                            ),
                          ),
                        ),
                        _navTile(
                          context,
                          icon: Icons.build_outlined,
                          title: 'Maintenance',
                          subtitle: 'Requests, technicians and completion',
                          onTap: () => Get.to(
                            () => MaintenanceManagementView(
                              controller: widget.controller,
                            ),
                          ),
                        ),
                        _navTile(
                          context,
                          icon: Icons.summarize_outlined,
                          title: 'Occupancy Reports',
                          subtitle: 'Building and room occupancy export',
                          onTap: () => Get.to(
                            () => OccupancyReportView(
                              controller: widget.controller,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  int _int(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  Widget _navTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: theme.colorScheme.onPrimaryContainer),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

/// Convenience wrapper opening a building's details.
Future<void> openBuildingDetails(
  BuildContext context,
  AccommodationsController controller,
  BuildingItem building,
) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          BuildingDetailsView(controller: controller, building: building),
    ),
  );
}
