import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/users_controller.dart';
import 'create_user_view.dart';
import 'user_details_view.dart';
import 'edit_user_view.dart';
import '../widgets/user_card.dart';
import '../widgets/user_filter_widget.dart';

class UsersView extends StatelessWidget {
  final UsersController controller;

  const UsersView({super.key, required this.controller});

  Future<void> _confirmDelete(
    BuildContext context,
    String id,
    String email,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete User'),
        content: Text(
          'Are you sure you want to delete "$email"? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      final ok = await controller.deleteUser(id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok ? 'User deleted' : (controller.error.value ?? 'Delete failed'),
            ),
            backgroundColor: ok ? null : Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _confirmToggleStatus(
    BuildContext context,
    String id,
    String email,
    bool isActive,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isActive ? 'Deactivate User' : 'Activate User'),
        content: Text(
          isActive
              ? 'Are you sure you want to deactivate "$email"?'
              : 'Are you sure you want to activate "$email"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isActive ? 'Deactivate' : 'Activate'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      final ok = await controller.changeUserStatus(id, !isActive);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? 'User ${!isActive ? 'activated' : 'deactivated'}'
                  : (controller.error.value ?? 'Failed to update status'),
            ),
            backgroundColor: ok ? null : Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('User Management'),
        actions: [
          IconButton(
            onPressed: controller.refreshUsers,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => CreateUserView(controller: controller),
          ),
        ),
        icon: const Icon(Icons.person_add),
        label: const Text('Add User'),
      ),
      body: Column(
        children: [
          UserFilterWidget(controller: controller),
          Expanded(
            child: Obx(() {
              if (controller.isLoading.value && controller.users.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }
              if (controller.error.value != null && controller.users.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 64,
                        color: Colors.grey,
                      ),
                      const SizedBox(height: 16),
                      Text(controller.error.value!),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: controller.refreshUsers,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                );
              }
              final items = controller.users;
              if (items.isEmpty) {
                return const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.people_outline, size: 64, color: Colors.grey),
                      SizedBox(height: 16),
                      Text('No users found'),
                    ],
                  ),
                );
              }
              return RefreshIndicator(
                onRefresh: controller.refreshUsers,
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final user = items[i];
                    final id = (user['id'] ?? '').toString();
                    final email = (user['email'] ?? '').toString();
                    final isActive = user['isActive'] == true;

                    return UserCard(
                      user: user,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => UserDetailsView(
                            controller: controller,
                            userId: id,
                          ),
                        ),
                      ),
                      onEdit: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              EditUserView(controller: controller, userId: id),
                        ),
                      ),
                      onToggleStatus: () =>
                          _confirmToggleStatus(context, id, email, isActive),
                      onDelete: () => _confirmDelete(context, id, email),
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
