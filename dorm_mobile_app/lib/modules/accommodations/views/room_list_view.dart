import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/accommodations_controller.dart';
import '../widgets/accommodation_widgets.dart';
import 'room_details_view.dart';

/// Room List — search/filter rooms across buildings and manage them.
class RoomListView extends StatefulWidget {
  final AccommodationsController controller;

  const RoomListView({super.key, required this.controller});

  @override
  State<RoomListView> createState() => _RoomListViewState();
}

class _RoomListViewState extends State<RoomListView> {
  final _searchCtrl = TextEditingController();
  List<BuildingItem> _buildings = [];

  @override
  void initState() {
    super.initState();
    widget.controller.loadRooms();
    widget.controller.loadBuildings().then((_) {
      if (mounted) {
        setState(() => _buildings = widget.controller.buildings.toList());
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openCreateRoom() async {
    final c = widget.controller;
    // Load floors for the chosen building.
    String? buildingId = _buildings.isNotEmpty ? _buildings.first.id : null;
    List<FloorItem> floors = [];
    String? floorId;
    final numberCtrl = TextEditingController();
    final capacityCtrl = TextEditingController(text: '4');
    String roomType = 'STANDARD';
    String? gender;

    Future<void> loadFloors() async {
      if (buildingId == null) return;
      floors = await c.loadFloors(buildingId: buildingId);
      floorId = floors.isNotEmpty ? floors.first.id : null;
    }

    await loadFloors();
    if (!mounted) return;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('New Room'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AccDropdown(
                  label: 'Building',
                  icon: Icons.apartment_outlined,
                  value: buildingId,
                  items: _buildings
                      .map((b) => (value: b.id, label: '${b.name} (${b.code})'))
                      .toList(),
                  onChanged: (v) async {
                    buildingId = v;
                    await loadFloors();
                    setState(() {});
                  },
                ),
                const SizedBox(height: 10),
                AccDropdown(
                  label: 'Floor',
                  icon: Icons.stairs_outlined,
                  value: floorId,
                  items: floors
                      .map((f) => (value: f.id, label: 'Floor ${f.number}'))
                      .toList(),
                  onChanged: (v) => setState(() => floorId = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: numberCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Room number',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: roomType,
                  decoration: const InputDecoration(
                    labelText: 'Room type',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'STANDARD',
                      child: Text('Standard Room'),
                    ),
                    DropdownMenuItem(
                      value: 'TWO_BED_ROOM',
                      child: Text('Two-Bed Room'),
                    ),
                    DropdownMenuItem(
                      value: 'FOUR_BED_ROOM',
                      child: Text('Four-Bed Room'),
                    ),
                    DropdownMenuItem(
                      value: 'SIX_BED_ROOM',
                      child: Text('Six-Bed Room'),
                    ),
                    DropdownMenuItem(
                      value: 'ACCESSIBLE_ROOM',
                      child: Text('Accessible Room'),
                    ),
                    DropdownMenuItem(
                      value: 'SPECIAL_ACCOMMODATION',
                      child: Text('Special Accommodation Room'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => roomType = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: capacityCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Capacity (beds)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  initialValue: gender,
                  decoration: const InputDecoration(
                    labelText: 'Gender restriction (optional)',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem<String?>(value: null, child: Text('None')),
                    DropdownMenuItem(value: 'MALE', child: Text('Male')),
                    DropdownMenuItem(value: 'FEMALE', child: Text('Female')),
                  ],
                  onChanged: (v) => setState(() => gender = v),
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
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    if (floorId == null) {
      Get.snackbar('Select floor', 'Choose a building with at least one floor');
      return;
    }
    if (numberCtrl.text.trim().isEmpty) {
      Get.snackbar('Validation', 'Room number is required');
      return;
    }
    final capacity = int.tryParse(capacityCtrl.text.trim()) ?? 4;
    final result = await c.createRoom(
      floorId: floorId!,
      roomNumber: numberCtrl.text.trim(),
      roomType: roomType,
      capacity: capacity,
      genderRestriction: gender,
    );
    if (!mounted) return;
    if (result != null) {
      Get.snackbar('Room created', 'Room ${numberCtrl.text.trim()} added');
      await c.loadRooms();
    } else {
      Get.snackbar(
        'Create failed',
        c.actionError.value ?? 'Unknown error',
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rooms'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => c.loadRooms(),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'New room',
            onPressed: _openCreateRoom,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search room number or type',
                border: const OutlineInputBorder(),
              ),
              onSubmitted: (v) {
                c.roomSearch.value = v;
                c.loadRooms();
              },
            ),
          ),
          const SizedBox(height: 8),
          Obx(
            () => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  for (final s in const [
                    'AVAILABLE',
                    'PARTIALLY_OCCUPIED',
                    'FULL',
                    'RESERVED',
                    'MAINTENANCE',
                    'INACTIVE',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(s.replaceAll('_', ' ')),
                        selected: c.roomStatusFilter.value == s,
                        onSelected: (_) {
                          c.roomStatusFilter.value =
                              c.roomStatusFilter.value == s ? '' : s;
                          c.loadRooms();
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Obx(() {
              if (c.isLoadingRooms.value && c.rooms.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }
              if (c.roomsError.value != null && c.rooms.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: AccErrorBanner(
                    message: c.roomsError.value!,
                    onRetry: () => c.loadRooms(),
                  ),
                );
              }
              if (c.rooms.isEmpty) {
                return AccEmptyState(
                  icon: Icons.meeting_room_outlined,
                  title: 'No rooms found',
                  message: 'Create rooms inside a building floor to define accommodation capacity.',
                  action: FilledButton.icon(
                    onPressed: _openCreateRoom,
                    icon: const Icon(Icons.add),
                    label: const Text('Add room'),
                  ),
                );
              }
              return RefreshIndicator(
                onRefresh: () => c.loadRooms(),
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                  itemCount: c.rooms.length,
                  itemBuilder: (context, index) {
                    final r = c.rooms[index];
                    return Card(
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => Get.to(
                          () => RoomDetailsView(controller: c, roomId: r.id),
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
                                      'Room ${r.roomNumber} • ${r.buildingCode}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  AccStatusChip(status: r.status),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Floor ${r.floorNumber} • ${r.roomType}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 8),
                              AccProgressBar(
                                value: r.occupancyPercentage,
                                label:
                                    '${r.occupiedBeds}/${r.capacity} occupied • ${r.availableBeds} available',
                              ),
                              if (r.genderRestriction != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text('Gender: ${r.genderRestriction}'),
                                ),
                            ],
                          ),
                        ),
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
