import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/announcements_controller.dart';

class AnnouncementsView extends StatelessWidget {
  final AnnouncementsController controller;

  const AnnouncementsView({super.key, required this.controller});

  Future<void> _openCreateDialog(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    String audience = 'ALL';
    String priority = 'NORMAL';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('New Announcement'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                TextField(
                  controller: bodyCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Message'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: audience,
                  decoration: const InputDecoration(labelText: 'Audience'),
                  items: const [
                    DropdownMenuItem(
                      value: 'ALL',
                      child: Text('All Residents'),
                    ),
                    DropdownMenuItem(value: 'MALE', child: Text('Male Wings')),
                    DropdownMenuItem(
                      value: 'FEMALE',
                      child: Text('Female Wings'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => audience = v);
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: priority,
                  decoration: const InputDecoration(labelText: 'Priority'),
                  items: const [
                    DropdownMenuItem(value: 'NORMAL', child: Text('Normal')),
                    DropdownMenuItem(value: 'URGENT', child: Text('Urgent')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => priority = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Publish'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || titleCtrl.text.trim().isEmpty) return;

    final ok = await controller.publishAnnouncement(
      title: titleCtrl.text,
      body: bodyCtrl.text,
      audience: audience,
      priority: priority,
    );

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Announcement published'
              : (controller.error.value ?? 'Failed to publish'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Announcements'),
        actions: [
          IconButton(
            onPressed: controller.loadAnnouncements,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCreateDialog(context),
        icon: const Icon(Icons.campaign),
        label: const Text('Post Notice'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: Obx(
              () => Wrap(
                spacing: 8,
                children: [
                  for (final f in const ['ALL', 'MALE', 'FEMALE'])
                    ChoiceChip(
                      label: Text(f),
                      selected: controller.audienceFilter.value == f,
                      onSelected: (_) => controller.audienceFilter.value = f,
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Obx(() {
              if (controller.isLoading.value) {
                return const Center(child: CircularProgressIndicator());
              }
              if (controller.error.value != null &&
                  controller.announcements.isEmpty) {
                return Center(child: Text(controller.error.value!));
              }
              final items = controller.filteredAnnouncements;
              if (items.isEmpty) {
                return const Center(child: Text('No announcements yet'));
              }
              return RefreshIndicator(
                onRefresh: controller.loadAnnouncements,
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final row = items[i] as Map;
                    final title = (row['title'] ?? '').toString();
                    final body = (row['body'] ?? '').toString();
                    final audience = (row['audience'] ?? 'ALL').toString();
                    final priority = (row['priority'] ?? 'NORMAL').toString();
                    final date = (row['created_at'] ?? '').toString();

                    return Card(
                      child: ListTile(
                        leading: Icon(
                          priority == 'URGENT'
                              ? Icons.priority_high
                              : Icons.campaign_outlined,
                        ),
                        title: Text(title),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (body.isNotEmpty) Text(body),
                            const SizedBox(height: 4),
                            Text(
                              '$audience • $priority${date.isEmpty ? '' : ' • $date'}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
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
