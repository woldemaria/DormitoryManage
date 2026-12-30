import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/complaints_controller.dart';

class ComplaintsView extends StatelessWidget {
  final ComplaintsController controller;

  const ComplaintsView({super.key, required this.controller});

  Future<void> _openCreateDialog(BuildContext context) async {
    final studentCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String category = 'NOISE';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Submit Complaint'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: studentCtrl,
                  decoration: const InputDecoration(labelText: 'Student ID'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: const [
                    DropdownMenuItem(value: 'NOISE', child: Text('Noise')),
                    DropdownMenuItem(
                      value: 'SANITATION',
                      child: Text('Sanitation'),
                    ),
                    DropdownMenuItem(
                      value: 'ROOMMATE',
                      child: Text('Roommate'),
                    ),
                    DropdownMenuItem(value: 'GENERAL', child: Text('General')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => category = v);
                  },
                ),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description'),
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
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || descCtrl.text.trim().isEmpty) return;

    final ok = await controller.submitComplaint(
      studentId: studentCtrl.text,
      category: category,
      description: descCtrl.text,
    );

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Complaint submitted'
              : (controller.error.value ?? 'Failed to submit complaint'),
        ),
      ),
    );
  }

  Future<void> _openResolveDialog(BuildContext context, String id) async {
    final resCtrl = TextEditingController(text: 'Reviewed and addressed');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Resolve Complaint'),
        content: TextField(
          controller: resCtrl,
          decoration: const InputDecoration(labelText: 'Resolution Note'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Mark Resolved'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    final ok = await controller.resolveComplaint(id, resolution: resCtrl.text);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Complaint resolved'
              : (controller.error.value ?? 'Failed to resolve'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Complaints'),
        actions: [
          IconButton(
            onPressed: controller.loadComplaints,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCreateDialog(context),
        icon: const Icon(Icons.report_problem),
        label: const Text('New Complaint'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: Obx(
              () => Wrap(
                spacing: 8,
                children: [
                  for (final f in const [
                    'ALL',
                    'OPEN',
                    'IN_REVIEW',
                    'RESOLVED',
                  ])
                    ChoiceChip(
                      label: Text(f),
                      selected: controller.statusFilter.value == f,
                      onSelected: (_) => controller.statusFilter.value = f,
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
                  controller.complaints.isEmpty) {
                return Center(child: Text(controller.error.value!));
              }
              final items = controller.filteredComplaints;
              if (items.isEmpty) {
                return const Center(child: Text('No complaints found'));
              }
              return RefreshIndicator(
                onRefresh: controller.loadComplaints,
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final row = items[i] as Map;
                    final id = (row['id'] ?? '').toString();
                    final studentId = (row['student_id'] ?? '').toString();
                    final category = (row['category'] ?? 'GENERAL').toString();
                    final desc = (row['description'] ?? '').toString();
                    final resolution = (row['resolution'] ?? '').toString();
                    final status = (row['status'] ?? 'OPEN').toString();

                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.support_agent),
                        title: Text('$category • $status'),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (desc.isNotEmpty) Text(desc),
                            Text(
                              'Student: ${studentId.isEmpty ? '-' : studentId}${resolution.isEmpty ? '' : ' • Note: $resolution'}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                        trailing: status != 'RESOLVED' && id.isNotEmpty
                            ? FilledButton.tonal(
                                onPressed: () =>
                                    _openResolveDialog(context, id),
                                child: const Text('Resolve'),
                              )
                            : const Icon(
                                Icons.check_circle,
                                color: Colors.green,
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
