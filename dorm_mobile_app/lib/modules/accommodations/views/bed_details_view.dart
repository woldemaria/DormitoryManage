import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/accommodations_controller.dart';
import '../widgets/accommodation_widgets.dart';

/// Bed Details — bed info, current occupant, allocation history, maintenance.
class BedDetailsView extends StatefulWidget {
  final AccommodationsController controller;
  final String bedId;
  final String? roomId;

  const BedDetailsView({
    super.key,
    required this.controller,
    required this.bedId,
    this.roomId,
  });

  @override
  State<BedDetailsView> createState() => _BedDetailsViewState();
}

class _BedDetailsViewState extends State<BedDetailsView> {
  Map<String, dynamic>? _detail;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final detail = await widget.controller.getBedDetails(widget.bedId);
    if (!mounted) return;
    setState(() {
      _detail = detail;
      _loading = false;
      if (detail == null) {
        _error = widget.controller.bedsError.value ?? 'Failed to load bed';
      }
    });
  }

  Map<String, dynamic> get _bed =>
      Map<String, dynamic>.from((_detail?['bed'] as Map?) ?? const {});
  Map<String, dynamic>? get _occupant {
    final occ = _detail?['currentOccupant'];
    return occ is Map ? Map<String, dynamic>.from(occ) : null;
  }

  List<Map<String, dynamic>> get _history =>
      ((_detail?['allocationHistory'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

  List<Map<String, dynamic>> get _maintenance =>
      ((_detail?['maintenanceHistory'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

  Future<void> _setStatus(String status, {String? note}) async {
    final ok = await verifyStatusChange(status);
    if (!ok || !mounted) return;
    if (status == 'MAINTENANCE' && note == null) {
      final noteCtrl = TextEditingController();
      final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Mark bed maintenance'),
          content: TextField(
            controller: noteCtrl,
            decoration: const InputDecoration(
              labelText: 'Maintenance notes (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      if (saved != true || !mounted) return;
      await _applyStatus('MAINTENANCE', noteCtrl.text.trim());
    } else {
      await _applyStatus(status, note);
    }
  }

  Future<bool> verifyStatusChange(String status) async {
    if (status == 'OCCUPIED' || status == 'RESERVED') {
      Get.snackbar(
        'Not allowed',
        'A bed becomes ${status.toLowerCase()} only through a student allocation',
      );
      return false;
    }
    return true;
  }

  Future<void> _applyStatus(String status, String? note) async {
    final ok = await widget.controller.updateBed(widget.bedId, {
      'status': status,
      if (status == 'MAINTENANCE') 'maintenanceStatus': 'PENDING',
      if (note != null && note.isNotEmpty) 'maintenanceNotes': note,
    });
    if (!mounted) return;
    if (ok) {
      Get.snackbar('Bed updated', 'Status changed to $status');
      await _load();
    } else {
      Get.snackbar(
        'Update failed',
        widget.controller.actionError.value ?? 'Unknown error',
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  Future<void> _releaseBed() async {
    final occ = _occupant;
    if (occ == null) return;
    final reasonCtrl = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Release bed'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This will cancel the active allocation of ${occ['fullName']} and free the bed.',
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'Reason (optional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Release'),
          ),
        ],
      ),
    );
    if (saved != true || !mounted) return;
    final ok = await widget.controller.releaseBed(
      widget.bedId,
      reason: reasonCtrl.text.trim().isEmpty ? null : reasonCtrl.text.trim(),
    );
    if (!mounted) return;
    if (ok) {
      Get.snackbar('Bed released', 'Allocation cancelled, bed is available');
      await _load();
    } else {
      Get.snackbar(
        'Release failed',
        widget.controller.actionError.value ?? 'Unknown error',
        backgroundColor: Colors.red.shade100,
      );
    }
  }

  Future<void> _reportMaintenance() async {
    final descCtrl = TextEditingController();
    final titleCtrl = TextEditingController();
    String priority = 'MEDIUM';
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Report bed maintenance'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Problem description',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: priority,
                decoration: const InputDecoration(
                  labelText: 'Priority',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'LOW', child: Text('Low')),
                  DropdownMenuItem(value: 'MEDIUM', child: Text('Medium')),
                  DropdownMenuItem(value: 'HIGH', child: Text('High')),
                  DropdownMenuItem(value: 'URGENT', child: Text('Urgent')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => priority = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    if (descCtrl.text.trim().isEmpty) {
      Get.snackbar('Validation', 'Description is required');
      return;
    }
    final result = await widget.controller.createMaintenance(
      bedId: widget.bedId,
      title: titleCtrl.text.trim().isEmpty ? null : titleCtrl.text.trim(),
      category: 'BED',
      priority: priority,
      description: descCtrl.text.trim(),
    );
    if (!mounted) return;
    if (result != null) {
      Get.snackbar('Reported', 'Maintenance request submitted; bed flagged');
      await _load();
    } else {
      Get.snackbar(
        'Failed',
        widget.controller.actionError.value ?? 'Unknown error',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bed = _bed;
    final occ = _occupant;
    return Scaffold(
      appBar: AppBar(
        title: Text('Bed ${bed['bedNumber'] ?? ''}'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: AccErrorBanner(message: _error!, onRetry: _load),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: theme.colorScheme.outlineVariant,
                        ),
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
                                    'Bed ${bed['bedNumber']}',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                AccStatusChip(
                                  status: (bed['status'] ?? '').toString(),
                                ),
                              ],
                            ),
                            Text(
                              '${bed['buildingCode']} • Floor ${bed['floorNumber']} • Room ${bed['roomNumber']}',
                              style: theme.textTheme.bodyMedium,
                            ),
                            const Divider(height: 22),
                            AccInfoRow(
                              label: 'Bed type',
                              value: '${bed['bedType'] ?? 'STANDARD'}',
                              icon: Icons.bed_outlined,
                            ),
                            AccInfoRow(
                              label: 'Accessible',
                              value: bed['isAccessible'] == true ? 'Yes' : 'No',
                              icon: Icons.accessible_outlined,
                            ),
                            AccInfoRow(
                              label: 'Maintenance',
                              value: '${bed['maintenanceStatus'] ?? 'NONE'}',
                              icon: Icons.build_outlined,
                            ),
                            if (bed['maintenanceNotes'] != null &&
                                bed['maintenanceNotes'].toString().isNotEmpty)
                              AccInfoRow(
                                label: 'Maintenance notes',
                                value: bed['maintenanceNotes'].toString(),
                                icon: Icons.notes_outlined,
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    AccSectionHeader(title: 'Current occupant'),
                    if (occ == null)
                      const Text('No active occupant — bed is free.')
                    else
                      Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: [
                              AccInfoRow(
                                label: 'Student',
                                value:
                                    '${occ['fullName']} (${occ['studentCode']})',
                                icon: Icons.person_outline,
                              ),
                              AccInfoRow(
                                label: 'Gender',
                                value: '${occ['gender'] ?? ''}',
                                icon: Icons.wc_outlined,
                              ),
                              AccInfoRow(
                                label: 'Year of study',
                                value: '${occ['yearOfStudy'] ?? ''}',
                                icon: Icons.calendar_today_outlined,
                              ),
                              if (occ['department'] != null)
                                AccInfoRow(
                                  label: 'Department',
                                  value: '${occ['department']}',
                                  icon: Icons.school_outlined,
                                ),
                              AccInfoRow(
                                label: 'Allocated at',
                                value: '${occ['allocatedAt'] ?? ''}',
                                icon: Icons.schedule,
                              ),
                              AccInfoRow(
                                label: 'Status',
                                value: '${occ['allocationStatus'] ?? ''}',
                                icon: Icons.info_outline,
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    if (occ != null)
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: theme.colorScheme.error,
                          ),
                          onPressed: _releaseBed,
                          icon: const Icon(Icons.cancel_outlined),
                          label: const Text('Release bed'),
                        ),
                      ),
                    const SizedBox(height: 16),
                    AccSectionHeader(title: 'Actions'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (bed['status'] != 'MAINTENANCE' && occ == null)
                          FilledButton.tonalIcon(
                            onPressed: () => _setStatus('MAINTENANCE'),
                            icon: const Icon(Icons.build_outlined, size: 16),
                            label: const Text('Maintenance'),
                          ),
                        if (bed['status'] == 'MAINTENANCE')
                          FilledButton.tonalIcon(
                            onPressed: () => _setStatus('AVAILABLE'),
                            icon: const Icon(Icons.check, size: 16),
                            label: const Text('Available'),
                          ),
                        if (bed['status'] != 'INACTIVE' && occ == null)
                          OutlinedButton.icon(
                            onPressed: () => _setStatus('INACTIVE'),
                            icon: const Icon(Icons.block, size: 16),
                            label: const Text('Inactive'),
                          ),
                        if (bed['status'] == 'INACTIVE')
                          OutlinedButton.icon(
                            onPressed: () => _setStatus('AVAILABLE'),
                            icon: const Icon(Icons.restore, size: 16),
                            label: const Text('Restore'),
                          ),
                        OutlinedButton.icon(
                          onPressed: _reportMaintenance,
                          icon: const Icon(
                            Icons.report_problem_outlined,
                            size: 16,
                          ),
                          label: const Text('Report issue'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    AccSectionHeader(title: 'Allocation history'),
                    _history.isEmpty
                        ? const Text('This bed has never been allocated.')
                        : Column(
                            children: _history.map((h) {
                              return Card(
                                elevation: 0,
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  dense: true,
                                  title: Text(
                                    '${h['fullName']} (${h['studentCode']})',
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Allocated: ${h['allocatedAt'] ?? '-'}',
                                      ),
                                      if (h['releasedAt'] != null)
                                        Text('Released: ${h['releasedAt']}'),
                                      if (h['notes'] != null)
                                        Text('Notes: ${h['notes']}'),
                                    ],
                                  ),
                                  trailing: AccStatusChip(
                                    status: (h['status'] ?? '').toString(),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                    const SizedBox(height: 12),
                    AccSectionHeader(title: 'Maintenance history'),
                    _maintenance.isEmpty
                        ? const Text('No maintenance history for this bed.')
                        : Column(
                            children: _maintenance.map((m) {
                              return Card(
                                elevation: 0,
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  dense: true,
                                  title: Text(
                                    '${m['title'] ?? m['description'] ?? 'Maintenance'}',
                                  ),
                                  subtitle: Text(
                                    'Priority ${m['priority'] ?? ''} • ${m['technician_name'] ?? 'Unassigned'}',
                                  ),
                                  trailing: AccStatusChip(
                                    status: (m['status'] ?? '').toString(),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
    );
  }
}
