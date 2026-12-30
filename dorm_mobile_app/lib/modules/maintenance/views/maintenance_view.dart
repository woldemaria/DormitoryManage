import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/maintenance_controller.dart';

class MaintenanceView extends StatelessWidget {
  final MaintenanceController controller;

  const MaintenanceView({super.key, required this.controller});

  Future<void> _openCreateDialog(BuildContext context) async {
    final studentCtrl = TextEditingController();
    final roomCtrl = TextEditingController();
    final issueCtrl = TextEditingController();
    String priority = 'MEDIUM';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Report Maintenance'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: studentCtrl,
                  decoration: const InputDecoration(labelText: 'Student ID'),
                ),
                TextField(
                  controller: roomCtrl,
                  decoration: const InputDecoration(labelText: 'Room Number'),
                ),
                TextField(
                  controller: issueCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Issue Description',
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: priority,
                  decoration: const InputDecoration(labelText: 'Priority'),
                  items: const [
                    DropdownMenuItem(value: 'LOW', child: Text('Low')),
                    DropdownMenuItem(value: 'MEDIUM', child: Text('Medium')),
                    DropdownMenuItem(value: 'HIGH', child: Text('High')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => priority = v);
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
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || issueCtrl.text.trim().isEmpty) return;

    final ok = await controller.createTicket(
      studentId: studentCtrl.text,
      roomNumber: roomCtrl.text,
      issue: issueCtrl.text,
      priority: priority,
    );

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Ticket submitted'
              : (controller.error.value ?? 'Failed to submit ticket'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Maintenance Tickets'),
        actions: [
          IconButton(
            onPressed: controller.loadTickets,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCreateDialog(context),
        icon: const Icon(Icons.build),
        label: const Text('New Ticket'),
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
                    'IN_PROGRESS',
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
                  controller.tickets.isEmpty) {
                return Center(child: Text(controller.error.value!));
              }
              final items = controller.filteredTickets;
              if (items.isEmpty) {
                return const Center(child: Text('No maintenance tickets'));
              }
              return RefreshIndicator(
                onRefresh: controller.loadTickets,
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final row = items[i] as Map;
                    final id = (row['id'] ?? '').toString();
                    final studentId = (row['student_id'] ?? '').toString();
                    final room = (row['room_number'] ?? '').toString();
                    final issue = (row['issue'] ?? '').toString();
                    final priority = (row['priority'] ?? 'MEDIUM').toString();
                    final status = (row['status'] ?? 'OPEN').toString();

                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.handyman_outlined),
                        title: Text('$issue • $status'),
                        subtitle: Text(
                          'Room ${room.isEmpty ? '-' : room} • Student ${studentId.isEmpty ? '-' : studentId} • $priority',
                        ),
                        trailing: status != 'RESOLVED' && id.isNotEmpty
                            ? PopupMenuButton<String>(
                                onSelected: (nextStatus) async {
                                  final ok = await controller.updateStatus(
                                    id,
                                    nextStatus,
                                  );
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        ok
                                            ? 'Marked $nextStatus'
                                            : (controller.error.value ??
                                                  'Update failed'),
                                      ),
                                    ),
                                  );
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'IN_PROGRESS',
                                    child: Text('Start (IN_PROGRESS)'),
                                  ),
                                  PopupMenuItem(
                                    value: 'RESOLVED',
                                    child: Text('Resolve (RESOLVED)'),
                                  ),
                                ],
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
