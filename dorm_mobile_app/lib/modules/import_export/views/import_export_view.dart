import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/network/api_client.dart';
import '../controllers/import_export_controller.dart';

class ImportExportView extends StatelessWidget {
  final ApiClient apiClient;
  final ImportExportController controller;
  ImportExportView({super.key, required this.apiClient})
    : controller = ImportExportController(api: apiClient);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Import / Export'), centerTitle: true),
      body: Obx(() {
        final mod = controller.module.value;
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Data Import / Export',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                'Manage bulk data operations for $mod',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),

              Text('Module', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: mod.isNotEmpty ? mod : null,
                items: const [
                  DropdownMenuItem(value: 'students', child: Text('Students')),
                  DropdownMenuItem(
                    value: 'buildings',
                    child: Text('Buildings'),
                  ),
                  DropdownMenuItem(
                    value: 'allocations',
                    child: Text('Allocations'),
                  ),
                ],
                onChanged: (v) => controller.setModule(v ?? ''),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'Select module',
                ),
              ),
              const SizedBox(height: 24),

              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Import Data',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              icon: const Icon(Icons.file_upload),
                              label: const Text('Select File'),
                              onPressed: controller.pickFile,
                            ),
                          ),
                          const SizedBox(width: 12),
                          if (controller.pickedFile != null) ...[
                            Expanded(
                              child: Text(
                                controller.pickedFile!.name,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              icon: const Icon(Icons.import_export),
                              label: const Text('Import'),
                              onPressed: controller.isImporting.value
                                  ? null
                                  : controller.importFile,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.description),
                              label: const Text('Template'),
                              onPressed: () =>
                                  controller.downloadTemplate(format: 'xlsx'),
                            ),
                          ),
                        ],
                      ),
                      if (controller.isImporting.value)
                        const LinearProgressIndicator(),
                      if (controller.message.value.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            controller.message.value,
                            style: TextStyle(
                              color: controller.failedCount.value > 0
                                  ? AppTheme.danger
                                  : AppTheme.success,
                            ),
                          ),
                        ),
                      if (controller.previewRows.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          'Preview (${controller.successCount.value} success, ${controller.failedCount.value} failed)',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: ListView.builder(
                            itemCount: controller.previewRows.length,
                            itemBuilder: (_, i) {
                              final row = controller.previewRows[i];
                              final ok = row['isSuccess'] == true;
                              return Card(
                                margin: const EdgeInsets.only(bottom: 6),
                                child: ListTile(
                                  leading: Icon(
                                    ok ? Icons.check_circle : Icons.error,
                                    color: ok
                                        ? AppTheme.success
                                        : AppTheme.danger,
                                  ),
                                  title: Text(
                                    row['data']?.toString() ?? row.toString(),
                                    style: TextStyle(fontSize: 12),
                                  ),
                                  subtitle: ok
                                      ? null
                                      : Text(
                                          row['errorMessage']?.toString() ?? '',
                                          style: const TextStyle(
                                            color: AppTheme.danger,
                                            fontSize: 11,
                                          ),
                                        ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 24),

              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Export Data',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              icon: const Icon(Icons.file_download),
                              label: const Text('Export Excel'),
                              onPressed: controller.isExporting.value
                                  ? null
                                  : () => controller.exportFile(format: 'xlsx'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              icon: const Icon(Icons.file_download),
                              label: const Text('Export CSV'),
                              onPressed: controller.isExporting.value
                                  ? null
                                  : () => controller.exportFile(format: 'csv'),
                            ),
                          ),
                        ],
                      ),
                      if (controller.isExporting.value)
                        const LinearProgressIndicator(),
                      if (controller.message.value.isNotEmpty &&
                          controller.message.value.contains('Exported'))
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            controller.message.value,
                            style: const TextStyle(color: AppTheme.success),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
