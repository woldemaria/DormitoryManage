import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/allocation_controller.dart';

class AllocationView extends StatelessWidget {
  const AllocationView({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.put(AllocationController());

    return Scaffold(
      appBar: AppBar(title: const Text('Student Room Allocation')),
      body: Obx(
        () => SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _SummaryCard(
                    label: 'Total',
                    value: '${c.totalStudents.value}',
                  ),
                  const SizedBox(width: 8),
                  _SummaryCard(
                    label: 'Allocated',
                    value: '${c.allocatedCount.value}',
                  ),
                  const SizedBox(width: 8),
                  _SummaryCard(
                    label: 'Pending',
                    value: '${c.pendingCount.value}',
                  ),
                  const SizedBox(width: 8),
                  _SummaryCard(
                    label: 'Rate',
                    value: '${c.allocationRate.toStringAsFixed(0)}%',
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search by name, ID, or department',
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => c.searchQuery.value = v,
              ),
              const SizedBox(height: 16),
              ...c.filteredStudents.map(
                (item) => Card(
                  child: ListTile(
                    title: Text(
                      '${item.fullName} (${item.studentId})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${item.department} • Year ${item.year}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 112),
                      child: FilledButton.tonal(
                        onPressed: () => c.selectStudent(item),
                        child: Text(
                          item.status == 'Already Allocated'
                              ? 'View'
                              : 'Allocate',
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (c.selectedStudent.value != null) ...[
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Room Allocation Panel — ${c.selectedStudent.value!.fullName}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: c.selectedRoom.value,
                          items: const [
                            DropdownMenuItem(
                              value: 'Room 101 (Single)',
                              child: Text('Room 101 (Single)'),
                            ),
                            DropdownMenuItem(
                              value: 'Room 102 (Double)',
                              child: Text('Room 102 (Double)'),
                            ),
                            DropdownMenuItem(
                              value: 'Room 205 (Dorm)',
                              child: Text('Room 205 (Dorm)'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) c.selectedRoom.value = v;
                          },
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: c.confirmAllocation,
                            child: const Text('Confirm Allocation'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryCard({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Text(value, style: Theme.of(context).textTheme.titleLarge),
              Text(label, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
