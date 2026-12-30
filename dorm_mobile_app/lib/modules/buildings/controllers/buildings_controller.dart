import 'package:dio/dio.dart';
import 'package:get/get.dart';

import '../../../core/network/api_client.dart';

class BuildingsController extends GetxController {
  final ApiClient api;
  BuildingsController({required this.api});

  final isLoading = false.obs;
  final error = RxnString();
  final genderFilter = 'ALL'.obs;
  final buildings = RxList<dynamic>();

  @override
  void onInit() {
    super.onInit();
    loadBuildings();
  }

  Future<void> loadBuildings() async {
    isLoading.value = true;
    error.value = null;
    try {
      final res = await api.dio.get('/dormitory/buildings');
      final data = res.data;
      final rows = <Map<String, dynamic>>[];

      if (data is List) {
        for (final item in data) {
          if (item is Map) {
            rows.add(_normalizeBuilding(Map<String, dynamic>.from(item)));
          }
        }
      } else if (data is Map && data['items'] is List) {
        for (final item in (data['items'] as List)) {
          if (item is Map) {
            rows.add(_normalizeBuilding(Map<String, dynamic>.from(item)));
          }
        }
      }

      buildings.assignAll(rows);
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to load buildings');
    } catch (e) {
      error.value = e.toString();
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> createBuilding({
    required String name,
    required String code,
    required String gender,
    required int floors,
    required int capacity,
  }) async {
    error.value = null;
    try {
      await api.dio.post(
        '/dormitory/buildings',
        data: {
          'name': name.trim(),
          'code': code.trim().toUpperCase(),
          'gender': gender,
        },
      );
      await loadBuildings();
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to create building');
      return false;
    }
  }

  List<dynamic> get filteredBuildings {
    if (genderFilter.value == 'ALL') return buildings;
    return buildings.where((item) {
      final row = item as Map;
      return (row['gender'] ?? '').toString().toUpperCase() ==
          genderFilter.value;
    }).toList();
  }

  Map<String, dynamic> _normalizeBuilding(Map<String, dynamic> raw) {
    int toInt(dynamic v, int fallback) =>
        v is int ? v : int.tryParse(v?.toString() ?? '') ?? fallback;

    return <String, dynamic>{
      'id': (raw['id'] ?? raw['code'] ?? '').toString(),
      'code': (raw['code'] ?? '').toString(),
      'name': (raw['name'] ?? '').toString(),
      'gender': (raw['gender'] ?? 'MIXED').toString().toUpperCase(),
      'floors': toInt(raw['floor_count'] ?? raw['floors'], 0),
      'capacity': toInt(
        raw['bed_count'] ?? raw['capacity'] ?? raw['total_beds'],
        0,
      ),
      'occupied': toInt(
        raw['occupied_bed_count'] ?? raw['occupied'] ?? raw['occupied_beds'],
        0,
      ),
    };
  }
}
