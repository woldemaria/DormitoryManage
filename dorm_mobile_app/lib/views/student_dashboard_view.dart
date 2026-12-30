import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';

import '../controllers/student_dashboard_controller.dart';

class StudentAvatar extends StatelessWidget {
  const StudentAvatar({
    super.key,
    required this.photoUrl,
    required this.fallbackText,
    this.radius = 40,
  });

  final String? photoUrl;
  final String fallbackText;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: radius,
      backgroundImage: photoUrl != null ? NetworkImage(photoUrl!) : null,
      child: photoUrl == null
          ? Text(
              fallbackText.isNotEmpty ? fallbackText[0].toUpperCase() : '?',
              style: Theme.of(context).textTheme.titleLarge,
            )
          : null,
    );
  }
}

class StudentDashboardView extends GetView<StudentDashboardController> {
  const StudentDashboardView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Student Dashboard')),
      body: RefreshIndicator(
        onRefresh: controller.fetchMe,
        child: Obx(() {
          final user = controller.me.value;
          final student = user?['student'] as Map<String, dynamic>?;
          final name = (student?['fullName'] as String?) ?? 'Student';

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  StudentAvatar(
                    photoUrl: controller.resolvedPhotoUrl,
                    fallbackText: name,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text((student?['studentId'] as String?) ?? ''),
                      ],
                    ),
                  ),
                  Obx(
                    () => FilledButton.tonalIcon(
                      onPressed: controller.isUploadingPhoto.value
                          ? null
                          : () => controller.pickAndUploadMyPhoto(
                              source: ImageSource.gallery,
                            ),
                      icon: const Icon(Icons.photo_camera),
                      label: Text(
                        controller.isUploadingPhoto.value
                            ? 'Uploading...'
                            : 'Change Photo',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              if (user == null)
                const Center(child: CircularProgressIndicator())
              else
                ListTile(
                  leading: const Icon(Icons.badge_outlined),
                  title: const Text('Department'),
                  subtitle: Text(
                    (student?['department'] as String?) ?? 'Unassigned',
                  ),
                ),
            ],
          );
        }),
      ),
    );
  }
}
