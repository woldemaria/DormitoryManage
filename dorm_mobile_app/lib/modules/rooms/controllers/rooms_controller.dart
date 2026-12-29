import 'package:dio/dio.dart';
import 'package:get/get.dart';

import '../../../core/network/api_client.dart';

class RoomsController extends GetxController {
  final ApiClient api;

  RoomsController({required this.api});

  final isLoading = false.obs;
  final isLoadingBeds = false.obs;
  final isUpdatingBed = false.obs;

  final error = RxnString();
  final statusFilter = 'ALL'.obs;

  final rooms = RxList<Map<String, dynamic>>();
  final beds = RxList<Map<String, dynamic>>();

  @override
  void onInit() {
    super.onInit();
    loadRooms();
  }

  // LOAD ROOMS
  Future<void> loadRooms() async {
    isLoading.value = true;
    error.value = null;

    try {
      final response = await api.dio.get('/dormitory/rooms');

      final rows = _extractList(response.data);

      rooms.assignAll(
        rows.whereType<Map>().map(
          (item) => _normalizeRoom(Map<String, dynamic>.from(item)),
        ),
      );

      await loadBeds();
    } on DioException catch (e) {
      error.value = _errorMessage(e, 'Failed to load rooms');
    } catch (e) {
      error.value = e.toString();
    } finally {
      isLoading.value = false;
    }
  }

  // LOAD BEDS
  Future<void> loadBeds() async {
    isLoadingBeds.value = true;

    try {
      final response = await api.dio.get('/dormitory/availability');
      final data = response.data;

      dynamic bedData;

      if (data is Map) {
        bedData = data['beds'];

        if (bedData == null && data['data'] is Map) {
          bedData = data['data']['beds'];
        }
      }

      final rows = bedData is List ? bedData : <dynamic>[];

      beds.assignAll(
        rows.whereType<Map>().map(
          (item) => _normalizeBed(Map<String, dynamic>.from(item)),
        ),
      );
    } on DioException catch (e) {
      error.value = _errorMessage(e, 'Failed to load beds');
    } catch (e) {
      error.value = e.toString();
    } finally {
      isLoadingBeds.value = false;
    }
  }

  // CREATE ROOM
  Future<bool> createRoom({
    required String floorId,
    required String roomNumber,
    required int capacity,
    String roomType = 'Standard',
  }) async {
    error.value = null;

    try {
      await api.dio.post(
        '/dormitory/rooms',
        data: {
          'floorId': floorId.trim(),
          'roomNumber': roomNumber.trim(),
          'capacity': capacity,
          'roomType': roomType,
        },
      );

      await loadRooms();
      return true;
    } on DioException catch (e) {
      error.value = _errorMessage(e, 'Failed to create room');
      return false;
    } catch (e) {
      error.value = e.toString();
      return false;
    }
  }

  // UPDATE INDIVIDUAL BED STATUS
  Future<bool> updateBedStatus(String bedId, String status) async {
    if (bedId.trim().isEmpty) {
      error.value = 'Bed ID is missing';
      return false;
    }

    const allowedStatuses = [
      'AVAILABLE',
      'OCCUPIED',
      'MAINTENANCE',
      'RESERVED',
    ];

    final normalizedStatus = status.toUpperCase();

    if (!allowedStatuses.contains(normalizedStatus)) {
      error.value = 'Invalid bed status';
      return false;
    }

    error.value = null;
    isUpdatingBed.value = true;

    try {
      await api.dio.patch(
        '/dormitory/beds/${bedId.trim()}/status',
        data: {'status': normalizedStatus},
      );

      // Refresh rooms and beds after successful update.
      await loadRooms();

      return true;
    } on DioException catch (e) {
      error.value = _errorMessage(e, 'Failed to update bed status');
      return false;
    } catch (e) {
      error.value = e.toString();
      return false;
    } finally {
      isUpdatingBed.value = false;
    }
  }

  // FILTER ROOMS
  List<Map<String, dynamic>> get filteredRooms {
    if (statusFilter.value == 'ALL') {
      return rooms.toList();
    }

    return rooms.where((room) {
      return (room['status'] ?? '').toString().toUpperCase() ==
          statusFilter.value;
    }).toList();
  }

  // NORMALIZE ROOM
  Map<String, dynamic> _normalizeRoom(Map<String, dynamic> raw) {
    return {
      'id': (raw['id'] ?? '').toString(),
      'room_number':
          (raw['room_number'] ?? raw['roomNumber'] ?? raw['number'] ?? '')
              .toString(),
      'building':
          (raw['building_name'] ??
                  raw['building_code'] ??
                  raw['building_id'] ??
                  '')
              .toString(),
      'building_id': (raw['building_id'] ?? '').toString(),
      'floor_id': (raw['floor_id'] ?? '').toString(),
      'floor_number': _toInt(raw['floor_number'], 0),
      'room_type': (raw['room_type'] ?? raw['roomType'] ?? 'Standard')
          .toString(),
      'capacity': _toInt(raw['capacity'] ?? raw['total_beds'], 0),
      'occupied_beds': _toInt(raw['occupied_beds'] ?? raw['occupiedBeds'], 0),
      'total_beds': _toInt(raw['total_beds'], 0),
      'status': (raw['status'] ?? 'AVAILABLE').toString().toUpperCase(),
    };
  }

  // NORMALIZE BED
  Map<String, dynamic> _normalizeBed(Map<String, dynamic> raw) {
    return {
      'id': (raw['id'] ?? '').toString(),
      'bed_number': (raw['bed_number'] ?? raw['bedNumber'] ?? '').toString(),
      'room_id': (raw['room_id'] ?? raw['roomId'] ?? '').toString(),
      'room_number': (raw['room_number'] ?? raw['roomNumber'] ?? '').toString(),
      'building_name': (raw['building_name'] ?? raw['buildingName'] ?? '')
          .toString(),
      'status': (raw['status'] ?? 'AVAILABLE').toString().toUpperCase(),
    };
  }

  // RESPONSE HELPERS
  List<dynamic> _extractList(dynamic data) {
    if (data is List) return data;

    if (data is Map) {
      if (data['items'] is List) return data['items'];
      if (data['data'] is List) return data['data'];
    }

    return [];
  }

  int _toInt(dynamic value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.toInt();

    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  String _errorMessage(DioException exception, String fallback) {
    final body = exception.response?.data;

    if (body is Map && body['message'] != null) {
      final message = body['message'];

      if (message is List) {
        return message.join(', ');
      }

      return message.toString();
    }

    return exception.message ?? fallback;
  }
}
