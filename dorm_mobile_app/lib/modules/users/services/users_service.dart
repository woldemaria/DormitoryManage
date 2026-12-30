import '../../../core/network/api_client.dart';

class UsersService {
  final ApiClient api;

  UsersService({required this.api});

  Future<Map<String, dynamic>> getUsers({
    int page = 1,
    int limit = 10,
    String? search,
    String? role,
    bool? isActive,
    String sortBy = 'created_at',
    String sortOrder = 'desc',
  }) async {
    final query = <String, dynamic>{
      'page': page,
      'limit': limit,
      'sortBy': sortBy,
      'sortOrder': sortOrder,
    };
    if (search != null && search.isNotEmpty) query['search'] = search;
    if (role != null && role.isNotEmpty) query['role'] = role;
    if (isActive != null) query['isActive'] = isActive ? 'true' : 'false';

    final res = await api.dio.get('/users', queryParameters: query);
    return res.data is Map ? Map<String, dynamic>.from(res.data) : {};
  }

  Future<Map<String, dynamic>> getUserById(String id) async {
    final res = await api.dio.get('/users/$id');
    return res.data is Map ? Map<String, dynamic>.from(res.data) : {};
  }

  Future<Map<String, dynamic>> createUser({
    required String email,
    required String password,
    required String roleId,
    bool isActive = true,
  }) async {
    final res = await api.dio.post(
      '/users',
      data: {
        'email': email.trim(),
        'password': password,
        'roleId': roleId,
        'isActive': isActive,
      },
    );
    return res.data is Map ? Map<String, dynamic>.from(res.data) : {};
  }

  Future<Map<String, dynamic>> updateUser(
    String id, {
    String? email,
    String? roleId,
    bool? isActive,
  }) async {
    final data = <String, dynamic>{};
    if (email != null) data['email'] = email.trim();
    if (roleId != null) data['roleId'] = roleId;
    if (isActive != null) data['isActive'] = isActive;

    final res = await api.dio.patch('/users/$id', data: data);
    return res.data is Map ? Map<String, dynamic>.from(res.data) : {};
  }

  Future<Map<String, dynamic>> updateUserRole(String id, String roleId) async {
    final res = await api.dio.patch(
      '/users/$id/role',
      data: {'roleId': roleId},
    );
    return res.data is Map ? Map<String, dynamic>.from(res.data) : {};
  }

  Future<Map<String, dynamic>> updateUserStatus(
    String id,
    bool isActive,
  ) async {
    final res = await api.dio.patch(
      '/users/$id/status',
      data: {'isActive': isActive},
    );
    return res.data is Map ? Map<String, dynamic>.from(res.data) : {};
  }

  Future<Map<String, dynamic>> changeUserPassword(
    String id,
    String password,
  ) async {
    final res = await api.dio.patch(
      '/users/$id/password',
      data: {'password': password},
    );
    return res.data is Map ? Map<String, dynamic>.from(res.data) : {};
  }

  Future<void> deleteUser(String id) async {
    await api.dio.delete('/users/$id');
  }

  Future<List<Map<String, dynamic>>> getRoles() async {
    final res = await api.dio.get('/users/roles');
    final data = res.data;
    if (data is List) {
      return List<Map<String, dynamic>>.from(
        data.map((e) => Map<String, dynamic>.from(e as Map)),
      );
    }
    return [];
  }
}
