import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/allocation_management_controller.dart';
import '../widgets/allocation_widgets.dart';

/// Manual Allocation — search student, pick building → floor → room → bed.
class ManualAllocationView extends StatefulWidget {
  final AllocationManagementController controller;

  const ManualAllocationView({super.key, required this.controller});

  @override
  State<ManualAllocationView> createState() => _ManualAllocationViewState();
}

class _ManualAllocationViewState extends State<ManualAllocationView> {
  final _studentCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  AllocationStudentItem? _student;
  bool _searching = false;
  String? _searchError;

  List<Map<String, dynamic>> _buildings = [];
  List<Map<String, dynamic>> _floors = [];
  List<Map<String, dynamic>> _rooms = [];
  List<Map<String, dynamic>> _beds = [];

  String? _buildingId;
  String? _floorId;
  String? _roomId;
  String? _bedId;
  bool _loadingBuildings = false;
  bool _loadingRooms = false;
  bool _loadingBeds = false;

  @override
  void initState() {
    super.initState();
    _loadBuildings();
  }

  @override
  void dispose() {
    _studentCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadBuildings() async {
    setState(() => _loadingBuildings = true);
    try {
      final list = await widget.controller.availableBuildings();
      setState(() => _buildings = list);
    } catch (e) {
      setState(() => _searchError = e.toString());
    } finally {
      if (mounted) setState(() => _loadingBuildings = false);
    }
  }

  Future<void> _selectBuilding(String? id) async {
    setState(() {
      _buildingId = id;
      _floorId = null;
      _roomId = null;
      _bedId = null;
      _floors = [];
      _rooms = [];
      _beds = [];
    });
    if (id == null) return;
    try {
      final floors = await widget.controller.availableFloors(id);
      final rooms = await widget.controller.availableRooms(buildingId: id);
      setState(() {
        _floors = floors;
        _rooms = rooms;
      });
    } catch (_) {}
  }

  Future<void> _selectFloor(String? id) async {
    setState(() {
      _floorId = id;
      _roomId = null;
      _bedId = null;
      _beds = [];
    });
    if (id == null) return;
    setState(() => _loadingRooms = true);
    try {
      final rooms = await widget.controller.availableRooms(
        buildingId: _buildingId,
        floorId: id,
      );
      setState(() => _rooms = rooms);
    } finally {
      if (mounted) setState(() => _loadingRooms = false);
    }
  }

  Future<void> _selectRoom(String? id) async {
    setState(() {
      _roomId = id;
      _bedId = null;
      _beds = [];
    });
    if (id == null) return;
    setState(() => _loadingBeds = true);
    try {
      final beds = await widget.controller.availableBeds(id);
      setState(() => _beds = beds);
    } finally {
      if (mounted) setState(() => _loadingBeds = false);
    }
  }

  Future<void> _searchStudent() async {
    final query = _studentCtrl.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _searching = true;
      _searchError = null;
      _student = null;
    });
    await widget.controller.loadStudents(search: query, page: 1);
    final matches = widget.controller.students;
    if (!mounted) return;
    setState(() {
      _searching = false;
      if (matches.isNotEmpty) {
        _student = matches.first;
      } else {
        _searchError = 'No registered student matches "$query"';
      }
    });
  }

  Future<void> _confirm() async {
    final student = _student;
    final bedId = _bedId;
    if (student == null) {
      Get.snackbar('Select a student', 'Search and select a student first');
      return;
    }
    if (bedId == null) {
      Get.snackbar('Select a bed', 'Choose a building, room and bed');
      return;
    }
    final result = await widget.controller.allocate(
      studentId: student.id,
      bedId: bedId,
      notes: _notesCtrl.text,
    );
    if (!mounted) return;
    if (result != null) {
      Get.snackbar(
        'Allocation successful',
        '${student.fullName} allocated to ${_selectedBedLabel()}',
        snackPosition: SnackPosition.BOTTOM,
      );
      Navigator.of(context).pop();
    } else {
      Get.snackbar(
        'Allocation failed',
        widget.controller.allocationError.value ?? 'Unknown error',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  String _selectedBedLabel() {
    final building = _buildings.where((b) => b['id'] == _buildingId).firstOrNull;
    final room = _rooms.where((r) => r['id'] == _roomId).firstOrNull;
    final bed = _beds.where((b) => b['id'] == _bedId).firstOrNull;
    return [
      if (building != null) '${building['code']}',
      if (room != null) '${room['room_number']}',
      if (bed != null) '${bed['bed_number']}',
    ].join(' / ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final roomsForFloor = _floorId == null
        ? _rooms
        : _rooms.where((r) => r['floor_id'] == _floorId).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Manual Allocation')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AllocationSectionHeader(
              title: '1. Select student',
              subtitle: 'Search registered students by ID or name',
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _studentCtrl,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'e.g. STU-1001 or Abebe',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _searchStudent(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: _searching ? null : _searchStudent,
                  icon: _searching
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.search),
                  label: const Text('Search'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_searchError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _searchError!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            if (_student != null) _studentCard(_student!),
            const SizedBox(height: 20),
            AllocationSectionHeader(
              title: '2. Select bed',
              subtitle: 'Only genuinely available beds are listed',
            ),
            _loadingBuildings
                ? const Center(child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(),
                  ))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DropdownButtonFormField<String>(
                        key: ValueKey('building-${_buildingId ?? 'none'}'),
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
                      if (_floors.isNotEmpty)
                        DropdownButtonFormField<String>(
                          key: ValueKey('floor-${_floorId ?? 'none'}'),
                          initialValue: _floorId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Floor (optional)',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.stairs_outlined),
                          ),
                          items: _floors
                              .map(
                                (f) => DropdownMenuItem(
                                  value: f['id'] as String,
                                  child: Text(
                                    'Floor ${f['number']} — ${f['available_beds']} beds',
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: _selectFloor,
                        ),
                      const SizedBox(height: 12),
                      if (_loadingRooms)
                        const LinearProgressIndicator()
                      else if (roomsForFloor.isNotEmpty)
                        DropdownButtonFormField<String>(
                          key: ValueKey('room-${_roomId ?? 'none'}'),
                          initialValue: _roomId,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: 'Room',
                            border: const OutlineInputBorder(),
                            prefixIcon: const Icon(Icons.meeting_room_outlined),
                            helperText: _roomId == null
                                ? '${roomsForFloor.where((r) => (r['available_beds'] as num? ?? 0) > 0).length} rooms with available beds'
                                : null,
                          ),
                          items: roomsForFloor
                              .where(
                                (r) => (r['available_beds'] as num? ?? 0) > 0,
                              )
                              .map(
                                (r) => DropdownMenuItem(
                                  value: r['id'] as String,
                                  child: Text(
                                    'Room ${r['room_number']} (${r['room_type']}, ${r['available_beds']}/${r['capacity']} free)',
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: _selectRoom,
                        ),
                      const SizedBox(height: 12),
                      if (_loadingBeds)
                        const LinearProgressIndicator()
                      else if (_beds.isNotEmpty)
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
                                  child: Text(
                                    'Bed ${b['bed_number']}${b['is_accessible'] == true ? ' (accessible)' : ''}',
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => _bedId = v),
                        ),
                    ],
                  ),
            const SizedBox(height: 20),
            AllocationSectionHeader(title: '3. Review and confirm'),
            TextField(
              controller: _notesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    AllocationInfoRow(
                      label: 'Student',
                      value: _student == null
                          ? 'Not selected'
                          : '${_student!.fullName} (${_student!.studentId})',
                      icon: Icons.person_outline,
                    ),
                    AllocationInfoRow(
                      label: 'Allocation status',
                      value: _student == null
                          ? '—'
                          : _student!.statusLabel,
                      icon: Icons.info_outline,
                    ),
                    AllocationInfoRow(
                      label: 'Bed',
                      value: _bedId == null ? 'Not selected' : _selectedBedLabel(),
                      icon: Icons.bed_outlined,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Obx(
              () => SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: widget.controller.isAllocating.value ||
                          _student == null ||
                          _bedId == null ||
                          _student!.isAllocated
                      ? null
                      : _confirm,
                  icon: widget.controller.isAllocating.value
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check),
                  label: Text(
                    _student != null && _student!.isAllocated
                        ? 'Student is already allocated (use Transfer)'
                        : 'Confirm Allocation',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _studentCard(AllocationStudentItem s) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            AllocationInfoRow(
              label: 'Name',
              value: s.fullName,
              icon: Icons.person,
            ),
            AllocationInfoRow(
              label: 'Student ID',
              value: s.studentId,
              icon: Icons.badge_outlined,
            ),
            AllocationInfoRow(
              label: 'Department',
              value: s.department ?? '—',
              icon: Icons.school_outlined,
            ),
            AllocationInfoRow(
              label: 'Year / Gender',
              value: 'Year ${s.yearOfStudy} • ${s.gender}',
              icon: Icons.info_outline,
            ),
            AllocationInfoRow(
              label: 'Current status',
              value: s.isAllocated ? '${s.statusLabel} — ${s.location}' : s.statusLabel,
              icon: Icons.event_seat_outlined,
            ),
            if (!s.isEligible)
              AllocationInfoRow(
                label: 'Eligibility',
                value: s.eligibilityReason ?? 'Not eligible for allocation',
                icon: Icons.block,
              ),
          ],
        ),
      ),
    );
  }
}