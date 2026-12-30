import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/accommodations_controller.dart';
import '../widgets/accommodation_widgets.dart';

/// Maintenance Management — requests across buildings/rooms/beds/assets.
class MaintenanceManagementView extends StatefulWidget {
  final AccommodationsController controller;

  const MaintenanceManagementView({super.key, required this.controller});

  @override
  State<MaintenanceManagementView> createState() =>
      _MaintenanceManagementViewState();
}

class _MaintenanceManagementViewState extends State<MaintenanceManagementView> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.controller.loadMaintenance();
    widget.controller.loadMaintenanceStats();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openCreate() async {
    final c = widget.controller;
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final buildings = await c.loadBuildings().then((_) => c.buildings.toList());
    String? buildingId;
    List<Map<String, dynamic>> rooms = [];
    List<BedItem> beds = [];
    String? roomId;
    String? bedId;
    String category = 'GENERAL';
    String priority = 'MEDIUM';

    Future<void> loadBuildingTree() async {
      rooms = [];
      beds = [];
      roomId = null;
      bedId = null;
      if (buildingId == null) return;
      final res = await c.api.dio.get(
        '/accommodations/rooms',
        queryParameters: {'buildingId': buildingId, 'limit': 200},
      );
      final data = Map<String, dynamic>.from(res.data as Map);
      rooms = ((data['items'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }

    Future<void> loadRoomBeds() async {
      beds = [];
      bedId = null;
      if (roomId == null) return;
      final res = await c.api.dio.get(
        '/accommodations/beds',
        queryParameters: {'roomId': roomId, 'limit': 100},
      );
      final data = Map<String, dynamic>.from(res.data as Map);
      beds = ((data['items'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => BedItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }

    if (!mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('New Maintenance Request'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                AccDropdown(
                  label: 'Building',
                  icon: Icons.apartment_outlined,
                  value: buildingId,
                  items: buildings
                      .map((b) => (value: b.id, label: '${b.name} (${b.code})'))
                      .toList(),
                  onChanged: (v) async {
                    buildingId = v;
                    await loadBuildingTree();
                    setState(() {});
                  },
                ),
                const SizedBox(height: 10),
                AccDropdown(
                  label: 'Room',
                  icon: Icons.meeting_room_outlined,
                  value: roomId,
                  items: rooms
                      .map(
                        (r) => (
                          value: (r['id'] ?? '').toString(),
                          label: 'Room ${r['roomNumber'] ?? ''}',
                        ),
                      )
                      .toList(),
                  onChanged: (v) async {
                    roomId = v;
                    await loadRoomBeds();
                    setState(() {});
                  },
                ),
                const SizedBox(height: 10),
                AccDropdown(
                  label: 'Bed (optional)',
                  icon: Icons.bed_outlined,
                  value: bedId,
                  items: beds
                      .map((b) => (value: b.id, label: 'Bed ${b.bedNumber}'))
                      .toList(),
                  onChanged: (v) => setState(() => bedId = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'GENERAL', child: Text('General')),
                    DropdownMenuItem(
                      value: 'PLUMBING',
                      child: Text('Plumbing'),
                    ),
                    DropdownMenuItem(
                      value: 'ELECTRICAL',
                      child: Text('Electrical'),
                    ),
                    DropdownMenuItem(
                      value: 'FURNITURE',
                      child: Text('Furniture'),
                    ),
                    DropdownMenuItem(value: 'DOOR', child: Text('Door')),
                    DropdownMenuItem(value: 'WINDOW', child: Text('Window')),
                    DropdownMenuItem(value: 'BED', child: Text('Bed')),
                    DropdownMenuItem(
                      value: 'CLEANING',
                      child: Text('Cleaning'),
                    ),
                    DropdownMenuItem(value: 'OTHER', child: Text('Other')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => category = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: priority,
                  decoration: const InputDecoration(
                    labelText: 'Priority',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'LOW', child: Text('Low')),
                    DropdownMenuItem(value: 'MEDIUM', child: Text('Medium')),
                    DropdownMenuItem(value: 'HIGH', child: Text('High')),
                    DropdownMenuItem(value: 'URGENT', child: Text('Urgent')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => priority = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    if (descCtrl.text.trim().isEmpty) {
      Get.snackbar('Validation', 'Description is required');
      return;
    }
    final result = await c.createMaintenance(
      buildingId: buildingId,
      roomId: roomId,
      bedId: bedId,
      title: titleCtrl.text.trim().isEmpty ? null : titleCtrl.text.trim(),
      category: category,
      priority: priority,
      description: descCtrl.text.trim(),
    );
    if (!mounted) return;
    if (result != null) {
      Get.snackbar('Submitted', 'Maintenance request created');
    } else {
      Get.snackbar(
        'Failed',
        c.actionError.value ?? 'Unknown error',
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  Future<void> _openDetails(MaintenanceItem item) async {
    final c = widget.controller;
    final detail = await c.getMaintenanceDetails(item.id);
    if (!mounted) return;
    final current = detail ?? item;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _MaintenanceSheet(
        controller: c,
        item: current,
        onUpdated: () {
          c.loadMaintenance();
          c.loadMaintenanceStats();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Maintenance Management'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () {
              c.loadMaintenance();
              c.loadMaintenanceStats();
            },
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'New request',
            onPressed: _openCreate,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: Column(
        children: [
          Obx(() {
            final stats = c.maintenanceStats.value;
            if (stats == null) return const SizedBox.shrink();
            final byStatus =
                (stats['byStatus'] as Map?)?.cast<String, dynamic>() ?? {};
            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in const [
                    'REPORTED',
                    'PENDING',
                    'ASSIGNED',
                    'IN_PROGRESS',
                    'COMPLETED',
                    'REJECTED',
                  ])
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${s.replaceAll('_', ' ')}: ${byStatus[s] ?? 0}',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                ],
              ),
            );
          }),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: TextField(
              controller: _searchCtrl,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search title, description or technician',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (v) {
                c.maintenanceSearch.value = v;
                c.loadMaintenance();
              },
            ),
          ),
          const SizedBox(height: 6),
          Obx(
            () => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  for (final s in const [
                    'REPORTED',
                    'PENDING',
                    'ASSIGNED',
                    'IN_PROGRESS',
                    'COMPLETED',
                    'REJECTED',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(s.replaceAll('_', ' ')),
                        selected: c.maintenanceStatusFilter.value == s,
                        onSelected: (_) {
                          c.maintenanceStatusFilter.value =
                              c.maintenanceStatusFilter.value == s ? '' : s;
                          c.loadMaintenance();
                        },
                      ),
                    ),
                  for (final p in const ['URGENT', 'HIGH', 'MEDIUM', 'LOW'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(p),
                        selected: c.maintenancePriorityFilter.value == p,
                        onSelected: (_) {
                          c.maintenancePriorityFilter.value =
                              c.maintenancePriorityFilter.value == p ? '' : p;
                          c.loadMaintenance();
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Obx(() {
              if (c.isLoadingMaintenance.value && c.maintenance.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }
              if (c.maintenanceError.value != null && c.maintenance.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: AccErrorBanner(
                    message: c.maintenanceError.value!,
                    onRetry: () => c.loadMaintenance(),
                  ),
                );
              }
              if (c.maintenance.isEmpty) {
                return AccEmptyState(
                  icon: Icons.build_outlined,
                  title: 'No maintenance requests',
                  message: 'Report problems in buildings, rooms, beds or furniture to start a maintenance ticket.',
                  action: FilledButton.icon(
                    onPressed: _openCreate,
                    icon: const Icon(Icons.add),
                    label: const Text('New request'),
                  ),
                );
              }
              return RefreshIndicator(
                onRefresh: () => c.loadMaintenance(),
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                  itemCount: c.maintenance.length,
                  itemBuilder: (context, index) {
                    final m = c.maintenance[index];
                    final location = [
                      if (m.buildingCode != null) m.buildingCode!,
                      if (m.roomNumber != null) 'Room ${m.roomNumber}',
                      if (m.bedNumber != null) 'Bed ${m.bedNumber}',
                      if (m.assetName != null) m.assetName!,
                    ].join(' • ');
                    return Card(
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      child: ListTile(
                        onTap: () => _openDetails(m),
                        leading: Icon(
                          m.priority == 'URGENT' || m.priority == 'HIGH'
                              ? Icons.priority_high
                              : Icons.handyman_outlined,
                        ),
                        title: Text(
                          m.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (location.isNotEmpty) Text(location),
                            Text(
                              '${m.category} • ${m.priority}${m.technicianName != null ? ' • ${m.technicianName}' : ''}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                        trailing: AccStatusChip(status: m.status),
                      ),
                    );
                  },
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _MaintenanceSheet extends StatefulWidget {
  final AccommodationsController controller;
  final MaintenanceItem item;
  final VoidCallback onUpdated;

  const _MaintenanceSheet({
    required this.controller,
    required this.item,
    required this.onUpdated,
  });

  @override
  State<_MaintenanceSheet> createState() => _MaintenanceSheetState();
}

class _MaintenanceSheetState extends State<_MaintenanceSheet> {
  late MaintenanceItem _item;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
  }

  Future<void> _assign() async {
    final techCtrl = TextEditingController(text: _item.technicianName ?? '');
    final costCtrl = TextEditingController(
      text: _item.estimatedCost?.toString() ?? '',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Assign technician'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: techCtrl,
              decoration: const InputDecoration(
                labelText: 'Technician name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: costCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Estimated cost',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Assign'),
          ),
        ],
      ),
    );
    if (saved != true || !mounted) return;
    setState(() => _busy = true);
    final updated = await widget.controller.assignMaintenance(
      _item.id,
      technicianName: techCtrl.text.trim().isEmpty
          ? null
          : techCtrl.text.trim(),
      estimatedCost: double.tryParse(costCtrl.text.trim()),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (updated != null) {
      setState(() => _item = updated);
      widget.onUpdated();
      Get.snackbar('Assigned', 'Technician assigned');
    } else {
      Get.snackbar(
        'Failed',
        widget.controller.actionError.value ?? 'Unknown error',
      );
    }
  }

  Future<void> _advanceStatus(String status) async {
    setState(() => _busy = true);
    final updated = await widget.controller.updateMaintenance(_item.id, {
      'status': status,
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (updated != null) {
      setState(() => _item = updated);
      widget.onUpdated();
    } else {
      Get.snackbar(
        'Failed',
        widget.controller.actionError.value ?? 'Unknown error',
      );
    }
  }

  Future<void> _close() async {
    final descCtrl = TextEditingController(text: _item.repairDescription ?? '');
    final costCtrl = TextEditingController(
      text: _item.actualCost?.toString() ?? '',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Close maintenance'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Repair description',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: costCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Actual cost',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Complete'),
          ),
        ],
      ),
    );
    if (saved != true || !mounted) return;
    setState(() => _busy = true);
    final updated = await widget.controller.closeMaintenance(
      _item.id,
      repairDescription: descCtrl.text.trim().isEmpty
          ? null
          : descCtrl.text.trim(),
      actualCost: double.tryParse(costCtrl.text.trim()),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (updated != null) {
      setState(() => _item = updated);
      widget.onUpdated();
      Get.snackbar('Completed', 'Maintenance request closed');
    } else {
      Get.snackbar(
        'Failed',
        widget.controller.actionError.value ?? 'Unknown error',
      );
    }
  }

  Future<void> _reject() async {
    final reasonCtrl = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject request'),
        content: TextField(
          controller: reasonCtrl,
          decoration: const InputDecoration(
            labelText: 'Reason',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (saved != true || !mounted) return;
    setState(() => _busy = true);
    final updated = await widget.controller.updateMaintenance(_item.id, {
      'status': 'REJECTED',
      'rejectionReason': reasonCtrl.text.trim().isEmpty
          ? 'Rejected'
          : reasonCtrl.text.trim(),
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (updated != null) {
      setState(() => _item = updated);
      widget.onUpdated();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final m = _item;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return ListView(
          controller: scrollController,
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    m.title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                AccStatusChip(status: m.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${m.category} • Priority ${m.priority}',
              style: theme.textTheme.bodyMedium,
            ),
            const Divider(height: 22),
            AccInfoRow(
              label: 'Description',
              value: m.description,
              icon: Icons.notes_outlined,
            ),
            if (m.buildingCode != null)
              AccInfoRow(
                label: 'Building',
                value: m.buildingCode!,
                icon: Icons.apartment_outlined,
              ),
            if (m.roomNumber != null)
              AccInfoRow(
                label: 'Room',
                value: m.roomNumber!,
                icon: Icons.meeting_room_outlined,
              ),
            if (m.bedNumber != null)
              AccInfoRow(
                label: 'Bed',
                value: m.bedNumber!,
                icon: Icons.bed_outlined,
              ),
            if (m.assetName != null)
              AccInfoRow(
                label: 'Asset',
                value: m.assetName!,
                icon: Icons.chair_outlined,
              ),
            AccInfoRow(
              label: 'Technician',
              value: m.technicianName ?? 'Unassigned',
              icon: Icons.engineering_outlined,
            ),
            if (m.estimatedCost != null)
              AccInfoRow(
                label: 'Estimated cost',
                value: '${m.estimatedCost}',
                icon: Icons.payments_outlined,
              ),
            if (m.actualCost != null)
              AccInfoRow(
                label: 'Actual cost',
                value: '${m.actualCost}',
                icon: Icons.payments_outlined,
              ),
            if (m.repairDescription != null)
              AccInfoRow(
                label: 'Repair',
                value: m.repairDescription!,
                icon: Icons.handyman_outlined,
              ),
            if (m.rejectionReason != null)
              AccInfoRow(
                label: 'Rejection reason',
                value: m.rejectionReason!,
                icon: Icons.block,
              ),
            AccInfoRow(
              label: 'Created',
              value: m.createdAt ?? '-',
              icon: Icons.schedule,
            ),
            if (m.completedAt != null)
              AccInfoRow(
                label: 'Completed',
                value: m.completedAt!,
                icon: Icons.check_circle_outline,
              ),
            const SizedBox(height: 14),
            if (_busy)
              const Center(child: CircularProgressIndicator())
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (m.status == 'REPORTED' || m.status == 'PENDING')
                    FilledButton.tonalIcon(
                      onPressed: _assign,
                      icon: const Icon(Icons.person_add_alt, size: 16),
                      label: const Text('Assign technician'),
                    ),
                  if (m.status == 'ASSIGNED')
                    FilledButton.tonalIcon(
                      onPressed: () => _advanceStatus('IN_PROGRESS'),
                      icon: const Icon(Icons.play_arrow, size: 16),
                      label: const Text('Start work'),
                    ),
                  if (m.status != 'COMPLETED' && m.status != 'REJECTED')
                    FilledButton.icon(
                      onPressed: _close,
                      icon: const Icon(Icons.check, size: 16),
                      label: const Text('Complete'),
                    ),
                  if (m.status != 'COMPLETED' && m.status != 'REJECTED')
                    OutlinedButton.icon(
                      onPressed: _reject,
                      icon: const Icon(Icons.block, size: 16),
                      label: const Text('Reject'),
                    ),
                ],
              ),
            const SizedBox(height: 20),
          ],
        );
      },
    );
  }
}
