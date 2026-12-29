import 'package:get/get.dart';

import '../controllers/student_dashboard_controller.dart';
import '../views/student_dashboard_view.dart';

abstract class AppRoutes {
  static const studentDashboard = '/student/dashboard';
}

class StudentDashboardBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut<StudentDashboardController>(
      StudentDashboardController.new,
    );
  }
}

class AppPages {
  static final pages = <GetPage<dynamic>>[
    GetPage<dynamic>(
      name: AppRoutes.studentDashboard,
      page: StudentDashboardView.new,
      binding: StudentDashboardBinding(),
    ),
  ];
}
