import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'attendance_lifecycle_controller.dart';
import 'attendance_lifecycle_widgets.dart';
import 'attendance_session_details_view.dart';

/// Attendance History — full session history with filters.
class AttendanceHistoryView extends StatefulWidget {
  final AttendanceLifecycleController controller;

  const AttendanceHistoryView({super.key, required this.controller});

  @override
  State<AttendanceHistoryView> createState() => _AttendanceHistoryViewState();
}

class _AttendanceHistoryViewState extends State<AttendanceHistoryView> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.controller.loadHistory();
    widget.controller.loadBuildings();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _dateOnly(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickDate({required bool from}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    if (from) {
      widget.controller.historyFrom.value = _dateOnly(picked);
    } else {
      widget.controller.historyTo.value = _dateOnly(picked);
    }
    widget.controller.loadHistory();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance History'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => c.loadHistory(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: TextField(
              controller: _searchCtrl,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search title or building',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (v) {
                c.historySearch.value = v;
                c.loadHistory();
              },
            ),
          ),
          const SizedBox(height: 6),
          Obx(
            () => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  for (final s in const [
                    'SCHEDULED',
                    'OPEN',
                    'CLOSED',
                    'FINALIZED',
                    'CANCELLED',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(s),
                        selected: c.historyStatusFilter.value == s,
                        onSelected: (_) {
                          c.historyStatusFilter.value =
                              c.historyStatusFilter.value == s ? '' : s;
                          c.loadHistory();
                        },
                      ),
                    ),
                  for (final t in const [
                    'MORNING',
                    'EVENING',
                    'NIGHT',
                    'CUSTOM',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(t),
                        selected: c.historyTypeFilter.value == t,
                        onSelected: (_) {
                          c.historyTypeFilter.value =
                              c.historyTypeFilter.value == t ? '' : t;
                          c.loadHistory();
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickDate(from: true),
                    icon: const Icon(Icons.date_range, size: 16),
                    label: Text(
                      c.historyFrom.value == null
                          ? 'From date'
                          : c.historyFrom.value!,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickDate(from: false),
                    icon: const Icon(Icons.date_range, size: 16),
                    label: Text(
                      c.historyTo.value == null
                          ? 'To date'
                          : c.historyTo.value!,
                    ),
                  ),
                ),
                if (c.historyFrom.value != null || c.historyTo.value != null)
                  IconButton(
                    tooltip: 'Clear dates',
                    onPressed: () {
                      c.historyFrom.value = null;
                      c.historyTo.value = null;
                      c.loadHistory();
                    },
                    icon: const Icon(Icons.clear),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: Obx(() {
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
                return const AttEmptyState(
                  icon: Icons.history,
                  title: 'No sessions found',
                  message: 'Adjust the filters or schedule a new attendance session.',
                );
              }
              return RefreshIndicator(
                onRefresh: () => c.loadHistory(),
                child: ListView.builder(
                  padding: const EdgeInsets.all(12),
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
          ),
        ],
      ),
    );
  }
}
