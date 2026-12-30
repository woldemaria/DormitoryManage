import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/audit_logs_controller.dart';

class AuditLogsView extends StatelessWidget {
  final AuditLogsController controller;

  const AuditLogsView({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Audit Logs'),
        actions: [
          IconButton(
            onPressed: controller.fetchLogs,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Obx(
              () => Wrap(
                spacing: 8,
                children: [
                  for (final entry in const [
                    ('', 'All'),
                    ('clearance', 'Clearance'),
                    ('allocations', 'Allocations'),
                    ('auth', 'Auth'),
                  ])
                    ChoiceChip(
                      label: Text(entry.$2),
                      selected: controller.entityFilter.value == entry.$1,
                      onSelected: (_) {
                        controller.entityFilter.value = entry.$1;
                        controller.fetchLogs();
                      },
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
              if (controller.error.value != null) {
                return Center(child: Text(controller.error.value!));
              }
              if (controller.logs.isEmpty) {
                return const Center(child: Text('No audit records found'));
              }
              return RefreshIndicator(
                onRefresh: controller.fetchLogs,
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: controller.logs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final row = controller.logs[i];
                    final action = (row['action'] ?? '').toString();
                    final entity = (row['entity'] ?? '').toString();
                    final entityId = (row['entity_id'] ?? '').toString();
                    final actorId = (row['actor_id'] ?? 'system').toString();
                    final createdAt = (row['created_at'] ?? '').toString();

                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.history),
                        title: Text(action.isEmpty ? 'AUDIT_EVENT' : action),
                        subtitle: Text('$entity • $entityId\nActor: $actorId'),
                        trailing: Text(
                          createdAt.length >= 10
                              ? createdAt.substring(0, 10)
                              : createdAt,
                          style: Theme.of(context).textTheme.bodySmall,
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
