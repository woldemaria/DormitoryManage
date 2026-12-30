import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../controllers/reports_controller.dart';

class ReportsView extends StatelessWidget {
  final ReportsController controller;

  const ReportsView({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        actions: [
          IconButton(
            onPressed: () => controller.loadReport(),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Copy CSV',
            icon: const Icon(Icons.copy_all),
            onPressed: () async {
              final csv = controller.lastExportCsv.value;
              if (csv.isEmpty) return;
              await Clipboard.setData(ClipboardData(text: csv));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Report CSV copied to clipboard')),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: Obx(
              () => Wrap(
                spacing: 8,
                children: [
                  for (final t in const [
                    'OCCUPANCY',
                    'CLEARANCE',
                    'ATTENDANCE',
                    'MAINTENANCE',
                  ])
                    ChoiceChip(
                      label: Text(t),
                      selected: controller.selectedType.value == t,
                      onSelected: (_) => controller.loadReport(t),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Obx(() {
              if (controller.isLoading.value) {
                return const Center(child: CircularProgressIndicator());
              }
              if (controller.error.value != null && controller.rows.isEmpty) {
                return Center(child: Text(controller.error.value!));
              }
              if (controller.rows.isEmpty) {
                return const Center(child: Text('No report rows available'));
              }
              return RefreshIndicator(
                onRefresh: () => controller.loadReport(),
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: controller.rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final row = controller.rows[i] as Map;
                    final entries = row.entries
                        .map((e) => '${e.key}: ${e.value}')
                        .join(' • ');
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.assessment_outlined),
                        title: Text('Record #${i + 1}'),
                        subtitle: Text(entries),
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
