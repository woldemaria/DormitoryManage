import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/users_controller.dart';

class EditUserView extends StatelessWidget {
  final UsersController controller;
  final String userId;

  const EditUserView({
    super.key,
    required this.controller,
    required this.userId,
  });

  Map<String, dynamic>? get user => controller.findUserById(userId);

  @override
  Widget build(BuildContext context) {
    final u = user;
    if (u == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Edit User')),
        body: const Center(child: Text('User not found')),
      );
    }

    final emailCtrl = TextEditingController(text: u['email']?.toString() ?? '');
    String? selectedRoleId = u['role_id']?.toString();
    bool isActive = u['isActive'] == true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit User'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Obx(() {
        if (controller.isSaving.value) {
          return const Center(child: CircularProgressIndicator());
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: emailCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    prefixIcon: Icon(Icons.email),
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 16),
                Obx(() {
                  return DropdownButtonFormField<String>(
                    initialValue: selectedRoleId,
                    decoration: const InputDecoration(
                      labelText: 'Role',
                      border: OutlineInputBorder(),
                    ),
                    items: controller.roles.map((role) {
                      return DropdownMenuItem<String>(
                        value: role['id']?.toString(),
                        child: Text(role['name']?.toString() ?? ''),
                      );
                    }).toList(),
                    onChanged: (val) => selectedRoleId = val,
                  );
                }),
                const SizedBox(height: 16),
                SwitchListTile(
                  title: Text(isActive ? 'Account Active' : 'Account Inactive'),
                  subtitle: Text(
                    isActive ? 'User can sign in' : 'User cannot sign in',
                  ),
                  value: isActive,
                  onChanged: (val) async {
                    final ok = await controller.changeUserStatus(userId, val);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'Status updated'
                                : (controller.error.value ??
                                      'Failed to update status'),
                          ),
                          backgroundColor: ok ? null : Colors.red,
                        ),
                      );
                    }
                  },
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () async {
                    final email = emailCtrl.text.trim();
                    if (email.isEmpty) return;

                    final ok = await controller.updateUser(
                      userId,
                      email: email,
                      roleId: selectedRoleId,
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'User updated'
                                : (controller.error.value ??
                                      'Failed to update user'),
                          ),
                          backgroundColor: ok ? null : Colors.red,
                        ),
                      );
                      if (ok) Navigator.of(context).pop();
                    }
                  },
                  child: const Text('Save Changes'),
                ),
                if (controller.error.value != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    controller.error.value!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ],
              ],
            ),
          ),
        );
      }),
    );
  }
}
