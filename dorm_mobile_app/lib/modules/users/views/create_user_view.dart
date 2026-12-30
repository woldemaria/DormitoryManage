import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/users_controller.dart';

class CreateUserView extends StatelessWidget {
  final UsersController controller;

  const CreateUserView({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final emailCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();
    final confirmPasswordCtrl = TextEditingController();
    String? selectedRoleId;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create User'),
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
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Email is required';
                    }
                    if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$')
                        .hasMatch(v.trim())) {
                      return 'Invalid email';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: passwordCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Password',
                    prefixIcon: Icon(Icons.lock),
                    border: OutlineInputBorder(),
                  ),
                  obscureText: true,
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Password is required';
                    if (v.length < 6) {
                      return 'Password must be at least 6 characters';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: confirmPasswordCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Confirm Password',
                    prefixIcon: Icon(Icons.lock_outline),
                    border: OutlineInputBorder(),
                  ),
                  obscureText: true,
                  validator: (v) {
                    if (v == null || v.isEmpty) {
                      return 'Confirm password is required';
                    }
                    if (v != passwordCtrl.text) return 'Passwords do not match';
                    return null;
                  },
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
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Please select a role';
                      return null;
                    },
                  );
                }),
                const SizedBox(height: 16),
                SwitchListTile(
                  title: const Text('Account Active'),
                  subtitle: const Text('Allow the user to sign in'),
                  value: true,
                  onChanged: (_) {},
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: controller.roles.isEmpty || selectedRoleId == null
                      ? null
                      : () async {
                          if (emailCtrl.text.trim().isEmpty ||
                              passwordCtrl.text.isEmpty ||
                              confirmPasswordCtrl.text.isEmpty ||
                              selectedRoleId == null) {
                            return;
                          }
                          if (passwordCtrl.text != confirmPasswordCtrl.text) {
                            return;
                          }

                          final ok = await controller.createUser(
                            email: emailCtrl.text,
                            password: passwordCtrl.text,
                            roleId: selectedRoleId!,
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  ok
                                      ? 'User created'
                                      : (controller.error.value ??
                                            'Failed to create user'),
                                ),
                                backgroundColor: ok ? null : Colors.red,
                              ),
                            );
                            if (ok) Navigator.of(context).pop();
                          }
                        },
                  child: const Text('Create User'),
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
