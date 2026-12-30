import 'package:get/get.dart';

import '../services/users_service.dart';

class UsersController extends GetxController {
  final UsersService usersService;

  UsersController({required this.usersService});

  final isLoading = false.obs;
  final isSaving = false.obs;
  final error = RxnString();
  final searchQuery = ''.obs;
  final selectedRole = ''.obs;
  final selectedStatus = ''.obs;
  final users = RxList<Map<String, dynamic>>([]);
  final roles = RxList<Map<String, dynamic>>([]);

  @override
  void onInit() {
    super.onInit();
    loadUsers();
    loadRoles();
  }

  Future<void> loadUsers({bool refresh = false}) async {
    if (isLoading.value) return;
    if (refresh) {
      users.clear();
    }

    isLoading.value = true;
    error.value = null;

    try {
      final data = await usersService.getUsers(
        page: 1,
        limit: 10,
        search: searchQuery.value.isEmpty ? null : searchQuery.value.trim(),
        role: selectedRole.value.isEmpty ? null : selectedRole.value,
        isActive: selectedStatus.value.isEmpty
            ? null
            : selectedStatus.value == 'true',
      );

      final list = (data['users'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      if (refresh) {
        users.assignAll(list);
      } else {
        users.addAll(list);
      }
    } on Exception catch (e) {
      error.value = e.toString();
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> refreshUsers() async {
    await loadUsers(refresh: true);
  }

  Future<void> loadRoles() async {
    try {
      final roleList = await usersService.getRoles();
      roles.assignAll(roleList);
    } catch (_) {
      roles.assignAll([]);
    }
  }

  void setSearch(String query) {
    searchQuery.value = query;
  }

  void setRoleFilter(String? role) {
    selectedRole.value = role ?? '';
  }

  void setStatusFilter(String? status) {
    selectedStatus.value = status ?? '';
  }

  Future<bool> createUser({
    required String email,
    required String password,
    required String roleId,
    bool isActive = true,
  }) async {
    isSaving.value = true;
    error.value = null;
    try {
      await usersService.createUser(
        email: email,
        password: password,
        roleId: roleId,
        isActive: isActive,
      );
      await refreshUsers();
      return true;
    } on Exception catch (e) {
      error.value = e.toString();
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<bool> updateUser(
    String id, {
    String? email,
    String? roleId,
    bool? isActive,
  }) async {
    isSaving.value = true;
    error.value = null;
    try {
      await usersService.updateUser(
        id,
        email: email,
        roleId: roleId,
        isActive: isActive,
      );
      await refreshUsers();
      return true;
    } on Exception catch (e) {
      error.value = e.toString();
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<bool> changeUserRole(String id, String roleId) async {
    isSaving.value = true;
    error.value = null;
    try {
      await usersService.updateUserRole(id, roleId);
      await refreshUsers();
      return true;
    } on Exception catch (e) {
      error.value = e.toString();
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<bool> changeUserStatus(String id, bool isActive) async {
    isSaving.value = true;
    error.value = null;
    try {
      await usersService.updateUserStatus(id, isActive);
      await refreshUsers();
      return true;
    } on Exception catch (e) {
      error.value = e.toString();
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<bool> changeUserPassword(String id, String password) async {
    isSaving.value = true;
    error.value = null;
    try {
      await usersService.changeUserPassword(id, password);
      return true;
    } on Exception catch (e) {
      error.value = e.toString();
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<bool> deleteUser(String id) async {
    isSaving.value = true;
    error.value = null;
    try {
      await usersService.deleteUser(id);
      await refreshUsers();
      return true;
    } on Exception catch (e) {
      error.value = e.toString();
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Map<String, dynamic>? findUserById(String id) {
    try {
      return users.firstWhere((u) => u['id'].toString() == id);
    } catch (_) {
      return null;
    }
  }

  int get activeCount => users.where((u) => u['isActive'] == true).length;
  int get inactiveCount => users.where((u) => u['isActive'] == false).length;
  int get adminCount =>
      users.where((u) => u['role'].toString().toUpperCase() == 'ADMIN').length;
  int get otherCount => users.length - adminCount;
}
