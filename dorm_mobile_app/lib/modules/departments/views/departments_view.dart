import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/departments_controller.dart';

class DepartmentsView extends StatelessWidget {
  final DepartmentsController controller;

  const DepartmentsView({super.key, required this.controller});

  Future<void> _openCreateDialog(BuildContext context) async {
    final codeCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final facultyCtrl = TextEditingController(text: 'Computing & Engineering');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Department'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: codeCtrl,
              decoration: const InputDecoration(labelText: 'Code (e.g. CS)'),
            ),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Department Name'),
            ),
            TextField(
              controller: facultyCtrl,
              decoration: const InputDecoration(labelText: 'Faculty / College'),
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
    );

    if (confirmed != true) return;
    if (codeCtrl.text.trim().isEmpty || nameCtrl.text.trim().isEmpty) return;

    final ok = await controller.createDepartment(
      code: codeCtrl.text,
      name: nameCtrl.text,
      faculty: facultyCtrl.text,
    );

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Department added'
              : (controller.error.value ?? 'Failed to add department'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Department Management'),
        actions: [
          IconButton(
            onPressed: controller.loadDepartments,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCreateDialog(context),
        icon: const Icon(Icons.add),
        label: const Text('Add Dept'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: TextField(
              onChanged: (v) => controller.searchQuery.value = v,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search by code, name, or faculty',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: Obx(() {
              if (controller.isLoading.value) {
                return const Center(child: CircularProgressIndicator());
              }
              if (controller.error.value != null &&
                  controller.departments.isEmpty) {
                return Center(child: Text(controller.error.value!));
              }
              final items = controller.filteredDepartments;
              if (items.isEmpty) {
                return const Center(child: Text('No departments found'));
              }
              return RefreshIndicator(
                onRefresh: controller.loadDepartments,
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final row = items[i] as Map;
                    final id = (row['id'] ?? '').toString();
                    final code = (row['code'] ?? '').toString();
                    final name = (row['name'] ?? '').toString();
                    final faculty = (row['faculty'] ?? '').toString();
                    final studentCount = (row['student_count'] ?? 0).toString();

                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          child: Text(code.isEmpty ? '?' : code),
                        ),
                        title: Text(name),
                        subtitle: Text(
                          '${faculty.isEmpty ? 'General' : faculty} • $studentCount students',
                        ),
                        trailing: id.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () async {
                                  final ok = await controller.deleteDepartment(
                                    id,
                                  );
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        ok
                                            ? 'Department removed'
                                            : (controller.error.value ??
                                                  'Delete failed'),
                                      ),
                                    ),
                                  );
                                },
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
