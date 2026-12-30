import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dorm_mobile_app/core/network/api_client.dart';
import 'package:dorm_mobile_app/modules/accommodations/controllers/accommodations_controller.dart';

class _FakeAdapter implements HttpClientAdapter {
  final Map<String, dynamic> handlers;
  final List<String> calls = [];

  _FakeAdapter(this.handlers);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add('${options.method} ${options.path}');
    final raw = handlers[options.path];
    if (raw == null) {
      return ResponseBody.fromString('{"message":"Not found"}', 404);
    }
    final status = raw is Map && raw['status'] is int
        ? raw['status'] as int
        : 200;
    final body = raw is Map && raw.containsKey('body') ? raw['body'] : raw;
    return ResponseBody.fromString(
      body is String ? body : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

AccommodationsController _controller(Map<String, dynamic> handlers) {
  final client = ApiClient(baseUrl: 'http://test.local');
  client.dio.httpClientAdapter = _FakeAdapter(handlers);
  return AccommodationsController(api: client);
}

void main() {
  group('AccommodationsController', () {
    test('loads paginated buildings and maps occupancy', () async {
      final controller = _controller({
        '/accommodations/buildings': {
          'items': [
            {
              'id': 'b1',
              'name': 'Block A',
              'code': 'BLK-A',
              'campus': 'Main Campus',
              'buildingType': 'DORMITORY',
              'gender': 'MALE',
              'numberOfFloors': 3,
              'floorCount': 3,
              'roomCount': 12,
              'totalBeds': 48,
              'occupiedBeds': 30,
              'availableBeds': 14,
              'reservedBeds': 2,
              'maintenanceBeds': 2,
              'occupancyPercentage': 62.5,
              'status': 'ACTIVE',
              'isAccessible': false,
            },
          ],
          'total': 1,
          'page': 1,
          'limit': 50,
        },
      });

      await controller.loadBuildings();

      expect(controller.buildings, hasLength(1));
      final b = controller.buildings.first;
      expect(b.name, 'Block A');
      expect(b.campus, 'Main Campus');
      expect(b.totalBeds, 48);
      expect(b.occupiedBeds, 30);
      expect(b.availableBeds, 14);
      expect(b.availableCapacity, 18);
      expect(b.occupancyPercentage, 62.5);
      expect(controller.buildingsError.value, isNull);
    });

    test('creates a building and surfaces backend conflict errors', () async {
      final controller = _controller({
        '/accommodations/buildings': {
          'status': 409,
          'body': {'message': "Building with code 'BLK-A' already exists"},
        },
      });

      final result = await controller.createBuilding(
        name: 'Block A',
        code: 'blk-a',
      );
      expect(result, isNull);
      expect(
        controller.actionError.value,
        "Building with code 'BLK-A' already exists",
      );
    });

    test('loads room list with filters and maps computed status', () async {
      final controller = _controller({
        '/accommodations/rooms': {
          'items': [
            {
              'id': 'r1',
              'roomNumber': '101',
              'roomType': 'FOUR_BED_ROOM',
              'capacity': 4,
              'floorId': 'f1',
              'floorNumber': 1,
              'buildingId': 'b1',
              'buildingName': 'Block A',
              'buildingCode': 'BLK-A',
              'genderRestriction': 'MALE',
              'isAccessible': false,
              'totalBeds': 4,
              'occupiedBeds': 4,
              'availableBeds': 0,
              'reservedBeds': 0,
              'maintenanceBeds': 0,
              'occupancyPercentage': 100.0,
              'status': 'FULL',
            },
          ],
          'total': 1,
          'page': 1,
          'limit': 50,
        },
      });

      controller.roomStatusFilter.value = 'FULL';
      controller.roomBuildingFilter.value = 'b1';
      await controller.loadRooms();

      expect(controller.rooms, hasLength(1));
      expect(controller.rooms.first.status, 'FULL');
      expect(controller.rooms.first.occupiedBeds, 4);
      expect(controller.rooms.first.buildingCode, 'BLK-A');
    });

    test('loads asset inventory and maps condition/location', () async {
      final controller = _controller({
        '/accommodations/assets': {
          'items': [
            {
              'id': 'a1',
              'assetName': 'Study Chair',
              'assetCode': 'CH-001',
              'category': 'BEDROOM_FURNITURE',
              'categoryName': 'Bedroom Furniture',
              'assetType': 'CHAIR',
              'buildingCode': 'BLK-A',
              'roomNumber': '101',
              'quantity': 4,
              'condition': 'DAMAGED',
              'status': 'ACTIVE',
              'location': 'BLK-A / 1 / 101',
            },
          ],
          'total': 1,
          'page': 1,
          'limit': 100,
        },
        '/accommodations/assets/stats': {
          'totalAssets': 1,
          'totalQuantity': 4,
          'totalPurchaseValue': 1802.0,
          'byCategory': [],
          'byCondition': [],
          'byStatus': [],
        },
      });

      await controller.loadAssets();
      await controller.loadAssetStats();

      expect(controller.assets, hasLength(1));
      final a = controller.assets.first;
      expect(a.assetName, 'Study Chair');
      expect(a.condition, 'DAMAGED');
      expect(a.location, 'BLK-A / 1 / 101');
      expect(a.quantity, 4);
      expect(controller.assetStats.value?['totalQuantity'], 4);
    });

    test('moves an asset and updates condition', () async {
      final controller = _controller({
        '/accommodations/assets/a1/move': {'id': 'a1', 'moved': true},
        '/accommodations/assets/a1/condition': {
          'id': 'a1',
          'condition': 'FAIR',
          'previous': 'DAMAGED',
        },
        '/accommodations/assets': {'items': [], 'total': 0},
        '/accommodations/assets/stats': {'totalAssets': 0},
      });

      final moved = await controller.moveAsset(
        'a1',
        roomId: 'r2',
        notes: 'Moved to room 102',
      );
      expect(moved, isTrue);

      final condition = await controller.updateAssetCondition(
        'a1',
        'FAIR',
        notes: 'Repaired',
      );
      expect(condition, isTrue);
    });

    test('runs a maintenance workflow and maps status', () async {
      final controller = _controller({
        '/maintenance': {
          'items': [
            {
              'id': 'm1',
              'title': 'Broken desk',
              'category': 'FURNITURE',
              'priority': 'HIGH',
              'description': 'Desk top cracked',
              'status': 'REPORTED',
              'buildingCode': 'BLK-A',
              'roomNumber': '101',
            },
          ],
          'total': 1,
          'page': 1,
          'limit': 100,
        },
        '/maintenance/m1': {
          'id': 'm1',
          'title': 'Broken desk',
          'category': 'FURNITURE',
          'priority': 'HIGH',
          'description': 'Desk top cracked',
          'status': 'ASSIGNED',
          'technicianName': 'T1',
        },
        '/maintenance/stats': {
          'total': 1,
          'byStatus': {'REPORTED': 1},
        },
      });

      await controller.loadMaintenance();
      await controller.loadMaintenanceStats();

      expect(controller.maintenance, hasLength(1));
      expect(controller.maintenance.first.status, 'REPORTED');
      expect(controller.maintenance.first.roomNumber, '101');
      expect(
        (controller.maintenanceStats.value?['byStatus'] as Map)['REPORTED'],
        1,
      );
    });

    test('loads occupancy report summary', () async {
      final controller = _controller({
        '/accommodations/occupancy-report': {
          'summary': {
            'totalBuildings': 2,
            'totalRooms': 20,
            'totalBeds': 80,
            'occupiedBeds': 60,
            'availableBeds': 20,
            'reservedBeds': 0,
            'maintenanceBeds': 0,
            'occupancyPercentage': 75.0,
          },
          'buildings': [
            {
              'id': 'b1',
              'name': 'Block A',
              'code': 'BLK-A',
              'status': 'ACTIVE',
              'totalBeds': 40,
              'occupiedBeds': 30,
              'availableBeds': 10,
              'occupancyPercentage': 75.0,
              'floorCount': 2,
              'roomCount': 10,
            },
          ],
          'rooms': [],
        },
      });

      await controller.loadOccupancyReport();

      final s = controller.occupancySummary.value;
      expect(s, isNotNull);
      expect(s!.totalBeds, 80);
      expect(s.occupiedBeds, 60);
      expect(s.occupancyPercentage, 75.0);
      expect(controller.occupancyBuildings, hasLength(1));
    });

    test('generates beds and propagates capacity conflict', () async {
      final controller = _controller({
        '/accommodations/rooms/r1/generate-beds': {
          'status': 409,
          'body': {
            'message': 'Room 101 capacity is 4; it already has 4 bed(s). Cannot add 1.',
          },
        },
      });

      final created = await controller.generateBeds('r1', count: 1);
      expect(created, -1);
      expect(controller.actionError.value, contains('capacity is 4'));
    });

    test('releases a bed and surfaces active-allocation conflict', () async {
      final controller = _controller({
        '/accommodations/beds/b1/release': {
          'status': 409,
          'body': {'message': 'Bed has no active allocation to release'},
        },
      });

      final ok = await controller.releaseBed('b1');
      expect(ok, isFalse);
      expect(controller.actionError.value, contains('no active allocation'));
    });
  });
}
