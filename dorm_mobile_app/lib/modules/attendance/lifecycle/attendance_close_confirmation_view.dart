import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'attendance_final_summary_view.dart';
import 'attendance_lifecycle_controller.dart';
import 'attendance_lifecycle_widgets.dart';

/// Close Attendance Confirmation — shows the final summary and requires a
/// policy resolution (ABSENT / EXCUSED / OVERRIDE) when students are unrecorded.
class AttendanceCloseConfirmationView extends StatefulWidget {
  final AttendanceLifecycleController controller;
  final String sessionId;

  const AttendanceCloseConfirmationView({
    super.key,
    required this.controller,
    required this.sessionId,
  });

  @override
  State<AttendanceCloseConfirmationView> createState() =>
      _AttendanceCloseConfirmationViewState();
}

class _AttendanceCloseConfirmationViewState
    extends State<AttendanceCloseConfirmationView> {
  AttendanceSummary? _summary;
  bool _loading = true;
  String? _error;
  String? _resolution;
  bool _override = false;
  final _overrideReasonCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _markUnverified = false;

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  @override
  void dispose() {
    _overrideReasonCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSummary() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final summary = await widget.controller.fetchCloseSummary(widget.sessionId);
    if (!mounted) return;
    setState(() {
      _summary = summary;
      _loading = false;
      if (summary == null) {
        _error =
            widget.controller.actionError.value ?? 'Failed to load summary';
      }
    });
  }

  Future<void> _confirmClose() async {
    final summary = _summary;
    if (summary != null && summary.unrecorded > 0 && _resolution == null) {
      Get.snackbar(
        'Resolution required',
        '${summary.unrecorded} student(s) are unrecorded. Choose a policy resolution (Absent, Excused, or admin Override).',
        backgroundColor: Colors.orange.shade100,
      );
      return;
    }
    if (_resolution == 'OVERRIDE' &&
        (_overrideReasonCtrl.text.trim().isEmpty || !_override)) {
      Get.snackbar(
        'Override acknowledgement required',
        'Tick the override acknowledgement and provide a reason.',
        backgroundColor: Colors.orange.shade100,
      );
      return;
    }
    final ok = await attConfirm(
      context,
      title: 'Confirm closing attendance?',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Closing finalizes the attendance for this session. Normal '
            'attendance modifications will be blocked afterwards.',
          ),
          const SizedBox(height: 8),
          if (summary != null) ...[
            Text('Expected: ${summary.expectedStudents}'),
            Text('Present: ${summary.present}'),
            Text('Absent: ${summary.absent}'),
            Text('Late: ${summary.late}'),
            Text('Excused: ${summary.excused}'),
            Text('Unrecorded: ${summary.unrecorded}'),
            Text('Unverified: ${summary.unverified}'),
          ],
          if (_resolution != null) ...[
            const SizedBox(height: 6),
            Text('Missing policy: $_resolution'),
          ],
        ],
      ),
      confirmLabel: 'Close attendance',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final result = await widget.controller.closeSession(
      widget.sessionId,
      missingResolution: summary != null && summary.unrecorded > 0
          ? _resolution
          : null,
      override: _override,
      overrideReason: _overrideReasonCtrl.text,
      notes: _notesCtrl.text,
      markUnverifiedAsPresent: _markUnverified,
    );
    if (!mounted) return;
    if (result != null) {
      Get.snackbar(
        'Session closed',
        'Attendance finalized for ${result.title}',
      );
      Get.off(
        () => AttendanceFinalSummaryView(
          controller: widget.controller,
          sessionId: widget.sessionId,
        ),
      );
    } else {
      Get.snackbar(
        'Close failed',
        widget.controller.actionError.value ?? 'Unknown error',
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = _summary;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Close Attendance'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loadSummary,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: AttErrorBanner(message: _error!, onRetry: _loadSummary),
            )
          : summary == null
          ? const AttEmptyState(
              icon: Icons.inbox_outlined,
              title: 'No summary',
              message: 'The close summary could not be computed.',
            )
          : ListView(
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
                        Text(
                          'Final attendance summary',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _row(
                          'Expected students',
                          '${summary.expectedStudents}',
                        ),
                        _row('Recorded', '${summary.recorded}'),
                        _row('Present', '${summary.present}'),
                        _row('Absent', '${summary.absent}'),
                        _row('Late', '${summary.late}'),
                        _row('Excused', '${summary.excused}'),
                        _row(
                          'Students without recorded attendance',
                          '${summary.unrecorded}',
                          highlight: summary.unrecorded > 0,
                        ),
                        _row(
                          'Unverified attendance records',
                          '${summary.unverified}',
                          highlight: summary.unverified > 0,
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: (summary.completionPercentage / 100).clamp(
                              0,
                              1,
                            ),
                            minHeight: 8,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${summary.completionPercentage.toStringAsFixed(1)}% recorded',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                if (summary.unrecorded > 0) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Missing attendance resolution (required)',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Unrecorded students are never silently marked absent. '
                    'Choose how to resolve them before closing.',
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Mark absent'),
                        selected: _resolution == 'ABSENT',
                        onSelected: (_) =>
                            setState(() => _resolution = 'ABSENT'),
                      ),
                      ChoiceChip(
                        label: const Text('Mark excused'),
                        selected: _resolution == 'EXCUSED',
                        onSelected: (_) =>
                            setState(() => _resolution = 'EXCUSED'),
                      ),
                      ChoiceChip(
                        label: const Text('Admin override'),
                        selected: _resolution == 'OVERRIDE',
                        onSelected: (_) =>
                            setState(() => _resolution = 'OVERRIDE'),
                      ),
                    ],
                  ),
                  if (_resolution == 'OVERRIDE') ...[
                    const SizedBox(height: 10),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _override,
                      onChanged: (v) => setState(() => _override = v == true),
                      title: const Text(
                        'I acknowledge that unrecorded students will remain unresolved',
                      ),
                    ),
                    TextField(
                      controller: _overrideReasonCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Override reason (required)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                  if (summary.unrecordedStudents.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Unrecorded students (${summary.unrecordedStudents.length})',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    ...summary.unrecordedStudents.map(
                      (s) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.person_off_outlined),
                        title: Text('${s['fullName']} (${s['studentCode']})'),
                      ),
                    ),
                  ],
                ],
                if (summary.unverifiedRecords.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Unverified records (${summary.unverifiedRecords.length})',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  ...summary.unverifiedRecords.map(
                    (r) => ListTile(
                      dense: true,
                      leading: const Icon(Icons.help_outline),
                      title: Text('${r['fullName']} (${r['studentCode']})'),
                      trailing: AttStatusChip(
                        status: (r['status'] ?? '').toString(),
                      ),
                    ),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _markUnverified,
                    onChanged: (v) =>
                        setState(() => _markUnverified = v == true),
                    title: const Text(
                      'Mark all unverified records as verified on close',
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Closing notes (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                Obx(
                  () => SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.colorScheme.error,
                      ),
                      onPressed: widget.controller.isSubmitting.value
                          ? null
                          : _confirmClose,
                      icon: widget.controller.isSubmitting.value
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.lock_outline),
                      label: const Text('Confirm close attendance'),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
    );
  }

  Widget _row(String label, String value, {bool highlight = false}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: highlight ? theme.colorScheme.error : null,
            ),
          ),
        ],
      ),
    );
  }
}
