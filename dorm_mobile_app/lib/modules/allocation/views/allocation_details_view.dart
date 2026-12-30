import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/allocation_management_controller.dart';
import '../widgets/allocation_widgets.dart';
import 'student_transfer_view.dart';

/// Allocation Details — student profile, current allocation, history, and
/// eligibility controls.
class AllocationDetailsView extends StatefulWidget {
  final AllocationManagementController controller;
  final AllocationStudentItem student;

  const AllocationDetailsView({
    super.key,
    required this.controller,
    required this.student,
  });

  @override
  State<AllocationDetailsView> createState() => _AllocationDetailsViewState();
}

class _AllocationDetailsViewState extends State<AllocationDetailsView> {
  Map<String, dynamic>? _detail;
  bool _loading = true;
  late AllocationStudentItem _student;

  @override
  void initState() {
    super.initState();
    _student = widget.student;
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final detail = await widget.controller.studentHistory(_student.id);
    if (!mounted) return;
    setState(() {
      _detail = detail;
      _loading = false;
    });
  }

  Future<void> _toggleEligibility() async {
    final target = !_student.isEligible;
    final reasonCtrl = TextEditingController(
      text: target ? '' : (_student.eligibilityReason ?? 'Not eligible'),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(target ? 'Mark student eligible' : 'Mark student ineligible'),
        content: TextField(
          controller: reasonCtrl,
          decoration: InputDecoration(
            labelText: target ? 'Note (optional)' : 'Reason',
            border: const OutlineInputBorder(),
          ),
          maxLines: 2,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final result = await widget.controller.updateEligibility(_student.id, {
      'eligible': target,
      'reason': reasonCtrl.text.trim().isEmpty ? null : reasonCtrl.text.trim(),
    });
    if (!mounted) return;
    if (result != null) {
      Get.snackbar(
        'Eligibility updated',
        '${_student.fullName} is now ${target ? 'eligible' : 'ineligible'}',
      );
      _student = AllocationStudentItem(
        id: _student.id,
        studentId: _student.studentId,
        fullName: _student.fullName,
        gender: _student.gender,
        yearOfStudy: _student.yearOfStudy,
        department: _student.department,
        departmentCode: _student.departmentCode,
        allocationId: _student.allocationId,
        allocationStatus: _student.allocationStatus,
        isEligible: target,
        eligibilityReason: reasonCtrl.text.trim().isEmpty
            ? null
            : reasonCtrl.text.trim(),
        accessibilityRequired: _student.accessibilityRequired,
        hasDisability: _student.hasDisability,
        specialAccommodation: _student.specialAccommodation,
        isReturningStudent: _student.isReturningStudent,
        buildingCode: _student.buildingCode,
        buildingName: _student.buildingName,
        roomNumber: _student.roomNumber,
        bedNumber: _student.bedNumber,
        allocatedAt: _student.allocatedAt,
      );
      setState(() {});
    } else {
      Get.snackbar(
        'Update failed',
        widget.controller.allocationError.value ?? 'Unknown error',
      );
    }
  }

  Future<void> _cancelAllocation() async {
    final allocationId = _student.allocationId;
    if (allocationId == null) return;
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel allocation?'),
        content: TextField(
          controller: reasonCtrl,
          decoration: const InputDecoration(
            labelText: 'Reason (optional)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel allocation'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final result = await widget.controller.cancelAllocation(
      allocationId,
      reason: reasonCtrl.text.trim(),
    );
    if (!mounted) return;
    if (result != null) {
      Get.snackbar('Allocation cancelled', 'Bed released');
      Navigator.of(context).pop();
    } else {
      Get.snackbar(
        'Cancel failed',
        widget.controller.allocationError.value ?? 'Unknown error',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Allocation Details'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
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
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 26,
                            backgroundColor: theme.colorScheme.primaryContainer,
                            child: Text(
                              _student.fullName.isEmpty
                                  ? '?'
                                  : _student.fullName[0].toUpperCase(),
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _student.fullName,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  _student.studentId,
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                          AllocationStatusChip(
                            status: _student.allocationStatus ?? 'UNALLOCATED',
                          ),
                        ],
                      ),
                      const Divider(height: 24),
                      AllocationInfoRow(
                        label: 'Department',
                        value: _student.department ?? '—',
                        icon: Icons.school_outlined,
                      ),
                      AllocationInfoRow(
                        label: 'Year of study',
                        value: '${_student.yearOfStudy}',
                        icon: Icons.calendar_today_outlined,
                      ),
                      AllocationInfoRow(
                        label: 'Gender',
                        value: _student.gender,
                        icon: Icons.wc_outlined,
                      ),
                      AllocationInfoRow(
                        label: 'Eligibility',
                        value: _student.isEligible
                            ? 'Eligible for allocation'
                            : (_student.eligibilityReason ?? 'Ineligible'),
                        icon: _student.isEligible
                            ? Icons.verified_user_outlined
                            : Icons.block,
                      ),
                      if (_student.accessibilityRequired ||
                          _student.hasDisability)
                        const AllocationInfoRow(
                          label: 'Accessibility',
                          value: 'Requires accessible accommodation',
                          icon: Icons.accessible_outlined,
                        ),
                      if (_student.specialAccommodation != null &&
                          _student.specialAccommodation!.isNotEmpty)
                        AllocationInfoRow(
                          label: 'Special needs',
                          value: _student.specialAccommodation!,
                          icon: Icons.medical_services_outlined,
                        ),
                      if (_student.isReturningStudent)
                        const AllocationInfoRow(
                          label: 'Returning',
                          value: 'Returning student',
                          icon: Icons.replay_outlined,
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              AllocationSectionHeader(title: 'Current allocation'),
              _currentAllocationCard(context),
              const SizedBox(height: 16),
              AllocationSectionHeader(title: 'Allocation history'),
              _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _historyList(context),
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_student.isAllocated)
                    FilledButton.icon(
                      onPressed: () => Get.to(
                        () => StudentTransferView(
                          controller: widget.controller,
                          student: _student,
                        ),
                      ),
                      icon: const Icon(Icons.swap_horiz),
                      label: const Text('Transfer student'),
                    ),
                  if (_student.isAllocated)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                      ),
                      onPressed: _cancelAllocation,
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text('Cancel allocation'),
                    ),
                  OutlinedButton.icon(
                    onPressed: _toggleEligibility,
                    icon: Icon(
                      _student.isEligible ? Icons.block : Icons.check_circle,
                    ),
                    label: Text(
                      _student.isEligible
                          ? 'Mark ineligible'
                          : 'Mark eligible',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _currentAllocationCard(BuildContext context) {
    final theme = Theme.of(context);
    final detail = _detail;
    final current = detail == null ? null : detail['currentAllocation'];
    if (!_student.isAllocated && current == null) {
      return Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        child: const Padding(
          padding: EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.event_busy_outlined),
              SizedBox(width: 10),
              Expanded(child: Text('Student has no active allocation.')),
            ],
          ),
        ),
      );
    }
    final source = current is Map ? Map<String, dynamic>.from(current) : null;
    final building = source == null
        ? _student.buildingCode
        : (source['building_code']?.toString() ?? _student.buildingCode);
    final room = source == null
        ? _student.roomNumber
        : (source['room_number']?.toString() ?? _student.roomNumber);
    final bed = source == null
        ? _student.bedNumber
        : (source['bed_number']?.toString() ?? _student.bedNumber);
    final status = source == null
        ? _student.allocationStatus
        : (source['status']?.toString() ?? _student.allocationStatus);
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${building ?? '—'} / ${room ?? '—'} / ${bed ?? '—'}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                AllocationStatusChip(status: status ?? 'ACTIVE'),
              ],
            ),
            const SizedBox(height: 8),
            if (source != null && source['allocated_at'] != null)
              AllocationInfoRow(
                label: 'Allocated at',
                value: source['allocated_at'].toString(),
                icon: Icons.schedule,
              ),
            if (source != null && source['source'] != null)
              AllocationInfoRow(
                label: 'Source',
                value: source['source'].toString(),
                icon: Icons.source_outlined,
              ),
            if (source != null &&
                source['notes'] != null &&
                source['notes'].toString().isNotEmpty)
              AllocationInfoRow(
                label: 'Notes',
                value: source['notes'].toString(),
                icon: Icons.notes_outlined,
              ),
          ],
        ),
      ),
    );
  }

  Widget _historyList(BuildContext context) {
    final theme = Theme.of(context);
    final history = _detail == null
        ? const <dynamic>[]
        : ((_detail!['history'] as List?) ?? const <dynamic>[]);
    if (history.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Text('No allocation history yet.'),
      );
    }
    return Column(
      children: history.map((entry) {
        final map = Map<String, dynamic>.from(entry as Map);
        final status = (map['status'] ?? '').toString();
        final location = [
          map['building_code'] ?? '—',
          map['room_number'] ?? '—',
          map['bed_number'] ?? '—',
        ].join(' / ');
        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
          child: ListTile(
            dense: true,
            title: Text(location),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Allocated: ${map['allocated_at'] ?? '—'}'),
                if (map['released_at'] != null)
                  Text('Released: ${map['released_at']}'),
                if (map['source'] != null) Text('Source: ${map['source']}'),
                if (map['rejection_reason'] != null)
                  Text('Rejected: ${map['rejection_reason']}'),
                if (map['cancel_reason'] != null)
                  Text('Cancelled: ${map['cancel_reason']}'),
              ],
            ),
            trailing: AllocationStatusChip(status: status),
          ),
        );
      }).toList(),
    );
  }
}