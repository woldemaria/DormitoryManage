import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/accommodations_controller.dart';
import '../widgets/accommodation_widgets.dart';
import 'bed_details_view.dart';

/// Room Details — room information, bed list, allocated students,
/// bed generation, condition and room editing.
class RoomDetailsView extends StatefulWidget {
  final AccommodationsController controller;
  final String roomId;

  const RoomDetailsView({
    super.key,
    required this.controller,
    required this.roomId,
  });

  @override
  State<RoomDetailsView> createState() => _RoomDetailsViewState();
}

class _RoomDetailsViewState extends State<RoomDetailsView> {
  Map<String, dynamic>? _detail;
  bool _loading = true;
  String? _error;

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
    final detail = await widget.controller.getRoomDetails(widget.roomId);
    if (!mounted) return;
    setState(() {
      _detail = detail;
      _loading = false;
      if (detail == null) {
        _error = widget.controller.actionError.value ?? 'Failed to load room';
      }
    });
  }

  Map<String, dynamic> get _room =>
      Map<String, dynamic>.from((_detail?['room'] as Map?) ?? const {});
  List<Map<String, dynamic>> get _beds =>
      ((_detail?['beds'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
  List<Map<String, dynamic>> get _students =>
      ((_detail?['allocatedStudents'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

  Future<void> _generateBeds() async {
    final room = _room;
    final capacity = (room['capacity'] as num? ?? 0).toInt();
    final totalBeds = _beds.length;
    final remaining = capacity - totalBeds;
    if (remaining <= 0) {
      Get.snackbar('Room full', 'Room capacity is already reached');
      return;
    }
    final countCtrl = TextEditingController(text: '$remaining');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Generate beds'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Room capacity ${room['capacity']} • ${_beds.length} bed(s) exist • $remaining slot(s) free',
            ),
            const SizedBox(height: 10),
            TextField(
              controller: countCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Number of beds to add',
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
            child: const Text('Generate'),
          ),
        ],
      ),
    );
    if (saved != true || !mounted) return;
    final count = int.tryParse(countCtrl.text.trim()) ?? remaining;
    final created = await widget.controller.generateBeds(
      widget.roomId,
      count: count,
    );
    if (!mounted) return;
    if (created >= 0) {
      Get.snackbar('Beds generated', '$created bed(s) added');
      await _load();
    } else {
      Get.snackbar(
        'Generation failed',
        widget.controller.actionError.value ?? 'Unknown error',
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  Future<void> _addBed() async {
    final numberCtrl = TextEditingController();
    final typeCtrl = TextEditingController(text: 'STANDARD');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add bed'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: numberCtrl,
              decoration: const InputDecoration(
                labelText: 'Bed number',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: typeCtrl,
              decoration: const InputDecoration(
                labelText: 'Bed type',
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
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (saved != true || !mounted) return;
    final number = numberCtrl.text.trim();
    if (number.isEmpty) {
      Get.snackbar('Validation', 'Bed number is required');
      return;
    }
    try {
      await widget.controller.api.dio.post(
        '/accommodations/beds',
        data: {
          'roomId': widget.roomId,
          'bedNumber': number,
          'bedType': typeCtrl.text.trim().toUpperCase(),
        },
      );
      Get.snackbar('Bed added', 'Bed $number created');
      await _load();
    } catch (e) {
      Get.snackbar('Failed', 'Could not add bed: $e');
    }
  }

  Future<void> _editRoom() async {
    final room = _room;
    final capacityCtrl = TextEditingController(
      text: '${room['capacity'] ?? 0}',
    );
    final nameCtrl = TextEditingController(text: '${room['name'] ?? ''}');
    String status = 'ACTIVE';
    String? gender = room['genderRestriction']?.toString();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Edit Room'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Room name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: capacityCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Capacity',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(
                    labelText: 'Status (operational)',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'ACTIVE', child: Text('Active')),
                    DropdownMenuItem(
                      value: 'MAINTENANCE',
                      child: Text('Maintenance'),
                    ),
                    DropdownMenuItem(
                      value: 'INACTIVE',
                      child: Text('Inactive'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => status = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  initialValue: gender,
                  decoration: const InputDecoration(
                    labelText: 'Gender restriction',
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
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    final ok = await widget.controller.updateRoom(widget.roomId, {
      'capacity': int.tryParse(capacityCtrl.text.trim()),
      'name': nameCtrl.text.trim().isEmpty ? null : nameCtrl.text.trim(),
      'status': status,
      if (gender != null) 'genderRestriction': gender,
    });
    if (!mounted) return;
    if (ok) {
      Get.snackbar('Room updated', 'Changes saved');
      await _load();
    } else {
      Get.snackbar(
        'Update failed',
        widget.controller.actionError.value ?? 'Unknown error',
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  Future<void> _deleteRoom() async {
    final ok = await confirmAction(
      context,
      title: 'Delete room?',
      message:
          'Room ${_room['roomNumber']} can only be deleted if it has no beds and no active allocations.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final deleted = await widget.controller.deleteRoom(widget.roomId);
    if (!mounted) return;
    if (deleted) {
      Get.snackbar('Room deleted', 'Room removed');
      Navigator.of(context).pop();
    } else {
      Get.snackbar(
        'Cannot delete',
        widget.controller.actionError.value ?? 'Unknown error',
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final room = _room;
    return Scaffold(
      appBar: AppBar(
        title: Text('Room ${room['roomNumber'] ?? ''}'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'edit') _editRoom();
              if (v == 'generate') _generateBeds();
              if (v == 'add_bed') _addBed();
              if (v == 'delete') _deleteRoom();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit room')),
              PopupMenuItem(value: 'generate', child: Text('Generate beds')),
              PopupMenuItem(value: 'add_bed', child: Text('Add bed')),
              PopupMenuItem(value: 'delete', child: Text('Delete room')),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: AccErrorBanner(message: _error!, onRetry: _load),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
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
                                  'Room ${room['roomNumber']}',
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              AccStatusChip(
                                status: (room['status'] ?? '').toString(),
                              ),
                            ],
                          ),
                          Text(
                            '${room['buildingCode']} • Floor ${room['floorNumber']} • ${room['roomType']}',
                            style: theme.textTheme.bodyMedium,
                          ),
                          const Divider(height: 22),
                          AccInfoRow(
                            label: 'Capacity',
                            value: '${room['capacity']}',
                            icon: Icons.people_outline,
                          ),
                          AccInfoRow(
                            label: 'Beds',
                            value:
                                '${_beds.length} (${room['occupiedBeds'] ?? 0} occupied)',
                            icon: Icons.bed_outlined,
                          ),
                          AccInfoRow(
                            label: 'Available',
                            value: '${room['availableBeds'] ?? 0}',
                            icon: Icons.check_circle_outline,
                          ),
                          AccInfoRow(
                            label: 'Gender',
                            value:
                                (room['genderRestriction']?.toString() ??
                                'Inherited'),
                            icon: Icons.wc_outlined,
                          ),
                          if (room['isAccessible'] == true)
                            const AccInfoRow(
                              label: 'Accessibility',
                              value: 'Accessible room',
                              icon: Icons.accessible_outlined,
                            ),
                          const SizedBox(height: 8),
                          AccProgressBar(
                            value:
                                (room['occupancyPercentage'] as num?)
                                    ?.toDouble() ??
                                0,
                            label:
                                'Occupied ${room['occupiedBeds'] ?? 0}/${room['capacity']}',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  AccSectionHeader(
                    title: 'Beds',
                    subtitle: 'Bed status, occupants and maintenance',
                    trailing: FilledButton.tonalIcon(
                      onPressed: _generateBeds,
                      icon: const Icon(Icons.auto_awesome, size: 16),
                      label: const Text('Generate'),
                    ),
                  ),
                  _beds.isEmpty
                      ? const Text('No beds in this room yet.')
                      : Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: _beds.map((bed) {
                            final id = (bed['id'] ?? '').toString();
                            return InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => Get.to(
                                () => BedDetailsView(
                                  controller: widget.controller,
                                  bedId: id,
                                  roomId: widget.roomId,
                                ),
                              ),
                              child: BedCellVisual(
                                bedNumber: (bed['bedNumber'] ?? '').toString(),
                                status: (bed['status'] ?? '').toString(),
                                studentName: bed['studentName']?.toString(),
                              ),
                            );
                          }).toList(),
                        ),
                  const SizedBox(height: 16),
                  AccSectionHeader(
                    title: 'Allocated students',
                    subtitle: '${_students.length} active allocation(s)',
                  ),
                  _students.isEmpty
                      ? const Text('No students allocated to this room.')
                      : Column(
                          children: _students.map((s) {
                            return Card(
                              elevation: 0,
                              margin: const EdgeInsets.only(bottom: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: theme.colorScheme.outlineVariant,
                                ),
                              ),
                              child: ListTile(
                                leading: const Icon(Icons.person_outline),
                                title: Text(
                                  '${s['fullName']} (${s['studentCode']})',
                                ),
                                subtitle: Text(
                                  'Bed ${s['bedNumber']} • Year ${s['yearOfStudy'] ?? ''}${s['department'] != null ? ' • ${s['department']}' : ''}',
                                ),
                                trailing: Text(
                                  s['allocatedAt'] != null
                                      ? (s['allocatedAt'] as String)
                                            .split('T')
                                            .first
                                      : '',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }
}
