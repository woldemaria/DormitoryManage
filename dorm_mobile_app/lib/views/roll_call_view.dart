import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/roll_call_controller.dart';

class RollCallView extends GetView<RollCallController> {
  const RollCallView({super.key});

  static const _statusOptions = ['PRESENT', 'ABSENT', 'EXCUSED'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Roll-Call Sessions'),
        actions: [
          IconButton(
            onPressed: controller.fetchOpenSessions,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Obx(() {
        if (controller.isLoading.value && controller.sessions.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }

        if (controller.sessions.isEmpty) {
          return const Center(child: Text('No open roll-call sessions.'));
        }

        return Column(
          children: [
            SizedBox(
              height: 56,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                scrollDirection: Axis.horizontal,
                itemCount: controller.sessions.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final s = controller.sessions[index];
                  final selected =
                      controller.activeSession.value?['id'] == s['id'];
                  return ChoiceChip(
                    label: Text('${s['title'] ?? 'Session ${index + 1}'}'),
                    selected: selected,
                    onSelected: (_) => controller.selectSession(s),
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: controller.roster.isEmpty
                  ? const Center(
                      child: Text(
                        'Select a session with attached student roster.',
                      ),
                    )
                  : ListView.separated(
                      itemCount: controller.roster.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final student = controller.roster[index];
                        final id =
                            '${student['studentId'] ?? student['id'] ?? index}';
                        final name = '${student['fullName'] ?? id}';
                        final avatarUrl = controller.resolveAvatarUrl(student);
                        final current = controller.statuses[id] ?? 'PRESENT';

                        return ListTile(
                          leading: CircleAvatar(
                            backgroundImage: avatarUrl != null
                                ? NetworkImage(avatarUrl)
                                : null,
                            child: avatarUrl == null
                                ? Text(
                                    name.isNotEmpty
                                        ? name[0].toUpperCase()
                                        : '?',
                                  )
                                : null,
                          ),
                          title: Text(name),
                          subtitle: Text(id),
                          trailing: SegmentedButton<String>(
                            showSelectedIcon: false,
                            segments: _statusOptions
                                .map(
                                  (st) => ButtonSegment<String>(
                                    value: st,
                                    label: Text(st.substring(0, 1)),
                                    tooltip: st,
                                  ),
                                )
                                .toList(),
                            selected: {current},
                            onSelectionChanged: (next) {
                              controller.setStatus(id, next.first);
                            },
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      }),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Obx(() {
            final busy = controller.isSubmitting.value;
            return FilledButton.icon(
              onPressed: busy || controller.activeSession.value == null
                  ? null
                  : controller.submitRollCall,
              icon: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(busy ? 'Submitting...' : 'Submit Roll Call'),
            );
          }),
        ),
      ),
    );
  }
}
