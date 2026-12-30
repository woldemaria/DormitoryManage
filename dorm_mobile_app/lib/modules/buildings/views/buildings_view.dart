import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/buildings_controller.dart';

class BuildingsView extends StatelessWidget {
  final BuildingsController controller;

  const BuildingsView({super.key, required this.controller});

  Future<void> _openCreateDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    final floorsCtrl = TextEditingController(text: '4');
    final capCtrl = TextEditingController(text: '160');
    String gender = 'MALE';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Add Dormitory Building'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Building Name'),
                ),
                TextField(
                  controller: codeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Code (e.g. BLK-A)',
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: gender,
                  decoration: const InputDecoration(labelText: 'Wing Type'),
                  items: const [
                    DropdownMenuItem(value: 'MALE', child: Text('Male')),
                    DropdownMenuItem(value: 'FEMALE', child: Text('Female')),
                    DropdownMenuItem(value: 'MIXED', child: Text('Mixed')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => gender = v);
                  },
                ),
                TextField(
                  controller: floorsCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Floors'),
                ),
                TextField(
                  controller: capCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Total Capacity',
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

    if (confirmed != true) return;
    if (nameCtrl.text.trim().isEmpty || codeCtrl.text.trim().isEmpty) return;

    final ok = await controller.createBuilding(
      name: nameCtrl.text,
      code: codeCtrl.text,
      gender: gender,
      floors: int.tryParse(floorsCtrl.text.trim()) ?? 1,
      capacity: int.tryParse(capCtrl.text.trim()) ?? 0,
    );

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Building added'
              : (controller.error.value ?? 'Failed to add building'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dormitory Buildings'),
        actions: [
          IconButton(
            onPressed: controller.loadBuildings,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCreateDialog(context),
        icon: const Icon(Icons.add_business),
        label: const Text('Add Building'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: Obx(
              () => Wrap(
                spacing: 8,
                children: [
                  for (final f in const ['ALL', 'MALE', 'FEMALE', 'MIXED'])
                    ChoiceChip(
                      label: Text(f),
                      selected: controller.genderFilter.value == f,
                      onSelected: (_) => controller.genderFilter.value = f,
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Obx(() {
              if (controller.isLoading.value) {
                return const Center(child: CircularProgressIndicator());
              }
              if (controller.error.value != null &&
                  controller.buildings.isEmpty) {
                return Center(child: Text(controller.error.value!));
              }
              final items = controller.filteredBuildings;
              if (items.isEmpty) {
                return const Center(child: Text('No buildings found'));
              }
              return RefreshIndicator(
                onRefresh: controller.loadBuildings,
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final row = items[i] as Map;
                    final code = (row['code'] ?? '').toString();
                    final name = (row['name'] ?? '').toString();
                    final gender = (row['gender'] ?? '').toString();
                    final floors = (row['floors'] ?? 1).toString();
                    final capacity = (row['capacity'] as int?) ?? 0;
                    final occupied = (row['occupied'] as int?) ?? 0;

                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.apartment),
                        title: Text('$name ($code)'),
                        subtitle: Text(
                          '$gender • $floors floors • $occupied/$capacity beds occupied',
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
