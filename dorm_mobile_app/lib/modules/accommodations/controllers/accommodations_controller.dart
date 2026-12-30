import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:get/get.dart';

import '../../../core/network/api_client.dart';

/// Normalizes a backend row into a safe int.
int _intOf(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? fallback;
}

double _doubleOf(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString() ?? '') ?? 0;
}

String _str(dynamic v, [String fallback = '']) =>
    v == null ? fallback : v.toString();

class BuildingItem {
  final String id;
  final String name;
  final String code;
  final String? campus;
  final String buildingType;
  final String gender;
  final int numberOfFloors;
  final int floorCount;
  final int roomCount;
  final int totalBeds;
  final int occupiedBeds;
  final int availableBeds;
  final int reservedBeds;
  final int maintenanceBeds;
  final double occupancyPercentage;
  final String status;
  final bool isAccessible;
  final String? description;
  final String? imageUrl;
  final String? supervisorId;
  final String? supervisorEmail;

  const BuildingItem({
    required this.id,
    required this.name,
    required this.code,
    this.campus,
    required this.buildingType,
    required this.gender,
    required this.numberOfFloors,
    required this.floorCount,
    required this.roomCount,
    required this.totalBeds,
    required this.occupiedBeds,
    required this.availableBeds,
    required this.reservedBeds,
    required this.maintenanceBeds,
    required this.occupancyPercentage,
    required this.status,
    required this.isAccessible,
    this.description,
    this.imageUrl,
    this.supervisorId,
    this.supervisorEmail,
  });

  int get availableCapacity => (totalBeds - occupiedBeds).clamp(0, totalBeds);

  factory BuildingItem.fromJson(Map<String, dynamic> j) {
    return BuildingItem(
      id: _str(j['id']),
      name: _str(j['name']),
      code: _str(j['code']),
      campus: j['campus']?.toString(),
      buildingType: _str(j['buildingType'], 'DORMITORY'),
      gender: _str(j['gender'], 'MIXED'),
      numberOfFloors: _intOf(j['numberOfFloors'] ?? j['floorCount']),
      floorCount: _intOf(j['floorCount']),
      roomCount: _intOf(j['roomCount']),
      totalBeds: _intOf(j['totalBeds']),
      occupiedBeds: _intOf(j['occupiedBeds']),
      availableBeds: _intOf(j['availableBeds']),
      reservedBeds: _intOf(j['reservedBeds']),
      maintenanceBeds: _intOf(j['maintenanceBeds']),
      occupancyPercentage: _doubleOf(j['occupancyPercentage']),
      status: _str(j['status'], 'ACTIVE'),
      isAccessible: j['isAccessible'] == true,
      description: j['description']?.toString(),
      imageUrl: j['imageUrl']?.toString(),
      supervisorId: j['supervisorId']?.toString(),
      supervisorEmail: j['supervisorEmail']?.toString(),
    );
  }
}

class FloorItem {
  final String id;
  final String buildingId;
  final String buildingCode;
  final String buildingName;
  final int number;
  final String? name;
  final String status;
  final int roomCount;
  final int totalBeds;
  final int occupiedBeds;
  final int availableBeds;
  final int maintenanceBeds;
  final double occupancyPercentage;

  const FloorItem({
    required this.id,
    required this.buildingId,
    required this.buildingCode,
    required this.buildingName,
    required this.number,
    this.name,
    required this.status,
    required this.roomCount,
    required this.totalBeds,
    required this.occupiedBeds,
    required this.availableBeds,
    required this.maintenanceBeds,
    required this.occupancyPercentage,
  });

  factory FloorItem.fromJson(Map<String, dynamic> j) {
    return FloorItem(
      id: _str(j['id']),
      buildingId: _str(j['buildingId']),
      buildingCode: _str(j['buildingCode']),
      buildingName: _str(j['buildingName']),
      number: _intOf(j['number']),
      name: j['name']?.toString(),
      status: _str(j['status'], 'ACTIVE'),
      roomCount: _intOf(j['roomCount']),
      totalBeds: _intOf(j['totalBeds']),
      occupiedBeds: _intOf(j['occupiedBeds']),
      availableBeds: _intOf(j['availableBeds']),
      maintenanceBeds: _intOf(j['maintenanceBeds']),
      occupancyPercentage: _doubleOf(j['occupancyPercentage']),
    );
  }
}

class RoomItem {
  final String id;
  final String roomNumber;
  final String? name;
  final String roomType;
  final int capacity;
  final String floorId;
  final int floorNumber;
  final String? floorName;
  final String buildingId;
  final String buildingName;
  final String buildingCode;
  final String? genderRestriction;
  final String? description;
  final String? imageUrl;
  final bool isAccessible;
  final String? specialNeeds;
  final int totalBeds;
  final int occupiedBeds;
  final int availableBeds;
  final int reservedBeds;
  final int maintenanceBeds;
  final double occupancyPercentage;
  final String status;

  const RoomItem({
    required this.id,
    required this.roomNumber,
    this.name,
    required this.roomType,
    required this.capacity,
    required this.floorId,
    required this.floorNumber,
    this.floorName,
    required this.buildingId,
    required this.buildingName,
    required this.buildingCode,
    this.genderRestriction,
    this.description,
    this.imageUrl,
    required this.isAccessible,
    this.specialNeeds,
    required this.totalBeds,
    required this.occupiedBeds,
    required this.availableBeds,
    required this.reservedBeds,
    required this.maintenanceBeds,
    required this.occupancyPercentage,
    required this.status,
  });

  factory RoomItem.fromJson(Map<String, dynamic> j) {
    return RoomItem(
      id: _str(j['id']),
      roomNumber: _str(j['roomNumber'] ?? j['room_number']),
      name: j['name']?.toString(),
      roomType: _str(j['roomType'] ?? j['room_type'], 'STANDARD'),
      capacity: _intOf(j['capacity']),
      floorId: _str(j['floorId'] ?? j['floor_id']),
      floorNumber: _intOf(j['floorNumber'] ?? j['floor_number']),
      floorName: j['floorName']?.toString(),
      buildingId: _str(j['buildingId'] ?? j['building_id']),
      buildingName: _str(j['buildingName'] ?? j['building_name']),
      buildingCode: _str(j['buildingCode'] ?? j['building_code']),
      genderRestriction: j['genderRestriction']?.toString(),
      description: j['description']?.toString(),
      imageUrl: j['imageUrl']?.toString(),
      isAccessible: j['isAccessible'] == true,
      specialNeeds: j['specialNeeds']?.toString(),
      totalBeds: _intOf(j['totalBeds']),
      occupiedBeds: _intOf(j['occupiedBeds']),
      availableBeds: _intOf(j['availableBeds']),
      reservedBeds: _intOf(j['reservedBeds']),
      maintenanceBeds: _intOf(j['maintenanceBeds']),
      occupancyPercentage: _doubleOf(j['occupancyPercentage']),
      status: _str(j['status'], 'AVAILABLE'),
    );
  }
}

class BedItem {
  final String id;
  final String bedNumber;
  final String status;
  final String bedType;
  final bool isAccessible;
  final String maintenanceStatus;
  final String? maintenanceNotes;
  final String? notes;
  final String roomId;
  final String roomNumber;
  final String roomType;
  final String floorId;
  final int floorNumber;
  final String buildingId;
  final String buildingCode;
  final String buildingName;
  final String? allocationId;
  final String? allocatedAt;
  final String? allocationStatus;
  final String? studentDbId;
  final String? studentCode;
  final String? studentName;

  const BedItem({
    required this.id,
    required this.bedNumber,
    required this.status,
    required this.bedType,
    required this.isAccessible,
    required this.maintenanceStatus,
    this.maintenanceNotes,
    this.notes,
    required this.roomId,
    required this.roomNumber,
    required this.roomType,
    required this.floorId,
    required this.floorNumber,
    required this.buildingId,
    required this.buildingCode,
    required this.buildingName,
    this.allocationId,
    this.allocatedAt,
    this.allocationStatus,
    this.studentDbId,
    this.studentCode,
    this.studentName,
  });

  factory BedItem.fromJson(Map<String, dynamic> j) {
    return BedItem(
      id: _str(j['id']),
      bedNumber: _str(j['bedNumber'] ?? j['bed_number']),
      status: _str(j['status'], 'AVAILABLE'),
      bedType: _str(j['bedType'] ?? j['bed_type'], 'STANDARD'),
      isAccessible: j['isAccessible'] == true,
      maintenanceStatus: _str(
        j['maintenanceStatus'] ?? j['maintenance_status'],
        'NONE',
      ),
      maintenanceNotes: j['maintenanceNotes']?.toString(),
      notes: j['notes']?.toString(),
      roomId: _str(j['roomId'] ?? j['room_id']),
      roomNumber: _str(j['roomNumber'] ?? j['room_number']),
      roomType: _str(j['roomType'] ?? j['room_type']),
      floorId: _str(j['floorId'] ?? j['floor_id']),
      floorNumber: _intOf(j['floorNumber'] ?? j['floor_number']),
      buildingId: _str(j['buildingId'] ?? j['building_id']),
      buildingCode: _str(j['buildingCode'] ?? j['building_code']),
      buildingName: _str(j['buildingName'] ?? j['building_name']),
      allocationId: j['allocationId']?.toString(),
      allocatedAt: j['allocatedAt']?.toString(),
      allocationStatus: j['allocationStatus']?.toString(),
      studentDbId: j['studentDbId']?.toString(),
      studentCode: j['studentCode']?.toString(),
      studentName: j['studentName']?.toString(),
    );
  }
}

class AssetItem {
  final String id;
  final String assetName;
  final String assetCode;
  final String category;
  final String? categoryName;
  final String? assetType;
  final String? buildingId;
  final String? buildingName;
  final String? buildingCode;
  final String? floorNumber;
  final String? roomId;
  final String? roomNumber;
  final int quantity;
  final String condition;
  final String? purchaseDate;
  final double? purchasePrice;
  final String? supplier;
  final String? warrantyInformation;
  final String? description;
  final String? imageUrl;
  final String status;
  final String location;

  const AssetItem({
    required this.id,
    required this.assetName,
    required this.assetCode,
    required this.category,
    this.categoryName,
    this.assetType,
    this.buildingId,
    this.buildingName,
    this.buildingCode,
    this.floorNumber,
    this.roomId,
    this.roomNumber,
    required this.quantity,
    required this.condition,
    this.purchaseDate,
    this.purchasePrice,
    this.supplier,
    this.warrantyInformation,
    this.description,
    this.imageUrl,
    required this.status,
    required this.location,
  });

  factory AssetItem.fromJson(Map<String, dynamic> j) {
    return AssetItem(
      id: _str(j['id']),
      assetName: _str(j['assetName']),
      assetCode: _str(j['assetCode']),
      category: _str(j['category']),
      categoryName: j['categoryName']?.toString(),
      assetType: j['assetType']?.toString(),
      buildingId: j['buildingId']?.toString(),
      buildingName: j['buildingName']?.toString(),
      buildingCode: j['buildingCode']?.toString(),
      floorNumber: j['floorNumber']?.toString(),
      roomId: j['roomId']?.toString(),
      roomNumber: j['roomNumber']?.toString(),
      quantity: _intOf(j['quantity'], 1),
      condition: _str(j['condition'], 'GOOD'),
      purchaseDate: j['purchaseDate']?.toString(),
      purchasePrice: j['purchasePrice'] == null
          ? null
          : _doubleOf(j['purchasePrice']),
      supplier: j['supplier']?.toString(),
      warrantyInformation: j['warrantyInformation']?.toString(),
      description: j['description']?.toString(),
      imageUrl: j['imageUrl']?.toString(),
      status: _str(j['status'], 'ACTIVE'),
      location: _str(j['location'], 'Unassigned'),
    );
  }
}

class MaintenanceItem {
  final String id;
  final String? buildingId;
  final String? buildingCode;
  final String? roomNumber;
  final String? bedNumber;
  final String? assetName;
  final String title;
  final String category;
  final String priority;
  final String description;
  final String status;
  final String? technicianName;
  final double? estimatedCost;
  final double? actualCost;
  final String? repairDescription;
  final String? maintenanceDate;
  final String? beforeImageUrl;
  final String? afterImageUrl;
  final String? rejectionReason;
  final String? createdAt;
  final String? completedAt;

  const MaintenanceItem({
    required this.id,
    this.buildingId,
    this.buildingCode,
    this.roomNumber,
    this.bedNumber,
    this.assetName,
    required this.title,
    required this.category,
    required this.priority,
    required this.description,
    required this.status,
    this.technicianName,
    this.estimatedCost,
    this.actualCost,
    this.repairDescription,
    this.maintenanceDate,
    this.beforeImageUrl,
    this.afterImageUrl,
    this.rejectionReason,
    this.createdAt,
    this.completedAt,
  });

  factory MaintenanceItem.fromJson(Map<String, dynamic> j) {
    return MaintenanceItem(
      id: _str(j['id']),
      buildingId: j['buildingId']?.toString(),
      buildingCode: j['buildingCode']?.toString(),
      roomNumber: j['roomNumber']?.toString(),
      bedNumber: j['bedNumber']?.toString(),
      assetName: j['assetName']?.toString(),
      title: _str(j['title'] ?? j['description'], 'Maintenance'),
      category: _str(j['category'], 'GENERAL'),
      priority: _str(j['priority'], 'MEDIUM'),
      description: _str(j['description']),
      status: _str(j['status'], 'REPORTED'),
      technicianName: j['technicianName']?.toString(),
      estimatedCost: j['estimatedCost'] == null
          ? null
          : _doubleOf(j['estimatedCost']),
      actualCost: j['actualCost'] == null ? null : _doubleOf(j['actualCost']),
      repairDescription: j['repairDescription']?.toString(),
      maintenanceDate: j['maintenanceDate']?.toString(),
      beforeImageUrl: j['beforeImageUrl']?.toString(),
      afterImageUrl: j['afterImageUrl']?.toString(),
      rejectionReason: j['rejectionReason']?.toString(),
      createdAt: j['createdAt']?.toString(),
      completedAt: j['completedAt']?.toString(),
    );
  }
}

class OccupancySummary {
  final int totalBuildings;
  final int totalRooms;
  final int totalBeds;
  final int occupiedBeds;
  final int availableBeds;
  final int reservedBeds;
  final int maintenanceBeds;
  final double occupancyPercentage;

  const OccupancySummary({
    required this.totalBuildings,
    required this.totalRooms,
    required this.totalBeds,
    required this.occupiedBeds,
    required this.availableBeds,
    required this.reservedBeds,
    required this.maintenanceBeds,
    required this.occupancyPercentage,
  });

  factory OccupancySummary.fromJson(Map<String, dynamic> j) => OccupancySummary(
    totalBuildings: _intOf(j['totalBuildings']),
    totalRooms: _intOf(j['totalRooms']),
    totalBeds: _intOf(j['totalBeds']),
    occupiedBeds: _intOf(j['occupiedBeds']),
    availableBeds: _intOf(j['availableBeds']),
    reservedBeds: _intOf(j['reservedBeds']),
    maintenanceBeds: _intOf(j['maintenanceBeds']),
    occupancyPercentage: _doubleOf(j['occupancyPercentage']),
  );
}

/// Handles every accommodation (building/floor/room/bed/asset/maintenance)
/// screen against the real NestJS backend.
class AccommodationsController extends GetxController {
  final ApiClient api;
  AccommodationsController({required this.api});

  // Building state
  final isLoadingBuildings = false.obs;
  final buildingsError = RxnString();
  final buildings = <BuildingItem>[].obs;
  final buildingsTotal = 0.obs;
  final buildingSearch = ''.obs;
  final buildingStatusFilter = RxnString();
  final buildingGenderFilter = RxnString();
  final buildingCampusFilter = RxnString();

  // Room state
  final isLoadingRooms = false.obs;
  final roomsError = RxnString();
  final rooms = <RoomItem>[].obs;
  final roomsTotal = 0.obs;
  final roomSearch = ''.obs;
  final roomBuildingFilter = RxnString();
  final roomFloorFilter = RxnString();
  final roomStatusFilter = RxnString();
  final roomGenderFilter = RxnString();

  // Bed state
  final isLoadingBeds = false.obs;
  final bedsError = RxnString();
  final beds = <BedItem>[].obs;
  final bedsTotal = 0.obs;
  final bedStatusFilter = RxnString();

  // Asset state
  final isLoadingAssets = false.obs;
  final assetsError = RxnString();
  final assets = <AssetItem>[].obs;
  final assetsTotal = 0.obs;
  final assetSearch = ''.obs;
  final assetCategoryFilter = RxnString();
  final assetConditionFilter = RxnString();
  final assetStatusFilter = RxnString();
  final assetStats = Rxn<Map<String, dynamic>>();

  // Maintenance state
  final isLoadingMaintenance = false.obs;
  final maintenanceError = RxnString();
  final maintenance = <MaintenanceItem>[].obs;
  final maintenanceTotal = 0.obs;
  final maintenanceStatusFilter = RxnString();
  final maintenancePriorityFilter = RxnString();
  final maintenanceSearch = ''.obs;
  final maintenanceStats = Rxn<Map<String, dynamic>>();

  // Occupancy report
  final isLoadingOccupancy = false.obs;
  final occupancyError = RxnString();
  final occupancySummary = Rxn<OccupancySummary>();
  final occupancyBuildings = <BuildingItem>[].obs;

  // Generic action state
  final isSaving = false.obs;
  final actionError = RxnString();

  // ---------------------------------------------------------------------
  // Buildings
  // ---------------------------------------------------------------------
  Future<void> loadBuildings({int page = 1}) async {
    isLoadingBuildings.value = true;
    buildingsError.value = null;
    try {
      final query = <String, dynamic>{'page': page, 'limit': 50};
      if (buildingSearch.value.trim().isNotEmpty) {
        query['search'] = buildingSearch.value.trim();
      }
      if (buildingStatusFilter.value != null &&
          buildingStatusFilter.value!.isNotEmpty) {
        query['status'] = buildingStatusFilter.value!;
      }
      if (buildingGenderFilter.value != null &&
          buildingGenderFilter.value!.isNotEmpty) {
        query['gender'] = buildingGenderFilter.value!;
      }
      if (buildingCampusFilter.value != null &&
          buildingCampusFilter.value!.isNotEmpty) {
        query['campus'] = buildingCampusFilter.value!;
      }
      final res = await api.dio.get(
        '/accommodations/buildings',
        queryParameters: query,
      );
      final data = Map<String, dynamic>.from(res.data as Map);
      final items = (data['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => BuildingItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      buildings.assignAll(items);
      buildingsTotal.value = _intOf(data['total'], items.length);
    } on DioException catch (e) {
      buildingsError.value = _messageOf(e, 'Failed to load buildings');
    } catch (e) {
      buildingsError.value = e.toString();
    } finally {
      isLoadingBuildings.value = false;
    }
  }

  Future<Map<String, dynamic>?> createBuilding({
    required String name,
    required String code,
    String? campus,
    String buildingType = 'DORMITORY',
    String gender = 'MIXED',
    int? numberOfFloors,
    String? description,
    String status = 'ACTIVE',
    String? supervisorId,
  }) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      final res = await api.dio.post(
        '/accommodations/buildings',
        data: {
          'name': name,
          'code': code,
          'campus': campus,
          'buildingType': buildingType,
          'gender': gender,
          'numberOfFloors': numberOfFloors,
          'description': description,
          'status': status,
          if (supervisorId != null) 'supervisorId': supervisorId,
        },
      );
      await loadBuildings();
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to create building');
      return null;
    } finally {
      isSaving.value = false;
    }
  }

  Future<Map<String, dynamic>?> getBuildingDetails(String buildingId) async {
    try {
      final res = await api.dio.get('/accommodations/buildings/$buildingId');
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to load building');
      return null;
    }
  }

  Future<bool> updateBuilding(
    String buildingId,
    Map<String, dynamic> fields,
  ) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      await api.dio.patch(
        '/accommodations/buildings/$buildingId',
        data: fields,
      );
      await loadBuildings();
      return true;
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Update failed');
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<bool> deleteBuilding(String buildingId) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      await api.dio.delete('/accommodations/buildings/$buildingId');
      await loadBuildings();
      return true;
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Delete failed');
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<Map<String, dynamic>?> buildingStats() async {
    try {
      final res = await api.dio.get('/accommodations/buildings/stats');
      return Map<String, dynamic>.from(res.data as Map);
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> buildingStructure(String buildingId) async {
    try {
      final res = await api.dio.get(
        '/accommodations/buildings/$buildingId/structure',
      );
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to load structure');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> supervisorCandidates() async {
    try {
      final res = await api.dio.get(
        '/users',
        queryParameters: {'role': 'SUPERVISOR', 'limit': 100},
      );
      final data = res.data;
      final list = data is List
          ? data
          : (data is Map
                ? (data['items'] ?? data['data'] ?? const [])
                : const []);
      return (list as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return [];
    }
  }

  // ---------------------------------------------------------------------
  // Floors
  // ---------------------------------------------------------------------
  Future<List<FloorItem>> loadFloors({String? buildingId}) async {
    try {
      final res = await api.dio.get(
        '/accommodations/floors',
        queryParameters: {if (buildingId != null) 'buildingId': buildingId},
      );
      final list = (res.data as List? ?? const []);
      return list
          .whereType<Map>()
          .map((e) => FloorItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<bool> createFloor({
    required String buildingId,
    required int number,
    String? name,
  }) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      await api.dio.post(
        '/accommodations/floors',
        data: {
          'buildingId': buildingId,
          'number': number,
          if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
        },
      );
      return true;
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to create floor');
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<bool> updateFloor(String floorId, Map<String, dynamic> fields) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      await api.dio.patch('/accommodations/floors/$floorId', data: fields);
      return true;
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to update floor');
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<bool> deleteFloor(String floorId) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      await api.dio.delete('/accommodations/floors/$floorId');
      return true;
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to delete floor');
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  // ---------------------------------------------------------------------
  // Rooms
  // ---------------------------------------------------------------------
  Future<void> loadRooms({int page = 1}) async {
    isLoadingRooms.value = true;
    roomsError.value = null;
    try {
      final query = <String, dynamic>{'page': page, 'limit': 50};
      if (roomSearch.value.trim().isNotEmpty) {
        query['search'] = roomSearch.value.trim();
      }
      if (roomBuildingFilter.value != null &&
          roomBuildingFilter.value!.isNotEmpty) {
        query['buildingId'] = roomBuildingFilter.value!;
      }
      if (roomFloorFilter.value != null && roomFloorFilter.value!.isNotEmpty) {
        query['floorId'] = roomFloorFilter.value!;
      }
      if (roomStatusFilter.value != null &&
          roomStatusFilter.value!.isNotEmpty) {
        query['status'] = roomStatusFilter.value!;
      }
      if (roomGenderFilter.value != null &&
          roomGenderFilter.value!.isNotEmpty) {
        query['gender'] = roomGenderFilter.value!;
      }
      final res = await api.dio.get(
        '/accommodations/rooms',
        queryParameters: query,
      );
      final data = Map<String, dynamic>.from(res.data as Map);
      final items = (data['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => RoomItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      rooms.assignAll(items);
      roomsTotal.value = _intOf(data['total'], items.length);
    } on DioException catch (e) {
      roomsError.value = _messageOf(e, 'Failed to load rooms');
    } catch (e) {
      roomsError.value = e.toString();
    } finally {
      isLoadingRooms.value = false;
    }
  }

  Future<Map<String, dynamic>?> createRoom({
    required String floorId,
    required String roomNumber,
    String? name,
    String roomType = 'STANDARD',
    int capacity = 4,
    String? genderRestriction,
    String? description,
    bool isAccessible = false,
    String? specialNeeds,
  }) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      final res = await api.dio.post(
        '/accommodations/rooms',
        data: {
          'floorId': floorId,
          'roomNumber': roomNumber,
          'roomType': roomType,
          'capacity': capacity,
          if (name != null) 'name': name,
          if (genderRestriction != null) 'genderRestriction': genderRestriction,
          if (description != null) 'description': description,
          'isAccessible': isAccessible,
          if (specialNeeds != null) 'specialNeeds': specialNeeds,
        },
      );
      await loadRooms();
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to create room');
      return null;
    } finally {
      isSaving.value = false;
    }
  }

  Future<Map<String, dynamic>?> getRoomDetails(String roomId) async {
    try {
      final res = await api.dio.get('/accommodations/rooms/$roomId');
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to load room');
      return null;
    }
  }

  Future<bool> updateRoom(String roomId, Map<String, dynamic> fields) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      await api.dio.patch('/accommodations/rooms/$roomId', data: fields);
      await loadRooms();
      return true;
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to update room');
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<bool> deleteRoom(String roomId) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      await api.dio.delete('/accommodations/rooms/$roomId');
      await loadRooms();
      return true;
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to delete room');
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<int> generateBeds(
    String roomId, {
    int? count,
    String? bedType,
    bool accessible = false,
  }) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      final res = await api.dio.post(
        '/accommodations/rooms/$roomId/generate-beds',
        data: {'count': ?count, 'bedType': ?bedType, 'accessible': accessible},
      );
      final data = Map<String, dynamic>.from(res.data as Map);
      await loadRooms();
      return _intOf(data['created']);
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to generate beds');
      return -1;
    } finally {
      isSaving.value = false;
    }
  }

  // ---------------------------------------------------------------------
  // Beds
  // ---------------------------------------------------------------------
  Future<void> loadBeds({
    String? roomId,
    String? buildingId,
    int page = 1,
  }) async {
    isLoadingBeds.value = true;
    bedsError.value = null;
    try {
      final res = await api.dio.get(
        '/accommodations/beds',
        queryParameters: {
          'page': page,
          'limit': 200,
          'buildingId': ?buildingId,
          'roomId': ?roomId,
          'status': ?(bedStatusFilter.value?.isNotEmpty == true
              ? bedStatusFilter.value
              : null),
        },
      );
      final data = Map<String, dynamic>.from(res.data as Map);
      final items = (data['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => BedItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      beds.assignAll(items);
      bedsTotal.value = _intOf(data['total'], items.length);
    } on DioException catch (e) {
      bedsError.value = _messageOf(e, 'Failed to load beds');
    } catch (e) {
      bedsError.value = e.toString();
    } finally {
      isLoadingBeds.value = false;
    }
  }

  Future<Map<String, dynamic>?> getBedDetails(String bedId) async {
    try {
      final res = await api.dio.get('/accommodations/beds/$bedId');
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      bedsError.value = _messageOf(e, 'Failed to load bed');
      return null;
    }
  }

  Future<bool> updateBed(String bedId, Map<String, dynamic> fields) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      await api.dio.patch('/accommodations/beds/$bedId', data: fields);
      return true;
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to update bed');
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<bool> deleteBed(String bedId) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      await api.dio.delete('/accommodations/beds/$bedId');
      return true;
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to delete bed');
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<bool> releaseBed(String bedId, {String? reason}) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      await api.dio.post(
        '/accommodations/beds/$bedId/release',
        data: {'reason': ?reason},
      );
      return true;
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to release bed');
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  // ---------------------------------------------------------------------
  // Assets
  // ---------------------------------------------------------------------
  Future<void> loadAssets({int page = 1}) async {
    isLoadingAssets.value = true;
    assetsError.value = null;
    try {
      final query = <String, dynamic>{'page': page, 'limit': 100};
      if (assetSearch.value.trim().isNotEmpty) {
        query['search'] = assetSearch.value.trim();
      }
      if (assetCategoryFilter.value != null &&
          assetCategoryFilter.value!.isNotEmpty) {
        query['category'] = assetCategoryFilter.value!;
      }
      if (assetConditionFilter.value != null &&
          assetConditionFilter.value!.isNotEmpty) {
        query['condition'] = assetConditionFilter.value!;
      }
      if (assetStatusFilter.value != null &&
          assetStatusFilter.value!.isNotEmpty) {
        query['status'] = assetStatusFilter.value!;
      }
      final res = await api.dio.get(
        '/accommodations/assets',
        queryParameters: query,
      );
      final data = Map<String, dynamic>.from(res.data as Map);
      final items = (data['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => AssetItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      assets.assignAll(items);
      assetsTotal.value = _intOf(data['total'], items.length);
    } on DioException catch (e) {
      assetsError.value = _messageOf(e, 'Failed to load assets');
    } catch (e) {
      assetsError.value = e.toString();
    } finally {
      isLoadingAssets.value = false;
    }
  }

  Future<void> loadAssetStats() async {
    try {
      final res = await api.dio.get('/accommodations/assets/stats');
      assetStats.value = Map<String, dynamic>.from(res.data as Map);
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> createAsset(
    Map<String, dynamic> payload,
  ) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      final res = await api.dio.post('/accommodations/assets', data: payload);
      await loadAssets();
      await loadAssetStats();
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to register asset');
      return null;
    } finally {
      isSaving.value = false;
    }
  }

  Future<Map<String, dynamic>?> getAssetDetails(String assetId) async {
    try {
      final res = await api.dio.get('/accommodations/assets/$assetId');
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to load asset');
      return null;
    }
  }

  Future<bool> updateAsset(String assetId, Map<String, dynamic> fields) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      await api.dio.patch('/accommodations/assets/$assetId', data: fields);
      await loadAssets();
      return true;
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to update asset');
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<bool> deleteAsset(String assetId) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      await api.dio.delete('/accommodations/assets/$assetId');
      await loadAssets();
      return true;
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to delete asset');
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<bool> moveAsset(
    String assetId, {
    String? buildingId,
    String? floorId,
    String? roomId,
    String? notes,
  }) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      await api.dio.post(
        '/accommodations/assets/$assetId/move',
        data: {
          'buildingId': ?buildingId,
          'floorId': ?floorId,
          'roomId': ?roomId,
          'notes': ?notes,
        },
      );
      await loadAssets();
      return true;
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to move asset');
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<bool> updateAssetCondition(
    String assetId,
    String condition, {
    String? notes,
  }) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      await api.dio.post(
        '/accommodations/assets/$assetId/condition',
        data: {'condition': condition, 'notes': ?notes},
      );
      await loadAssets();
      return true;
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to update condition');
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  Future<void> loadAssetCategories() async {
    try {
      final res = await api.dio.get('/accommodations/asset-categories');
      final list = (res.data as List? ?? const []);
      categories.assignAll(
        list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
      );
    } catch (_) {}
  }

  final categories = RxList<Map<String, dynamic>>();

  // ---------------------------------------------------------------------
  // Maintenance
  // ---------------------------------------------------------------------
  Future<void> loadMaintenance({int page = 1}) async {
    isLoadingMaintenance.value = true;
    maintenanceError.value = null;
    try {
      final query = <String, dynamic>{'page': page, 'limit': 100};
      if (maintenanceStatusFilter.value != null &&
          maintenanceStatusFilter.value!.isNotEmpty) {
        query['status'] = maintenanceStatusFilter.value!;
      }
      if (maintenancePriorityFilter.value != null &&
          maintenancePriorityFilter.value!.isNotEmpty) {
        query['priority'] = maintenancePriorityFilter.value!;
      }
      if (maintenanceSearch.value.trim().isNotEmpty) {
        query['search'] = maintenanceSearch.value.trim();
      }
      final res = await api.dio.get('/maintenance', queryParameters: query);
      final data = Map<String, dynamic>.from(res.data as Map);
      final items = (data['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => MaintenanceItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      maintenance.assignAll(items);
      maintenanceTotal.value = _intOf(data['total'], items.length);
    } on DioException catch (e) {
      maintenanceError.value = _messageOf(e, 'Failed to load maintenance');
    } catch (e) {
      maintenanceError.value = e.toString();
    } finally {
      isLoadingMaintenance.value = false;
    }
  }

  Future<void> loadMaintenanceStats() async {
    try {
      final res = await api.dio.get('/maintenance/stats');
      maintenanceStats.value = Map<String, dynamic>.from(res.data as Map);
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> createMaintenance({
    String? buildingId,
    String? floorId,
    String? roomId,
    String? bedId,
    String? assetId,
    String? title,
    String category = 'GENERAL',
    String priority = 'MEDIUM',
    required String description,
    String? beforeImageUrl,
  }) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      final res = await api.dio.post(
        '/maintenance',
        data: {
          'buildingId': ?buildingId,
          'floorId': ?floorId,
          'roomId': ?roomId,
          'bedId': ?bedId,
          'assetId': ?assetId,
          'title': ?title,
          'category': category,
          'priority': priority,
          'description': description,
          'beforeImageUrl': ?beforeImageUrl,
        },
      );
      await loadMaintenance();
      await loadMaintenanceStats();
      return Map<String, dynamic>.from(res.data as Map);
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to submit maintenance');
      return null;
    } finally {
      isSaving.value = false;
    }
  }

  Future<MaintenanceItem?> getMaintenanceDetails(String id) async {
    try {
      final res = await api.dio.get('/maintenance/$id');
      return MaintenanceItem.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } on DioException catch (e) {
      maintenanceError.value = _messageOf(e, 'Failed to load request');
      return null;
    }
  }

  Future<MaintenanceItem?> updateMaintenance(
    String id,
    Map<String, dynamic> fields,
  ) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      final res = await api.dio.patch('/maintenance/$id', data: fields);
      await loadMaintenance();
      await loadMaintenanceStats();
      return MaintenanceItem.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to update maintenance');
      return null;
    } finally {
      isSaving.value = false;
    }
  }

  Future<MaintenanceItem?> assignMaintenance(
    String id, {
    String? technicianName,
    String? assignedTo,
    double? estimatedCost,
  }) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      final res = await api.dio.post(
        '/maintenance/$id/assign',
        data: {
          'technicianName': ?technicianName,
          'assignedTo': ?assignedTo,
          'estimatedCost': ?estimatedCost,
        },
      );
      await loadMaintenance();
      return MaintenanceItem.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to assign technician');
      return null;
    } finally {
      isSaving.value = false;
    }
  }

  Future<MaintenanceItem?> closeMaintenance(
    String id, {
    String? repairDescription,
    double? actualCost,
    String? afterImageUrl,
  }) async {
    isSaving.value = true;
    actionError.value = null;
    try {
      final res = await api.dio.post(
        '/maintenance/$id/close',
        data: {
          'repairDescription': ?repairDescription,
          'actualCost': ?actualCost,
          'afterImageUrl': ?afterImageUrl,
        },
      );
      await loadMaintenance();
      await loadMaintenanceStats();
      return MaintenanceItem.fromJson(
        Map<String, dynamic>.from(res.data as Map),
      );
    } on DioException catch (e) {
      actionError.value = _messageOf(e, 'Failed to close maintenance');
      return null;
    } finally {
      isSaving.value = false;
    }
  }

  // ---------------------------------------------------------------------
  // Occupancy report + downloads
  // ---------------------------------------------------------------------
  Future<void> loadOccupancyReport({String? buildingId}) async {
    isLoadingOccupancy.value = true;
    occupancyError.value = null;
    try {
      final res = await api.dio.get(
        '/accommodations/occupancy-report',
        queryParameters: {'buildingId': ?buildingId},
      );
      final data = Map<String, dynamic>.from(res.data as Map);
      occupancySummary.value = OccupancySummary.fromJson(
        Map<String, dynamic>.from(data['summary'] as Map? ?? const {}),
      );
      final list = (data['buildings'] as List? ?? const []);
      occupancyBuildings.assignAll(
        list
            .whereType<Map>()
            .map((e) => BuildingItem.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
    } on DioException catch (e) {
      occupancyError.value = _messageOf(e, 'Failed to load occupancy');
    } catch (e) {
      occupancyError.value = e.toString();
    } finally {
      isLoadingOccupancy.value = false;
    }
  }

  Future<Uint8List?> downloadReport(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    try {
      final res = await api.dio.get<List<int>>(
        path,
        queryParameters: query,
        options: Options(responseType: ResponseType.bytes),
      );
      final data = res.data;
      if (data == null) return null;
      return Uint8List.fromList(data);
    } catch (_) {
      return null;
    }
  }

  String _messageOf(DioException e, String fallback) {
    final body = e.response?.data;
    if (body is Map && body['message'] != null) {
      final msg = body['message'];
      if (msg is List) return msg.join(', ');
      return msg.toString();
    }
    return e.message ?? fallback;
  }
}
