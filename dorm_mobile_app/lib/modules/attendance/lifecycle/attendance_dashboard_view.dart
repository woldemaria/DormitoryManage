import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'attendance_audit_timeline_view.dart';
import 'attendance_history_view.dart';
import 'attendance_lifecycle_controller.dart';
import 'attendance_lifecycle_widgets.dart';
import 'attendance_recording_view.dart';
import 'attendance_scheduled_view.dart';
import 'attendance_session_details_view.dart';

/// Attendance Session Dashboard — proctor/manager view with today's sessions,
/// active session, completion rate and quick Open/View/Close actions.
class AttendanceDashboardView extends StatefulWidget {
  final AttendanceLifecycleController controller;

  const AttendanceDashboardView({super.key, required this.controller});

  @override
  State<AttendanceDashboardView> createState() =>
      _AttendanceDashboardViewState();
}

class _AttendanceDashboardViewState extends State<AttendanceDashboardView> {
  @override
  void initState() {
    super.initState();
    widget.controller.loadDashboard();
    widget.controller.loadBuildings();
  }

  Future<void> _openConfirm(AttendanceSessionItem session) async {
    final ok = await attConfirm(
      context,
      title: 'Open attendance session?',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${session.title} — ${session.displayType}'),
          const SizedBox(height: 8),
          Text('Building: ${session.buildingCode ?? '-'}'),
          Text('Date: ${session.attendanceDate ?? '-'}'),
          Text(
            'Scheduled: ${session.startTime ?? '-'} to ${session.scheduledCloseTime ?? '-'}',
          ),
          const SizedBox(height: 8),
          const Text(
            'Opening will enable attendance recording for authorized officers '
            'and notify supervisors. This cannot be undone by you.',
          ),
        ],
      ),
      confirmLabel: 'Open attendance',
    );
    if (!ok || !mounted) return;
    final result = await widget.controller.openSession(session.id);
    if (!mounted) return;
    if (result != null) {
      Get.snackbar('Session opened', '${session.title} is now OPEN');
      widget.controller.loadDashboard();
    } else {
      Get.snackbar(
        'Open failed',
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
        title: const Text('Attendance Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Schedule sessions',
            onPressed: () =>
                Get.to(() => AttendanceScheduledView(controller: c)),
            icon: const Icon(Icons.event_note_outlined),
          ),
          IconButton(
            tooltip: 'History',
            onPressed: () => Get.to(() => AttendanceHistoryView(controller: c)),
            icon: const Icon(Icons.history),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => c.loadDashboard(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Obx(() {
        if (c.isLoadingDashboard.value && c.dashboard.value == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (c.dashboardError.value != null && c.dashboard.value == null) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: AttErrorBanner(
              message: c.dashboardError.value!,
              onRetry: () => c.loadDashboard(),
            ),
          );
        }
        final d = c.dashboard.value;
        if (d == null) {
          return const AttEmptyState(
            icon: Icons.fact_check_outlined,
            title: 'No attendance data',
            message: 'Schedule an attendance session to get started.',
          );
        }
        return RefreshIndicator(
          onRefresh: () => c.loadDashboard(),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Card(
                  elevation: 0,
                  color: theme.colorScheme.primaryContainer,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const Icon(Icons.fact_check_outlined, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Attendance completion rate',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.onPrimaryContainer,
                                ),
                              ),
                              Text(
                                '${d.completionRate.toStringAsFixed(1)}% of expected students recorded across resolved sessions',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onPrimaryContainer,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${d.completionRate.toStringAsFixed(0)}%',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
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
                      label: 'Today scheduled',
                      value: '${d.todayScheduledCount}',
                      icon: Icons.event_outlined,
                    ),
                    AttStatCard(
                      label: 'Active sessions',
                      value: '${d.activeCount}',
                      icon: Icons.radio_button_checked,
                      color: Colors.green.shade700,
                    ),
                    AttStatCard(
                      label: 'Closed today',
                      value: '${d.closedTodayCount}',
                      icon: Icons.task_alt,
                      color: Colors.indigo.shade600,
                    ),
                    AttStatCard(
                      label: 'Incomplete',
                      value: '${d.incompleteAttendance.length}',
                      icon: Icons.warning_amber_outlined,
                      color: Colors.orange.shade700,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _section(context, 'Active attendance sessions'),
                if (d.activeSessions.isEmpty)
                  const Text(
                    'No active sessions. Open a scheduled session to start recording.',
                  )
                else
                  ...d.activeSessions.map(
                    (s) => AttSessionTile(
                      session: s,
                      onTap: () => Get.to(
                        () => AttendanceRecordingView(
                          controller: c,
                          sessionId: s.id,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                    ),
                  ),
                const SizedBox(height: 16),
                _section(context, "Today's scheduled sessions"),
                if (d.todayScheduled.isEmpty)
                  const Text('No sessions scheduled for today.')
                else
                  ...d.todayScheduled.map(
                    (s) => AttSessionTile(
                      session: s,
                      onTap: () => Get.to(
                        () => AttendanceSessionDetailsView(
                          controller: c,
                          sessionId: s.id,
                        ),
                      ),
                      trailing: Wrap(
                        spacing: 6,
                        children: [
                          if (s.canOpen)
                            FilledButton.tonal(
                              onPressed: () => _openConfirm(s),
                              child: const Text('Open'),
                            ),
                          if (s.isOpen)
                            FilledButton.tonal(
                              onPressed: () => Get.to(
                                () => AttendanceRecordingView(
                                  controller: c,
                                  sessionId: s.id,
                                ),
                              ),
                              child: const Text('Record'),
                            ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                _section(context, 'Closed today'),
                if (d.closedToday.isEmpty)
                  const Text('No closed sessions today.')
                else
                  ...d.closedToday.map(
                    (s) => AttSessionTile(
                      session: s,
                      onTap: () => Get.to(
                        () => AttendanceSessionDetailsView(
                          controller: c,
                          sessionId: s.id,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                _section(context, 'Buildings with incomplete attendance'),
                if (d.incompleteAttendance.isEmpty)
                  const Text('All buildings have complete attendance.')
                else
                  Column(
                    children: d.incompleteAttendance.map((r) {
                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          dense: true,
                          leading: const Icon(Icons.apartment_outlined),
                          title: Text(
                            '${r['buildingCode'] ?? '-'} — ${r['title'] ?? 'Attendance'}',
                          ),
                          subtitle: Text(
                            'Recorded ${r['recorded']} of ${r['expectedStudents']} expected',
                          ),
                          trailing: AttStatusChip(
                            status: (r['status'] ?? '').toString(),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                const SizedBox(height: 16),
                _section(context, 'Students with repeated absences'),
                if (d.repeatedAbsences.isEmpty)
                  const Text(
                    'No students with repeated absences in the last 30 days.',
                  )
                else
                  Column(
                    children: d.repeatedAbsences.map((r) {
                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          dense: true,
                          leading: const Icon(Icons.person_off_outlined),
                          title: Text('${r['fullName']} (${r['studentCode']})'),
                          trailing: Text('${r['absenceCount']} absences'),
                        ),
                      );
                    }).toList(),
                  ),
                const SizedBox(height: 16),
                _section(context, 'Recent attendance activity'),
                if (d.recentActivity.isEmpty)
                  const Text('No recent activity.')
                else
                  Column(
                    children: d.recentActivity.map((r) {
                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          dense: true,
                          leading: const Icon(Icons.timeline),
                          title: Text(
                            '${(r['action'] ?? '').toString().replaceAll('_', ' ')} — ${r['sessionTitle'] ?? ''}',
                          ),
                          subtitle: Text(
                            '${r['actorEmail'] ?? r['actorRole'] ?? ''} • ${r['createdAt'] ?? ''}',
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () =>
                          Get.to(() => AttendanceScheduledView(controller: c)),
                      icon: const Icon(Icons.event_note_outlined, size: 16),
                      label: const Text('Scheduled sessions'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () =>
                          Get.to(() => AttendanceHistoryView(controller: c)),
                      icon: const Icon(Icons.history, size: 16),
                      label: const Text('Attendance history'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Get.to(
                        () => AttendanceAuditTimelineView(controller: c),
                      ),
                      icon: const Icon(Icons.timeline, size: 16),
                      label: const Text('Audit timeline'),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _section(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}
