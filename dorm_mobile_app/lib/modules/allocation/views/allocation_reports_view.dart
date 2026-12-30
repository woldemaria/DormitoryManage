import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/allocation_management_controller.dart';

class _ReportDef {
  final String key;
  final String title;
  final String description;
  final IconData icon;

  const _ReportDef({
    required this.key,
    required this.title,
    required this.description,
    required this.icon,
  });
}

const _reports = <_ReportDef>[
  _ReportDef(
    key: 'allocated-students',
    title: 'Allocated Students',
    description: 'Students with an active allocation and their location',
    icon: Icons.check_circle_outline,
  ),
  _ReportDef(
    key: 'unallocated-students',
    title: 'Unallocated Students',
    description: 'Registered students without an active allocation',
    icon: Icons.person_off_outlined,
  ),
  _ReportDef(
    key: 'building-occupancy',
    title: 'Building Occupancy',
    description: 'Occupied, available and reserved beds per building',
    icon: Icons.apartment_outlined,
  ),
  _ReportDef(
    key: 'room-occupancy',
    title: 'Room Occupancy',
    description: 'Bed usage per room with capacity',
    icon: Icons.meeting_room_outlined,
  ),
  _ReportDef(
    key: 'available-beds',
    title: 'Available Beds',
    description: 'All beds currently available for allocation',
    icon: Icons.bed_outlined,
  ),
  _ReportDef(
    key: 'gender-distribution',
    title: 'Gender Distribution',
    description: 'Students and allocations by gender',
    icon: Icons.wc_outlined,
  ),
  _ReportDef(
    key: 'department-distribution',
    title: 'Department Distribution',
    description: 'Students and allocations by department',
    icon: Icons.school_outlined,
  ),
  _ReportDef(
    key: 'allocation-history',
    title: 'Allocation History',
    description: 'Every allocation record with status and dates',
    icon: Icons.history,
  ),
  _ReportDef(
    key: 'transfer-history',
    title: 'Transfer History',
    description: 'Student transfers with previous and new locations',
    icon: Icons.swap_horiz,
  ),
  _ReportDef(
    key: 'failed-allocations',
    title: 'Failed Allocations',
    description: 'Bulk batches with failed or unallocated rows',
    icon: Icons.error_outline,
  ),
];

/// Allocation Reports — real backend reports exported as XLSX, CSV or PDF.
class AllocationReportsView extends StatefulWidget {
  final AllocationManagementController controller;

  const AllocationReportsView({super.key, required this.controller});

  @override
  State<AllocationReportsView> createState() => _AllocationReportsViewState();
}

class _AllocationReportsViewState extends State<AllocationReportsView> {
  String? _exporting;

  Future<void> _export(_ReportDef def, String format) async {
    setState(() => _exporting = '${def.key}-$format');
    final bytes = await widget.controller.downloadReport(
      def.key,
      format: format,
    );
    if (!mounted) return;
    setState(() => _exporting = null);
    if (bytes == null) {
      Get.snackbar(
        'Export failed',
        'Could not generate ${def.title} ($format)',
      );
      return;
    }
    final fileName = '${def.key}.$format';
    final path = await _saveBytes(bytes, fileName);
    if (!mounted) return;
    if (path != null) {
      Get.snackbar('Report exported', 'Saved $fileName to $path');
    }
  }

  Future<String?> _saveBytes(Uint8List bytes, String fileName) async {
    try {
      final dir = Directory.systemTemp.createTempSync('dorm_report_');
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes);
      return file.path;
    } catch (_) {
      Get.snackbar('Report ready', '$fileName (${bytes.length} bytes)');
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Allocation Reports')),
      body: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _reports.length,
        itemBuilder: (context, index) {
          final def = _reports[index];
          return Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(def.icon, color: theme.colorScheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          def.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(def.description, style: theme.textTheme.bodySmall),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _exportButton(def, 'xlsx', 'Excel'),
                      _exportButton(def, 'csv', 'CSV'),
                      _exportButton(def, 'pdf', 'PDF'),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _exportButton(_ReportDef def, String format, String label) {
    final busy = _exporting == '${def.key}-$format';
    return FilledButton.tonalIcon(
      onPressed: _exporting != null ? null : () => _export(def, format),
      icon: busy
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.download, size: 16),
      label: Text(label),
    );
  }
}
