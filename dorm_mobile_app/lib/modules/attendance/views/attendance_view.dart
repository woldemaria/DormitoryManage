import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/attendance_controller.dart';

class AttendanceView extends StatelessWidget {
  final AttendanceController controller;

  const AttendanceView({super.key, required this.controller});

  Future<void> _openCheckInDialog(BuildContext context) async {
    final studentCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String status = 'PRESENT';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Log Attendance'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: studentCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Student Number',
                    hintText: 'Enter student number',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(
                    labelText: 'Attendance Status',
                    prefixIcon: Icon(Icons.fact_check_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'PRESENT',
                      child: Text('Present'),
                    ),
                    DropdownMenuItem(
                      value: 'LATE',
                      child: Text('Late'),
                    ),
                    DropdownMenuItem(
                      value: 'ABSENT',
                      child: Text('Absent'),
                    ),
                    DropdownMenuItem(
                      value: 'ON_LEAVE',
                      child: Text('On Leave'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => status = value);
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Notes (Optional)',
                    prefixIcon: Icon(Icons.notes),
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
              onPressed: () {
                if (studentCtrl.text.trim().isNotEmpty) {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;

    final ok = await controller.recordCheckIn(
      studentId: studentCtrl.text,
      status: status,
      notes: notesCtrl.text,
    );

    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Attendance recorded successfully'
              : (controller.error.value ?? 'Failed to log attendance'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: controller.loadAttendance,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCheckInDialog(context),
        icon: const Icon(Icons.how_to_reg),
        label: const Text('Log Check-In'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: Obx(
              () => Wrap(
                spacing: 8,
                children: [
                  for (final filter in const [
                    'ALL',
                    'PRESENT',
                    'LATE',
                    'ABSENT',
                    'ON_LEAVE',
                  ])
                    ChoiceChip(
                      label: Text(filter == 'ON_LEAVE' ? 'ON LEAVE' : filter),
                      selected: controller.statusFilter.value == filter,
                      onSelected: (_) {
                        controller.statusFilter.value = filter;
                      },
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Obx(() {
              if (controller.isLoading.value) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              if (controller.error.value != null &&
                  controller.records.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      controller.error.value!,
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }

              final items = controller.filteredRecords;

              if (items.isEmpty) {
                return RefreshIndicator(
                  onRefresh: controller.loadAttendance,
                  child: ListView(
                    children: const [
                      SizedBox(height: 150),
                      Center(child: Text('No attendance records')),
                    ],
                  ),
                );
              }

              return RefreshIndicator(
                onRefresh: controller.loadAttendance,
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, index) {
                    final row = items[index];
                    final studentId =
                        (row['student_id'] ?? '').toString();
                    final name =
                        (row['student_name'] ?? '').toString();
                    final status =
                        (row['status'] ?? 'PRESENT').toString();
                    final timestamp =
                        (row['timestamp'] ?? '').toString();
                    final notes =
                        (row['notes'] ?? '').toString();

                    final color = switch (status) {
                      'PRESENT' => Colors.green,
                      'LATE' => Colors.orange,
                      'ABSENT' => Colors.red,
                      'ON_LEAVE' => Colors.blue,
                      _ => Colors.grey,
                    };

                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: color.withValues(alpha: 0.12),
                          child: Icon(
                            Icons.fact_check_outlined,
                            color: color,
                          ),
                        ),
                        title: Text(
                          name.isEmpty
                              ? 'Student: $studentId'
                              : '$name ($studentId)',
                        ),
                        subtitle: Text(
                          '$status'
                          '${timestamp.isEmpty ? '' : ' • $timestamp'}'
                          '${notes.isEmpty ? '' : ' • $notes'}',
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
