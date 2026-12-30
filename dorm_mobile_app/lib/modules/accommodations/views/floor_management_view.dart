import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/accommodations_controller.dart';
import '../widgets/accommodation_widgets.dart';

/// Floor Management — add/edit/view floors for a building, monitor occupancy.
class FloorManagementView extends StatefulWidget {
  final AccommodationsController controller;
  final BuildingItem building;

  const FloorManagementView({
    super.key,
    required this.controller,
    required this.building,
  });

  @override
  State<FloorManagementView> createState() => _FloorManagementViewState();
}

class _FloorManagementViewState extends State<FloorManagementView> {
  List<FloorItem> _floors = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final floors = await widget.controller.loadFloors(
      buildingId: widget.building.id,
    );
    if (!mounted) return;
    setState(() {
      _floors = floors;
      _loading = false;
    });
  }

  Future<void> _addFloor() async {
    final next = _floors.isEmpty
        ? 1
        : _floors.map((f) => f.number).reduce((a, b) => a > b ? a : b) + 1;
    final numberCtrl = TextEditingController(text: '$next');
    final nameCtrl = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Floor'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: numberCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Floor number',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Floor name (optional)',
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
    final number = int.tryParse(numberCtrl.text.trim());
    if (number == null || number < 0) {
      Get.snackbar('Validation', 'Enter a valid floor number');
      return;
    }
    final ok = await widget.controller.createFloor(
      buildingId: widget.building.id,
      number: number,
      name: nameCtrl.text.trim().isEmpty ? null : nameCtrl.text.trim(),
    );
    if (!mounted) return;
    if (ok) {
      Get.snackbar('Floor added', 'Floor $number created');
      await _load();
    } else {
      Get.snackbar(
        'Failed',
        widget.controller.actionError.value ?? 'Unknown error',
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  Future<void> _renameFloor(FloorItem floor) async {
    final nameCtrl = TextEditingController(text: floor.name ?? '');
    final numberCtrl = TextEditingController(text: '${floor.number}');
    String status = floor.status;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Edit Floor'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: numberCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Floor number',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Floor name',
                  border: OutlineInputBorder(),
                ),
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
                  DropdownMenuItem(value: 'INACTIVE', child: Text('Inactive')),
                  DropdownMenuItem(
                    value: 'MAINTENANCE',
                    child: Text('Maintenance'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => status = v);
                },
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
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    final ok = await widget.controller.updateFloor(floor.id, {
      'number': int.tryParse(numberCtrl.text.trim()) ?? floor.number,
      'name': nameCtrl.text.trim(),
      'status': status,
    });
    if (!mounted) return;
    if (ok) {
      Get.snackbar('Floor updated', 'Changes saved');
      await _load();
    } else {
      Get.snackbar(
        'Update failed',
        widget.controller.actionError.value ?? 'Unknown error',
      );
    }
  }

  Future<void> _deleteFloor(FloorItem floor) async {
    final ok = await confirmAction(
      context,
      title: 'Delete floor?',
      message: 'Floor ${floor.number} can only be deleted if it has no rooms.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final deleted = await widget.controller.deleteFloor(floor.id);
    if (!mounted) return;
    if (deleted) {
      Get.snackbar('Floor deleted', 'Floor ${floor.number} removed');
      await _load();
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
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.building.code} Floors'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addFloor,
        icon: const Icon(Icons.add),
        label: const Text('Add Floor'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _floors.isEmpty
          ? AccEmptyState(
              icon: Icons.stairs_outlined,
              title: 'No floors',
              message:
                  'Add floors to structure ${widget.building.name} into levels.',
              action: FilledButton.icon(
                onPressed: _addFloor,
                icon: const Icon(Icons.add),
                label: const Text('Add floor'),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
                itemCount: _floors.length,
                itemBuilder: (context, index) {
                  final f = _floors[index];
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
                              CircleAvatar(
                                backgroundColor:
                                    theme.colorScheme.primaryContainer,
                                child: Text(
                                  '${f.number}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onPrimaryContainer,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      f.name != null && f.name!.isNotEmpty
                                          ? '${f.name}'
                                          : 'Floor ${f.number}',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    Text(
                                      '${f.roomCount} room(s) • ${f.totalBeds} bed(s)',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              AccStatusChip(status: f.status),
                              PopupMenuButton<String>(
                                onSelected: (v) {
                                  if (v == 'edit') _renameFloor(f);
                                  if (v == 'delete') _deleteFloor(f);
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Edit'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Delete'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          AccProgressBar(
                            value: f.occupancyPercentage,
                            label:
                                '${f.occupiedBeds}/${f.totalBeds} occupied • ${f.availableBeds} available',
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
