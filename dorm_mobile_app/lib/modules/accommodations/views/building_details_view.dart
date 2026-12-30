import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/accommodations_controller.dart';
import '../widgets/accommodation_widgets.dart';
import 'floor_management_view.dart';
import 'room_details_view.dart';

/// Building Details — info, occupancy, floors, room list, and the
/// interactive floor → room → bed structure.
class BuildingDetailsView extends StatefulWidget {
  final AccommodationsController controller;
  final BuildingItem building;

  const BuildingDetailsView({
    super.key,
    required this.controller,
    required this.building,
  });

  @override
  State<BuildingDetailsView> createState() => _BuildingDetailsViewState();
}

class _BuildingDetailsViewState extends State<BuildingDetailsView> {
  Map<String, dynamic>? _structure;
  bool _loading = true;
  String? _error;
  int? _expandedFloor;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await widget.controller.buildingStructure(
      widget.building.id,
    );
    if (!mounted) return;
    setState(() {
      _structure = result;
      _loading = false;
      if (result == null) {
        _error =
            widget.controller.actionError.value ?? 'Failed to load structure';
      }
    });
  }

  Future<void> _editBuilding() async {
    final b = widget.building;
    final nameCtrl = TextEditingController(text: b.name);
    final codeCtrl = TextEditingController(text: b.code);
    final campusCtrl = TextEditingController(text: b.campus ?? '');
    final descCtrl = TextEditingController(text: b.description ?? '');
    String status = b.status;
    String gender = b.gender;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Edit Building'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: codeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Code',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: campusCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Campus',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: gender,
                  decoration: const InputDecoration(
                    labelText: 'Gender',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'MALE', child: Text('Male')),
                    DropdownMenuItem(value: 'FEMALE', child: Text('Female')),
                    DropdownMenuItem(value: 'MIXED', child: Text('Mixed')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => gender = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(
                    labelText: 'Status',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'ACTIVE', child: Text('Active')),
                    DropdownMenuItem(
                      value: 'INACTIVE',
                      child: Text('Inactive'),
                    ),
                    DropdownMenuItem(
                      value: 'MAINTENANCE',
                      child: Text('Maintenance'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => status = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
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
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    final ok = await widget.controller.updateBuilding(b.id, {
      'name': nameCtrl.text.trim(),
      'code': codeCtrl.text.trim().toUpperCase(),
      'campus': campusCtrl.text.trim(),
      'gender': gender,
      'status': status,
      'description': descCtrl.text.trim(),
    });
    if (!mounted) return;
    Get.snackbar(
      ok ? 'Building updated' : 'Update failed',
      ok
          ? nameCtrl.text.trim()
          : (widget.controller.actionError.value ?? 'Error'),
    );
    if (ok) _load();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.building;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Building Details'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Edit building',
            onPressed: _editBuilding,
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Card(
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
                          Expanded(
                            child: Text(
                              b.name,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          AccStatusChip(status: b.status),
                        ],
                      ),
                      Text(
                        '${b.code}${b.campus != null ? ' • ${b.campus}' : ''}',
                        style: theme.textTheme.bodyMedium,
                      ),
                      const Divider(height: 24),
                      AccInfoRow(
                        label: 'Type',
                        value: b.buildingType,
                        icon: Icons.category_outlined,
                      ),
                      AccInfoRow(
                        label: 'Gender',
                        value: b.gender,
                        icon: Icons.wc_outlined,
                      ),
                      AccInfoRow(
                        label: 'Floors',
                        value: '${b.floorCount}',
                        icon: Icons.stairs_outlined,
                      ),
                      AccInfoRow(
                        label: 'Rooms',
                        value: '${b.roomCount}',
                        icon: Icons.meeting_room_outlined,
                      ),
                      AccInfoRow(
                        label: 'Total beds',
                        value: '${b.totalBeds}',
                        icon: Icons.bed_outlined,
                      ),
                      AccInfoRow(
                        label: 'Supervisor',
                        value: b.supervisorEmail ?? 'Not assigned',
                        icon: Icons.supervisor_account_outlined,
                      ),
                      if (b.description != null && b.description!.isNotEmpty)
                        AccInfoRow(
                          label: 'Description',
                          value: b.description!,
                          icon: Icons.notes_outlined,
                        ),
                      const SizedBox(height: 8),
                      AccProgressBar(
                        value: b.occupancyPercentage,
                        label:
                            'Occupancy ${b.occupiedBeds}/${b.totalBeds} (${b.availableBeds} free)',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: AccSectionHeader(
                      title: 'Floors',
                      subtitle: 'Tap a floor to see its rooms and beds',
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => Get.to(
                      () => FloorManagementView(
                        controller: widget.controller,
                        building: b,
                      ),
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Manage'),
                  ),
                ],
              ),
              _loading
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : _error != null
                  ? AccErrorBanner(message: _error!, onRetry: _load)
                  : _buildFloors(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFloors(BuildContext context) {
    final theme = Theme.of(context);
    final floors = (_structure?['floors'] as List?) ?? const [];
    if (floors.isEmpty) {
      return AccEmptyState(
        icon: Icons.stairs_outlined,
        title: 'No floors yet',
        message:
            'Add floors to this building to start creating rooms and beds.',
        action: FilledButton.icon(
          onPressed: () => Get.to(
            () => FloorManagementView(
              controller: widget.controller,
              building: widget.building,
            ),
          ),
          icon: const Icon(Icons.add),
          label: const Text('Add floor'),
        ),
      );
    }
    return Column(
      children: floors.map((floorRaw) {
        final floor = Map<String, dynamic>.from(floorRaw as Map);
        final floorId = (floor['id'] ?? '').toString();
        final rooms = (floor['rooms'] as List? ?? const []);
        final expanded = _expandedFloor == floor['number'];
        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
          child: Column(
            children: [
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Text(
                    '${floor['number']}',
                    style: TextStyle(
                      color: theme.colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                title: Text(
                  floor['name'] != null
                      ? 'Floor ${floor['number']} — ${floor['name']}'
                      : 'Floor ${floor['number']}',
                ),
                subtitle: Text(
                  '${rooms.length} room(s) • ${_floorBeds(rooms)} bed(s)',
                ),
                trailing: Icon(
                  expanded ? Icons.expand_less : Icons.expand_more,
                ),
                onTap: () => setState(
                  () =>
                      _expandedFloor = expanded ? null : floor['number'] as int,
                ),
              ),
              if (expanded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: rooms.isEmpty
                      ? const Text(
                          'No rooms on this floor yet.',
                          style: TextStyle(color: Colors.grey),
                        )
                      : Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: rooms.map((roomRaw) {
                            final room = Map<String, dynamic>.from(
                              roomRaw as Map,
                            );
                            final beds = (room['beds'] as List? ?? const []);
                            return InkWell(
                              onTap: () => Get.to(
                                () => RoomDetailsView(
                                  controller: widget.controller,
                                  roomId: (room['id'] ?? '').toString(),
                                ),
                              ),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                width: 220,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color:
                                      theme.colorScheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            'Room ${room['roomNumber']}',
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ),
                                        AccStatusChip(
                                          status: (room['status'] ?? '')
                                              .toString(),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${room['occupiedBeds']}/${room['capacity']} occupied • ${room['roomType']}',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: beds.map((bedRaw) {
                                        final bed = Map<String, dynamic>.from(
                                          bedRaw as Map,
                                        );
                                        return BedCellVisual(
                                          bedNumber: (bed['bedNumber'] ?? '')
                                              .toString(),
                                          status: (bed['status'] ?? '')
                                              .toString(),
                                          studentName: bed['studentName']
                                              ?.toString(),
                                          onTap: () => Get.to(
                                            () => RoomDetailsView(
                                              controller: widget.controller,
                                              roomId: floorId.isEmpty
                                                  ? (room['id'] ?? '')
                                                        .toString()
                                                  : (room['id'] ?? '')
                                                        .toString(),
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                ),
            ],
          ),
        );
      }).toList(),
    );
  }

  int _floorBeds(List<dynamic> rooms) {
    var total = 0;
    for (final roomRaw in rooms) {
      final room = Map<String, dynamic>.from(roomRaw as Map);
      total += (room['beds'] as List? ?? const []).length;
    }
    return total;
  }
}
