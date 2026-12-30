import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../lifecycle/attendance_close_confirmation_view.dart';
import 'attendance_lifecycle_controller.dart';
import 'attendance_lifecycle_widgets.dart';

/// Session Details and Audit Timeline — full session info, records and the
/// immutable lifecycle audit trail. Supports open / close / reopen / cancel.
class AttendanceSessionDetailsView extends StatefulWidget {
  final AttendanceLifecycleController controller;
  final String sessionId;

  const AttendanceSessionDetailsView({
    super.key,
    required this.controller,
    required this.sessionId,
  });

  @override
  State<AttendanceSessionDetailsView> createState() =>
      _AttendanceSessionDetailsViewState();
}

class _AttendanceSessionDetailsViewState
    extends State<AttendanceSessionDetailsView> {
  @override
  void initState() {
    super.initState();
    widget.controller.loadDetails(widget.sessionId);
  }

  Future<void> _open() async {
    final c = widget.controller;
    final ok = await attConfirm(
      context,
      title: 'Open attendance session?',
      content: const Text(
        'Opening will enable attendance recording and notify supervisors and '
        'attendance officers.',
      ),
      confirmLabel: 'Open',
    );
    if (!ok || !mounted) return;
    final result = await c.openSession(widget.sessionId);
    if (!mounted) return;
    if (result != null) {
      Get.snackbar('Session opened', 'Recording is now enabled');
      c.loadDetails(widget.sessionId);
    } else {
      Get.snackbar(
        'Open failed',
        c.actionError.value ?? 'Unknown error',
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  Future<void> _close() async {
    await Get.to(
      () => AttendanceCloseConfirmationView(
        controller: widget.controller,
        sessionId: widget.sessionId,
      ),
    );
    if (mounted) widget.controller.loadDetails(widget.sessionId);
  }

  Future<void> _reopen() async {
    final c = widget.controller;
    final reasonCtrl = TextEditingController();
    final ok = await attConfirm(
      context,
      title: 'Reopen session?',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Reopening re-enables attendance recording. The original opening '
            'and closing history is preserved and all changes are audited. '
            'A reason is required.',
          ),
          const SizedBox(height: 10),
          TextField(
            controller: reasonCtrl,
            decoration: const InputDecoration(
              labelText: 'Reopening reason (required)',
              border: OutlineInputBorder(),
            ),
            maxLines: 2,
          ),
        ],
      ),
      confirmLabel: 'Reopen',
    );
    if (!ok || !mounted) return;
    if (reasonCtrl.text.trim().length < 3) {
      Get.snackbar('Reason required', 'Provide a valid reopening reason');
      return;
    }
    final result = await c.reopenSession(
      widget.sessionId,
      reasonCtrl.text.trim(),
    );
    if (!mounted) return;
    if (result != null) {
      Get.snackbar('Session reopened', 'Recording re-enabled');
      c.loadDetails(widget.sessionId);
    } else {
      Get.snackbar(
        'Reopen failed',
        c.actionError.value ?? 'Unknown error',
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  Future<void> _cancel() async {
    final c = widget.controller;
    final reasonCtrl = TextEditingController();
    final ok = await attConfirm(
      context,
      title: 'Cancel scheduled session?',
      content: TextField(
        controller: reasonCtrl,
        decoration: const InputDecoration(
          labelText: 'Cancellation reason (optional)',
          border: OutlineInputBorder(),
        ),
      ),
      confirmLabel: 'Cancel session',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final result = await c.cancelSession(
      widget.sessionId,
      reasonCtrl.text.trim(),
    );
    if (!mounted) return;
    if (result != null) {
      Get.snackbar('Session cancelled', 'The session will not be held');
      c.loadDetails(widget.sessionId);
    } else {
      Get.snackbar(
        'Cancel failed',
        c.actionError.value ?? 'Unknown error',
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
        title: const Text('Session Details'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => c.loadDetails(widget.sessionId),
            icon: const Icon(Icons.refresh),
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
            icon: Icons.inbox_outlined,
            title: 'Session unavailable',
            message: 'The session details could not be loaded.',
          );
        }
        final s = d.session;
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
                      _row('Scheduled start', s.startTime ?? '—'),
                      _row('Scheduled close', s.scheduledCloseTime ?? '—'),
                      _row('Expected students', '${s.expectedStudents}'),
                      _row('Opened by', s.openedByEmail ?? '—'),
                      _row('Opened at', s.openedAt ?? '—'),
                      _row('Closed by', s.closedByEmail ?? '—'),
                      _row('Closed at', s.closedAt ?? '—'),
                      if (s.reopenCount > 0) ...[
                        _row('Reopened by', s.reopenedByEmail ?? '—'),
                        _row('Reopened at', s.reopenedAt ?? '—'),
                        _row('Reopen reason', s.reopenReason ?? '—'),
                      ],
                      if (s.instructions != null &&
                          s.instructions!.isNotEmpty) ...[
                        const Divider(height: 20),
                        _row('Instructions', s.instructions!),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (s.canOpen)
                    FilledButton.icon(
                      onPressed: _open,
                      icon: const Icon(Icons.play_arrow, size: 16),
                      label: const Text('Open attendance'),
                    ),
                  if (s.canClose)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.colorScheme.error,
                      ),
                      onPressed: _close,
                      icon: const Icon(Icons.lock_outline, size: 16),
                      label: const Text('Close attendance'),
                    ),
                  if (s.canReopen)
                    OutlinedButton.icon(
                      onPressed: _reopen,
                      icon: const Icon(Icons.lock_open, size: 16),
                      label: const Text('Reopen session'),
                    ),
                  if (s.isOpen)
                    OutlinedButton.icon(
                      onPressed: () => c.loadDetails(widget.sessionId),
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Reload'),
                    ),
                  if (s.isScheduled)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                      ),
                      onPressed: _cancel,
                      icon: const Icon(Icons.block, size: 16),
                      label: const Text('Cancel session'),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              _heading(context, 'Summary'),
              _summaryGrid(context, d.summary),
              const SizedBox(height: 16),
              _heading(context, 'Audit timeline'),
              if (d.auditTimeline.isEmpty)
                const Text('No audit events recorded.')
              else
                ...d.auditTimeline.map((a) {
                  return Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: theme.colorScheme.outlineVariant),
                    ),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.timeline),
                      title: Text(a.label),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${a.actorEmail ?? a.actorRole ?? 'system'} • ${a.createdAt ?? ''}',
                            style: theme.textTheme.bodySmall,
                          ),
                          if (a.details is Map && (a.details as Map).isNotEmpty)
                            Text(
                              _detailsPreview(a.details as Map),
                              style: theme.textTheme.bodySmall,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                  );
                }),
              const SizedBox(height: 16),
              _heading(context, 'Attendance records (${d.records.length})'),
              if (d.records.isEmpty)
                const Text('No records yet.')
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
                            )
                          else
                            Text(
                              'Unverified',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.error,
                              ),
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

  String _detailsPreview(Map details) {
    final keys = [
      'reason',
      'missingResolution',
      'overrideReason',
      'notes',
      'status',
      'previousStatus',
    ];
    final parts = <String>[];
    for (final k in keys) {
      if (details[k] != null) parts.add('$k: ${details[k]}');
    }
    if (parts.isEmpty) return details.keys.take(3).map((k) => '$k').join(', ');
    return parts.join(' • ');
  }

  Widget _heading(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _summaryGrid(BuildContext context, AttendanceSummary s) {
    final items = [
      ('Expected', '${s.expectedStudents}', Icons.people_outline),
      ('Present', '${s.present}', Icons.check_circle_outline),
      ('Absent', '${s.absent}', Icons.cancel_outlined),
      ('Late', '${s.late}', Icons.schedule),
      ('Excused', '${s.excused}', Icons.medical_services_outlined),
      ('Unrecorded', '${s.unrecorded}', Icons.person_off_outlined),
      ('Unverified', '${s.unverified}', Icons.help_outline),
      (
        'Recorded',
        '${s.completionPercentage.toStringAsFixed(0)}%',
        Icons.pie_chart_outline,
      ),
    ];
    return GridView.count(
      crossAxisCount: MediaQuery.of(context).size.width >= 900 ? 4 : 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.6,
      children: items
          .map((e) => AttStatCard(label: e.$1, value: e.$2, icon: e.$3))
          .toList(),
    );
  }

  Widget _row(String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
