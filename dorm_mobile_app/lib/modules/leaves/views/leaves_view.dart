import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/leaves_controller.dart';

class LeavesView extends StatelessWidget {
  final LeavesController controller;

  const LeavesView({super.key, required this.controller});

  Future<void> _openCreateDialog(BuildContext context) async {
    final studentCtrl = TextEditingController();
    final reasonCtrl = TextEditingController(text: 'Family travel');
    final startCtrl = TextEditingController(text: '2026-12-30');
    final endCtrl = TextEditingController(text: '2027-01-03');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Request Leave'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: studentCtrl,
                decoration: const InputDecoration(labelText: 'Student ID'),
              ),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(labelText: 'Reason'),
              ),
              TextField(
                controller: startCtrl,
                decoration: const InputDecoration(
                  labelText: 'Start Date (YYYY-MM-DD)',
                ),
              ),
              TextField(
                controller: endCtrl,
                decoration: const InputDecoration(
                  labelText: 'End Date (YYYY-MM-DD)',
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
            child: const Text('Submit'),
          ),
        ],
      ),
    );

    if (confirmed != true || studentCtrl.text.trim().isEmpty) return;

    final ok = await controller.submitLeave(
      studentId: studentCtrl.text,
      reason: reasonCtrl.text,
      startDate: startCtrl.text,
      endDate: endCtrl.text,
    );

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Leave request submitted'
              : (controller.error.value ?? 'Failed to submit leave'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Leave Requests'),
        actions: [
          IconButton(
            onPressed: controller.loadLeaves,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCreateDialog(context),
        icon: const Icon(Icons.event_available),
        label: const Text('Request Leave'),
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
                    'PENDING',
                    'APPROVED',
                    'REJECTED',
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
              if (controller.error.value != null && controller.leaves.isEmpty) {
                return Center(child: Text(controller.error.value!));
              }
              final items = controller.filteredLeaves;
              if (items.isEmpty) {
                return const Center(child: Text('No leave requests'));
              }
              return RefreshIndicator(
                onRefresh: controller.loadLeaves,
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final row = items[i] as Map;
                    final id = (row['id'] ?? '').toString();
                    final studentId = (row['student_id'] ?? '').toString();
                    final reason = (row['reason'] ?? '').toString();
                    final start = (row['start_date'] ?? '').toString();
                    final end = (row['end_date'] ?? '').toString();
                    final status = (row['status'] ?? 'PENDING').toString();

                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.event_busy),
                        title: Text('Student: $studentId • $status'),
                        subtitle: Text(
                          '$reason${start.isEmpty ? '' : ' ($start -> $end)'}',
                        ),
                        trailing: status == 'PENDING' && id.isNotEmpty
                            ? Wrap(
                                spacing: 6,
                                children: [
                                  FilledButton(
                                    onPressed: () async {
                                      final ok = await controller.decideLeave(
                                        id,
                                        true,
                                      );
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                ok
                                                    ? 'Leave approved'
                                                    : (controller.error.value ??
                                                          'Action failed'),
                                              ),
                                            ),
                                          );
                                    },
                                    child: const Text('Approve'),
                                  ),
                                  OutlinedButton(
                                    onPressed: () async {
                                      final ok = await controller.decideLeave(
                                        id,
                                        false,
                                      );
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                ok
                                                    ? 'Leave rejected'
                                                    : (controller.error.value ??
                                                          'Action failed'),
                                              ),
                                            ),
                                          );
                                    },
                                    child: const Text('Reject'),
                                  ),
                                ],
                              )
                            : null,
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
