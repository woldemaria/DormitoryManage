import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'attendance_close_confirmation_view.dart';
import 'attendance_lifecycle_controller.dart';
import 'attendance_lifecycle_widgets.dart';
import 'attendance_session_details_view.dart';

/// Attendance Recording — active session detail + per-student recording.
class AttendanceRecordingView extends StatefulWidget {
  final AttendanceLifecycleController controller;
  final String sessionId;

  const AttendanceRecordingView({
    super.key,
    required this.controller,
    required this.sessionId,
  });

  @override
  State<AttendanceRecordingView> createState() =>
      _AttendanceRecordingViewState();
}

class _AttendanceRecordingViewState extends State<AttendanceRecordingView> {
  final _studentCtrl = TextEditingController();
  final _remarksCtrl = TextEditingController();
  String _status = 'PRESENT';
  bool _verified = false;

  @override
  void initState() {
    super.initState();
    widget.controller.loadDetails(widget.sessionId);
  }

  @override
  void dispose() {
    _studentCtrl.dispose();
    _remarksCtrl.dispose();
    super.dispose();
  }

  Future<void> _record() async {
    final code = _studentCtrl.text.trim();
    if (code.isEmpty) {
      Get.snackbar('Validation', 'Enter a student ID');
      return;
    }
    final result = await widget.controller.recordAttendance(
      widget.sessionId,
      studentId: code,
      status: _status,
      remarks: _remarksCtrl.text,
      verified: _verified,
    );
    if (!mounted) return;
    if (result != null) {
      Get.snackbar('Recorded', '$code marked $_status');
      _studentCtrl.clear();
      _remarksCtrl.clear();
      setState(() {
        _verified = false;
      });
      await widget.controller.loadDetails(widget.sessionId);
    } else {
      Get.snackbar(
        'Recording failed',
        widget.controller.actionError.value ?? 'Unknown error',
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance Recording'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => c.loadDetails(widget.sessionId),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Session details',
            onPressed: () => Get.to(
              () => AttendanceSessionDetailsView(
                controller: c,
                sessionId: widget.sessionId,
              ),
            ),
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: Obx(() {
        if (c.isLoadingDetails.value && c.details.value == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (c.detailsError.value != null && c.details.value == null) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: AttErrorBanner(
              message: c.detailsError.value!,
              onRetry: () => c.loadDetails(widget.sessionId),
            ),
          );
        }
        final d = c.details.value;
        if (d == null) {
          return const AttEmptyState(
            icon: Icons.fact_check_outlined,
            title: 'Session unavailable',
            message: 'The attendance session could not be loaded.',
          );
        }
        final s = d.session;
        final canRecord = s.isOpen;
        return RefreshIndicator(
          onRefresh: () => c.loadDetails(widget.sessionId),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.title,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          AttStatusChip(status: s.status),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${s.buildingCode ?? '-'} • ${s.attendanceDate ?? '-'} • ${s.displayType}',
                        style: theme.textTheme.bodyMedium,
                      ),
                      const Divider(height: 22),
                      Wrap(
                        spacing: 14,
                        runSpacing: 6,
                        children: [
                          Text('Expected ${d.summary.expectedStudents}'),
                          Text('Present ${d.summary.present}'),
                          Text('Absent ${d.summary.absent}'),
                          Text('Late ${d.summary.late}'),
                          Text('Excused ${d.summary.excused}'),
                          if (d.summary.unrecorded > 0)
                            Text(
                              'Unrecorded ${d.summary.unrecorded}',
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                        ],
                      ),
                      if (s.openedAt != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Opened at ${s.openedAt}${s.openedByEmail != null ? ' by ${s.openedByEmail}' : ''}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      const SizedBox(height: 8),
                      if (s.isOpen)
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => Get.to(
                              () => AttendanceCloseConfirmationView(
                                controller: c,
                                sessionId: widget.sessionId,
                              ),
                            ),
                            icon: const Icon(Icons.lock_outline),
                            label: const Text('Close attendance'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (!canRecord)
                Card(
                  elevation: 0,
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        const Icon(Icons.lock_outline),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Attendance recording is disabled because the session is ${s.status}.',
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                Text(
                  'Record attendance',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: theme.colorScheme.outlineVariant),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        TextField(
                          controller: _studentCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Student ID',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.badge_outlined),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: ['PRESENT', 'ABSENT', 'LATE', 'EXCUSED']
                              .map(
                                (st) => ChoiceChip(
                                  label: Text(st),
                                  selected: _status == st,
                                  onSelected: (_) =>
                                      setState(() => _status = st),
                                ),
                              )
                              .toList(),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _remarksCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Remarks (optional)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 6),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _verified,
                          onChanged: (v) =>
                              setState(() => _verified = v == true),
                          title: const Text('Mark as verified'),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: double.infinity,
                          child: Obx(
                            () => FilledButton.icon(
                              onPressed: c.isSubmitting.value ? null : _record,
                              icon: const Icon(Icons.save_outlined),
                              label: const Text('Record attendance'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                'Recorded students (${d.records.length})',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (d.records.isEmpty)
                const Text('No attendance recorded yet.')
              else
                ...d.records.map((r) {
                  return Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: theme.colorScheme.outlineVariant),
                    ),
                    child: ListTile(
                      title: Text('${r.fullName} (${r.studentCode})'),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (r.remarks != null && r.remarks!.isNotEmpty)
                            Text(r.remarks!),
                          Text(
                            '${r.recordedAt ?? ''}${r.recordedByEmail != null ? ' • ${r.recordedByEmail}' : ''}',
                            style: theme.textTheme.bodySmall,
                          ),
                          if (r.verified)
                            Text(
                              'Verified${r.verifiedByEmail != null ? ' by ${r.verifiedByEmail}' : ''}',
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                      trailing: AttStatusChip(status: r.status),
                    ),
                  );
                }),
              const SizedBox(height: 24),
            ],
          ),
        );
      }),
    );
  }
}
