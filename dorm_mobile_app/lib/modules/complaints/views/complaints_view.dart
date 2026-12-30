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

  Future<void> _openAssignDialog(BuildContext context, String id) async {
    final assigneeCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Assign Complaint'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: assigneeCtrl,
              decoration: const InputDecoration(
                labelText: 'Assign to user email (optional)',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: notesCtrl,
              decoration: const InputDecoration(labelText: 'Assignment note'),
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
            child: const Text('Assign'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    // Resolve the email to a user id via the users endpoint when provided.
    String? assignedTo;
    final email = assigneeCtrl.text.trim();
    if (email.isNotEmpty) {
      try {
        final res = await controller.api.dio.get('/users', queryParameters: {'search': email, 'limit': 5});
        final list = res.data is List ? res.data : (res.data['items'] ?? []);
        for (final u in list) {
          if (u is Map && (u['email'] ?? '').toString().toLowerCase() == email.toLowerCase()) {
            assignedTo = (u['id'] ?? '').toString();
            break;
          }
        }
      } catch (_) {}
      if (assignedTo == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('User with email "$email" not found')),
        );
        return;
      }
    }
    final ok = await controller.assignComplaint(
      id,
      assignedTo: assignedTo,
      notes: notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Complaint assigned'
              : (controller.error.value ?? 'Failed to assign'),
        ),
      ),
    );
  }

  Future<void> _openProgressDialog(BuildContext context, String id) async {
    String status = 'IN_PROGRESS';
    final notesCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Update Progress'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: const [
                  DropdownMenuItem(value: 'ASSIGNED', child: Text('Assigned')),
                  DropdownMenuItem(value: 'INVESTIGATING', child: Text('Investigating')),
                  DropdownMenuItem(value: 'IN_PROGRESS', child: Text('In progress')),
                  DropdownMenuItem(value: 'RESOLVED', child: Text('Resolved')),
                  DropdownMenuItem(value: 'CLOSED', child: Text('Closed')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => status = v);
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Progress note'),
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
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final ok = await controller.updateProgress(
      id,
      status: status,
      progressNotes: notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Progress updated'
              : (controller.error.value ?? 'Failed to update'),
        ),
      ),
    );
  }

  Future<void> _openFeedbackDialog(BuildContext context, String id) async {
    final feedbackCtrl = TextEditingController();
    int rating = 5;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Complaint Feedback'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: feedbackCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Your feedback'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Text('Rating:'),
                  Expanded(
                    child: Slider(
                      value: rating.toDouble(),
                      min: 1,
                      max: 5,
                      divisions: 4,
                      label: '$rating',
                      onChanged: (v) => setState(() => rating = v.round()),
                    ),
                  ),
                ],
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
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !context.mounted) return;
    if (feedbackCtrl.text.trim().isEmpty) return;
    final ok = await controller.addFeedback(
      id,
      feedback: feedbackCtrl.text,
      rating: rating,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Feedback recorded'
              : (controller.error.value ?? 'Failed to add feedback'),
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
                    final progressNotes =
                        (row['progress_notes'] ?? '').toString();
                    final assignedTo =
                        (row['assigned_to_email'] ?? row['assigned_to'] ?? '')
                            .toString();
                    final feedback = (row['feedback'] ?? '').toString();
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
                              'Student: ${studentId.isEmpty ? '-' : studentId}${assignedTo.isEmpty ? '' : ' • Assigned: $assignedTo'}${resolution.isEmpty ? '' : ' • Note: $resolution'}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (progressNotes.isNotEmpty)
                              Text(
                                'Progress: $progressNotes',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            if (feedback.isNotEmpty)
                              Text(
                                'Feedback: $feedback',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                        trailing: id.isEmpty
                            ? null
                            : PopupMenuButton<String>(
                                onSelected: (action) async {
                                  if (action == 'assign') {
                                    await _openAssignDialog(context, id);
                                  } else if (action == 'progress') {
                                    await _openProgressDialog(context, id);
                                  } else if (action == 'resolve') {
                                    await _openResolveDialog(context, id);
                                  } else if (action == 'feedback') {
                                    await _openFeedbackDialog(context, id);
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'assign',
                                    child: Text('Assign officer'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'progress',
                                    child: Text('Update progress'),
                                  ),
                                  if (status != 'RESOLVED')
                                    const PopupMenuItem(
                                      value: 'resolve',
                                      child: Text('Resolve'),
                                    ),
                                  const PopupMenuItem(
                                    value: 'feedback',
                                    child: Text('Add feedback'),
                                  ),
                                ],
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
