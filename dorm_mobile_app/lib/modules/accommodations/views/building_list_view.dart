import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/accommodations_controller.dart';
import '../widgets/accommodation_widgets.dart';
import 'building_details_view.dart';

/// Building List — search, filter and manage buildings.
class BuildingListView extends StatefulWidget {
  final AccommodationsController controller;

  const BuildingListView({super.key, required this.controller});

  @override
  State<BuildingListView> createState() => _BuildingListViewState();
}

class _BuildingListViewState extends State<BuildingListView> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.controller.loadBuildings();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openEditor({BuildingItem? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final campusCtrl = TextEditingController(text: existing?.campus ?? '');
    final floorsCtrl = TextEditingController(
      text: '${existing?.numberOfFloors ?? 2}',
    );
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    String gender = existing?.gender ?? 'MIXED';
    String status = existing?.status ?? 'ACTIVE';
    String buildingType = existing?.buildingType ?? 'DORMITORY';

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'New Building' : 'Edit Building'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Building name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: codeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Building code (e.g. BLK-A)',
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
                  initialValue: buildingType,
                  decoration: const InputDecoration(
                    labelText: 'Building type',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'DORMITORY',
                      child: Text('Dormitory'),
                    ),
                    DropdownMenuItem(value: 'HOSTEL', child: Text('Hostel')),
                    DropdownMenuItem(
                      value: 'STAFF',
                      child: Text('Staff accommodation'),
                    ),
                    DropdownMenuItem(value: 'OTHER', child: Text('Other')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => buildingType = v);
                  },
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
                  controller: floorsCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Number of floors',
                    border: OutlineInputBorder(),
                  ),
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
    if (saved != true) return;
    if (nameCtrl.text.trim().isEmpty || codeCtrl.text.trim().isEmpty) {
      Get.snackbar('Validation', 'Name and code are required');
      return;
    }
    final c = widget.controller;
    if (existing == null) {
      final result = await c.createBuilding(
        name: nameCtrl.text.trim(),
        code: codeCtrl.text.trim().toUpperCase(),
        campus: campusCtrl.text.trim().isEmpty ? null : campusCtrl.text.trim(),
        buildingType: buildingType,
        gender: gender,
        numberOfFloors: int.tryParse(floorsCtrl.text.trim()),
        description: descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
        status: status,
      );
      if (!mounted) return;
      if (result != null) {
        Get.snackbar('Building created', '${result['name']} saved');
      } else {
        Get.snackbar('Create failed', c.actionError.value ?? 'Unknown error');
      }
    } else {
      final ok = await c.updateBuilding(existing.id, {
        'name': nameCtrl.text.trim(),
        'code': codeCtrl.text.trim().toUpperCase(),
        'campus': campusCtrl.text.trim(),
        'buildingType': buildingType,
        'gender': gender,
        'status': status,
        'numberOfFloors': int.tryParse(floorsCtrl.text.trim()),
        'description': descCtrl.text.trim(),
      });
      if (!mounted) return;
      Get.snackbar(
        ok ? 'Building updated' : 'Update failed',
        ok ? nameCtrl.text.trim() : (c.actionError.value ?? 'Unknown error'),
      );
    }
  }

  Future<void> _delete(BuildingItem building) async {
    final ok = await confirmAction(
      context,
      title: 'Delete building?',
      message:
          'Deleting ${building.name} (${building.code}) requires it to have no rooms, beds, assets or active allocations.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final c = widget.controller;
    final deleted = await c.deleteBuilding(building.id);
    if (!mounted) return;
    if (deleted) {
      Get.snackbar('Building deleted', '${building.name} removed');
    } else {
      Get.snackbar(
        'Cannot delete',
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
        title: const Text('Buildings'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => c.loadBuildings(),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'New building',
            onPressed: () => _openEditor(),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Search name, code or campus',
                    border: const OutlineInputBorder(),
                    suffixIcon: _searchCtrl.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchCtrl.clear();
                              c.loadBuildings();
                              setState(() {});
                            },
                          ),
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (v) {
                    c.buildingSearch.value = v;
                    c.loadBuildings();
                  },
                ),
                const SizedBox(height: 8),
                Obx(
                  () => SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final s in const [
                          'ALL',
                          'ACTIVE',
                          'INACTIVE',
                          'MAINTENANCE',
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: Text(s),
                              selected:
                                  (c.buildingStatusFilter.value ?? 'ALL') == s,
                              onSelected: (_) {
                                if (s == 'ALL') {
                                  c.buildingStatusFilter.value = '';
                                } else {
                                  c.buildingStatusFilter.value = s;
                                }
                                c.loadBuildings();
                              },
                            ),
                          ),
                        for (final g in const ['MALE', 'FEMALE', 'MIXED'])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: Text(g),
                              selected: c.buildingGenderFilter.value == g,
                              onSelected: (_) {
                                c.buildingGenderFilter.value =
                                    c.buildingGenderFilter.value == g ? '' : g;
                                c.loadBuildings();
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Obx(() {
              if (c.isLoadingBuildings.value && c.buildings.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }
              if (c.buildingsError.value != null && c.buildings.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: AccErrorBanner(
                    message: c.buildingsError.value!,
                    onRetry: () => c.loadBuildings(),
                  ),
                );
              }
              if (c.buildings.isEmpty) {
                return AccEmptyState(
                  icon: Icons.apartment_outlined,
                  title: 'No buildings yet',
                  message: 'Create the first dormitory building to start structuring floors, rooms and beds.',
                  action: FilledButton.icon(
                    onPressed: () => _openEditor(),
                    icon: const Icon(Icons.add),
                    label: const Text('Add building'),
                  ),
                );
              }
              return RefreshIndicator(
                onRefresh: () => c.loadBuildings(),
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                  itemCount: c.buildings.length,
                  itemBuilder: (context, index) {
                    final b = c.buildings[index];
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
                          () => BuildingDetailsView(controller: c, building: b),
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
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  AccStatusChip(status: b.status),
                                  PopupMenuButton<String>(
                                    onSelected: (value) {
                                      if (value == 'edit') {
                                        _openEditor(existing: b);
                                      } else if (value == 'delete') {
                                        _delete(b);
                                      }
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
                              if (b.campus != null)
                                Text(
                                  b.campus!,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              const SizedBox(height: 8),
                              AccProgressBar(
                                value: b.occupancyPercentage,
                                label:
                                    '${b.occupiedBeds}/${b.totalBeds} beds occupied • ${b.availableBeds} available',
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 12,
                                children: [
                                  Text('${b.floorCount} floors'),
                                  Text('${b.roomCount} rooms'),
                                  Text('Cap ${b.totalBeds}'),
                                  if (b.gender != 'MIXED') Text(b.gender),
                                ],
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
