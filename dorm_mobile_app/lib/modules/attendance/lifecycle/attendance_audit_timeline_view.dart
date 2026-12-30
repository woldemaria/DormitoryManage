import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'attendance_lifecycle_controller.dart';
import 'attendance_lifecycle_widgets.dart';

/// Audit Timeline — recent attendance lifecycle events across sessions.
class AttendanceAuditTimelineView extends StatefulWidget {
  final AttendanceLifecycleController controller;

  const AttendanceAuditTimelineView({super.key, required this.controller});

  @override
  State<AttendanceAuditTimelineView> createState() =>
      _AttendanceAuditTimelineViewState();
}

class _AttendanceAuditTimelineViewState
    extends State<AttendanceAuditTimelineView> {
  @override
  void initState() {
    super.initState();
    widget.controller.loadDashboard();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance Audit Timeline'),
        actions: [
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
        final events = c.dashboard.value?.recentActivity ?? const [];
        if (events.isEmpty) {
          return const AttEmptyState(
            icon: Icons.timeline,
            title: 'No audit events',
            message: 'Lifecycle events appear here once sessions are managed.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: events.length,
          itemBuilder: (context, index) {
            final e = events[index];
            return Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              child: ListTile(
                leading: const Icon(Icons.timeline),
                title: Text(
                  '${(e['action'] ?? '').toString().replaceAll('_', ' ')} — ${e['sessionTitle'] ?? ''}',
                ),
                subtitle: Text(
                  '${e['actorEmail'] ?? e['actorRole'] ?? ''}${e['buildingCode'] != null ? ' • ${e['buildingCode']}' : ''} • ${e['createdAt'] ?? ''}',
                ),
              ),
            );
          },
        );
      }),
    );
  }
}
