import 'package:flutter/material.dart';

import '../controllers/users_controller.dart';
import 'edit_user_view.dart';
import 'change_user_password_view.dart';

class UserDetailsView extends StatelessWidget {
  final UsersController controller;
  final String userId;

  const UserDetailsView({
    super.key,
    required this.controller,
    required this.userId,
  });

  Map<String, dynamic>? get user => controller.findUserById(userId);

  String get email => user?['email']?.toString() ?? '';

  @override
  Widget build(BuildContext context) {
    final u = user;
    if (u == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('User Details')),
        body: const Center(child: Text('User not found')),
      );
    }

    final isActive = u['isActive'] == true;
    final role = u['role']?.toString() ?? 'STUDENT';
    final email = u['email']?.toString() ?? '';
    final createdAt = u['createdAt']?.toString() ?? '';
    final updatedAt = u['updatedAt']?.toString() ?? '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('User Details'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    EditUserView(controller: controller, userId: userId),
              ),
            ),
          ),
          IconButton(
            icon: Icon(
              isActive ? Icons.block : Icons.check_circle,
              color: isActive ? Colors.orange : Colors.green,
            ),
            onPressed: () => _confirmToggleStatus(context, !isActive),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.red),
            onPressed: () => _confirmDelete(context),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: CircleAvatar(
                radius: 50,
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                child: Text(
                  email.isNotEmpty ? email.substring(0, 1).toUpperCase() : '?',
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Center(
              child: Text(
                email,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Chip(
                label: Text(role),
                backgroundColor: _roleColor(role, context),
              ),
            ),
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 16),
            _buildInfoRow(
              'Status',
              isActive ? 'Active' : 'Inactive',
              isActive ? Colors.green : Colors.grey,
            ),
            _buildInfoRow('Role', role, null),
            _buildInfoRow('Created', createdAt, null),
            _buildInfoRow('Updated', updatedAt, null),
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 16),
            const Text(
              'Actions',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.change_circle),
                label: const Text('Change Role'),
                onPressed: () => _changeRoleDialog(context),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.lock, color: Colors.blue),
                label: const Text('Change Password'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ChangeUserPasswordView(
                      controller: controller,
                      userId: userId,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, Color? color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: Text(value, style: TextStyle(color: color)),
          ),
        ],
      ),
    );
  }

  Color? _roleColor(String role, BuildContext context) {
    switch (role.toUpperCase()) {
      case 'ADMIN':
        return Colors.red.shade100;
      case 'DIRECTOR':
        return Colors.orange.shade100;
      case 'SUPERVISOR':
        return Colors.blue.shade100;
      default:
        return Colors.grey.shade100;
    }
  }

  Future<void> _changeRoleDialog(BuildContext context) async {
    String? selectedRole;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Change Role'),
          content: RadioGroup<String>(
            groupValue: selectedRole,
            onChanged: (val) => setState(() => selectedRole = val),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: controller.roles.map((role) {
                final name = role['name']?.toString() ?? '';
                return RadioListTile<String>(title: Text(name), value: name);
              }).toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: selectedRole != null
                  ? () => Navigator.pop(ctx, true)
                  : null,
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && selectedRole != null && context.mounted) {
      final role = controller.roles.firstWhere(
        (r) => r['name'] == selectedRole,
        orElse: () => {},
      );
      final roleId = role['id']?.toString();
      if (roleId != null) {
        final ok = await controller.changeUserRole(userId, roleId);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ok
                    ? 'Role updated'
                    : (controller.error.value ?? 'Failed to update role'),
              ),
              backgroundColor: ok ? null : Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _confirmToggleStatus(BuildContext context, bool activate) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(activate ? 'Activate User' : 'Deactivate User'),
        content: Text(
          activate
              ? 'Are you sure you want to activate "$email"?'
              : 'Are you sure you want to deactivate "$email"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(activate ? 'Activate' : 'Deactivate'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      final ok = await controller.changeUserStatus(userId, activate);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? 'User ${activate ? 'activated' : 'deactivated'}'
                  : (controller.error.value ?? 'Failed to update status'),
            ),
            backgroundColor: ok ? null : Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _confirmDelete(BuildContext context) async {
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
      final ok = await controller.deleteUser(userId);
      if (context.mounted) {
        if (ok) {
          Navigator.of(context).pop();
        }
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
}
