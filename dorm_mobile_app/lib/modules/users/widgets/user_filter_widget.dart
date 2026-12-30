import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/users_controller.dart';

class UserFilterWidget extends StatelessWidget {
  final UsersController controller;

  const UserFilterWidget({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: TextField(
              onChanged: controller.setSearch,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search by email or role',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: controller.selectedRole.value.isEmpty
                        ? null
                        : controller.selectedRole.value,
                    decoration: const InputDecoration(
                      labelText: 'Filter by Role',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem<String>(
                        value: '',
                        child: Text('All Roles'),
                      ),
                      ...controller.roles.map((role) {
                        final name = role['name']?.toString() ?? '';
                        return DropdownMenuItem<String>(
                          value: name,
                          child: Text(name),
                        );
                      }),
                    ],
                    onChanged: controller.setRoleFilter,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: controller.selectedStatus.value.isEmpty
                        ? null
                        : controller.selectedStatus.value,
                    decoration: const InputDecoration(
                      labelText: 'Filter by Status',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem<String>(
                        value: '',
                        child: Text('All Status'),
                      ),
                      DropdownMenuItem<String>(
                        value: 'true',
                        child: Text('Active'),
                      ),
                      DropdownMenuItem<String>(
                        value: 'false',
                        child: Text('Inactive'),
                      ),
                    ],
                    onChanged: controller.setStatusFilter,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    });
  }
}
