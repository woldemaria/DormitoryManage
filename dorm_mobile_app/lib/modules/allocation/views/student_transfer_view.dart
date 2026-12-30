import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/allocation_management_controller.dart';
import '../widgets/allocation_widgets.dart';

/// Student Transfer — room-to-room / bed-to-bed / building-to-building transfer.
class StudentTransferView extends StatefulWidget {
  final AllocationManagementController controller;
  final AllocationStudentItem student;

  const StudentTransferView({
    super.key,
    required this.controller,
    required this.student,
  });

  @override
  State<StudentTransferView> createState() => _StudentTransferViewState();
}

class _StudentTransferViewState extends State<StudentTransferView> {
  final _reasonCtrl = TextEditingController();

  List<Map<String, dynamic>> _buildings = [];
  List<Map<String, dynamic>> _rooms = [];
  List<Map<String, dynamic>> _beds = [];
  String? _buildingId;
  String? _roomId;
  String? _bedId;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    setState(() => _loading = true);
    try {
      final buildings = await widget.controller.availableBuildings();
      if (!mounted) return;
      setState(() {
        _buildings = buildings;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _selectBuilding(String? id) async {
    setState(() {
      _buildingId = id;
      _roomId = null;
      _bedId = null;
      _rooms = [];
      _beds = [];
    });
    if (id == null) return;
    final rooms = await widget.controller.availableRooms(buildingId: id);
    if (mounted) setState(() => _rooms = rooms);
  }

  Future<void> _selectRoom(String? id) async {
    setState(() {
      _roomId = id;
      _bedId = null;
      _beds = [];
    });
    if (id == null) return;
    final beds = await widget.controller.availableBeds(id);
    if (mounted) setState(() => _beds = beds);
  }

  Future<void> _confirm() async {
    if (_bedId == null) {
      Get.snackbar('Select a bed', 'Choose the target building, room and bed');
      return;
    }
    final result = await widget.controller.transfer(
      studentId: widget.student.id,
      newBedId: _bedId!,
      reason: _reasonCtrl.text,
    );
    if (!mounted) return;
    if (result != null) {
      Get.snackbar(
        'Transfer completed',
        '${widget.student.fullName} moved to the new bed',
      );
      Navigator.of(context).pop();
    } else {
      Get.snackbar(
        'Transfer failed',
        widget.controller.transferError.value ?? 'Unknown error',
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final roomsWithBeds = _rooms
        .where((r) => (r['available_beds'] as num? ?? 0) > 0)
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Student Transfer')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    AllocationInfoRow(
                      label: 'Student',
                      value:
                          '${widget.student.fullName} (${widget.student.studentId})',
                      icon: Icons.person_outline,
                    ),
                    AllocationInfoRow(
                      label: 'Current location',
                      value: widget.student.location,
                      icon: Icons.place_outlined,
                    ),
                    AllocationInfoRow(
                      label: 'Current status',
                      value: widget.student.statusLabel,
                      icon: Icons.info_outline,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            AllocationSectionHeader(
              title: 'Target location',
              subtitle: 'Only beds that are actually available are shown',
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              DropdownButtonFormField<String>(
                initialValue: _buildingId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Building',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.apartment_outlined),
                ),
                items: _buildings
                    .map(
                      (b) => DropdownMenuItem(
                        value: b['id'] as String,
                        child: Text(
                          '${b['name']} (${b['code']}) — ${b['available_beds']} available',
                        ),
                      ),
                    )
                    .toList(),
                onChanged: _selectBuilding,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('room-${_roomId ?? 'none'}'),
                initialValue: _roomId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Room',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.meeting_room_outlined),
                ),
                items: roomsWithBeds
                    .map(
                      (r) => DropdownMenuItem(
                        value: r['id'] as String,
                        child: Text(
                          'Room ${r['room_number']} (${r['room_type']}, ${r['available_beds']} free)',
                        ),
                      ),
                    )
                    .toList(),
                onChanged: _selectRoom,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('bed-${_bedId ?? 'none'}'),
                initialValue: _bedId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Bed',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.bed_outlined),
                ),
                items: _beds
                    .map(
                      (b) => DropdownMenuItem(
                        value: b['id'] as String,
                        child: Text('Bed ${b['bed_number']}'),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _bedId = v),
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _reasonCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Transfer reason (optional, recorded in audit log)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Obx(
              () => SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed:
                      widget.controller.isTransferring.value || _bedId == null
                      ? null
                      : _confirm,
                  icon: widget.controller.isTransferring.value
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.swap_horiz),
                  label: const Text('Confirm transfer'),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'The transfer is atomic: the old bed is released and the new bed '
              'occupied in one transaction. Allocation history is preserved.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
