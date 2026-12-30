import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'attendance_lifecycle_controller.dart';
import 'attendance_lifecycle_widgets.dart';
import 'attendance_session_details_view.dart';

/// Final Attendance Summary — shown after closing a session.
class AttendanceFinalSummaryView extends StatefulWidget {
  final AttendanceLifecycleController controller;
  final String sessionId;

  const AttendanceFinalSummaryView({
    super.key,
    required this.controller,
    required this.sessionId,
  });

  @override
  State<AttendanceFinalSummaryView> createState() =>
      _AttendanceFinalSummaryViewState();
}

class _AttendanceFinalSummaryViewState
    extends State<AttendanceFinalSummaryView> {
  @override
  void initState() {
    super.initState();
    widget.controller.loadDetails(widget.sessionId);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Final Attendance Summary'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => c.loadDetails(widget.sessionId),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Details & audit',
            onPressed: () => Get.to(
              () => AttendanceSessionDetailsView(
                controller: c,
                sessionId: widget.sessionId,
              ),
            ),
            icon: const Icon(Icons.timeline),
          ),
        ],
      ),
      body: Obx(() {
        if (c.isLoadingDetails.value && c.details.value == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final d = c.details.value;
        if (d == null) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: AttErrorBanner(
              message: c.detailsError.value ?? 'Unavailable',
              onRetry: () => c.loadDetails(widget.sessionId),
            ),
          );
        }
        final s = d.session;
        final summary = d.summary;
        return RefreshIndicator(
          onRefresh: () => c.loadDetails(widget.sessionId),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                elevation: 0,
                color: theme.colorScheme.primaryContainer,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.check_circle_outline),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              s.title,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                          AttStatusChip(status: s.status),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${s.buildingCode ?? '-'} • ${s.attendanceDate ?? '-'} • ${s.displayType}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              GridView.count(
                crossAxisCount: MediaQuery.of(context).size.width >= 900
                    ? 4
                    : 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.4,
                children: [
                  AttStatCard(
                    label: 'Expected',
                    value: '${summary.expectedStudents}',
                    icon: Icons.people_outline,
                  ),
                  AttStatCard(
                    label: 'Present',
                    value: '${summary.present}',
                    icon: Icons.check_circle_outline,
                    color: Colors.green.shade700,
                  ),
                  AttStatCard(
                    label: 'Absent',
                    value: '${summary.absent}',
                    icon: Icons.cancel_outlined,
                    color: Colors.red.shade700,
                  ),
                  AttStatCard(
                    label: 'Late',
                    value: '${summary.late}',
                    icon: Icons.schedule,
                    color: Colors.orange.shade700,
                  ),
                  AttStatCard(
                    label: 'Excused',
                    value: '${summary.excused}',
                    icon: Icons.medical_services_outlined,
                    color: Colors.teal.shade600,
                  ),
                  AttStatCard(
                    label: 'Unrecorded',
                    value: '${summary.unrecorded}',
                    icon: Icons.person_off_outlined,
                    color: Colors.deepOrange.shade600,
                  ),
                  AttStatCard(
                    label: 'Unverified',
                    value: '${summary.unverified}',
                    icon: Icons.help_outline,
                    color: Colors.purple.shade600,
                  ),
                  AttStatCard(
                    label: 'Recorded',
                    value:
                        '${summary.completionPercentage.toStringAsFixed(0)}%',
                    icon: Icons.pie_chart_outline,
                  ),
                ],
              ),
              const SizedBox(height: 16),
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
                        'Session audit',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _row('Opened by', s.openedByEmail ?? '—'),
                      _row('Opened at', s.openedAt ?? '—'),
                      _row('Closed by', s.closedByEmail ?? '—'),
                      _row('Closed at', s.closedAt ?? '—'),
                      if (s.reopenCount > 0) ...[
                        _row('Reopened by', s.reopenedByEmail ?? '—'),
                        _row('Reopened at', s.reopenedAt ?? '—'),
                        _row('Reopen reason', s.reopenReason ?? '—'),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Attendance records (${d.records.length})',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (d.records.isEmpty)
                const Text('No records.')
              else
                ...d.records.map((r) {
                  return Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      dense: true,
                      title: Text('${r.fullName} (${r.studentCode})'),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (r.remarks != null && r.remarks!.isNotEmpty)
                            Text(r.remarks!),
                          Text(
                            r.verified
                                ? 'Verified${r.verifiedByEmail != null ? ' by ${r.verifiedByEmail}' : ''}'
                                : 'Unverified',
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
