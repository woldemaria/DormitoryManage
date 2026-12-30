import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'attendance_lifecycle_controller.dart';
import 'attendance_lifecycle_widgets.dart';
import 'attendance_session_details_view.dart';

/// Scheduled Sessions — list scheduled/upcoming sessions and schedule new ones.
class AttendanceScheduledView extends StatefulWidget {
  final AttendanceLifecycleController controller;

  const AttendanceScheduledView({super.key, required this.controller});

  @override
  State<AttendanceScheduledView> createState() =>
      _AttendanceScheduledViewState();
}

class _AttendanceScheduledViewState extends State<AttendanceScheduledView> {
  @override
  void initState() {
    super.initState();
    widget.controller.historyStatusFilter.value = 'SCHEDULED';
    widget.controller.loadHistory();
    widget.controller.loadBuildings();
  }

  @override
  void dispose() {
    widget.controller.historyStatusFilter.value = null;
    super.dispose();
  }

  String _dateOnly(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _openScheduleForm() async {
    final c = widget.controller;
    final titleCtrl = TextEditingController();
    final instCtrl = TextEditingController();
    final expectedCtrl = TextEditingController();
    DateTime date = DateTime.now();
    TimeOfDay start = const TimeOfDay(hour: 6, minute: 0);
    TimeOfDay end = const TimeOfDay(hour: 7, minute: 0);
    String type = 'MORNING';
    String? buildingId;
    final buildings = await c.loadBuildings().then((_) => c.buildings.toList());
    if (!mounted) return;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Schedule Attendance Session'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Session title',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_today),
                  title: Text(_dateOnly(date)),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null && ctx.mounted) {
                      setState(() => date = picked);
                    }
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.schedule),
                  title: Text(
                    'Start ${start.hour.toString().padLeft(2, '0')}:${start.minute.toString().padLeft(2, '0')} — Close ${end.hour.toString().padLeft(2, '0')}:${end.minute.toString().padLeft(2, '0')}',
                  ),
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: ctx,
                      initialTime: start,
                    );
                    if (picked != null && ctx.mounted) {
                      setState(() => start = picked);
                    }
                    if (!ctx.mounted) return;
                    final pickedEnd = await showTimePicker(
                      context: ctx,
                      initialTime: end,
                    );
                    if (pickedEnd != null && ctx.mounted) {
                      setState(() => end = pickedEnd);
                    }
                  },
                ),
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(
                    labelText: 'Attendance type',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'MORNING', child: Text('Morning')),
                    DropdownMenuItem(value: 'EVENING', child: Text('Evening')),
                    DropdownMenuItem(value: 'NIGHT', child: Text('Night')),
                    DropdownMenuItem(value: 'CUSTOM', child: Text('Custom')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => type = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  initialValue: buildingId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Assigned building',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    ...buildings.map(
                      (b) => DropdownMenuItem<String?>(
                        value: (b['id'] ?? '').toString(),
                        child: Text(
                          '${b['name'] ?? ''} (${b['code'] ?? ''})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => buildingId = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: expectedCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Expected students (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: instCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Instructions (optional)',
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
              child: const Text('Schedule'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    if (titleCtrl.text.trim().isEmpty) {
      Get.snackbar('Validation', 'Session title is required');
      return;
    }
    final result = await c.scheduleSession(
      title: titleCtrl.text.trim(),
      attendanceDate: _dateOnly(date),
      startTime:
          '${start.hour.toString().padLeft(2, '0')}:${start.minute.toString().padLeft(2, '0')}',
      scheduledCloseTime:
          '${end.hour.toString().padLeft(2, '0')}:${end.minute.toString().padLeft(2, '0')}',
      attendanceType: type,
      buildingId: buildingId,
      expectedStudents: int.tryParse(expectedCtrl.text.trim()),
      instructions: instCtrl.text,
    );
    if (!mounted) return;
    if (result != null) {
      Get.snackbar(
        'Scheduled',
        '${result.title} scheduled for ${result.attendanceDate}',
      );
      c.loadHistory();
    } else {
      Get.snackbar(
        'Schedule failed',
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
        title: const Text('Scheduled Sessions'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => c.loadHistory(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openScheduleForm,
        icon: const Icon(Icons.add),
        label: const Text('Schedule'),
      ),
      body: Obx(() {
        if (c.isLoadingSessions.value && c.sessions.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (c.sessionsError.value != null && c.sessions.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: AttErrorBanner(
              message: c.sessionsError.value!,
              onRetry: () => c.loadHistory(),
            ),
          );
        }
        if (c.sessions.isEmpty) {
          return AttEmptyState(
            icon: Icons.event_note_outlined,
            title: 'No scheduled sessions',
            message: 'Schedule an attendance session for a building.',
            action: FilledButton.icon(
              onPressed: _openScheduleForm,
              icon: const Icon(Icons.add),
              label: const Text('Schedule session'),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () => c.loadHistory(),
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
            itemCount: c.sessions.length,
            itemBuilder: (context, index) {
              final s = c.sessions[index];
              return AttSessionTile(
                session: s,
                onTap: () => Get.to(
                  () => AttendanceSessionDetailsView(
                    controller: c,
                    sessionId: s.id,
                  ),
                ),
              );
            },
          ),
        );
      }),
    );
  }
}
