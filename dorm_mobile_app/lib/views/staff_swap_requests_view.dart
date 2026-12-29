import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;

import '../config/api_endpoints.dart';
import '../services/api_error_handler.dart';
import '../services/auth_session_service.dart';

class StaffSwapRequestsController extends GetxController {
  final isLoading = false.obs;
  final busyIds = <String>{}.obs;
  final requests = <Map<String, dynamic>>[].obs;

  String get _token => Get.isRegistered<AuthSessionService>()
      ? Get.find<AuthSessionService>().token.value.trim()
      : '';

  @override
  void onInit() {
    super.onInit();
    fetchPending();
  }

  Future<void> fetchPending() async {
    if (_token.isEmpty) return;
    isLoading.value = true;
    try {
      final res = await http.get(
        ApiEndpoints.swapRequests(status: 'PENDING'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      ApiErrorHandler.ensureSuccess(
        res,
        fallbackMessage: 'Failed to load swap requests',
      );

      final decoded = jsonDecode(res.body);
      final list = decoded is Map<String, dynamic>
          ? decoded['items'] ?? decoded['data']
          : decoded;
      if (list is List) {
        requests.assignAll(list.whereType<Map<String, dynamic>>().toList());
      }
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> decide(String id, String decision, {String? note}) async {
    if (_token.isEmpty) return;
    busyIds.add(id);
    busyIds.refresh();
    try {
      final res = await http.patch(
        ApiEndpoints.swapRequestDecision(id),
        headers: {
          'Authorization': 'Bearer $_token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'decision': decision,
          if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        }),
      );
      ApiErrorHandler.ensureSuccess(
        res,
        fallbackMessage: 'Swap decision failed',
      );
      requests.removeWhere((row) => row['id']?.toString() == id);
      Get.snackbar('Updated', 'Swap request marked as $decision');
    } finally {
      busyIds.remove(id);
      busyIds.refresh();
    }
  }
}

class StaffSwapRequestsView extends StatelessWidget {
  const StaffSwapRequestsView({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.put(StaffSwapRequestsController());

    return Scaffold(
      appBar: AppBar(title: const Text('Pending Room Swaps')),
      body: Obx(() {
        if (ctrl.isLoading.value && ctrl.requests.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        return RefreshIndicator(
          onRefresh: ctrl.fetchPending,
          child: ctrl.requests.isEmpty
              ? ListView(
                  children: const [
                    SizedBox(height: 120),
                    Center(child: Text('No pending room-swap requests')),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: ctrl.requests.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, index) {
                    final item = ctrl.requests[index];
                    final id = item['id']?.toString() ?? '';
                    final requester =
                        item['requesterStudentId'] ??
                        item['requester_student_id'] ??
                        'Requester';
                    final target =
                        item['targetStudentId'] ??
                        item['target_student_id'] ??
                        'Target';
                    final reason = item['reason']?.toString() ?? '';
                    final isBusy = ctrl.busyIds.contains(id);

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$requester ↔ $target',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            if (reason.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(reason),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                OutlinedButton(
                                  onPressed: isBusy
                                      ? null
                                      : () => ctrl.decide(id, 'REJECTED'),
                                  child: const Text('Reject'),
                                ),
                                const SizedBox(width: 8),
                                FilledButton(
                                  onPressed: isBusy
                                      ? null
                                      : () => ctrl.decide(id, 'APPROVED'),
                                  child: isBusy
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Text('Approve'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        );
      }),
    );
  }
}
