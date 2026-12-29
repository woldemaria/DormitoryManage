import 'package:get/get.dart';

import '../controllers/roll_call_controller.dart';
import '../services/auth_session_service.dart';
import '../views/roll_call_view.dart';

class RollCallBinding extends Bindings {
  @override
  void dependencies() {
    if (!Get.isRegistered<AuthSessionService>()) {
      Get.put<AuthSessionService>(AuthSessionService(), permanent: true);
    }
    Get.lazyPut<RollCallController>(() => RollCallController());
  }
}

class RollCallRoutes {
  static const String rollCall = '/staff/roll-call';

  static GetPage<dynamic> page() {
    return GetPage<dynamic>(
      name: rollCall,
      page: () => const RollCallView(),
      binding: RollCallBinding(),
    );
  }
}
