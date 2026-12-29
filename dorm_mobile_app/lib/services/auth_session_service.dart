import 'package:get/get.dart';

class AuthSessionService extends GetxService {
  final RxString token = ''.obs;
  final RxString role = ''.obs;

  void setSession({required String accessToken, String userRole = ''}) {
    token.value = accessToken;
    role.value = userRole;
  }

  void clear() {
    token.value = '';
    role.value = '';
  }
}
