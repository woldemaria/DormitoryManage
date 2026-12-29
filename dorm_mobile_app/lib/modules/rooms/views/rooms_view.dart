import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/rooms_controller.dart';

class RoomsView extends StatelessWidget {
  final RoomsController controller;

  const RoomsView({super.key, required this.controller});

  Future<void> _openCreateDialog(BuildContext context) async {
    final floorCtrl = TextEditingController();
    final numberCtrl = TextEditingController();
    final capacityCtrl = TextEditingController(text: '4');
    String roomType = 'Standard';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Add New Room'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: floorCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Floor ID (UUID)',
                    prefixIcon: Icon(Icons.layers_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: numberCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Room Number',
                    prefixIcon: Icon(Icons.meeting_room_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: capacityCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Bed Capacity (1–20)',
                    prefixIcon: Icon(Icons.bed_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: roomType,
                  decoration: const InputDecoration(
                    labelText: 'Room Type',
                    prefixIcon: Icon(Icons.category_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'Single', child: Text('Single')),
                    DropdownMenuItem(value: 'Standard', child: Text('Standard')),
                    DropdownMenuItem(value: 'Suite', child: Text('Suite')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => roomType = value);
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.save_outlined),
              label: const Text('Save Room'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;
    if (!context.mounted) return;

    final floorId = floorCtrl.text.trim();
    final roomNumber = numberCtrl.text.trim();
    final capacity = int.tryParse(capacityCtrl.text.trim());

    if (floorId.isEmpty || roomNumber.isEmpty || capacity == null ||
        capacity < 1 || capacity > 20) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid Floor ID, Room Number and Capacity (1–20).'),
        ),
      );
      return;
    }

    final ok = await controller.createRoom(
      floorId: floorId,
      roomNumber: roomNumber,
      capacity: capacity,
      roomType: roomType,
    );

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? 'Room created successfully' :
              (controller.error.value ?? 'Failed to create room'),
        ),
      ),
    );
  }

  Color _statusColor(String status, BuildContext context) {
    switch (status.toUpperCase()) {
      case 'AVAILABLE':
        return Colors.green;
      case 'OCCUPIED':
        return Colors.blue;
      case 'MAINTENANCE':
        return Colors.orange;
      case 'RESERVED':
        return Colors.purple;
      case 'FULL':
        return Colors.red;
      default:
        return Theme.of(context).colorScheme.outline;
    }
  }

  Widget _statusChip(String status, BuildContext context) {
    final color = _statusColor(status, context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Future<void> _changeBedStatus(
    BuildContext context,
    String bedId,
    String status,
  ) async {
    final ok = await controller.updateBedStatus(bedId, status);

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? 'Bed status updated to $status' :
              (controller.error.value ?? 'Failed to update bed status'),
        ),
      ),
    );
  }

  Widget _buildBedTile(
    BuildContext context,
    Map bed,
  ) {
    final bedId = (bed['id'] ?? '').toString();
    final bedNumber = (bed['bed_number'] ?? '').toString();
    final status = (bed['status'] ?? 'AVAILABLE').toString().toUpperCase();

    return ListTile(
      dense: true,
      leading: CircleAvatar(
        radius: 17,
        child: const Icon(Icons.bed, size: 18),
      ),
      title: Text(
        'Bed $bedNumber',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Align(
          alignment: Alignment.centerLeft,
          child: _statusChip(status, context),
        ),
      ),
      trailing: PopupMenuButton<String>(
        tooltip: 'Change bed status',
        onSelected: (value) {
          if (bedId.isNotEmpty) {
            _changeBedStatus(context, bedId, value);
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 'AVAILABLE',
            child: Text('Mark Available'),
          ),
          PopupMenuItem(
            value: 'OCCUPIED',
            child: Text('Mark Occupied'),
          ),
          PopupMenuItem(
            value: 'RESERVED',
            child: Text('Mark Reserved'),
          ),
          PopupMenuItem(
            value: 'MAINTENANCE',
            child: Text('Mark Maintenance'),
          ),
        ],
      ),
    );
  }

  Widget _buildRoomCard(BuildContext context, Map room) {
    final roomId = (room['id'] ?? '').toString();
    final number = (room['room_number'] ?? '').toString();
    final building = (room['building'] ?? '').toString();
    final type = (room['room_type'] ?? 'Standard').toString();
    final capacity = int.tryParse('${room['capacity'] ?? 0}') ?? 0;
    final occupied = int.tryParse('${room['occupied_beds'] ?? 0}') ?? 0;
    final roomStatus = (room['status'] ?? 'AVAILABLE').toString();

    final roomBeds = controller.beds.where((bed) {
      return (bed['room_id'] ?? '').toString() == roomId;
    }).toList();

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          child: Icon(
            Icons.meeting_room_outlined,
            color: Theme.of(context).colorScheme.onPrimaryContainer,
          ),
        ),
        title: Text(
          'Room $number',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${building.isEmpty ? 'Building' : building} • $type',
              ),
              const SizedBox(height: 5),
              Wrap(
                spacing: 8,
                runSpacing: 5,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '$occupied / $capacity beds occupied',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  _statusChip(roomStatus, context),
                ],
              ),
            ],
          ),
        ),
        children: [
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                const Icon(Icons.bed_outlined, size: 19),
                const SizedBox(width: 8),
                Text(
                  'Beds (${roomBeds.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Text(
                  'Capacity: $capacity',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (roomBeds.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No beds registered for this room.'),
            )
          else
            ...roomBeds.map((bed) => _buildBedTile(context, bed)),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Room & Bed Management'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: controller.loadRooms,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCreateDialog(context),
        icon: const Icon(Icons.add),
        label: const Text('Add Room'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: Obx(
              () => Wrap(
                spacing: 8,
                children: [
                  for (final filter in const [
                    'ALL',
                    'AVAILABLE',
                    'FULL',
                    'MAINTENANCE',
                  ])
                    ChoiceChip(
                      label: Text(filter),
                      selected: controller.statusFilter.value == filter,
                      onSelected: (_) {
                        controller.statusFilter.value = filter;
                      },
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Obx(() {
              if (controller.isLoading.value && controller.rooms.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }

              if (controller.error.value != null &&
                  controller.rooms.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline, size: 42),
                        const SizedBox(height: 12),
                        Text(
                          controller.error.value!,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: controller.loadRooms,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                );
              }

              final items = controller.filteredRooms;
              if (items.isEmpty) {
                return RefreshIndicator(
                  onRefresh: controller.loadRooms,
                  child: ListView(
                    children: const [
                      SizedBox(height: 150),
                      Center(child: Text('No rooms found')),
                    ],
                  ),
                );
              }

              return RefreshIndicator(
                onRefresh: controller.loadRooms,
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final room = items[index] as Map;
                    return _buildRoomCard(context, room);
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
