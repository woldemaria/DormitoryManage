import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/allocation_management_controller.dart';
import '../widgets/allocation_widgets.dart';
import 'allocation_details_view.dart';
import 'manual_allocation_view.dart';

/// Student Allocation List — registered students with allocation status.
class AllocationStudentListView extends StatefulWidget {
  final AllocationManagementController controller;

  const AllocationStudentListView({super.key, required this.controller});

  @override
  State<AllocationStudentListView> createState() =>
      _AllocationStudentListViewState();
}

class _AllocationStudentListViewState extends State<AllocationStudentListView> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.controller.loadStudents(page: 1);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Allocations'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => c.loadStudents(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Search by student ID or name',
                    border: const OutlineInputBorder(),
                    suffixIcon: _searchCtrl.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchCtrl.clear();
                              c.loadStudents(search: '', resetPage: true);
                              setState(() {});
                            },
                          ),
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (v) =>
                      c.loadStudents(search: v, resetPage: true),
                ),
                const SizedBox(height: 8),
                Obx(
                  () => SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        FilterChip(
                          label: const Text('All'),
                          selected: c.studentStatusFilter.value == null,
                          onSelected: (_) =>
                              c.loadStudents(status: '', resetPage: true),
                        ),
                        const SizedBox(width: 8),
                        FilterChip(
                          label: const Text('Allocated'),
                          selected: c.studentStatusFilter.value == 'ALLOCATED',
                          onSelected: (_) => c.loadStudents(
                            status: 'ALLOCATED',
                            resetPage: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilterChip(
                          label: const Text('Unallocated'),
                          selected:
                              c.studentStatusFilter.value == 'UNALLOCATED',
                          onSelected: (_) => c.loadStudents(
                            status: 'UNALLOCATED',
                            resetPage: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilterChip(
                          label: const Text('Pending'),
                          selected: c.studentStatusFilter.value == 'PENDING',
                          onSelected: (_) => c.loadStudents(
                            status: 'PENDING',
                            resetPage: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilterChip(
                          label: const Text('Male'),
                          selected: c.studentGenderFilter.value == 'MALE',
                          onSelected: (_) => c.loadStudents(
                            gender: c.studentGenderFilter.value == 'MALE'
                                ? ''
                                : 'MALE',
                            resetPage: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilterChip(
                          label: const Text('Female'),
                          selected: c.studentGenderFilter.value == 'FEMALE',
                          onSelected: (_) => c.loadStudents(
                            gender: c.studentGenderFilter.value == 'FEMALE'
                                ? ''
                                : 'FEMALE',
                            resetPage: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: Obx(() => _body(context, c))),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Get.to(() => ManualAllocationView(controller: c)),
        icon: const Icon(Icons.add_task),
        label: const Text('Allocate'),
      ),
    );
  }

  Widget _body(BuildContext context, AllocationManagementController c) {
    if (c.isLoadingStudents.value && c.students.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (c.studentsError.value != null && c.students.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: AllocationErrorBanner(
          message: c.studentsError.value!,
          onRetry: () => c.loadStudents(),
        ),
      );
    }
    if (c.students.isEmpty) {
      return AllocationEmptyState(
        icon: Icons.person_search_outlined,
        title: 'No students found',
        message: 'No registered students match the current search and filters. Register students in the Students module first.',
        action: FilledButton.tonal(
          onPressed: () => c.loadStudents(resetPage: true),
          child: const Text('Reload'),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => c.loadStudents(),
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
        itemCount: c.students.length,
        itemBuilder: (context, index) {
          final s = c.students[index];
          return Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: ListTile(
              onTap: () => Get.to(
                () => AllocationDetailsView(controller: c, student: s),
              ),
              leading: CircleAvatar(
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                child: Text(
                  s.fullName.isEmpty ? '?' : s.fullName[0].toUpperCase(),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              title: Text(
                '${s.fullName} (${s.studentId})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${s.department ?? 'No department'} • Year ${s.yearOfStudy} • ${s.gender}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      AllocationStatusChip(
                        status: s.allocationStatus ?? 'UNALLOCATED',
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.isAllocated ? s.location : 'No bed assigned',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              trailing: !s.isEligible
                  ? const Tooltip(
                      message: 'Ineligible for allocation',
                      child: Icon(Icons.block, size: 20),
                    )
                  : null,
            ),
          );
        },
      ),
    );
  }
}
