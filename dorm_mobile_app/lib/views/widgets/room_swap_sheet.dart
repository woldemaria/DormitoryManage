import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;

import '../../config/api_config.dart';
import '../../services/api_error_handler.dart';

import '../../services/auth_session_service.dart';

class RoomSwapSheet extends StatefulWidget {
  const RoomSwapSheet({super.key});

  static Future<void> open() {
    return Get.bottomSheet<void>(
      const RoomSwapSheet(),
      isScrollControlled: true,
      backgroundColor: Get.theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    );
  }

  @override
  State<RoomSwapSheet> createState() => _RoomSwapSheetState();
}

class _RoomSwapSheetState extends State<RoomSwapSheet> {
  final _formKey = GlobalKey<FormState>();
  final _targetStudentIdController = TextEditingController();
  final _reasonController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _targetStudentIdController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submitSwap() async {
    if (!_formKey.currentState!.validate()) return;

    final token = Get.isRegistered<AuthSessionService>()
        ? Get.find<AuthSessionService>().token.value.trim()
        : '';
    if (token.isEmpty) {
      Get.snackbar('Auth required', 'Missing bearer token');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/allocations/swap-requests');
      final res = await http.post(
        uri,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'targetStudentId': _targetStudentIdController.text.trim(),
          'reason': _reasonController.text.trim(),
        }),
      );

      ApiErrorHandler.ensureSuccess(
        res,
        fallbackMessage: 'Could not submit room swap request',
      );

      Get.back<void>();
      Get.snackbar(
        'Swap requested',
        'Sent to ${_targetStudentIdController.text.trim()} for review',
      );
    } catch (e) {
      Get.snackbar('Swap request failed', e.toString());
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomInset),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                'Request Mutual Room Swap',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Swaps must stay within the same gender block and campus rules.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _targetStudentIdController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Target Student ID',
                  hintText: 'e.g. WDU/0942/16',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Enter a student ID'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _reasonController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Reason',
                  hintText: 'Department study group, ground-floor access, etc.',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter a reason' : null,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isSubmitting ? null : () => Get.back<void>(),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _isSubmitting ? null : _submitSwap,
                      icon: _isSubmitting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.swap_horiz),
                      label: Text(_isSubmitting ? 'Sending...' : 'Submit Swap'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
