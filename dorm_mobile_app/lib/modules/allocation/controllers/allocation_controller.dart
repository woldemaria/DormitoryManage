import 'package:dio/dio.dart';
import 'package:get/get.dart';

import '../../../core/network/api_client.dart';

/// Summary model used by the dashboard quick-view. Values now come from the
/// real backend (GET /allocations/stats/dashboard) instead of hardcoded data.
class StudentAllocationItem {
  final String studentId;
  final String fullName;
  final String department;
  final int year;
  final String status;
  final String? currentRoom;

  const StudentAllocationItem({
    required this.studentId,
    required this.fullName,
    required this.department,
    required this.year,
    required this.status,
    this.currentRoom,
  });
}

/// Dashboard summary controller. Kept for compatibility with the existing
/// admin dashboard; the full allocation management controllers live in
/// [AllocationManagementController].
class AllocationController extends GetxController {
  final ApiClient? api;
  AllocationController({this.api});

  final isSubmitting = false.obs;
  final error = RxnString();

  // Real values loaded from the backend; start at 0 (never fake numbers).
  final totalStudents = 0.obs;
  final allocatedCount = 0.obs;
  final pendingCount = 0.obs;
  final availableBeds = 0.obs;

  final selectedBuilding = ''.obs;
  final selectedRoomType = ''.obs;
  final selectedAcademicYear = ''.obs;
  final searchQuery = ''.obs;

  final selectedStudent = Rxn<StudentAllocationItem>();
  final selectedRoom = ''.obs;
  final notes = ''.obs;

  final students = <StudentAllocationItem>[].obs;

  double get allocationRate => totalStudents.value == 0
      ? 0
      : (allocatedCount.value / totalStudents.value) * 100;

  List<StudentAllocationItem> get filteredStudents {
    final q = searchQuery.value.trim().toLowerCase();
    if (q.isEmpty) return students;
    return students
        .where(
          (s) =>
              s.studentId.toLowerCase().contains(q) ||
              s.fullName.toLowerCase().contains(q) ||
              s.department.toLowerCase().contains(q),
        )
        .toList();
  }

  @override
  void onInit() {
    super.onInit();
    loadSummary();
  }

  /// Pulls live statistics from the backend.
  Future<void> loadSummary() async {
    final client = api;
    if (client == null) return;
    error.value = null;
    try {
      final res = await client.dio.get('/allocations/stats/dashboard');
      final data = res.data;
      if (data is Map) {
        totalStudents.value = _asInt(data['totalStudents']);
        allocatedCount.value = _asInt(data['allocatedStudents']);
        pendingCount.value = _asInt(data['unallocatedStudents']);
        availableBeds.value = _asInt(data['availableBeds']);
      }
    } on DioException catch (e) {
      final body = e.response?.data;
      error.value = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Failed to load allocation summary');
    } catch (e) {
      error.value = e.toString();
    }
  }

  void selectStudent(StudentAllocationItem item) {
    selectedStudent.value = item;
    error.value = null;
  }

  /// Allocates the selected student to the selected room via the real API.
  /// The backend picks the first genuinely available bed in that room.
  Future<bool> confirmAllocationBackend() async {
    final current = selectedStudent.value;
    if (current == null) {
      error.value = 'Please select a student first';
      return false;
    }
    final client = api;
    if (client == null) {
      error.value = 'API client unavailable';
      return false;
    }

    isSubmitting.value = true;
    error.value = null;
    try {
      await client.dio.post(
        '/allocations',
        data: {
          'studentId': current.studentId,
          'building': selectedBuilding.value,
          'roomType': selectedRoomType.value,
          'academicYear': selectedAcademicYear.value,
          'room': selectedRoom.value,
          'notes': notes.value.trim(),
        },
      );
      await loadSummary();
      return true;
    } on DioException catch (e) {
      final body = e.response?.data;
      final message = body is Map && body['message'] != null
          ? body['message'].toString()
          : (e.message ?? 'Allocation failed');
      error.value = e.response?.statusCode == 409
          ? 'Conflict: $message'
          : message;
      return false;
    } catch (e) {
      error.value = e.toString();
      return false;
    } finally {
      isSubmitting.value = false;
    }
  }

  int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}
