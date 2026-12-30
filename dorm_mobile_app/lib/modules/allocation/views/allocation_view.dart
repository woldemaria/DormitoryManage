import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../core/network/api_client.dart';
import '../controllers/allocation_management_controller.dart';
import 'allocation_home_view.dart';

/// Legacy route (`AllocationView`) — now opens the complete allocation module.
///
/// Entry point for the whole Student Allocation System: dashboard, student
/// list, automatic allocation, Excel/CSV import, manual allocation, details,
/// room availability, transfers, history, reports and settings.
class AllocationView extends StatelessWidget {
  const AllocationView({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.isRegistered<AllocationManagementController>()
        ? Get.find<AllocationManagementController>()
        : Get.put(
            AllocationManagementController(api: Get.find<ApiClient>()),
            permanent: false,
          );
    return AllocationHomeView(controller: controller);
  }
}
