import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dorm_mobile_app/core/network/api_client.dart';
import 'package:dorm_mobile_app/modules/allocation/controllers/allocation_management_controller.dart';

/// Fake Dio adapter returning canned responses per path.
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
      _encode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  String _encode(dynamic body) {
    if (body is String) return body;
    return jsonEncode(body);
  }

  @override
  void close({bool force = false}) {}
}

AllocationManagementController _controller(Map<String, dynamic> handlers) {
  final client = ApiClient(baseUrl: 'http://test.local');
  client.dio.httpClientAdapter = _FakeAdapter(handlers);
  return AllocationManagementController(api: client);
}

void main() {
  group('AllocationManagementController', () {
    test('loads dashboard statistics from the backend', () async {
      final controller = _controller({
        '/allocations/stats/dashboard': {
          'totalStudents': 120,
          'eligibleStudents': 100,
          'ineligibleStudents': 20,
          'allocatedStudents': 80,
          'pendingStudents': 5,
          'unallocatedStudents': 15,
          'totalBeds': 150,
          'availableBeds': 70,
          'occupiedBeds': 80,
          'reservedBeds': 5,
          'maintenanceBeds': 5,
          'allocationCompletionPercentage': 80.0,
          'bedOccupancyPercentage': 53.3,
          'buildings': [
            {
              'id': 'b1',
              'name': 'Block A',
              'code': 'BLD-A',
              'gender': 'MALE',
              'totalRooms': 10,
              'totalBeds': 20,
              'occupiedBeds': 12,
              'availableBeds': 8,
              'reservedBeds': 0,
              'maintenanceBeds': 0,
              'occupancyPercentage': 60.0,
            },
          ],
          'rooms': {
            'totalRooms': 10,
            'fullyOccupied': 3,
            'partiallyOccupied': 4,
            'empty': 2,
            'maintenance': 1,
            'occupancyPercentage': 60.0,
          },
          'genderOccupancy': [
            {'gender': 'MALE', 'totalStudents': 60, 'allocatedStudents': 40},
          ],
          'departmentOccupancy': [
            {
              'department': 'Computer Science',
              'totalStudents': 30,
              'allocatedStudents': 20,
            },
          ],
          'recentAllocations': [
            {
              'id': 'a1',
              'status': 'ACTIVE',
              'student_id': 'STU-1001',
              'full_name': 'Abebe Kebede',
              'building_code': 'BLD-A',
              'room_number': '101',
              'bed_number': '1',
            },
          ],
        },
      });

      await controller.loadDashboard();

      final d = controller.dashboard.value;
      expect(d, isNotNull);
      expect(d!.totalStudents, 120);
      expect(d.eligibleStudents, 100);
      expect(d.allocatedStudents, 80);
      expect(d.unallocatedStudents, 15);
      expect(d.availableBeds, 70);
      expect(d.allocationCompletionPercentage, 80.0);
      expect(d.buildings, hasLength(1));
      expect(d.buildings.first.code, 'BLD-A');
      expect(d.rooms.totalRooms, 10);
      expect(d.genderOccupancy.first.gender, 'MALE');
      expect(d.recentAllocations.first.fullName, 'Abebe Kebede');
      expect(controller.dashboardError.value, isNull);
    });

    test('loads paginated student allocation list with filters', () async {
      final controller = _controller({
        '/allocations/student-list': {
          'items': [
            {
              'id': 's1',
              'student_id': 'STU-1001',
              'full_name': 'Abebe Kebede',
              'gender': 'MALE',
              'year_of_study': 2,
              'department': 'Computer Science',
              'allocation_id': 'a1',
              'allocation_status': 'ACTIVE',
              'eligible_for_allocation': true,
              'building_code': 'BLD-A',
              'room_number': '101',
              'bed_number': '1',
            },
            {
              'id': 's2',
              'student_id': 'STU-1002',
              'full_name': 'Birtukan Seyoum',
              'gender': 'FEMALE',
              'year_of_study': 3,
              'department': 'Mechanical Engineering',
              'eligible_for_allocation': true,
            },
          ],
          'total': 2,
          'page': 1,
          'limit': 20,
        },
      });

      await controller.loadStudents(
        search: 'STU',
        status: 'ALLOCATED',
        gender: 'MALE',
      );

      expect(controller.students, hasLength(2));
      expect(controller.studentsTotal.value, 2);
      expect(controller.students.first.isAllocated, isTrue);
      expect(controller.students.first.location, 'BLD-A / 101 / 1');
      expect(controller.students[1].isAllocated, isFalse);
      expect(controller.students[1].statusLabel, 'Unallocated');
    });

    test('preview then confirm allocation batch', () async {
      final controller = _controller({
        '/allocations/auto-allocate/preview': {
          'batchId': 'batch-1',
          'academicYear': {'id': 'y1', 'name': '2024/2025'},
          'totalRows': 2,
          'registeredStudents': 2,
          'eligibleStudents': 2,
          'invalidRows': 0,
          'duplicateRows': 0,
          'alreadyAllocated': 0,
          'previewAllocated': 1,
          'noBedAvailable': 1,
          'rows': [
            {
              'rowNumber': 2,
              'studentId': 'STU-1001',
              'fullName': 'Abebe Kebede',
              'gender': 'MALE',
              'registrationStatus': 'REGISTERED',
              'allocationStatus': 'ALLOCATED',
              'building': 'BLD-A',
              'room': '101',
              'bed': '1',
              'priorityScore': 50,
              'reason': 'Assigned to BLD-A / 101 / 1',
            },
            {
              'rowNumber': 3,
              'studentId': 'STU-1002',
              'fullName': 'Birtukan Seyoum',
              'gender': 'FEMALE',
              'registrationStatus': 'REGISTERED',
              'allocationStatus': 'NO_BED_AVAILABLE',
              'error': 'No available bed in any eligible building',
            },
          ],
        },
        '/allocations/import/confirm': {
          'batchId': 'batch-1',
          'totalRows': 2,
          'allocatedStudents': 1,
          'awaitingAllocation': 1,
          'invalidRows': 0,
          'allocationFailures': 0,
          'report': [
            {
              'rowNumber': 2,
              'studentId': 'STU-1001',
              'fullName': 'Abebe Kebede',
              'gender': 'MALE',
              'registrationStatus': 'REGISTERED',
              'allocationStatus': 'ALLOCATED',
              'building': 'BLD-A',
              'room': '101',
              'bed': '1',
            },
          ],
        },
      });

      final preview = await controller.previewAllStudents();
      expect(preview, isNotNull);
      expect(preview!.batchId, 'batch-1');
      expect(preview.previewAllocated, 1);
      expect(preview.rows, hasLength(2));
      expect(preview.rows.first.isAllocated, isTrue);
      expect(preview.rows[1].displayStatus, 'No bed available');
      expect(preview.academicYear, '2024/2025');

      final confirmed = await controller.confirmPreview();
      expect(confirmed, isNotNull);
      expect(confirmed!.allocatedStudents, 1);
      expect(confirmed.awaitingAllocation, 1);
    });

    test('surfaces backend conflict errors on manual allocation', () async {
      final client = ApiClient(baseUrl: 'http://test.local');
      client.dio.httpClientAdapter = _FakeAdapter({
        '/allocations': {
          'status': 409,
          'body': {'message': 'Bed is currently OCCUPIED'},
        },
      });
      final controller = AllocationManagementController(api: client);

      final result = await controller.allocate(
        studentId: 's1',
        bedId: 'bed-1',
      );
      expect(result, isNull);
      expect(controller.allocationError.value, 'Bed is currently OCCUPIED');
    });

    test('loads and updates the allocation policy', () async {
      final controller = _controller({
        '/allocations/settings/policy': {
          'requireEligibility': true,
          'enforceGenderRestrictions': true,
          'packRooms': true,
          'priorities': [
            {
              'key': 'ACCESSIBILITY',
              'label': 'Accessibility',
              'weight': 100,
              'enabled': true,
            },
          ],
        },
      });

      final policy = await controller.loadPolicy();
      expect(policy, isNotNull);
      expect(policy!['enforceGenderRestrictions'], true);

      final updated = await controller.updatePolicy({
        'enforceGenderRestrictions': false,
        'packRooms': false,
      });
      expect(updated, isNotNull);
      expect(updated!['enforceGenderRestrictions'], true);
    });

    test('available accommodation cascade returns real backend data', () async {
      final controller = _controller({
        '/allocations/available/buildings': [
          {
            'id': 'b1',
            'name': 'Block A',
            'code': 'BLD-A',
            'available_beds': 4,
          },
        ],
        '/allocations/available/floors': [
          {'id': 'f1', 'number': 1, 'available_beds': 4},
        ],
        '/allocations/available/rooms': [
          {
            'id': 'r1',
            'room_number': '101',
            'room_type': 'DOUBLE',
            'capacity': 2,
            'available_beds': 2,
            'floor_id': 'f1',
          },
        ],
        '/allocations/available/beds': [
          {'id': 'bed1', 'bed_number': '1', 'status': 'AVAILABLE'},
          {'id': 'bed2', 'bed_number': '2', 'status': 'AVAILABLE'},
        ],
      });

      final buildings = await controller.availableBuildings();
      expect(buildings, hasLength(1));

      final floors = await controller.availableFloors('b1');
      expect(floors, hasLength(1));

      final rooms = await controller.availableRooms(buildingId: 'b1');
      expect(rooms, hasLength(1));

      final beds = await controller.availableBeds('r1');
      expect(beds, hasLength(2));
      expect(beds.every((b) => b['status'] == 'AVAILABLE'), isTrue);
    });

    test('cancels an allocation through the API', () async {
      final controller = _controller({
        '/allocations/alloc-1/cancel': {
          'id': 'alloc-1',
          'status': 'CANCELLED',
        },
        '/allocations/stats/dashboard': {'totalStudents': 0},
        '/allocations/student-list': {'items': [], 'total': 0},
      });

      final result = await controller.cancelAllocation(
        'alloc-1',
        reason: 'Withdrew',
      );
      expect(result, isNotNull);
      expect(result!['status'], 'CANCELLED');
    });
  });
}
