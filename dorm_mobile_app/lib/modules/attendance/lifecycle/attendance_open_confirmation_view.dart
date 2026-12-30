import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'attendance_lifecycle_controller.dart';
import 'attendance_lifecycle_widgets.dart';
import 'attendance_recording_view.dart';

/// Open Attendance Confirmation — a dedicated confirmation screen that verifies
/// the session is eligible to open, records the open and moves to recording.
class AttendanceOpenConfirmationView extends StatefulWidget {
  final AttendanceLifecycleController controller;
  final AttendanceSessionItem session;

  const AttendanceOpenConfirmationView({
    super.key,
    required this.controller,
    required this.session,
  });

  @override
  State<AttendanceOpenConfirmationView> createState() =>
      _AttendanceOpenConfirmationViewState();
}

class _AttendanceOpenConfirmationViewState
    extends State<AttendanceOpenConfirmationView> {
  Future<void> _open() async {
    final c = widget.controller;
    final ok = await attConfirm(
      context,
      title: 'Open attendance session?',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${widget.session.title} — ${widget.session.displayType}'),
          const SizedBox(height: 6),
          Text('Building: ${widget.session.buildingCode ?? '-'}'),
          Text('Date: ${widget.session.attendanceDate ?? '-'}'),
          Text(
            'Scheduled: ${widget.session.startTime ?? '-'} to ${widget.session.scheduledCloseTime ?? '-'}',
          ),
          Text('Expected students: ${widget.session.expectedStudents}'),
          const SizedBox(height: 8),
          const Text(
            'Opening enables attendance recording for authorized officers and '
            'notifies assigned supervisors and attendance officers.',
          ),
        ],
      ),
      confirmLabel: 'Open attendance',
    );
    if (!ok || !mounted) return;
    final result = await c.openSession(widget.session.id);
    if (!mounted) return;
    if (result != null) {
      Get.snackbar('Session opened', 'Recording enabled for ${result.title}');
      Get.off(
        () => AttendanceRecordingView(
          controller: c,
          sessionId: widget.session.id,
        ),
      );
    } else {
      Get.snackbar(
        'Open failed',
        c.actionError.value ?? 'Unknown error',
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = widget.session;
    return Scaffold(
      appBar: AppBar(title: const Text('Open Attendance')),
      body: ListView(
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
                  const SizedBox(height: 10),
                  _row(context, 'Building', s.buildingCode ?? '—'),
                  _row(context, 'Date', s.attendanceDate ?? '—'),
                  _row(context, 'Attendance type', s.displayType),
                  _row(context, 'Scheduled start', s.startTime ?? '—'),
                  _row(context, 'Scheduled close', s.scheduledCloseTime ?? '—'),
                  _row(context, 'Expected students', '${s.expectedStudents}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (s.status != 'SCHEDULED')
            Card(
              elevation: 0,
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      color: theme.colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'This session is ${s.displayStatus} and cannot be opened. Only SCHEDULED sessions can be opened.',
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Obx(
              () => FilledButton.icon(
                onPressed: widget.controller.isSubmitting.value ? null : _open,
                icon: widget.controller.isSubmitting.value
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_arrow),
                label: const Text('Confirm & open attendance'),
              ),
            ),
          const SizedBox(height: 12),
          Text(
            'The opening timestamp and the opening proctor are recorded '
            'automatically. Duplicate opening is prevented by the backend.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
