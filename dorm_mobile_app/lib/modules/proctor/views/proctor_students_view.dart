import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../services/offline_sync_ui.dart';
import '../controllers/proctor_students_controller.dart';

class ProctorStudentsView extends StatelessWidget {
  final ProctorStudentsController controller;
  final VoidCallback? onLogout;

  const ProctorStudentsView({
    super.key,
    required this.controller,
    this.onLogout,
  });

  String _value(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }
    return 'N/A';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Assigned Students'),
        actions: [
          const Padding(
            padding: EdgeInsets.only(right: 4),
            child: OfflineStatusChip(),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => controller.loadStudents(page: 1),
            icon: const Icon(Icons.refresh),
          ),
          if (onLogout != null)
            IconButton(
              tooltip: 'Log out',
              onPressed: onLogout,
              icon: const Icon(Icons.logout),
            ),
        ],
      ),
      body: Column(
        children: [
          const OfflineSyncBanner(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              onChanged: controller.search,
              decoration: InputDecoration(
                hintText: 'Search student ID, name or department',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    controller.search('');
                  },
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          Expanded(
            child: Obx(() {
              if (controller.isLoading.value && controller.students.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }

              if (controller.error.value != null &&
                  controller.students.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_outlined, size: 48),
                        const SizedBox(height: 12),
                        Text(
                          controller.error.value!,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: () => controller.loadStudents(),
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                );
              }

              if (controller.students.isEmpty) {
                return RefreshIndicator(
                  onRefresh: controller.loadStudents,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: 100),
                      Icon(Icons.school_outlined, size: 64, color: Colors.grey),
                      SizedBox(height: 16),
                      Center(child: Text('No assigned students found')),
                    ],
                  ),
                );
              }

              return RefreshIndicator(
                onRefresh: controller.loadStudents,
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  itemCount: controller.students.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final student = controller.students[index];

                    final name = _value(student, [
                      'full_name',
                      'fullName',
                      'name',
                    ]);

                    final studentId = _value(student, [
                      'student_id',
                      'studentId',
                    ]);

                    final department = _value(student, [
                      'department',
                      'department_name',
                    ]);

                    final year = _value(student, [
                      'year_of_study',
                      'yearOfStudy',
                    ]);

                    final building = _value(student, [
                      'building_name',
                      'building',
                    ]);

                    final room = _value(student, [
                      'room_number',
                      'room_name',
                      'room',
                    ]);

                    return Card(
                      elevation: 1,
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        leading: CircleAvatar(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: Icon(
                            Icons.person_outline,
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                        title: Text(
                          name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('ID: $studentId'),
                              Text('$department • Year $year'),
                              Text('Building: $building • Room: $room'),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            }),
          ),
          Obx(() {
            if (controller.isLoading.value && controller.students.isNotEmpty) {
              return const LinearProgressIndicator();
            }

            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Page ${controller.currentPage.value} '
                    'of ${controller.totalPages}',
                  ),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Previous page',
                        onPressed:
                            controller.currentPage.value > 1 &&
                                !controller.isLoading.value
                            ? controller.previousPage
                            : null,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      IconButton(
                        tooltip: 'Next page',
                        onPressed:
                            controller.currentPage.value <
                                    controller.totalPages &&
                                !controller.isLoading.value
                            ? controller.nextPage
                            : null,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
