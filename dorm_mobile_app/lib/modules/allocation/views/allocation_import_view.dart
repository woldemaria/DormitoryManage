import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:get/get.dart';

import '../controllers/allocation_management_controller.dart';
import '../widgets/allocation_widgets.dart';

/// Excel/CSV Import — template download, upload, validation report, preview, confirm.
class AllocationImportView extends StatefulWidget {
  final AllocationManagementController controller;

  const AllocationImportView({super.key, required this.controller});

  @override
  State<AllocationImportView> createState() => _AllocationImportViewState();
}

class _AllocationImportViewState extends State<AllocationImportView> {
  String? _fileName;
  Uint8List? _fileBytes;

  @override
  void initState() {
    super.initState();
    widget.controller.preview.value = null;
    widget.controller.confirmation.value = null;
    widget.controller.previewError.value = null;
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'xls', 'csv'],
    );
    if (result.isEmpty) return;
    final file = result.first;
    final Uint8List bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      Get.snackbar('Empty file', 'The selected file contains no data');
      return;
    }
    setState(() {
      _fileName = file.name;
      _fileBytes = bytes;
    });
    await _preview();
  }

  Future<void> _preview() async {
    final bytes = _fileBytes;
    final name = _fileName;
    if (bytes == null || name == null) return;
    final isExcel = isExcelFile(name);
    final result = await widget.controller.previewFile(
      bytes: bytes,
      fileName: name,
      isExcel: isExcel,
    );
    if (!mounted) return;
    if (result == null) {
      Get.snackbar(
        'Import validation failed',
        widget.controller.previewError.value ?? 'Unknown error',
      );
    }
  }

  Future<void> _confirm() async {
    final preview = widget.controller.preview.value;
    if (preview == null) return;
    if (preview.previewAllocated == 0) {
      Get.snackbar(
        'Nothing to confirm',
        'No students were allocated in the preview',
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm bulk allocation'),
        content: Text(
          'Allocate ${preview.previewAllocated} students? '
          '${preview.noBedAvailable} will remain unallocated, '
          '${preview.alreadyAllocated} already have allocations, '
          '${preview.invalidRows} rows are invalid.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final confirmed = await widget.controller.confirmPreview();
    if (!mounted) return;
    if (confirmed != null) {
      Get.snackbar(
        'Allocation committed',
        '${confirmed.allocatedStudents} allocated, '
            '${confirmed.awaitingAllocation} awaiting a bed, '
            '${confirmed.allocationFailures} failed.',
      );
    } else {
      Get.snackbar(
        'Confirmation failed',
        widget.controller.previewError.value ?? 'Unknown error',
      );
    }
  }

  Future<void> _downloadTemplate({required bool excel}) async {
    final bytes = await widget.controller.downloadTemplate(isExcel: excel);
    if (!mounted) return;
    if (bytes == null) {
      Get.snackbar('Download failed', 'Could not download the template');
      return;
    }
    final fileName = excel
        ? 'allocation-template.xlsx'
        : 'allocation-template.csv';
    final path = await _saveBytes(bytes, fileName);
    if (!mounted) return;
    if (path != null) {
      Get.snackbar('Template saved', 'Saved to $path');
    }
  }

  Future<String?> _saveBytes(Uint8List bytes, String fileName) async {
    try {
      final dir = Directory.systemTemp.createTempSync('dorm_alloc_');
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes);
      return file.path;
    } catch (_) {
      // No file system access (e.g. web) — report bytes only.
      Get.snackbar(
        'Download ready',
        'Downloaded $fileName (${bytes.length} bytes)',
      );
      return null;
    }
  }

  Future<void> _downloadReport() async {
    final batchId =
        widget.controller.confirmation.value?.batchId ??
        widget.controller.preview.value?.batchId;
    if (batchId == null) return;
    final bytes = await widget.controller.downloadBatchReport(
      batchId,
      format: 'csv',
    );
    if (!mounted) return;
    if (bytes == null) {
      Get.snackbar('Download failed', 'Could not download the result report');
      return;
    }
    final path = await _saveBytes(bytes, 'allocation-result.csv');
    if (!mounted) return;
    if (path != null) {
      Get.snackbar('Result report saved', 'Saved to $path');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Excel / CSV Import'),
        actions: [
          IconButton(
            tooltip: 'Excel template',
            onPressed: () => _downloadTemplate(excel: true),
            icon: const Icon(Icons.table_view),
          ),
          IconButton(
            tooltip: 'CSV template',
            onPressed: () => _downloadTemplate(excel: false),
            icon: const Icon(Icons.description_outlined),
          ),
        ],
      ),
      body: Obx(() {
        final preview = c.preview.value;
        final confirmation = c.confirmation.value;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Card(
                elevation: 0,
                color: theme.colorScheme.surfaceContainerHighest,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '1. Download the official template',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Columns: Student ID, Full Name, Gender, Department, Faculty, '
                        'Academic Year, Special Accommodation, Preferred Building, '
                        'Preferred Room. Student ID is matched against registered '
                        'students — allocation never creates student records.',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: () => _downloadTemplate(excel: true),
                            icon: const Icon(Icons.table_view, size: 18),
                            label: const Text('Excel'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonalIcon(
                            onPressed: () => _downloadTemplate(excel: false),
                            icon: const Icon(
                              Icons.description_outlined,
                              size: 18,
                            ),
                            label: const Text('CSV'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '2. Upload the completed file',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: c.isPreviewing.value ? null : _pickFile,
                          icon: c.isPreviewing.value
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.upload_file),
                          label: Text(
                            _fileName == null
                                ? 'Choose Excel or CSV file'
                                : 'Selected: $_fileName — tap to replace',
                          ),
                        ),
                      ),
                      if (_fileName != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Upload triggers validation and a preview (no allocations are committed yet).',
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                            TextButton.icon(
                              onPressed: c.isPreviewing.value ? null : _preview,
                              icon: const Icon(Icons.refresh, size: 16),
                              label: const Text('Re-validate'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (c.previewError.value != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: AllocationErrorBanner(message: c.previewError.value!),
              ),
            Expanded(
              child: preview == null
                  ? const AllocationEmptyState(
                      icon: Icons.upload_file_outlined,
                      title: 'No preview yet',
                      message: 'Upload a completed Excel or CSV file to validate student IDs, detect duplicates, and generate the allocation preview.',
                    )
                  : _previewBody(context, c, preview, confirmation),
            ),
          ],
        );
      }),
    );
  }

  Widget _previewBody(
    BuildContext context,
    AllocationManagementController c,
    AllocationPreview preview,
    ConfirmationResult? confirmation,
  ) {
    final theme = Theme.of(context);
    final rows = confirmation?.rows ?? preview.rows;
    final eligible = rows
        .where((r) => r.registrationStatus == 'REGISTERED')
        .toList();
    final rejected = rows
        .where((r) => r.registrationStatus == 'INVALID')
        .toList();
    final allocated = rows.where((r) => r.isAllocated).toList();
    final noBed = rows
        .where((r) => r.allocationStatus == 'NO_BED_AVAILABLE')
        .toList();
    final already = rows
        .where((r) => r.allocationStatus == 'DUPLICATE_EXISTING')
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '3. Validation report',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      AllocationStatusChip(
                        status: confirmation != null ? 'ACTIVE' : 'PENDING',
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _stat(context, 'Rows', '${preview.totalRows}'),
                      _stat(context, 'Registered', '${eligible.length}'),
                      _stat(context, 'Invalid', '${rejected.length}'),
                      _stat(context, 'Duplicates', '${preview.duplicateRows}'),
                      _stat(
                        context,
                        'Preview allocated',
                        '${preview.previewAllocated}',
                      ),
                      _stat(context, 'No bed', '${preview.noBedAvailable}'),
                      _stat(
                        context,
                        'Already allocated',
                        '${preview.alreadyAllocated}',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: c.isConfirming.value || confirmation != null
                      ? null
                      : _confirm,
                  icon: const Icon(Icons.check),
                  label: Text(
                    confirmation != null
                        ? 'Committed'
                        : 'Confirm ${preview.previewAllocated} allocations',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: c.isConfirming.value ? null : _downloadReport,
                icon: const Icon(Icons.download),
                label: const Text('Report'),
              ),
            ],
          ),
        ),
        if (preview.academicYear != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Academic year: ${preview.academicYear}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: DefaultTabController(
            length: 5,
            child: Column(
              children: [
                TabBar(
                  isScrollable: true,
                  tabs: [
                    Tab(text: 'All (${rows.length})'),
                    Tab(text: 'Eligible (${eligible.length})'),
                    Tab(text: 'Rejected (${rejected.length})'),
                    Tab(text: 'Allocated (${allocated.length})'),
                    Tab(text: 'Issues (${noBed.length + already.length})'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _rowList(context, rows, confirmation != null),
                      _rowList(context, eligible, confirmation != null),
                      _rowList(context, rejected, confirmation != null),
                      _rowList(context, allocated, confirmation != null),
                      _rowList(context, [
                        ...noBed,
                        ...already,
                      ], confirmation != null),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _rowList(BuildContext context, List<PreviewRow> rows, bool committed) {
    final theme = Theme.of(context);
    if (rows.isEmpty) {
      return const AllocationEmptyState(
        icon: Icons.inbox_outlined,
        title: 'Nothing here',
        message: 'No rows match this category.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final row = rows[index];
        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
          child: ListTile(
            dense: true,
            leading: Text('#${row.rowNumber}'),
            title: Text(
              '${row.fullName} (${row.studentId})',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.isAllocated
                      ? '${row.building} / ${row.room} / ${row.bed}'
                      : (row.error ?? row.displayStatus),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (row.reason != null && row.isAllocated)
                  Text(
                    row.reason!,
                    style: theme.textTheme.bodySmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                if (row.priorityScore != null)
                  Text(
                    'Priority ${row.priorityScore}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AllocationStatusChip(status: row.allocationStatus),
                if (committed && row.isAllocated)
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(Icons.verified, size: 14, color: Colors.green),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _stat(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text('$label: $value', style: theme.textTheme.labelMedium),
    );
  }
}

bool isExcelFile(String fileName) {
  final lower = fileName.toLowerCase();
  return lower.endsWith('.xlsx') || lower.endsWith('.xls');
}
