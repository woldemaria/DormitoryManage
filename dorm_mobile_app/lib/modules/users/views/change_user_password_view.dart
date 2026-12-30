import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/users_controller.dart';

class ChangeUserPasswordView extends StatelessWidget {
  final UsersController controller;
  final String userId;

  const ChangeUserPasswordView({
    super.key,
    required this.controller,
    required this.userId,
  });

  @override
  Widget build(BuildContext context) {
    final passwordCtrl = TextEditingController();
    final confirmPasswordCtrl = TextEditingController();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Change Password'),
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
                  controller: passwordCtrl,
                  decoration: const InputDecoration(
                    labelText: 'New Password',
                    prefixIcon: Icon(Icons.lock),
                    border: OutlineInputBorder(),
                  ),
                  obscureText: true,
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Password is required';
                    if (v.length < 6) return 'At least 6 characters';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: confirmPasswordCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Confirm New Password',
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
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () async {
                    if (passwordCtrl.text.isEmpty ||
                        confirmPasswordCtrl.text.isEmpty) {
                      return;
                    }
                    if (passwordCtrl.text != confirmPasswordCtrl.text) {
                      return;
                    }

                    final ok = await controller.changeUserPassword(
                      userId,
                      passwordCtrl.text,
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'Password changed'
                                : (controller.error.value ??
                                      'Failed to change password'),
                          ),
                          backgroundColor: ok ? null : Colors.red,
                        ),
                      );
                      if (ok) Navigator.of(context).pop();
                    }
                  },
                  child: const Text('Change Password'),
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
